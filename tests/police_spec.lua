local Police=require('modules/police')
local function fixture()
    local api={allowed=true,phase=0,heat=2,notices={}}
    local bridge={calls={},resets=0,ready=true}
    function bridge:Reset() self.resets=self.resets+1 end
    function bridge:EndEncounter() self:Reset();self.ended=(self.ended or 0)+1 end
    function bridge:KnockdownReady() return self.ready end
    function bridge:Tick(player,enabled,accepted,radius,duration,cooldown,warning)
        self.calls[#self.calls+1]={player=player,enabled=enabled,accepted=accepted,radius=radius,duration=duration,cooldown=cooldown,warning=warning}
    end
    function api:canAct() return self.allowed end
    function api:readState() return {phase=self.phase} end
    function api:stars() return self.heat end
    function api:locations(id) if not self.noJail and (id~=2 or self.severePlaced) then return {x=0,y=0,z=0,yaw=0} end end
    function api:policeBridge() if not self.missing then return bridge end end
    function api:player() return self end
    function api:GetGame() return self end
    api.quests={GetFact=function(_,key)assert(key=='arrest_jail_v1_phase');return api.phase end}
    function api:GetPreventionSystem()return self end
    function api:GetHeatStageAsInt()return self.heat end
    function api:notify(t) self.notices[#self.notices+1]=t end
    local config={policeControlAI=true,knockdownArrest=true,policeApproachDistance=20,policeCommandSeconds=4,policeRetrySeconds=6,
        policeWarningSeconds=8,offenderProfiles=require('modules/profiles').defaults,finePerStar=1000,secondsPerStar=60,gameHoursPerStar=6}
    return Police.new(api,config),api,bridge,config
end
local count=0
local function test(name,fn) fn();count=count+1;print('PASS Police '..name) end
test('active pursuit passes bounded command policy',function()
    local p,a,b=fixture();p:update()
    local call=b.calls[1];assert(call.player==a and call.enabled and not call.accepted)
    assert(call.radius==20 and call.duration==4 and call.cooldown==6 and call.warning==8)
end)
test('AI off cleans owned commands',function()
    local p,a,b,c=fixture();p:update();c.policeControlAI=false;p:update()
    assert(b.resets==1 and p.bridge==nil and #b.calls==1)
end)
test('auto arrest off also disables control attacks',function()
    local p,a,b,c=fixture();c.knockdownArrest=false;p:update();assert(#b.calls==0)
end)
test('no heat and serving sentence never start attacks',function()
    local p,a,b=fixture();a.heat=0;p:update();assert(#b.calls==0)
    a.heat=5;a.phase=1;p:update();assert(#b.calls==0)
    a.phase=2;p:update();assert(#b.calls==0)
end)
test('accepted transaction stops attacks even with both toggles off',function()
    local p,a,b,c=fixture();c.knockdownArrest=false;c.policeControlAI=false;a.phase=3;a.heat=0;p:update()
    assert(#b.calls==1 and b.calls[1].accepted and not b.calls[1].enabled)
end)
test('restricted gameplay immediately resets command ownership',function()
    local p,a,b=fixture();p:update();a.allowed=false;p:update();assert(b.resets==1 and #b.calls==1)
end)
test('native sleep immediately resets command ownership',function()
    local p,a,b=fixture();p:update();a.nativeSleep={active=function()return true end};p:update();assert(b.resets==1)
end)
test('missing bridge reports once and does not crash booking',function()
    local p,a,b=fixture();a.missing=true;p:update();p:update();assert(#a.notices==1 and #b.calls==0)
end)
test('unsupported knockdown record is reported without repeated notices',function()
    local p,a,b=fixture();b.ready=false;p:update();p:update();assert(#a.notices==1)
end)
test('load resets cached bridge and acquires current service',function()
    local p,a,b=fixture();p:update();p:reset();assert(p.bridge==nil and b.resets==1)
    p:update();assert(#b.calls==2)
end)
test('clearing accepted state ends protection refresh',function()
    local p,a,b=fixture();a.phase=3;p:update();a.phase=0;a.heat=0;p:update()
    assert(b.resets==1 and #b.calls==1)
end)
test('unavailable profiles and missing jail cannot offer a false surrender window',function()
    local p,a,b=fixture();a.heat=3;p:update();assert(#b.calls==0)
    a.heat=2;a.noJail=true;p:update();assert(#b.calls==0)
end)
test('menu reset preserves encounter, no heat and lifecycle reset allow a new warning',function()
    local p,a,b=fixture();p:update();a.allowed=false;p:update();assert(not b.ended)
    a.allowed=true;a.heat=0;p:update();assert(b.ended==1)
    p:reset(true);assert(b.ended==2)
end)
test('severe pursuit requires both enabled policy and separate placement',function()
    local p,a,b,c=fixture();a.heat=4;c.severeArrestEnabled=true
    p:update();assert(#b.calls==0)
    a.severePlaced=true;p:update();assert(#b.calls==1 and b.calls[1].enabled)
    c.severeArrestEnabled=false;p:update();assert(#b.calls==1 and b.resets>0)
end)

print(('Police: %d lifecycle/policy contract tests passed; engine behavior requires in-game verification'):format(count))
