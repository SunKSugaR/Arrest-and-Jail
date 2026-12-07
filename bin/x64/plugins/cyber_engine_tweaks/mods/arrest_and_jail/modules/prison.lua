local L = require('modules/localization')
local Core = require('modules/core')
local Layout = require('modules/layout')
local WorldLayout = require('modules/world_layout')
local Profiles = require('modules/profiles')
local Prison = {}
Prison.__index = Prison
local STATIC_TAG, DOOR_TAG = 'arrest_jail_cell_static_v3', 'aaj_prison_native_door_v1'
local BED_TAG = 'aaj_lab_bed_anchor_v1'
local SEVERE_TAG = 'aaj_prison_severe_static_v1'

function Prison.new(api)
    local self = setmetatable({api=api, layout={}, timer=0, ready=false, failed=false, world=WorldLayout}, Prison)
    local file = io.open('prison.json','r')
    if file then
        local text = file:read('*a'); file:close()
        local ok, data = pcall(json.decode,text)
        if not ok or type(data) ~= 'table' or (data.origin~=nil and not Core.validPosition(data.origin))
            or (data.severeOrigin~=nil and not Core.validPosition(data.severeOrigin)) then
            error('Invalid prison.json: restore a backup or remove this file and place the cell again')
        end
        self.layout = data
    end
    return self
end

function Prison:reset()
    if self.navigation then self.navigation:Clear() end
    self.navigation, self.navigationReady, self.navigationCount = nil, false, 0
    self.timer, self.ready, self.failed, self.requested, self.doorOpen = 0,false,false,false,nil
    self.origin, self.staticID, self.doorID, self.bedID, self.bridge = nil,nil,nil,nil,nil
    self.lockRequested, self.lockTimer, self.hackOffered = nil, 0, nil
    self.reason='reset'
    self.parts=nil
    self.facilityId=nil
    self.fixedWorld,self.wallCheckTimer,self.wallNPC,self.wallPlayer=nil,0,nil,nil
    self.worldBridge,self.floorReady=nil,nil
    self.devicesReady,self.visitPending=false,nil
    self.unreadyFor,self.retryWait,self.rebuilds=0,0,0
end

function Prison:retry()
    -- Reuse tagged entities on acceptance, but retry a previous readiness timeout.
    self:reset()
end

function Prison:diagnostic()
    return {ready=self.ready,failed=self.failed,requested=self.requested,
        timer=self.timer,reason=self.reason,parts=self.parts,origin=self.origin,facilityId=self.facilityId,
        unreadyFor=self.unreadyFor,rebuilds=self.rebuilds,
        navigationReady=self.navigationReady,navigationObstacles=self.navigationCount,
        fixedWorld=self.fixedWorld,wallNPC=self.wallNPC,wallPlayer=self.wallPlayer,floorReady=self.floorReady,devicesReady=self.devicesReady,
        visiting=self.visitPending~=nil}
end

function Prison:save()
    local text = json.encode(self.layout)
    local file, err = io.open('prison.json.tmp','w')
    if not file then error(err) end
    local ok, writeErr = file:write(text); file:close()
    if not ok then error(writeErr) end
    -- Keep a recoverable prior placement; never ship this local file in the mod.
    os.remove('prison.json.bak')
    local old = io.open('prison.json','r')
    if old then
        old:close()
        assert(os.rename('prison.json','prison.json.bak'))
    end
    assert(os.rename('prison.json.tmp','prison.json'))
end

function Prison:selectedFacility() return self.layout.selectedFacility==2 and 2 or 1 end
function Prison:getFacility(state)
    if state.prisonMode==1 and state.phase~=0 then return state.facilityId==2 and 2 or 1 end
    return self:selectedFacility()
end
function Prison:placement(id)
    if self.world then return self.world.origins[id] end
    if id==1 then return self.layout.origin end
    if id==2 then return self.layout.severeOrigin end
end

function Prison:isFixed(origin,id)
    local fixed=self.world and self.world.origins[id]
    return fixed and Core.validPosition(origin) and Core.distance(origin,fixed)<.01
        and math.abs((origin.yaw-fixed.yaw+180)%360-180)<.01 or false
end
function Prison:select(id)
    if id~=1 and id~=2 then return end
    local allowed,reason=self.api:canAct()
    if not allowed then return self.api:notify(reason) end
    if self.api:readState().phase~=0 or self.api.booking or self.visitPending then return self.api:notify(L("AAJ-UI-161")) end
    if self.api.nativeSleep and self.api.nativeSleep:active() then return self.api:notify(L("AAJ-UI-029")) end
    if self.origin and Core.distance(self.api:position(),self.origin)<8 then return self.api:notify(L("AAJ-UI-162")) end
    self.layout.selectedFacility=id;self.layout.activeFacility=nil;self:save();self:reset()
    self.api:notify(id==2 and L("AAJ-UI-163") or L("AAJ-UI-164"))
end

function Prison:getOrigin(state)
    if state.prisonMode == 1 and state.phase ~= 0 then return state.roomOrigin end
    local active=self.layout.activeFacility
    if type(active)=='table' and active.id==self:selectedFacility() and Core.validPosition(active.origin) then return active.origin end
    return self:placement(self:getFacility(state))
end

function Prison:configured(id)
    if id then return Core.validPosition(self:placement(id)) end
    return Core.validPosition(self:getOrigin({phase=0}))
end

function Prison:system()
    local ok, system = pcall(function() return Game.GetDynamicEntitySystem() end)
    if not ok or not system then error('Codeware DynamicEntitySystem is required for the cell model') end
    return system
end

local function entityPosition(entity)
    local p = entity:GetWorldPosition()
    return {x=p.x,y=p.y,z=p.z}
end

function Prison:create(system, tag, path, point)
    -- Tags, rather than cached IDs, prevent duplicates after Lua/session resets.
    for _, id in ipairs(system:GetTaggedIDs(CName.new(tag))) do
        local entity = system:GetEntity(id)
        if entity and Core.distance(entityPosition(entity),point) < .1
            and math.abs((entity:GetWorldYaw()-point.yaw+180)%360-180) < .1 then return id end
        system:DeleteEntity(id)
    end
    local spec = NewObject('DynamicEntitySpec')
    spec.templatePath = ResRef.FromString(path)
    spec.position = Vector4.new(point.x,point.y,point.z,1)
    spec.orientation = EulerAngles.ToQuat(EulerAngles.new(0,0,point.yaw))
    spec.persistState, spec.persistSpawn = false,false
    spec.alwaysSpawned, spec.spawnInView, spec.active = true,true,true
    spec.tags = {CName.new(tag)}
    return system:CreateEntity(spec)
end

function Prison:update(dt, state)
    self.devicesReady=false
    local facilityId=self:getFacility(state)
    local origin = self:getOrigin(state)
    if not Core.validPosition(origin) then self.ready=false;self.reason='not_configured'; return false end
    -- Old accepted sentences retain their location until release and departure.
    if self.world and state.phase==0 and not self:isFixed(origin,facilityId)
        and Core.distance(self.api:position(),origin)>=8 then
        self.layout.activeFacility=nil;self:save();self:reset()
        origin=self:placement(facilityId)
    end
    local fixedWorld=self:isFixed(origin,facilityId)
    if self.facilityId and self.facilityId~=facilityId then
        if self.origin and Core.distance(self.api:position(),self.origin)<8 then
            self.ready=false;self.reason='leave_current_facility_before_switch';return false
        end
        self:reset()
    end
    if self.origin and (Core.distance(origin,self.origin) > .01 or math.abs(origin.yaw-self.origin.yaw) > .01) then self:reset() end
    -- Keep probing after a timeout: streaming/device initialization may recover.
    -- A failed first load must not permanently require moving the prison.
    if self.failed then
        self.retryWait=(self.retryWait or 0)+dt
        if self.retryWait<2 then return false end
        dt=self.retryWait;self.retryWait=0
    end
    local system = self:system()
    if not system:IsReady() or not system:IsRestored() then self.ready=false;self.reason='dynamic_system_not_ready';return false end
    if self.retiringIDs then
        for _,id in ipairs(self.retiringIDs) do
            if system:GetEntity(id) then self.reason='waiting_facility_detach';return false end
        end
        self.retiringIDs=nil
    end
    if not self.requested then
        -- Retire only AAJ legacy cell entities; the replacement has no baked bed.
        for _,tag in ipairs({'arrest_jail_cell_static_v2','arrest_jail_cell_door_v2','aaj_native_door_probe_v1'}) do
            for _,id in ipairs(system:GetTaggedIDs(CName.new(tag))) do system:DeleteEntity(id) end
        end
        -- Only one live sleep anchor. Retire the opposite building and its
        -- devices before creating the selected facility; wait for detach.
        local opposite=facilityId==2 and STATIC_TAG or SEVERE_TAG
        local retireTags=fixedWorld and {STATIC_TAG,SEVERE_TAG} or {opposite}
        for _,tag in ipairs(retireTags) do
            for _,id in ipairs(system:GetTaggedIDs(CName.new(tag))) do
                local entity=system:GetEntity(id)
                if entity and Core.distance(self.api:position(),entityPosition(entity))<8 then
                    self.reason='leave_current_facility_before_switch';return false
                end
            end
        end
        local retired=false
        local retiring={}
        -- Both world shells stay loaded. Only the active bed/door pair moves;
        -- wait for old device detach before assigning the unique sleep tag.
        -- The same wait applies when restoring a pre-migration sentence.
        if self.world then
            local target=Layout.world(origin,Layout.forFacility(facilityId).nativeBed)
            for _,id in ipairs(system:GetTaggedIDs(CName.new(BED_TAG))) do
                local bed=system:GetEntity(id)
                if bed and Core.distance(entityPosition(bed),target)>.1 then
                    if Core.distance(self.api:position(),entityPosition(bed))<8 then
                        self.reason='leave_current_facility_before_switch';return false
                    end
                    retired=true
                end
            end
        end
        for _,tag in ipairs(retireTags) do
            for _,id in ipairs(system:GetTaggedIDs(CName.new(tag))) do
                system:DeleteEntity(id);retired=true;retiring[#retiring+1]=id
            end
        end
        if retired then
            for _,tag in ipairs({DOOR_TAG,BED_TAG}) do
                for _,id in ipairs(system:GetTaggedIDs(CName.new(tag))) do system:DeleteEntity(id);retiring[#retiring+1]=id end
            end
            self.retiringIDs=retiring
            self.reason='switching_facility';return false
        end
        self.facilityId=facilityId
        self.fixedWorld=fixedWorld
        local anchors=Layout.forFacility(facilityId)
        self.origin = {x=origin.x,y=origin.y,z=origin.z,yaw=origin.yaw}
        if not fixedWorld then
            self.staticID = self:create(system,facilityId==2 and SEVERE_TAG or STATIC_TAG,facilityId==2 and 'arrest_jail\\cell\\severe_static.ent' or 'arrest_jail\\cell\\cell_static.ent',origin)
        end
        self.doorID = self:create(system,DOOR_TAG,'base\\gameplay\\devices\\doors\\single_door\\single_door_1.ent',Layout.world(origin,anchors.nativeDoor))
        self.bedID = self:create(system,BED_TAG,'arrest_jail\\native_lab\\bed.ent',Layout.world(origin,anchors.nativeBed))
        self.requested = true
    end
    if state.prisonMode==1 and state.phase~=0 then
        local active=self.layout.activeFacility
        if self:selectedFacility()~=facilityId or type(active)~='table' or active.id~=facilityId
            or not Core.validPosition(active.origin) or Core.distance(active.origin,origin)>.01
            or math.abs(active.origin.yaw-origin.yaw)>.01 then
            -- Keep the snapshot building under the player after release/load,
            -- without overwriting a separately edited configured placement.
            self.layout.selectedFacility=facilityId
            self.layout.activeFacility={id=facilityId,origin={x=origin.x,y=origin.y,z=origin.z,yaw=origin.yaw}}
            self:save()
        end
    end
    local body = not fixedWorld and system:GetEntity(self.staticID) or nil
    local door,bed=system:GetEntity(self.doorID),system:GetEntity(self.bedID)
    if fixedWorld then
        self.worldBridge=self.worldBridge or Game.GetScriptableServiceContainer():GetService(CName.new('AAJPrisonWorld'))
        self.worldRegistered=self.worldBridge and self.worldBridge:Registered(facilityId) or false
        self.wallCheckTimer=(self.wallCheckTimer or 0)+dt
        if self.worldRegistered and (self.wallCheckTimer>=2 or self.wallNPC==nil) then
            self.wallNPC=self.worldBridge:WallHits(facilityId,CName.new('NPCBlocker'))
            self.wallPlayer=self.worldBridge:WallHits(facilityId,CName.new('PlayerBlocker'))
            self.wallCheckTimer=0
        elseif not self.worldRegistered then self.wallNPC,self.wallPlayer=0,0 end
    end
    self.navigation = self.navigation or Game.GetScriptableServiceContainer():GetService(CName.new('AAJPrisonNavigation'))
    self.parts={body=fixedWorld and self.worldRegistered or (body~=nil and body:IsAttached() and system:IsSpawned(self.staticID)),
        door=door~=nil and door:IsAttached() and system:IsSpawned(self.doorID),
        bed=bed~=nil and bed:IsAttached() and system:IsSpawned(self.bedID)}
    self.reason='entities_not_attached_or_spawned'
    self.timer = self.timer + dt
    -- IsSpawned + attached and a grace period confirm the runtime spawn, not physics cooking.
    self.ready = self.timer >= 1 and self.parts.body and self.parts.door and self.parts.bed
    if fixedWorld and not self.parts.body then self.reason='world_node_not_registered' end
    if self.ready then
        self.bridge = self.bridge or Game.GetScriptableServiceContainer():GetService(CName.new('AAJNativeDoorProbe'))
        self.parts.bridge=self.bridge~=nil
        self.parts.doorLogic=self.bridge and self.bridge:IsReady(self.doorID) or false
        self.parts.bedInteraction=self.bridge and self.bridge:IsBedReady(self.bedID) or false
        if self.bridge then
            -- A saved placement may be outside the camera. Ask the vanilla
            -- device task to initialize; only later readiness receipts count.
            if not self.parts.doorLogic then self.bridge:RequestInitialization(self.doorID) end
            if not self.parts.bedInteraction then self.bridge:RequestInitialization(self.bedID) end
            if not self.parts.doorLogic or not self.parts.bedInteraction then
                self.parts.doorDiagnostic=self.bridge:DeviceDiagnostic(self.doorID)
                self.parts.bedDiagnostic=self.bridge:DeviceDiagnostic(self.bedID)
            end
        end
        self.reason='native_device_not_ready'
        self.ready=self.parts.doorLogic and self.parts.bedInteraction
        if self.ready and not self.bridge:IsBedTagResolved(self.bedID) then
            self.reason='bed_scene_tag_unresolved'
            self.ready = self.bridge:RepairBedTag(self.bedID)
        end
    end
    -- Devices can initialize remotely; local physics cannot. Keep these receipts
    -- separate so admission can first travel to the safe exterior approach.
    self.devicesReady=self.ready
    if self.devicesReady and fixedWorld then
        local jail=state.jail or Layout.world(origin,Layout.forFacility(facilityId).jail)
        self.floorReady=self:hasFloor(jail)
    end
    if self.ready and fixedWorld and (not self.floorReady or self.wallNPC~=5 or self.wallPlayer~=5) then
        self.ready=false;self.reason='world_collision_not_ready'
    end
    if self.navigation then
        if self.ready then self.navigationReady=self.navigation:Ensure(fixedWorld and door or body,facilityId,fixedWorld)
        else self.navigation:Clear();self.navigationReady=false end
        self.navigationCount=self.navigation:Count()
    end
    if not self.ready then
        self.unreadyFor=(self.unreadyFor or 0)+dt
        if self.unreadyFor>=15 and not self.failed and self.reason~='world_collision_not_ready' then
            self.failed=true
            self.api:notify(L("AAJ-UI-165"))
        end
        -- Re-request only missing entities, at most three times per session/reset.
        -- Never rebuild around a serving player or during a native sleep scene.
        if self.unreadyFor>=25 and (self.rebuilds or 0)<3 and (state.phase==0 or state.phase==3)
            and ((not fixedWorld and not body) or not door or not bed)
            and not (self.api.nativeSleep and self.api.nativeSleep:active()) then
            self.requested=false;self.unreadyFor=0;self.timer=0
            self.rebuilds=(self.rebuilds or 0)+1
            self.reason='retry_missing_entities'
        end
    else
        self.unreadyFor,self.failed,self.retryWait=0,false,0
    end
    if self.ready then
        self.reason='ready'
        self.lockTimer = (self.lockTimer or 0) + dt
        local serving=state.phase==1 and (state.remaining or 0)>0
        local eligible=serving and fixedWorld and state.breached~=1 and state.blindfolded~=1
        local hack=eligible and ((state.profileId==2 and facilityId==2) or (state.profileId==1 and facilityId==1
            and self.api.config and self.api.config.severeArrestEnabled
            and self.api:fact('confinementCompleted')==1
            and Profiles.forPursuit(self.api.config,3,1)
            and self.worldBridge:Registered(2) and self:configured(2))) or false
        local locked = serving and state.breached~=1
            or self.api.booking == true
        local confirmed = self.bridge:IsLocked(self.doorID) == locked
            and (not locked or not self.bridge:IsOpen(self.doorID))
        if self.lockRequested ~= locked or self.hackOffered~=hack or (not confirmed and self.lockTimer >= 1) then
            if not self:requestLock(locked,hack) then self.ready=false;self.reason='door_request_rejected' end
        end
    end
    return self.ready
end

function Prison:requestLock(locked,hack)
    if not self.ready or not self.bridge then return false end
    self.api:setFact('escapeHack',hack and 1 or 0)
    if not self.bridge:SetSentenceLocked(self.doorID,locked) then return false end
    self.lockRequested=locked; self.lockTimer=0; self.hackOffered=hack
    return true
end

function Prison:setDoor(open)
    -- The native device owns animation and collision. Releasing only unlocks it.
    return self:requestLock(not open,false)
end

function Prison:secured()
    return self.ready and self.bridge:IsLocked(self.doorID) and not self.bridge:IsOpen(self.doorID)
end

function Prison:isDoorOpen()
    return self.ready and self.bridge:IsOpen(self.doorID) and not self.bridge:IsLocked(self.doorID)
end

function Prison:place()
    if self.world then return self.api:notify(L("AAJ-UI-166")) end
    local allowed, reason = self.api:canAct()
    if not allowed then return self.api:notify(reason) end
    if self.api:readState().phase ~= 0 then return self.api:notify(L("AAJ-UI-167")) end
    if self.api.nativeSleep and self.api.nativeSleep:active() then return self.api:notify(L("AAJ-UI-029")) end
    local player = self.api:position()
    if self.origin and Core.distance(player,self.origin) < 8 then return self.api:notify(L("AAJ-UI-168")) end
    local origin = Layout.world(player,{x=0,y=12,z=.3,yaw=0})
    if self:selectedFacility()==2 then self.layout.severeOrigin=origin else self.layout.origin=origin end
    self.layout.activeFacility=nil
    self.layout.previewReturn = player
    self:save()
    self:reset()
    self.api:notify(L("AAJ-UI-169"))
end

function Prison:hasFloor(jail)
    return self.worldBridge and self.worldBridge:SupportsLanding(Vector4.new(jail.x,jail.y,jail.z,1)) or false
end

function Prison:entryReady(jail)
    if not self.ready then return false end
    if not self.fixedWorld then return true end
    -- Distant positives can outlive the physical streaming region. Stage at
    -- the exterior first, then sample the actual saved destination on entry.
    return Core.distance(self.api:position(),jail)<=32 and math.abs(self.api:player():GetVelocity().z)<0.5 and self:hasFloor(jail)
end

function Prison:landed(jail)
    if not self.fixedWorld then return true end
    return self.worldBridge and self.worldBridge:StandingAtLanding(self.api:player(),Vector4.new(jail.x,jail.y,jail.z,1))
end

-- A teleport may still be pending. Only classify a fall in the destination's
-- horizontal footprint, never by comparing elevations across districts.
function Prison.belowLanding(position,target)
    return position.z<target.z-2 and (position.x-target.x)^2+(position.y-target.y)^2<=16
end

function Prison:statusText()
    if self.visitPending then return L("AAJ-UI-171") end
    if self.ready then return L("AAJ-UI-170") end
    if self.devicesReady and self.fixedWorld then
        if self.floorReady==false then return L("AAJ-UI-299") end
        return L("AAJ-UI-172")
    end
    if self.reason=='world_node_not_registered' then return L("AAJ-UI-173") end
    return L("AAJ-UI-174")
end

function Prison:visit()
    if self.api:readState().phase ~= 0 or self.api.booking then return self.api:notify(L("AAJ-UI-175")) end
    if self.visitPending then return self.api:notify(L("AAJ-UI-176")) end
    local allowed, reason = self.api:canAct()
    if not allowed then return self.api:notify(reason) end
    if not self.ready and not (self.fixedWorld and self.devicesReady) then return self.api:notify(self:statusText()) end
    self.layout.previewReturn = self.api:position()
    self:save()
    local jail=Layout.world(self.origin,Layout.forFacility(self.facilityId).jail)
    if self:entryReady(jail) then
        self.api:teleport(jail)
    else
        self.visitPending={elapsed=0,origin=self.layout.previewReturn}
        self.api:teleport(self.world.approach)
        self.api:notify(L("AAJ-UI-177"))
    end
end

function Prison:updateVisit(dt)
    local visit=self.visitPending
    if not visit then return end
    if not self.api:canAct() then return end
    visit.elapsed=visit.elapsed+dt
    if self.api:readState().phase~=0 or self.api.booking or Prison.belowLanding(self.api:position(),self.world.approach) then
        self.visitPending=nil
        self.api:teleport(visit.origin)
    elseif self.ready and self:entryReady(Layout.world(self.origin,Layout.forFacility(self.facilityId).jail)) then
        self.visitPending=nil
        self.api:teleport(Layout.world(self.origin,Layout.forFacility(self.facilityId).jail))
        self.api:notify(L("AAJ-UI-178"))
    elseif visit.elapsed>=30 then
        self.visitPending=nil
        self.api:teleport(visit.origin)
        self.api:notify(L("AAJ-UI-179"))
    end
end

function Prison:returnFromPreview()
    local allowed, reason = self.api:canAct()
    if not allowed then return self.api:notify(reason) end
    if self.api:readState().phase ~= 0 then return end
    self.visitPending=nil
    if Core.validPosition(self.layout.previewReturn) then self.api:teleport(self.layout.previewReturn) end
end

return Prison
