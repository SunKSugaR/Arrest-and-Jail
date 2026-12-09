local Core = require('modules/core')
local config = require('config')
local count = 0
IsDefined = function(value) return value ~= nil end
MaxF = math.max
AbsF, SinF, CosF, Deg2Rad = math.abs, math.sin, math.cos, math.rad
Vector4 = {new=function(x,y,z,w) return {X=x,Y=y,Z=z,W=w} end,
    Distance=function(a,b) return math.sqrt((a.X-b.X)^2+(a.Y-b.Y)^2+(a.Z-b.Z)^2) end}
GameInstance = {GetQuestsSystem=function(game) return game.quests end,
    GetTeleportationFacility=function(game) return game end}
EPreventionSystemInstruction={Active=1}
EPreventionHeatStage={Heat_3=3,Heat_5=5}
AAJHandcuffEquipment = {IsEquipped=function(player) return player.wearingCuffs == true end}
Max, FloorF = math.max, math.floor
GameTime = {GetSeconds=function(n)return n end}
NewObject = function(name)
    if name=='AAJConfinement' then return setmetatable({heatRetry=0},{__index=AAJConfinement}) end
    if name=='PreventionConsoleInstructionRequest' then return {} end
    if name=='AAJSavedPosition' then return {} end
    if name=='AAJSentenceClock' then return setmetatable({fraction=0},{__index=AAJSentenceClock}) end
    assert(name=='AAJArrestTransfer')
    return setmetatable({facilityWait=0, arrivalWait=0, entrySeen=false, clearRequests=0, clearRetry=0}, {__index=AAJArrestTransfer})
end
local function eq(a, b) assert(a == b, tostring(a) .. ' ~= ' .. tostring(b)) end
local function pos(x) return {x=x, y=0, z=0, yaw=0} end
local function copy(t)
    if type(t) ~= 'table' then return t end
    local c = {}; for k, v in pairs(t) do c[k] = copy(v) end; return c
end
local function fixture(stars, money)
    local a = {state={phase=0}, wanted=stars or 1, cash=money or 5000, owed=0,
        location=pos(0), cell=pos(100), exit=pos(200), active=true, officer=true,
        clock=10000, notices={}, teleports=0, timeChanges=0, charges=0}
    function a:notify(t) self.notices[#self.notices+1] = t end
    function a:canAct() return self.active, 'blocked' end
    function a:readState() return copy(self.state) end
    function a:writeState(s) if self.failSave then error('save failed') end; self.state=copy(s) end
    function a:clearState() self.state={phase=0} end
    function a:stars() return self.wanted end
    function a:locations(id)
        if id==2 then return copy(self.severeCell),copy(self.severeExit),copy(self.severeMeta) end
        return copy(self.cell), copy(self.exit), copy(self.prisonMeta)
    end
    function a:prisonReady() return self.prisonLoaded end
    function a:canStageTransfer() return false end
    function a:enterCell(p) p.kind,p.elapsed='booking',0;self:teleport(p.jail);return true end
    function a:returnArrestOrigin(p) self:teleport(p.origin);return true end
    function a:bookingArrived(p)
        local near = Core.distance(self:position(), p.jail) <= 2
        if not p.prison then return near end
        local ready = near and self:prisonReady(p.policy.facilityId, p.prison.roomOrigin)
            and (not self.nativePrison or self.prison:secured())
        if not (self.prison and self.prison.fixedWorld) then return ready end
        local landed = ready and self.stationary
        local confirmed = landed and p.landingSeen
        p.landingSeen = landed
        return confirmed
    end
    function a:openPrisonDoor() self.doorRequests=(self.doorRequests or 0)+1 end
    function a:officerNearby() return self.officer end
    function a:position() return copy(self.location) end
    function a:clearWanted() if not self.lockedPolice then self.wanted=0 end end
    function a:teleport(p)
        self.teleports=self.teleports+1
        if not self.blockTeleport then self.location=copy(p) end
    end
    function a:commitBooking(s,free)
        if self.failSave then error('save failed') end
        if self.state.phase==1 then return -2 end
        local paid=0
        if not free then
            paid=math.min(s.fine,self.cash)
            if paid>0 and self.failCharge then return -1 end
            self.cash=self.cash-paid
            if paid>0 then self.charges=self.charges+1 end
            self.owed=self.owed+(s.fine-paid)
        end
        local case=self.state.escapeCase or 0
        s.escapeCase=0
        s.blindfolded=(case==1 or case==2) and s.facilityId==2 and 1 or 0
        s.paid=paid;self:writeState(s)
        return paid
    end
    function a:gameTime() return self.clock end
    local quests = {}
    a.cuffFacts = {}
    function quests:GetFact(key)
        if key:match('^aaj_cuff_') then return a.cuffFacts[key] or 0 end
        return a.state[key:match('^arrest_jail_v1_(.+)')] or 0
    end
    function quests:SetFact(key,n)
        if key:match('^aaj_cuff_') then a.cuffFacts[key]=n; return end
        a.state[assert(key:match('^arrest_jail_v1_(.+)'))]=n
    end
    local time = {}
    function time:GetGameTime() return a.clock end
    function time:SetGameTimeBySeconds(n)
        if a.failTime then error('time failed') end
        a.clock=n; a.timeChanges=a.timeChanges+1
    end
    function a:tickSentence(clock, dt) return clock:Tick(quests,time,dt) end
    function a:serveRest(target) return AAJSentenceClock.ServeRest(quests,time,target) end
    function quests:GetFactStr(key)
        local name,axis=key:match('^arrest_jail_v1_(%w+)_(%w+)$')
        local point=a.state[({exit='release',cell='jail'})[name] or name]
        if axis=='valid' then return point and 1 or 0 end
        return point[axis]*1000
    end
    function quests:SetFactStr(key,value)
        local name,axis=key:match('^arrest_jail_v1_(%w+)_(%w+)$')
        name=({exit='release',escapeRoom='escapeRoom'})[name]
        assert(name)
        if axis=='valid' and value==0 then a.state[name]={} end
        if axis~='valid' then a.state[name][axis]=value/1000 end
    end
    a.quests=quests
    function a:player() return self end
    function a:GetGame() return self end
    function a:GetWorldPosition() return Vector4.new(self.location.x,self.location.y,self.location.z,1) end
    function a:Teleport(_,point,rotation) self:teleport({x=point.X,y=point.Y,z=point.Z,yaw=rotation.Yaw}) end
    function a:GetPreventionSystem() return self end
    function a:IsSystemEnabled() return not self.disabledPolice end
    function a:GetHeatStageAsInt() return self.wanted end
    function a:QueueRequest(request)
        eq(request.instruction,EPreventionSystemInstruction.Active)
        self.pursuits=(self.pursuits or 0)+1
        self.requestedHeat=request.heatStage
        if not self.delayHeat then self.wanted=request.heatStage end
    end
    a.observeConfinement=require('modules/game').observeConfinement
    local ledger={}
    function ledger:StartGearReturn() return not a.collectPrisonGear or a:collectPrisonGear() end
    function ledger:GearPending() return false end
    function ledger:Pending() return a.custody and a.custody:pending() or false end
    function ledger:Phase() return self.returnPhase or 2 end
    function ledger:BeginReturn() self.returnPhase=3 end
    function ledger:Return() return a.custody:restore() and 1 or 0 end
    function a:releaseEscapeCase() return AAJConfinement.EmergencyRelease(self,ledger) end
    function a:beginCheckout(...) return AAJSentenceCheckout.Begin(quests,...) end
    function a:confirmCheckoutArrival(...) return AAJSentenceCheckout.ConfirmArrival(quests,...) end
    function a:settleCheckout() return AAJSentenceCheckout.Settle(quests,time,self,ledger) end
    return Core.new(a,config), a
end
local function book(c) c:surrender(); c:update(.25); c:update(.25) end
local function test(name, f)
    local ok, err=pcall(f); if not ok then error(name .. ': ' .. tostring(err)) end
    count=count+1; print('PASS ' .. name)
end

test('one star: fine, sentence, confinement, natural release', function()
    local c,a=fixture(); book(c)
    eq(a.state.phase,1); eq(a.cash,4000); eq(a.state.remaining,60)
    a.location=pos(500); c:update(1); eq(a.location.x,100)
    c:update(59); c:update(.25)
    eq(a.state.phase,0); eq(a.location.x,200); eq(a.clock,31600); eq(a.charges,1)
end)
test('two stars: 2000 fine, 120 seconds and 12 game hours', function()
    local c,a=fixture(2); book(c)
    eq(a.cash,3000); eq(a.state.remaining,120); eq(a.state.releaseTime,53200)
end)
test('zero, five stars and unplaced severe facility do not arrest', function()
    for _,stars in ipairs({0,3,4,5}) do
        local c,a=fixture(stars); book(c); eq(a.state.phase,0); eq(a.charges,0); eq(a.teleports,0)
    end
end)
test('no configured cell refuses arrest', function()
    local c,a=fixture(); a.cell=nil; book(c); eq(a.wanted,1); eq(a.teleports,0)
end)
test('invalid exit refuses arrest', function()
    local c,a=fixture(); a.exit={x=0}; book(c); eq(a.wanted,1)
end)
test('no live officer in line of sight refuses arrest', function()
    local c,a=fixture(); a.officer=false; book(c); eq(a.wanted,1); eq(a.cash,5000)
end)
test('menu and restricted scene gate all progression', function()
    local c,a=fixture(); a.active=false; book(c); eq(a.wanted,1)
    a.active=true; book(c); a.active=false; c:update(500); eq(a.state.remaining,60)
end)
test('unpaid portion becomes save-local debt on admission', function()
    local c,a=fixture(2,500); book(c)
    eq(a.cash,0); eq(a.owed,1500); eq(a.state.fine,2000)
end)
test('zero balance does not call RemoveItem with zero', function()
    local c,a=fixture(1,0); book(c); eq(a.charges,0); eq(a.owed,1000)
end)
test('skip releases, advances time and cannot charge twice', function()
    local c,a=fixture(); book(c); c:startRelease(false); c:update(.25)
    eq(a.state.phase,0); eq(a.clock,31600)
    c:startRelease(false); c:update(.25); eq(a.charges,1); eq(a.timeChanges,1)
end)
test('double surrender during booking and sentence is ignored', function()
    local c,a=fixture(); c:surrender(); c:surrender(); c:update(.25); c:update(.25)
    c:surrender(); eq(a.charges,1)
end)
test('police reset timeout charges nothing and never teleports', function()
    local c,a=fixture(); a.lockedPolice=true; c:surrender(); c:update(c.config.policeTimeout)
    eq(c.pending,nil); eq(a.charges,0); eq(a.teleports,0)
end)
test('a lost first clear request retries without requiring a second knockdown',function()
    local c,a=fixture();local requests=0
    function a:clearWanted() requests=requests+1;if requests==2 then self.wanted=0 end end
    c:surrender();eq(requests,1);eq(a.wanted,1)
    c:update(.5);eq(requests,1);eq(a.charges,0)
    c:update(.5);eq(requests,2);eq(a.wanted,0)
    c:update(.25);c:update(.25);eq(a.state.phase,1);eq(a.charges,1)
end)
test('clear retries are bounded and stop on escalation or timeout',function()
    local c,a=fixture();local requests=0
    function a:clearWanted() requests=requests+1 end
    c:surrender();for i=1,10 do c:update(1) end
    eq(requests,5);eq(a.charges,0);assert(c.pending)
    c:update(2);eq(c.pending,nil);eq(a.teleports,0)
    c,a=fixture();requests=0
    function a:clearWanted() requests=requests+1 end
    c:surrender();a.wanted=3;c:update(1);eq(requests,1);eq(c.pending,nil)
end)
test('three star escalation cancels pending surrender', function()
    local c,a=fixture(); a.lockedPolice=true; c:surrender(); a.wanted=3; c:update(.25)
    eq(c.pending,nil); eq(a.charges,0)
end)
test('failed cell transfer never charges', function()
    local c,a=fixture(); a.blockTeleport=true; c:surrender(); c:update(.25); c:update(13)
    eq(c.pending,nil); eq(a.charges,0); eq(a.state.phase,0)
end)
test('failed deduction returns to arrest origin', function()
    local c,a=fixture(); a.failCharge=true; book(c)
    eq(a.location.x,0); eq(a.state.phase,0); eq(a.cash,5000)
end)
test('fact write failure leaves wallet intact and clears incomplete sentence', function()
    local c,a=fixture(); a.failSave=true
    local ok=pcall(function() book(c) end)
    eq(ok,false); eq(a.cash,5000); eq(a.owed,0); eq(a.state.phase,0); eq(a.location.x,0)
end)
test('load during jail preserves timer and does not deduct again', function()
    local c,a=fixture(); book(c); c:update(20)
    c=Core.new(a,config); c:update(1)
    eq(a.state.remaining,39); eq(a.charges,1)
end)
test('fractional serving time pauses in menus and resets on save load',function()
    local c,a=fixture();book(c)
    c:update(.75);eq(a.state.remaining,60)
    a.active=false;c:update(10);a.active=true
    c:update(.25);eq(a.state.remaining,59)
    c:update(.75);c:reset()
    c:update(.25);eq(a.state.remaining,59)
    c:update(.75);eq(a.state.remaining,58);eq(a.charges,1)
end)
test('load during release resumes once without adding time twice', function()
    local c,a=fixture(); book(c); c:startRelease(false)
    c=Core.new(a,config); c:update(.25); c:update(.25)
    eq(a.state.phase,0); eq(a.timeChanges,1); eq(a.charges,1)
end)
test('fresh save resets pending arrest and cannot inherit old sentence', function()
    local c,a=fixture(); c:surrender(); c:reset()
    a.state={phase=0}; a.cash=800; c:update(5)
    eq(a.cash,800); eq(a.state.phase,0); eq(a.teleports,0)
end)
test('failed release keeps durable intent and supports manual retry', function()
    local c,a=fixture(); book(c); a.blockTeleport=true
    c:startRelease(false); c:update(13)
    eq(a.state.phase,2); eq(a.clock,10000)
    c:update(1); eq(c.pending,nil)
    a.blockTeleport=false; c:startRelease(false); c:update(.25)
    eq(a.state.phase,0); eq(a.clock,31600)
end)
test('time write failure retains release and retries idempotently', function()
    local c,a=fixture(); book(c); c:startRelease(false); a.failTime=true
    eq(pcall(function() c:update(.25) end),false); eq(a.state.phase,2)
    a.failTime=false; c:reset(); c:update(.25); c:update(.25)
    eq(a.timeChanges,1); eq(a.state.phase,0)
end)
test('emergency release preserves money/debt and does not advance world time', function()
    local c,a=fixture(2,500); book(c); c:startRelease(true); c:update(.25)
    eq(a.state.phase,0); eq(a.clock,10000); eq(a.cash,0); eq(a.owed,1500)
end)
test('release does not rewind an already later world clock', function()
    local c,a=fixture(); book(c); a.clock=100000
    c:startRelease(false); c:update(.25); eq(a.clock,100000); eq(a.timeChanges,0)
end)
test('no exit uses the arrest origin', function()
    local c,a=fixture(); a.exit=nil; book(c); eq(a.state.release.x,0)
end)
test('active sentence snapshots survive location config changes', function()
    local c,a=fixture(); book(c); a.cell=pos(700); a.exit=pos(800)
    a.location=pos(500); c:update(1); eq(a.location.x,100)
    c:startRelease(false); c:update(.25); eq(a.location.x,200)
end)
test('non-finite positions are rejected', function()
    eq(Core.validPosition({x=0/0,y=0,z=0,yaw=0}),false)
    eq(Core.validPosition({x=math.huge,y=0,z=0,yaw=0}),false)
end)
local function prisonFixture()
    local c,a=fixture()
    a.prisonMeta={roomOrigin=pos(100),bed=pos(102.5),gate=pos(97.8)}
    a.exit=pos(96);a.prisonLoaded=true
    return c,a
end
test('model mode accepts before entities load but waits before transfer or charging', function()
    local c,a=prisonFixture();a.prisonLoaded=false;book(c)
    eq(a.wanted,0);eq(a.cash,5000);eq(a.teleports,0);assert(c.pending)
    a.prisonLoaded=true;c:update(.25);c:update(.25);eq(a.state.phase,1);eq(a.charges,1)
end)
test('model booking snapshots bed, gate, room and emergency return point', function()
    local c,a=prisonFixture();book(c)
    eq(a.state.prisonMode,1);eq(a.state.bed.x,102.5);eq(a.state.gate.x,97.8)
    eq(a.state.roomOrigin.x,100);eq(a.state.returnPoint.x,0)
end)
test('model cannot rest remotely or release before sentence ends', function()
    local c,a=prisonFixture();book(c);c:interact();eq(a.state.remaining,60)
    c:startRelease(false);eq(a.state.phase,1);eq(a.doorRequests,nil)
end)
test('bed rest serves time but keeps player inside until gate checkout', function()
    local c,a=prisonFixture();book(c);a.location=pos(102.5);c:interact()
    eq(a.state.remaining,0);eq(a.state.phase,1);eq(a.clock,31600);eq(a.location.x,102.5)
    c:interact();eq(a.state.phase,1)
    a.location=pos(97.8);c:interact()
    eq(a.state.phase,2);eq(a.doorRequests,1);eq(a.location.x,97.8)
    c:update(.25);eq(a.state.phase,2) -- cannot finish release through a closed wall/at the inside point
    a.location=pos(96);c:update(.25)
    eq(a.state.phase,0);eq(a.charges,1);eq(a.timeChanges,1)
end)
test('model natural expiry stays in jail and waits for player checkout', function()
    local c,a=prisonFixture();book(c);c:update(60)
    eq(a.state.remaining,0);eq(a.state.phase,1);eq(a.clock,31600);eq(c.pending,nil)
end)
test('model timer pauses if entity is missing after load', function()
    local c,a=prisonFixture();book(c);a.prisonLoaded=false;c:update(60)
    eq(a.state.remaining,60);eq(a.charges,1)
end)
test('model emergency returns to arrest origin even when entities fail', function()
    local c,a=prisonFixture();book(c);a.prisonLoaded=false;c:startRelease(true);c:update(.25)
    eq(a.location.x,0);eq(a.state.phase,0);eq(a.clock,10000);eq(a.cash,4000)
end)
test('load after bed rest does not add more hours or release remotely', function()
    local c,a=prisonFixture();book(c);a.location=pos(102.5);c:interact()
    c=Core.new(a,config);c:update(2)
    eq(a.state.phase,1);eq(a.timeChanges,1);eq(a.charges,1)
end)
test('load during model release reopens door and waits for walk-out', function()
    local c,a=prisonFixture();book(c);a.location=pos(102.5);c:interact()
    a.location=pos(97.8);c:interact();c=Core.new(a,config);c:update(.25)
    eq(a.doorRequests,2);eq(a.state.phase,2);eq(a.location.x,97.8)
    a.location=pos(96);c:update(.25);eq(a.state.phase,0);eq(a.timeChanges,1)
end)
test('free direct admission needs no police and never touches money or debt', function()
    local c,a=prisonFixture();a.wanted=0;a.officer=false;a.owed=789
    local commit=a.commitBooking
    function a:commitBooking(state,free) assert(free and state.fine==0);return commit(self,state,free) end
    c:directJail();c:update(.25)
    eq(a.state.phase,1);eq(a.state.remaining,60);eq(a.state.fine,0);eq(a.state.paid,0)
    eq(a.cash,5000);eq(a.owed,789);eq(a.state.returnPoint.x,0)
    a.location=pos(102.5);c:interact();a.location=pos(97.8);c:interact()
    a.location=pos(96);c:update(.25);eq(a.state.phase,0);eq(a.clock,31600)
end)
test('free admission clears existing pursuit without needing a target', function()
    local c,a=fixture(5);a.officer=false;c:directJail();c:update(.25);c:update(.25)
    eq(a.wanted,0);eq(a.state.phase,1);eq(a.charges,0);eq(a.owed,0)
end)
test('free admission still requires safe context and ready valid cell', function()
    local c,a=prisonFixture();a.active=false;c:directJail();eq(c.pending,nil);eq(a.teleports,0)
    a.active=true;a.prisonLoaded=false;c:directJail();eq(c.pending,nil)
    a.prisonLoaded=true;a.cell=nil;c:directJail();eq(c.pending,nil)
end)
test('free admission preserves debt on transfer failure and save failure', function()
    local c,a=fixture(0);a.blockTeleport=true;a.owed=500;c:directJail();c:update(13)
    eq(c.pending,nil);eq(a.state.phase,0);eq(a.owed,500);eq(a.charges,0)
    c,a=fixture(0);a.failSave=true;a.owed=500;c:directJail()
    eq(pcall(function() c:update(.25) end),false)
    eq(a.state.phase,0);eq(a.location.x,0);eq(a.owed,500);eq(a.cash,5000)
end)
test('free admission cannot duplicate a sentence or make future arrests free', function()
    local c,a=fixture(0);c:directJail();c:directJail();c:update(.25)
    local transfers=a.teleports;c:directJail();eq(a.teleports,transfers)
    c=Core.new(a,config);c:update(1);eq(a.state.fine,0);eq(a.charges,0)
    c:startRelease(true);c:update(.25);a.wanted=1;book(c)
    eq(a.state.fine,1000);eq(a.cash,4000);eq(a.charges,1)
end)
local function nativeFixture()
    local c,a=prisonFixture()
    a.nativePrison=true
    a.prison={secured=function()return a.secure==true end,isDoorOpen=function()return a.open==true end}
    return c,a
end

test('native booking waits for closed locked door before charging',function()
    local c,a=nativeFixture();book(c)
    eq(a.charges,0);eq(a.state.phase,0)
    a.secure=true;c:update(.25);eq(a.state.phase,1);eq(a.charges,1)
end)
test('native lock failure times out without charging',function()
    local c,a=nativeFixture();book(c);c:update(13)
    eq(a.charges,0);eq(a.state.phase,0);eq(a.location.x,0)
end)
test('native rest requires correct sentence and skips once, then native opening and walk-out',function()
    local c,a=nativeFixture();a.secure=true;book(c)
    a.location=pos(102.5);c:interact();eq(a.state.remaining,60)
    eq(a:serveRest(a.state.releaseTime+1),false);eq(a.state.remaining,60)
    eq(a:serveRest(a.state.releaseTime),true);eq(a.state.remaining,0);eq(a.timeChanges,1)
    c:update(.25);eq(a.state.phase,1)
    a.open=true;c:update(.25);eq(a.state.phase,2)
    a.location=pos(96);a.open=false;c:update(.25);eq(a.state.phase,2)
    a.open=true;c:update(.25);eq(a.state.phase,0);eq(a.timeChanges,1);eq(a.charges,1)
end)
test('native sleeping request pauses sentence, confinement and release',function()
    local c,a=nativeFixture();a.secure=true;book(c)
    a.nativeSleep={active=function()return true end}
    a.location=pos(999);local transfers=a.teleports
    c:update(90);eq(a.state.remaining,60);eq(a.teleports,transfers)
    c:startRelease(true);eq(a.state.phase,1)
end)
local function automaticFixture(stars)
    local c,a=fixture(stars)
    c.config=copy(config)
    a.down=true
    function a:isKnockedDown() return self.down end
    function a:arrestOfficerNearby(radius) eq(radius,5); return self.officer end
    function a:saveArrest(p)
        self.accepted=copy(p)
        self.state={phase=3}
    end
    function a:restoreArrest() return copy(self.accepted) end
    return c,a
end
test('actual knockdown accepts once and waits for recovery before teleport',function()
    local c,a=automaticFixture(2)
    c:pollArrest();eq(a.state.phase,3);eq(a.wanted,0);eq(a.teleports,0)
    for i=1,20 do c:pollArrest();c:update(.25) end
    eq(a.charges,0);eq(a.teleports,0)
    a.down=false;c:update(.25);c:update(.25)
    eq(a.charges,1);eq(a.state.stars,2);eq(a.state.profileId,1)
end)
test('officer can enter radius after knockdown starts',function()
    local c,a=automaticFixture();a.officer=false;c:pollArrest();eq(c.pending,nil)
    a.officer=true;c:pollArrest();assert(c.pending)
end)
test('zero wanted accident, disabled switch, unavailable facilities and blocked state do not arrest',function()
    for _,stars in ipairs({0,3,4,5}) do local c,a=automaticFixture(stars);c:pollArrest();eq(c.pending,nil);eq(a.wanted,stars) end
    local c,a=automaticFixture();c.config.knockdownArrest=false;c:pollArrest();eq(c.pending,nil)
    c.config.knockdownArrest=true;a.active=false;c:pollArrest();eq(c.pending,nil)
end)
test('accepted monetary and sentence snapshot survives configuration edits',function()
    local c,a=automaticFixture(2);c:pollArrest()
    c.config.finePerStar=9999;c.config.secondsPerStar=999;c.config.gameHoursPerStar=99
    a.down=false;c:update(.25);c:update(.25)
    eq(a.state.fine,2000);eq(a.state.remaining,120);eq(a.state.releaseTime,53200)
end)
test('accepted arrest reload resumes snapshot without charging twice',function()
    local c,a=automaticFixture(2);c:pollArrest();c:reset();a.down=false
    c:update(.25);c:update(.25);c:reset();c:update(.25)
    eq(a.charges,1);eq(a.state.phase,1);eq(a.state.stars,2)
end)
test('cancel during recovery clears saved intent without money changes',function()
    local c,a=automaticFixture();c:pollArrest();c:startRelease(true)
    eq(a.state.phase,0);eq(a.charges,0);eq(c.pending,nil)
    c:pollArrest();eq(c.pending,nil)
end)
test('failed transfer clears accepted intent and cannot resume charging on load',function()
    local c,a=automaticFixture();c:pollArrest();a.down=false;a.blockTeleport=true
    c:update(.25);c:update(13);eq(a.state.phase,0);eq(a.charges,0)
    c:reset();c:update(.25);eq(c.pending,nil)
end)
test('duplicate profile mappings fail closed; alternative mapping uses stable ID',function()
    local c,a=automaticFixture(2)
    c.config.offenderProfiles[2].stars={2,3,4};c:pollArrest();eq(c.pending,nil)
    c.config.offenderProfiles={{id=42,stars={2},enabled=true,facility=1,custody=0,restraint=0,fineScale=2,sentenceScale=3}}
    c:pollArrest();a.down=false;c:update(.25);c:update(.25)
    eq(a.state.profileId,42);eq(a.state.fine,4000);eq(a.state.remaining,360)
end)
test('AI takeover sees persisted acceptance and original heat before clearWanted',function()
    local c,a=automaticFixture(2)
    function a:onArrestAccepted()
        eq(self.state.phase,3);eq(self.wanted,2);assert(c.pending)
        self.takeovers=(self.takeovers or 0)+1
    end
    c:pollArrest();c:pollArrest();eq(a.takeovers,1);eq(a.wanted,0)
end)
test('effect recovery blocks transfer even after down state exits',function()
    local c,a=automaticFixture();a.recovering=true
    function a:canTransferAfterKnockdown() return not self.recovering end
    c:pollArrest();a.down=false;c:update(.25);eq(a.teleports,0);eq(a.charges,0)
    a.recovering=false;c:update(.25);c:update(.25);eq(a.state.phase,1);eq(a.charges,1)
end)
test('automatic arrest explains disabled, absent police and accepted states',function()
    local c,a=automaticFixture();c.config.knockdownArrest=false;c:pollArrest();eq(c.arrestStatus,'倒地自动逮捕已关闭')
    c.config.knockdownArrest=true;a.officer=false;c:pollArrest();assert(c.arrestStatus:find('下车警员'))
    a.officer=true;c:pollArrest();eq(c.arrestStatus,'已受理')
end)
test('real knockdown accepts with unloaded jail and starts facility timeout after recovery',function()
    local c,a=automaticFixture();a.prisonMeta={roomOrigin=pos(100),bed=pos(102),gate=pos(98)}
    a.prisonLoaded=false
    c:pollArrest();eq(a.state.phase,3);eq(a.wanted,0)
    c:update(20);eq(a.state.phase,3);eq(a.teleports,0);eq(a.charges,0)
    a.down=false;c:update(.25);assert(c.pending);eq(a.teleports,0)
    a.prisonLoaded=true;c:update(.25);c:update(.25);eq(a.state.phase,1);eq(a.charges,1)
end)
test('accepted arrest cancels without charge when facility stays unavailable',function()
    local c,a=automaticFixture();a.prisonMeta={roomOrigin=pos(100),bed=pos(102),gate=pos(98)}
    a.prisonLoaded=false;c:pollArrest();a.down=false;c:update(c.config.transferTimeout)
    eq(a.state.phase,0);eq(c.pending,nil);eq(a.charges,0);eq(a.teleports,0)
end)
test('warning surrender uses verified nearby officer without requiring crosshair',function()
    local c,a=automaticFixture();a.down=false;a.officer=false
    function a:warningOfficerNearby() return true end
    c:surrender();eq(a.state.phase,3);eq(a.wanted,0);eq(a.charges,0)
end)
local function custodyFixture()
    local c,a=fixture()
    c.config=copy(config);c.config.custodyEnabled=true
    local v={held=false,storeResult=0,returnReady=false,aborted=0,stores=0,returns=0}
    function v:pending()return self.held end
    function v:store()self.stores=self.stores+1;self.held=true;return self.storeResult,'custody pending' end
    function v:abort()self.aborted=self.aborted+1 end
    function v:restore()self.returns=self.returns+1;if self.returnReady then self.held=false end;return self.returnReady,'return pending' end
    function v:checkoutNotice(t)self.noticeText=t end
    v.notice=v.checkoutNotice
    a.custody=v
    return c,a,v
end
test('custody collection delays fine and sentence until inventory confirmed',function()
    local c,a,v=custodyFixture();book(c)
    eq(a.state.phase,0);eq(a.charges,0);eq(v.stores,1)
    v.storeResult=1;c:update(.25)
    eq(a.state.phase,1);eq(a.state.custodyPolicy,1);eq(a.charges,1)
end)
test('custody policy is fixed at acceptance despite settings changing',function()
    local c,a,v=custodyFixture();c:surrender();c.config.custodyEnabled=false
    c:update(.25);c:update(.25);eq(v.stores,1);eq(a.charges,0)
end)
test('custody store failure rolls back without charge and blocks new arrest',function()
    local c,a,v=custodyFixture();v.storeResult=-1;book(c)
    eq(a.state.phase,0);eq(a.location.x,0);eq(a.charges,0);eq(v.aborted,1)
    c:surrender();eq(c.pending,nil)
end)
test('charge failure after custody requests return',function()
    local c,a,v=custodyFixture();v.storeResult=1;a.failCharge=true;book(c)
    eq(v.aborted,1);eq(a.state.phase,0);eq(a.location.x,0)
end)
test('fact failure after custody restores cash and retains recoverable ledger',function()
    local c,a,v=custodyFixture();v.storeResult=1;a.failSave=true
    local ok=pcall(function()book(c)end);eq(ok,false)
    eq(a.cash,5000);eq(a.state.phase,0);eq(v.held,true);eq(v.aborted,1)
end)
test('release waits for original items even if option is disabled',function()
    local c,a,v=custodyFixture();v.storeResult=1;book(c);c.config.custodyEnabled=false
    c:startRelease(true);c:update(.25)
    eq(a.state.phase,2);eq(v.returns,1)
    v.returnReady=true;c:update(.25);eq(a.state.phase,0);eq(v.held,false)
    c:update(.25);eq(v.returns,2);eq(a.charges,1)
end)
test('release reload continues outstanding return once',function()
    local c,a,v=custodyFixture();v.storeResult=1;book(c);c:startRelease(true);c:reset()
    c:update(.25);c:update(.25);eq(a.state.phase,2)
    v.returnReady=true;c:update(.25);eq(a.state.phase,0);eq(a.charges,1)
end)
test('old sentence does not retroactively collect items',function()
    local c,a,v=custodyFixture();c.config.custodyEnabled=false;book(c)
    c.config.custodyEnabled=true;c:update(.25);eq(v.stores,0)
    c:startRelease(true);c:update(.25);eq(v.returns,0);eq(a.state.phase,0)
end)
test('enabled custody without module refuses admission before charging',function()
    local c,a=custodyFixture();a.custody=nil;book(c)
    eq(a.state.phase,0);eq(a.charges,0);eq(a.location.x,0)
end)
test('direct free admission also uses custody without charging',function()
    local c,a,v=custodyFixture();a.wanted=0;c:directJail();c:update(.25)
    eq(v.stores,1);eq(a.charges,0);v.storeResult=1;c:update(.25)
    eq(a.state.phase,1);eq(a.state.custodyPolicy,1);eq(a.charges,0)
end)
test('once release arrival is committed, walking away or closing the door cannot strand returns',function()
    local c,a,v=custodyFixture();v.storeResult=1;book(c)
    c:startRelease(true);c:update(.25)
    eq(a.state.releaseArrived,1);eq(v.returns,1)
    a.location=pos(999);c:update(20)
    eq(v.returns,2);assert(c.pending);eq(a.state.phase,2)
    v.returnReady=true;c:update(.25);eq(a.state.phase,0);eq(a.location.x,999)
end)

test('saved release arrival resumes without re-teleporting or requiring the door again',function()
    local c,a,v=custodyFixture();v.storeResult=1;book(c)
    c:startRelease(true);c:update(.25);eq(a.state.releaseArrived,1)
    a.location=pos(999);local teleports=a.teleports;c:reset()
    c:update(.25);c:update(20)
    eq(a.teleports,teleports);eq(a.location.x,999);eq(v.returns,2)
    v.returnReady=true;c:update(.25);eq(a.state.phase,0)
end)

test('normal prison arrival is required once, including an open native door',function()
    local c,a=nativeFixture();c.config=copy(config);c.config.custodyEnabled=true;a.secure=true
    local v={returns=0}
    function v:pending()return false end
    function v:store()return 1 end
    function v:restore()self.returns=self.returns+1;return self.ready end
    function v:checkoutNotice()end
    a.custody=v;book(c);a:serveRest(a.state.releaseTime)
    a.open=true;c:update(.25);eq(a.state.phase,2)
    c:update(.25);eq(v.returns,0) -- still at bed
    a.location=pos(96);a.open=false;c:update(.25);eq(v.returns,0)
    a.open=true;c:update(.25);eq(v.returns,1);eq(a.state.releaseArrived,1)
    a.open=false;a.location=pos(999);c:reset();c:update(.25);c:update(20)
    eq(v.returns,2);eq(a.location.x,999)
    v.ready=true;c:update(.25);eq(a.state.phase,0)
    -- A new admission must not inherit the last sentence's release arrival.
    a.wanted=0;c:directJail();c:update(.25);eq(a.state.phase,1)
    assert(a.state.releaseArrived~=1)
end)

test('normal release removes combat restrictions before returning and equipping custody items',function()
    local c,a=nativeFixture();c.config=copy(config);c.config.custodyEnabled=true;a.secure=true
    local cleaned,returns=false,0
    local collections=0
    function a:collectPrisonGear()
        assert(cleaned and self.state.releaseArrived==1)
        collections=collections+1
        return collections==2
    end
    a.restrictions={sync=function(_,state)
        eq(state.releaseArrived,1);eq(a.state.releaseArrived,1);cleaned=true
    end}
    a.custody={pending=function()return false end,store=function()return 1 end,checkoutNotice=function()end,
        restore=function()assert(cleaned,'equipment restored while restricted');returns=returns+1;return returns>2 end}
    book(c);a:serveRest(a.state.releaseTime);a.open=true;c:update(.25)
    c:update(.25);eq(cleaned,false);eq(returns,0) -- still inside, not yet authorized to restore
    a.location=pos(96);c:update(.25);eq(cleaned,true);eq(returns,1)
    eq(collections,1);c:update(.25);eq(returns,2);eq(a.state.gearCollected,1)
    cleaned=false;a.location=pos(999);a.prisonLoaded=false;c:reset();c:update(.25);c:update(.25)
    eq(cleaned,true);eq(returns,3);eq(collections,2);eq(a.state.phase,0)
end)

test('emergency return also clears restrictions before restoring equipment',function()
    local c,a,v=custodyFixture();v.storeResult=1;book(c)
    local cleaned=false
    a.restrictions={sync=function(_,state)eq(state.emergency,1);eq(state.releaseArrived,1);cleaned=true end}
    function v:restore()assert(cleaned);self.held=false;return true end
    c:startRelease(true);c:update(.25);eq(cleaned,true);eq(a.state.phase,0)
end)

local function severeFixture(stars)
    local c,a=nativeFixture();c.config=copy(config);c.config.severeArrestEnabled=true
    a.wanted=stars or 3;a.severeCell=pos(500);a.severeExit=pos(496)
    a.severeMeta={roomOrigin=pos(500),bed=pos(501),gate=pos(498)}
    a.activeFacility=2;a.secure=true
    function a:prisonReady(id)return self.prisonLoaded and (not id or id==self.activeFacility)end
    local v={held=false,stores=0,returns=0}
    function v:pending()return self.held end
    function v:store()self.stores=self.stores+1;self.held=true;return 1 end
    function v:restore()self.returns=self.returns+1;self.held=false;return true end
    function v:abort()self.aborted=true end
    function v:checkoutNotice()end
    a.custody=v
    return c,a,v
end

test('three and four stars use severe facility and forced custody, five remains unavailable',function()
    for _,stars in ipairs({3,4}) do
        local c,a,v=severeFixture(stars);book(c)
        eq(a.state.phase,1);eq(a.state.facilityId,2);eq(a.state.profileId,2)
        eq(a.state.jail.x,500);eq(a.state.returnPoint.x,0);eq(a.state.restraintPolicy,1)
        eq(a.state.remaining,stars*60);eq(a.state.fine,stars*1000);eq(v.stores,1)
        eq(a.state.custodyPolicy,1);eq(c.config.custodyEnabled,false)
    end
    local c,a,v=severeFixture(5);book(c);eq(a.charges,0);eq(v.stores,0);eq(a.wanted,5)
end)

test('severe feature off or missing location refuses before police clearing or custody',function()
    local c,a,v=severeFixture();c.config.severeArrestEnabled=false;book(c)
    eq(a.wanted,3);eq(a.teleports,0);eq(v.stores,0)
    c.config.severeArrestEnabled=true;a.severeCell=nil;book(c)
    eq(a.wanted,3);eq(a.teleports,0);eq(a.charges,0);eq(v.stores,0)
end)

test('wrong active facility cannot satisfy severe booking readiness',function()
    local c,a,v=severeFixture();a.activeFacility=1;book(c)
    eq(a.teleports,0);eq(v.stores,0);eq(a.charges,0)
    a.activeFacility=2;c:update(.25);c:update(.25)
    eq(a.state.phase,1);eq(a.state.facilityId,2)
end)

test('severe sentence retains snapshot after config changes and completes native rest and walk-out',function()
    local c,a,v=severeFixture();book(c)
    local releaseTime=a.state.releaseTime
    c.config.severeArrestEnabled=false;a.severeCell=pos(999);a.severeExit=pos(995)
    c:reset();a.location=pos(700);c:update(.25);eq(a.location.x,500)
    assert(a:serveRest(releaseTime));a.open=true;c:update(.25)
    eq(a.state.phase,2);eq(v.returns,0)
    a.location=pos(496);c:update(.25);eq(a.state.phase,0);eq(v.returns,1);eq(v.held,false)
end)

test('severe emergency release returns to arrest origin with original property',function()
    local c,a,v=severeFixture(4);book(c);c:startRelease(true);c:update(.25)
    eq(a.location.x,0);eq(a.state.phase,0);eq(v.returns,1);eq(a.timeChanges,0)
end)

test('free severe admission permits facility checks before enabling real arrest',function()
    local c,a,v=severeFixture();c.config.severeArrestEnabled=false;a.wanted=0
    c:directJail(3);c:update(.25)
    eq(a.state.phase,1);eq(a.state.facilityId,2);eq(a.state.remaining,180)
    eq(a.charges,0);eq(a.cash,5000);eq(v.stores,1)
end)

local function stagedFixture()
    local c,a=nativeFixture();a.prisonLoaded=false;a.secure=true
    function a:saveArrest(p)self.accepted=copy(p);self.accepted.transfer=nil;self.state={phase=3}end
    function a:restoreArrest()local p=copy(self.accepted);p.kind='police';p.elapsed=0;return p end
    function a:canPreparePrison()return true end
    function a:canStageTransfer() return true end
    function a:stageTransfer(p)
        if not p.staged then p.staged=true;self:saveArrest(p);self:teleport(pos(90)) end
        return true
    end
    return c,a
end

test('fixed admission waits outside without charge then verifies walls and lock',function()
    local c,a=stagedFixture();c:surrender();c:update(.25)
    eq(a.location.x,90);eq(a.charges,0);eq(a.state.phase,3)
    c:update(5);eq(a.teleports,1);eq(a.charges,0)
    a.prisonLoaded=true;c:update(.25);eq(a.location.x,100);eq(a.charges,0)
    a.secure=false;c:update(.25);eq(a.charges,0)
    a.secure=true;c:update(.25);eq(a.state.phase,1);eq(a.charges,1)
end)

test('fixed admission timeout and police escalation return to the arrest position',function()
    for _,escalation in ipairs({false,true}) do
        local c,a=stagedFixture();c:surrender();c:update(.25);eq(a.location.x,90)
        if escalation then a.wanted=2;c:update(.25) else c:update(30) end
        eq(a.location.x,0);eq(a.charges,0);eq(c.pending,nil)
    end
end)

test('free fixed admission can load remotely and still never charge',function()
    local c,a=stagedFixture();a.wanted=0;c:directJail();assert(c.pending)
    c:update(.25);eq(a.location.x,90);eq(a.charges,0)
    a.prisonLoaded=true;c:update(.25);c:update(.25)
    eq(a.state.phase,1);eq(a.charges,0);eq(a.state.fine,0)
end)

test('fixed free admission samples the landing twice and rolls back a fall',function()
    for _,fallAt in ipairs({'approach','cell','none'}) do
        local c,a=stagedFixture()
        a.cash=80000;a.owed=37;a.wanted=0
        a.prison.fixedWorld=true
        a.prison.world={approach=pos(90)}
        a.prison.belowLanding=require('modules/prison').belowLanding
        c:directJail();c:update(.25);eq(a.location.x,90)
        if fallAt=='approach' then a.location.z=-3;c:update(.25)
        else
            a.prisonLoaded=true;c:update(.25);eq(a.location.x,90)
            a.prisonLoaded=false;c:update(.25)
            a.prisonLoaded=true;c:update(.25);eq(a.location.x,90)
            c:update(.25);eq(a.location.x,100)
            c:update(.25);eq(a.state.phase,3)
            a.stationary=true;c:update(.25);eq(a.state.phase,3)
            if fallAt=='cell' then a.location.z=-3 end
            c:update(.25)
        end
        eq(a.state.phase,fallAt=='none' and 1 or 0)
        eq(a.location.x,fallAt=='none' and 100 or 0)
        eq(a.cash,80000);eq(a.owed,37);eq(a.charges,0)
    end
end)

test('physics lost after entry cannot commit a sentence',function()
    local c,a=stagedFixture();c:surrender();c:update(.25)
    a.prisonLoaded=true;c:update(.25);eq(a.location.x,100)
    a.prisonLoaded=false;c:update(.25);eq(a.charges,0)
    c:update(13);eq(a.location.x,0);eq(c.pending,nil)
end)

test('visit transfer blocks concurrent arrests and direct bookings',function()
    local c,a=stagedFixture();a.prison.visitPending={}
    c:surrender();eq(c.pending,nil);c:directJail();eq(c.pending,nil);eq(a.teleports,0)
end)

test('reload outside preserves rollback origin and resumes without repeat staging',function()
    local c,a=stagedFixture();c:surrender();c:update(.25);eq(a.location.x,90)
    c:reset();c:update(.25);eq(a.teleports,1);eq(a.charges,0)
    eq(c.pending.origin.x,0);eq(c.pending.staged,true)
    a.prisonLoaded=true;c:update(.25);c:update(.25)
    eq(a.state.phase,1);eq(a.charges,1);eq(a.state.returnPoint.x,0)
end)

test('emergency cancellation after staged reload returns without charging',function()
    local c,a=stagedFixture();c:surrender();c:update(.25);c:reset()
    c:startRelease(true);eq(a.location.x,0);eq(a.state.phase,0);eq(a.charges,0)
    c:update(.25);eq(c.pending,nil)
end)

test('reload after cell entry observes the existing teleport and settles only on arrival',function()
    local c,a=stagedFixture()
    c:surrender();c:update(.25);a.prisonLoaded=true;c:update(.25)
    eq(c.pending.kind,'booking');eq(a.teleports,2)
    function a:restoreArrest()
        local restored=copy(self.accepted);restored.kind='booking';restored.elapsed=0
        return restored
    end
    function a:clearWanted()error('Cell entry already followed police clearance')end
    a.secure=false
    for _=1,2 do
        c:reset();c:update(.25);eq(c.pending.kind,'booking');eq(a.teleports,2);eq(a.charges,0)
    end
    a.secure=true;c:update(.25);eq(a.charges,1);eq(a.state.phase,1);eq(a.teleports,2)
end)

test('ordinary escape requires a live outward crossing; heat loss preserves confinement recapture',function()
    local Layout=require('modules/layout')
    local c,a=fixture()
    c.config=copy(config)
    a.nativePrison,a.prisonLoaded=true,true
    a.prison={isDoorOpen=function()return true end,secured=function()return true end}
    local origin={x=20,y=30,z=2,yaw=54}
    a.state=Layout.snapshot(origin,1)
    a.state.phase,a.state.profileId,a.state.remaining=1,1,60
    function a:setFact(k,v)self.state[k]=v end
    function a:clearState()self.state={phase=0,escapeCase=self.state.escapeCase}end
    local function walk(y)
        a.location=Layout.world(origin,{x=0,y=y,z=.04});c:update(.25)
    end
    walk(-3);walk(-4.1);eq(a.state.phase,1)
    a.state.breached=1;walk(-3);walk(-3.4);eq(a.state.phase,1)
    c:reset();walk(-4.1);eq(a.state.phase,1) -- loading outside is not a crossing
    walk(-3.3);walk(-4.1);eq(a.state.phase,0);eq(a.state.escapeCase,2)
    a.wanted=0;c:update(.25);c:update(.25);eq(a.pursuits,1);eq(a.requestedHeat,3);eq(a.state.escapeCase,1)
    a.wanted=0;c:reset();c:update(3);eq(a.pursuits,1)
    a.severeMeta=Layout.snapshot(origin,2)
    a.severeCell,a.severeExit=a.severeMeta.jail,a.severeMeta.release
    a.custody={pending=function()return true end,store=function(_,recapture)assert(recapture);return 1 end}
    a.wanted=5;c:surrender();eq(c.pending,nil)
    a.wanted=1;c:surrender();eq(c.pending.policy.profileId,2);eq(c.pending.stars,1)
    c:update(.25);c:update(.25);eq(a.state.phase,1);eq(a.state.escapeCase,0);eq(a.state.facilityId,2)
    eq(a.state.blindfolded,1)
    c:reset();a.state.breached=1;walk(-3);walk(-3.4);eq(a.state.phase,1)
    assert(a:serveRest(a.state.releaseTime));eq(a.state.remaining,0)
end)

for _,scenario in ipairs({
    {name='wearing cuffs', worn=true, unlocked=0, expected=1},
    {name='with loose cuffs', worn=false, unlocked=0, expected=0},
    {name='after unlocking', worn=true, unlocked=1, expected=0},
}) do
    test('direct confinement escape ' .. scenario.name .. ' keeps five-star case across heat loss',function()
        local Layout=require('modules/layout')
        local c,a=fixture()
        a.nativePrison,a.prisonLoaded=true,true
        a.prison={isDoorOpen=function()return true end,secured=function()return true end}
        local origin={x=20,y=30,z=2,yaw=20}
        a.severeMeta=Layout.snapshot(origin,2)
        a.severeCell,a.severeExit=a.severeMeta.jail,a.severeMeta.release
        a.custody={pending=function()return false end,store=function(_,recapture)assert(not recapture);return 1 end}
        function a:setFact(k,v)self.state[k]=v end
        function a:clearState()self.state={phase=0,escapeCase=self.state.escapeCase}end
        c:directJail(4);c:update(.25);c:update(.25)
        eq(a.state.facilityId,2);eq(a.state.blindfolded,0);a.state.breached=1
        a.wearingCuffs=scenario.worn
        a.quests:SetFact('aaj_cuff_unlocked',scenario.unlocked)
        a.location=Layout.world(origin,{x=0,y=-2.9,z=.04});c:update(.25)
        a.location=Layout.world(origin,{x=0,y=-3.4,z=.04});c:update(.25)
        eq(a.state.phase,0);eq(a.state.escapeCase,4)
        c:reset();a.wanted=0;c:update(.25);c:update(.25);eq(a.state.escapeCase,3);eq(a.requestedHeat,5)
        eq(a.quests:GetFact('aaj_cuff_manual'),scenario.expected)
        for _,heat in ipairs({5,3,1}) do a.wanted=heat;c:surrender();eq(c.pending,nil) end
        a.custody={pending=function()return true end,retry=function()eq(a.state.escapeCase,0);a.returned=true end}
        function a:collectPrisonGear()return self.canCollect==true end
        c:startRelease(true);eq(a.state.escapeCase,0);eq(a.state.gearRecovery,1);assert(a.returned)
    end)
end

test('pending escape heat retries at two seconds and stops once observed',function()
    local c,a=fixture();a.state={phase=0,escapeCase=4}
    a.disabledPolice=true;c:update(3);eq(a.pursuits,nil)
    a.disabledPolice=false;a.delayHeat=true;c:update(.25);eq(a.pursuits,1)
    c:update(1.75);eq(a.pursuits,1);eq(a.state.escapeCase,4)
    c:update(.25);eq(a.pursuits,2)
    a.wanted=5;c:update(.25);eq(a.state.escapeCase,3)
    a.wanted=0;c:reset();c:update(3);eq(a.pursuits,2)
end)

test('corridor boundary excludes sideways, vertical and teleport travel',function()
    local origin={x=0,y=0,z=0,yaw=0}
    local boundary=require('modules/layout').anchors.release.y
    local function crossed(x1,y1,z1,x2,y2,z2)
        return AAJConfinement.CrossedExit(origin,Vector4.new(x1,y1,z1,1),Vector4.new(x2,y2,z2,1),boundary)
    end
    assert(crossed(0,-3,0,0,-4,0))
    assert(not crossed(2,-3,0,2,-4,0))
    assert(not crossed(0,-3,3,0,-4,3))
    assert(not crossed(0,1,0,0,-5,0))
end)
print(('Core: %d tests passed'):format(count))
