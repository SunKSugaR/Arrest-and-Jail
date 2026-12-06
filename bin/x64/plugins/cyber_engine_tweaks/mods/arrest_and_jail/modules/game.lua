local L = require('modules/localization')
-- CET bridge. No undocumented NPC AI override or private heat-stage call.
local Adapter = {}
Adapter.__index = Adapter
local PREFIX = 'arrest_jail_v1_'
local fields = {'remaining', 'releaseTime', 'stars', 'fine', 'paid', 'emergency', 'prisonMode',
    'schema','profileId','facilityId','custodyPolicy','restraintPolicy','sentenceSeconds','sentenceHours','automatic','testFree','releaseArrived','transferStaged','breached','blindfolded','gearCollected'}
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

function Adapter:readPositionFact(name)
    if self:fact(name .. '_valid') ~= 1 then return nil end
    local p = {}
    for _, key in ipairs({'x', 'y', 'z', 'yaw'}) do p[key] = self:fact(name .. '_' .. key) / 1000 end
    return p
end

function Adapter:writePositionFact(name, p)
    self:setFact(name .. '_valid', 0)
    for _, key in ipairs({'x', 'y', 'z', 'yaw'}) do self:setFact(name .. '_' .. key, p[key] * 1000) end
    self:setFact(name .. '_valid', 1)
end

function Adapter:readState()
    local state = {phase = self:fact('phase'), escapeCase = self:fact('escapeCase'), gearRecovery = self:fact('gearRecovery')}
    if state.phase ~= 0 then
        for _, key in ipairs(fields) do state[key] = self:fact(key) end
        state.jail, state.release = self:readPositionFact('cell'), self:readPositionFact('exit')
        if state.phase==3 then state.origin=self:readPositionFact('arrestOrigin') end
        if state.prisonMode == 1 then
            for _, key in ipairs({'roomOrigin','bed','gate','returnPoint'}) do state[key] = self:readPositionFact(key) end
        end
    end
    return state
end

function Adapter:writeState(state)
    if state.escapeCase ~= nil then self:setFact('escapeCase',state.escapeCase) end
    if state.phase==0 or state.phase==3 then
        Game.GetQuestsSystem():SetFactStr('aaj_cuff_unlocked',0)
    end
    for _, key in ipairs(fields) do self:setFact(key, state[key] or 0) end
    if state.jail then self:writePositionFact('cell', state.jail) end
    self:writePositionFact('exit', state.release)
    if state.origin then self:writePositionFact('arrestOrigin',state.origin) end
    if state.prisonMode == 1 then
        for _, key in ipairs({'roomOrigin','bed','gate','returnPoint'}) do
            if state[key] then self:writePositionFact(key,state[key]) end
        end
    end
    self:setFact('phase', state.phase) -- Commit marker written last.
end

function Adapter:saveArrest(p)
    local s={phase=3,stars=p.stars,jail=p.jail,release=p.release,origin=p.origin,automatic=p.automatic and 1 or 0,testFree=p.testFree and 1 or 0,transferStaged=p.staged and 1 or 0}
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
    local p={kind='police',elapsed=0,stars=s.stars,jail=s.jail,release=s.release,origin=s.origin,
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

function Adapter:writeRemaining(n) self:setFact('remaining', n) end
function Adapter:clearState() self:setFact('phase', 0) end
function Adapter:debt() return math.max(0, self:fact('debt')) end
function Adapter:setDebt(n) self:setFact('debt', n) end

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
function Adapter:preparePrisonTransfer(p)
    if not self:canPreparePrison(p.policy.facilityId,p.prison.roomOrigin) then return false end
    if p.staged then return true end
    local prison=self.prison
    local switchBlocked=prison.reason=='leave_current_facility_before_switch'
        and p.policy.facilityId==2 and self:fact('escapeCase')>0
    if not switchBlocked and (not prison.devicesReady or not prison.fixedWorld or prison.facilityId~=p.policy.facilityId) then return false end
    p.staged=true
    local ok,err=pcall(function() self:saveArrest(p) end)
    if not ok then p.staged=nil;error(err) end
    p.facilityWait=0
    self:teleport(prison.world.approach)
    self:notify(L("AAJ-UI-112"))
    return true
end

function Adapter:prisonReady(facilityId,expectedOrigin)
    if not self.prison or not self.prison.ready or (facilityId and self.prison.facilityId~=facilityId) then return false end
    if expectedOrigin then
        local Core=require('modules/core')
        if not Core.validPosition(self.prison.origin) or Core.distance(self.prison.origin,expectedOrigin)>.01
            or math.abs((self.prison.origin.yaw-expectedOrigin.yaw+180)%360-180)>.01 then return false end
    end
    return true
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
    local request = NewObject('PreventionConsoleInstructionRequest')
    request.instruction = EPreventionSystemInstruction.Safe
    request.heatStage = EPreventionHeatStage.Heat_0
    Game.GetPlayer():GetPreventionSystem():QueueRequest(request)
end

local function moneyID() return ItemID.FromTDBID(TweakDBID.new('Items.money')) end
function Adapter:money() return Game.GetTransactionSystem():GetItemQuantity(Game.GetPlayer(), moneyID()) end
function Adapter:takeMoney(amount)
    return Game.GetTransactionSystem():RemoveItem(Game.GetPlayer(), moneyID(), amount)
end
function Adapter:giveMoney(amount)
    if not Game.GetTransactionSystem():GiveItem(Game.GetPlayer(), moneyID(), amount) then error('Money refund failed') end
end

function Adapter:teleport(p)
    Game.GetTeleportationFacility():Teleport(Game.GetPlayer(), Vector4.new(p.x, p.y, p.z, 1), EulerAngles.new(0, 0, p.yaw))
end

function Adapter:gameTime() return GameTime.GetSeconds(Game.GetTimeSystem():GetGameTime()) end
function Adapter:advanceTimeTo(seconds)
    if seconds > self:gameTime() then Game.GetTimeSystem():SetGameTimeBySeconds(seconds) end
end

return Adapter
