local L = require('modules/localization')
-- CET bridge. No undocumented NPC AI override or private heat-stage call.
local Adapter = {}
Adapter.__index = Adapter
local PREFIX = 'arrest_jail_v1_'
local fields = {'remaining', 'releaseTime', 'stars', 'fine', 'paid', 'emergency', 'prisonMode',
    'schema','profileId','facilityId','custodyPolicy','restraintPolicy','sentenceSeconds','sentenceHours','automatic','testFree','releaseArrived','transferStaged','transferEntered','breached','blindfolded','gearCollected'}
local Layout = require('modules/layout')

local function round(n)
    return n >= 0 and math.floor(n + 0.5) or math.ceil(n - 0.5)
end

local function clone(p)
    return p and {x=p.x, y=p.y, z=p.z, yaw=p.yaw} or nil
end

function Adapter.new()
    local self = setmetatable({points = {}, message = L("AAJ-UI-100")}, Adapter)
    local file = io.open('locations.json', 'r')
    if file then
        local text = file:read('*a'); file:close()
        local ok, points = pcall(json.decode, text)
        if ok and type(points) == 'table' then self.points = points end
    end
    return self
end

function Adapter:notify(text)
    local changed=self.message~=text
    self.message = text
    print('[Arrest and Jail] ' .. text)
    if changed then pcall(function()
        local bridge=self:arrestBridge()
        if bridge then bridge:ShowNotice(self:player(),text) end
    end) end
end

function Adapter:fact(name) return Game.GetQuestsSystem():GetFactStr(PREFIX .. name) end
function Adapter:setFact(name, value) Game.GetQuestsSystem():SetFactStr(PREFIX .. name, round(value)) end

-- Keep signed thousandths as integers across CET's RTTI boundary. Passing a
-- world position through a Float here can change an existing save on checkout.
local positions = {'jail','release','origin','roomOrigin','bed','gate','returnPoint'}

local function toSnapshot(state)
    local snapshot = NewObject('AAJSentenceSnapshot')
    snapshot.phase = state.phase
    snapshot.hasEscapeCase = state.escapeCase ~= nil
    snapshot.escapeCase = state.escapeCase or 0
    for _, key in ipairs(fields) do snapshot[key] = round(state[key] or 0) end
    for _, key in ipairs(positions) do
        local point = state[key]
        if point then
            local saved = NewObject('AAJSavedPosition')
            for _, axis in ipairs({'x','y','z','yaw'}) do saved[axis] = round(point[axis] * 1000) end
            snapshot[key] = saved
        end
    end
    return snapshot
end

function Adapter:readState()
    local snapshot = AAJSentenceSnapshot.Read(Game.GetQuestsSystem())
    local state = {phase=snapshot.phase, escapeCase=snapshot.escapeCase, gearRecovery=snapshot.gearRecovery}
    if state.phase == 0 then return state end
    for _, key in ipairs(fields) do state[key] = snapshot[key] end
    for _, key in ipairs(positions) do
        local p = snapshot[key]
        if p then state[key] = {x=p.x/1000, y=p.y/1000, z=p.z/1000, yaw=p.yaw/1000} end
    end
    return state
end

function Adapter:writeState(state)
    assert(toSnapshot(state):Save(Game.GetQuestsSystem()), 'Missing sentence release position')
end

function Adapter:commitBooking(state, free)
    return toSnapshot(state):Book(self:player(), free)
end

function Adapter:saveArrest(p)
    local s={phase=3,stars=p.stars,jail=p.jail,release=p.release,origin=p.origin,automatic=p.automatic and 1 or 0,testFree=p.testFree and 1 or 0,transferStaged=p.staged and 1 or 0,transferEntered=p.kind=='booking' and 1 or 0}
    for k,v in pairs(p.policy) do s[k]=v end
    if p.prison then
        s.prisonMode=1
        s.roomOrigin,s.bed,s.gate,s.returnPoint=p.prison.roomOrigin,p.prison.bed,p.prison.gate,p.origin
    end
    self:writeState(s)
end

function Adapter:restoreArrest(s)
    local Core=require('modules/core')
    if s.schema~=2 or s.profileId<1 or (s.facilityId~=1 and s.facilityId~=2) or (s.custodyPolicy~=0 and s.custodyPolicy~=1) or (s.restraintPolicy~=0 and s.restraintPolicy~=1)
        or s.stars<1 or s.stars>5 or s.fine<0 or s.sentenceSeconds<=0 or s.sentenceHours<0
        or not Core.validPosition(s.jail) or not Core.validPosition(s.release) or not Core.validPosition(s.origin) then return nil end
    if s.facilityId==2 and s.prisonMode~=1 then return nil end
    local p={kind=s.transferEntered==1 and 'booking' or 'police',elapsed=0,stars=s.stars,jail=s.jail,release=s.release,origin=s.origin,
        automatic=s.automatic==1,testFree=s.testFree==1,staged=s.transferStaged==1,policy={}}
    for _,k in ipairs({'schema','profileId','facilityId','custodyPolicy','restraintPolicy','fine','sentenceSeconds','sentenceHours'}) do p.policy[k]=s[k] end
    if s.prisonMode==1 then
        if not Core.validPosition(s.roomOrigin) or not Core.validPosition(s.bed) or not Core.validPosition(s.gate) then return nil end
        p.prison={roomOrigin=s.roomOrigin,bed=s.bed,gate=s.gate}
    end
    return p
end

function Adapter:arrestBridge()
    return Game.GetScriptableServiceContainer():GetService(CName.new('AAJArrestBridge'))
end

function Adapter:player() return Game.GetPlayer() end
function Adapter:collectPrisonGear()
    local custody=self:custodyBridge()
    return custody and custody:StartGearReturn(self:player())
end
function Adapter:custodyBridge()
    return Game.GetScriptableSystemsContainer():Get(CName.new('AAJCustodySystem'))
end
function Adapter:policeBridge()
    return Game.GetScriptableServiceContainer():GetService(CName.new('AAJPoliceAI'))
end
function Adapter:onArrestAccepted()
    if self.prison and not self.prison.ready then self.prison:retry() end
    if self.police then
        local ok,err=pcall(function() self.police:update() end)
        if not ok then
            pcall(function() self.police:reset() end)
            print('[Arrest and Jail] AI takeover failed: '..tostring(err))
        end
    end
end

function Adapter:warningOfficerNearby()
    local bridge=self:policeBridge()
    return bridge and bridge:WarningActive() and self:arrestOfficerNearby(20) or false
end

function Adapter:isKnockedDown()
    local bridge=self:arrestBridge()
    return bridge and bridge:IsKnockedDown(Game.GetPlayer()) or false
end

function Adapter:canTransferAfterKnockdown()
    local bridge=self:arrestBridge()
    return bridge and bridge:CanTransfer(Game.GetPlayer()) or false
end

function Adapter:arrestOfficerNearby(radius)
    local bridge=self:arrestBridge()
    return bridge and bridge:OfficerNearby(Game.GetPlayer(),radius) or false
end

function Adapter:clearState() AAJSentenceSnapshot.Clear(Game.GetQuestsSystem()) end
function Adapter:debt() return math.max(0, self:fact('debt')) end

function Adapter:canAct(allowNativeSleep)
    if self.loading then return false, L("AAJ-UI-101") end
    local player = Game.GetPlayer()
    if not player or not player:IsAttached() then return false, L("AAJ-UI-102") end
    if GetSingleton('inkMenuScenario'):GetSystemRequestsHandler():IsPreGame() then return false, L("AAJ-UI-102") end
    if player:IsDeadNoStatPool() then return false, L("AAJ-UI-103") end
    if player:IsReplacer() or player:IsJohnnyReplacer() then return false, L("AAJ-UI-104") end
    local defs = Game.GetAllBlackboardDefs()
    local system = Game.GetBlackboardSystem()
    local ui = system:Get(defs.UI_System)
    local photo = system:Get(defs.PhotoMode)
    local bd = system:Get(defs.Braindance)
    local vehicle = system:Get(defs.UI_ActiveVehicleData)
    local psm = system:GetLocalInstanced(player:GetEntityID(), defs.PlayerStateMachine)
    if not ui or not photo or not bd or not vehicle or not psm then return false, L("AAJ-UI-105") end
    if ui:GetBool(defs.UI_System.IsInMenu) or ui:GetBool(defs.UI_System.CircularBlurEnabled)
        or photo:GetBool(defs.PhotoMode.IsActive) or bd:GetBool(defs.Braindance.IsActive)
        or Game.GetTimeSystem():IsTimeDilationActive('UI_TutorialPopup') then
        return false, L("AAJ-UI-106")
    end
    local abortingSleep=allowNativeSleep and self.nativeSleep and self.nativeSleep:active()
    if not abortingSleep and (psm:GetInt(defs.PlayerStateMachine.SceneTier) >= 3
        or psm:GetInt(defs.PlayerStateMachine.HighLevel) > 1) then
        return false, L("AAJ-UI-107")
    end
    -- UI vehicle data can lag behind a collision/ejection. Query the actual mount.
    local arrestBridge=self:arrestBridge()
    if not arrestBridge then return false, L("AAJ-UI-108") end
    if arrestBridge:IsPlayerMounted(player) then return false, L("AAJ-UI-109") end
    local possessionFact = Game.GetPlayerSystem():GetPossessedByJohnnyFactName()
    if Game.GetQuestsSystem():GetFactStr(possessionFact) == 1 then return false, L("AAJ-UI-110") end
    if StatusEffectSystem.ObjectHasStatusEffectWithTag(player, CName.new('CyberspacePresence')) then
        return false, L("AAJ-UI-111")
    end
    return true
end

function Adapter:position()
    local player = Game.GetPlayer()
    local p = player:GetWorldPosition()
    return {x=p.x, y=p.y, z=p.z, yaw=Quaternion.ToEulerAngles(player:GetWorldOrientation()).yaw}
end

function Adapter:locations(facilityId)
    facilityId=facilityId or 1
    if self.prison and self.prison:configured(facilityId) then
        local prison = Layout.snapshot(self.prison:placement(facilityId),facilityId)
        return prison.jail, prison.release, prison
    end
    if facilityId~=1 then return nil end
    return clone(self.points.jail), clone(self.points.release)
end

-- The fixed world's physical region loads near the player, even with an
-- AlwaysLoaded sector. Travel only to native ground before checking its walls.
function Adapter:canPreparePrison(facilityId,origin)
    return self.prison and not self.prison.visitPending and self.prison:isFixed(origin,facilityId) or false
end
function Adapter:canStageTransfer(p)
    if not self:canPreparePrison(p.policy.facilityId,p.prison.roomOrigin) then return false end
    local prison=self.prison
    local switchBlocked=prison.reason=='leave_current_facility_before_switch'
        and p.policy.facilityId==2 and self:fact('escapeCase')>0
    return switchBlocked or (prison.devicesReady and prison.fixedWorld and prison.facilityId==p.policy.facilityId) or false
end

function Adapter:stageTransfer(p)
    local point = self.prison.world.approach
    if not AAJArrestTransfer.Stage(self:player(), Vector4.new(point.x, point.y, point.z, 1), point.yaw) then return false end
    p.staged = true
    self:notify(L("AAJ-UI-112"))
    return true
end

function Adapter:enterCell(p)
    if not AAJArrestTransfer.Enter(self:player()) then return false end
    p.kind, p.elapsed = 'booking', 0
    return true
end

function Adapter:returnArrestOrigin()
    return AAJArrestTransfer.ReturnToOrigin(self:player())
end

function Adapter:prisonReady(facilityId,expectedOrigin,jail)
    if not self.prison or not self.prison.ready or (facilityId and self.prison.facilityId~=facilityId) then return false end
    if expectedOrigin then
        local Core=require('modules/core')
        if not Core.validPosition(self.prison.origin) or Core.distance(self.prison.origin,expectedOrigin)>.01
            or math.abs((self.prison.origin.yaw-expectedOrigin.yaw+180)%360-180)>.01 then return false end
    end
    return not jail or self.prison:entryReady(jail)
end

function Adapter:bookingArrived(p)
    local target = Vector4.new(p.jail.x, p.jail.y, p.jail.z, 1)
    if not p.prison then return AAJBookingArrival.AtDestination(self:player(), target) end
    if not self:prisonReady(p.policy.facilityId, p.prison.roomOrigin) then
        p.arrival = nil
        return false
    end
    local prison = self.prison
    p.arrival = p.arrival or NewObject('AAJBookingArrival')
    return p.arrival:Observe(self:player(), target, prison.bridge, prison.doorID, p.policy.facilityId, prison.fixedWorld == true)
end
function Adapter:openPrisonDoor()
    if not self.prison or not self.prison:setDoor(true) then error('Prison door entity is not ready') end
end

function Adapter:markPoint(name)
    local allowed, reason = self:canAct()
    if not allowed then return self:notify(reason) end
    if self:readState().phase ~= 0 then return self:notify(L("AAJ-UI-113")) end
    local old = self.points[name]
    self.points[name] = self:position()
    local file, err = io.open('locations.json', 'w')
    if not file then self.points[name] = old; error(err) end
    local result, writeErr = file:write(json.encode(self.points))
    file:close()
    if not result then self.points[name] = old; error(writeErr) end
    self:notify(L("AAJ-UI-114") .. name)
end

function Adapter:stars() return tonumber(Game.GetPlayer():GetPreventionSystem():GetHeatStageAsInt()) end

function Adapter:startEscapePursuit(stars)
    local system = Game.GetPlayer():GetPreventionSystem()
    if not system:IsSystemEnabled() then return false end
    local request = NewObject('PreventionConsoleInstructionRequest')
    request.instruction = EPreventionSystemInstruction.Active
    request.heatStage = stars==5 and EPreventionHeatStage.Heat_5 or EPreventionHeatStage.Heat_3
    system:QueueRequest(request)
    return true
end

function Adapter:officerNearby(maxDistance)
    local player = Game.GetPlayer()
    local target = Game.GetTargetingSystem():GetLookAtObject(player, true, false)
    if not target or not target:IsA(CName.new('NPCPuppet')) then return false end
    if not target:IsCharacterPolice() or target:IsDeadNoStatPool() or target:IsIncapacitated() then return false end
    local a, b = player:GetWorldPosition(), target:GetWorldPosition()
    return (a.x-b.x)^2 + (a.y-b.y)^2 + (a.z-b.z)^2 <= maxDistance^2
end

function Adapter:clearWanted()
    AAJArrestTransfer.ClearPursuit(self:player())
end

function Adapter:teleport(p)
    Game.GetTeleportationFacility():Teleport(Game.GetPlayer(), Vector4.new(p.x, p.y, p.z, 1), EulerAngles.new(0, 0, p.yaw))
end

function Adapter:gameTime() return GameTime.GetSeconds(Game.GetTimeSystem():GetGameTime()) end
function Adapter:tickSentence(clock, dt)
    return clock:Tick(Game.GetQuestsSystem(), Game.GetTimeSystem(), dt)
end
function Adapter:serveRest(target)
    return AAJSentenceClock.ServeRest(Game.GetQuestsSystem(), Game.GetTimeSystem(), target)
end
function Adapter:beginCheckout(emergency, ready, gateAccessible)
    return AAJSentenceCheckout.Begin(Game.GetQuestsSystem(), emergency, ready, gateAccessible)
end

function Adapter:confirmCheckoutArrival(distance, doorOpen)
    return AAJSentenceCheckout.ConfirmArrival(Game.GetQuestsSystem(), distance, doorOpen)
end

function Adapter:settleCheckout()
    return AAJSentenceCheckout.Settle(Game.GetQuestsSystem(), Game.GetTimeSystem(), self:player(), self:custodyBridge())
end

return Adapter
