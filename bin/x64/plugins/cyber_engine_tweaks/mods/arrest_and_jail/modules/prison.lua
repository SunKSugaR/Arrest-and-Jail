local Core = require('modules/core')
local Layout = require('modules/layout')
local Prison = {}
Prison.__index = Prison
local STATIC_TAG, DOOR_TAG = 'arrest_jail_cell_static_v3', 'aaj_prison_native_door_v1'
local BED_TAG = 'aaj_lab_bed_anchor_v1'

function Prison.new(api)
    local self = setmetatable({api=api, layout={}, timer=0, ready=false, failed=false}, Prison)
    local file = io.open('prison.json','r')
    if file then
        local text = file:read('*a'); file:close()
        local ok, data = pcall(json.decode,text)
        if not ok or type(data) ~= 'table' or not Core.validPosition(data.origin) then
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
    self.lockRequested, self.lockTimer = nil, 0
    self.reason='reset'
    self.parts=nil
    self.unreadyFor,self.retryWait,self.rebuilds=0,0,0
end

function Prison:retry()
    -- Reuse tagged entities on acceptance, but retry a previous readiness timeout.
    self:reset()
end

function Prison:diagnostic()
    return {ready=self.ready,failed=self.failed,requested=self.requested,
        timer=self.timer,reason=self.reason,parts=self.parts,origin=self.origin,
        unreadyFor=self.unreadyFor,rebuilds=self.rebuilds,
        navigationReady=self.navigationReady,navigationObstacles=self.navigationCount}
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

function Prison:getOrigin(state)
    if state.prisonMode == 1 and state.phase ~= 0 then return state.roomOrigin end
    return self.layout.origin
end

function Prison:configured() return Core.validPosition(self.layout.origin) end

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
    local origin = self:getOrigin(state)
    if not Core.validPosition(origin) then self.ready=false;self.reason='not_configured'; return false end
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
    if not self.requested then
        -- Retire only AAJ legacy cell entities; the replacement has no baked bed.
        for _,tag in ipairs({'arrest_jail_cell_static_v2','arrest_jail_cell_door_v2','aaj_native_door_probe_v1'}) do
            for _,id in ipairs(system:GetTaggedIDs(CName.new(tag))) do system:DeleteEntity(id) end
        end
        self.origin = {x=origin.x,y=origin.y,z=origin.z,yaw=origin.yaw}
        self.staticID = self:create(system,STATIC_TAG,'arrest_jail\\cell\\cell_static.ent',origin)
        self.doorID = self:create(system,DOOR_TAG,'base\\gameplay\\devices\\doors\\single_door\\single_door_1.ent',Layout.world(origin,Layout.anchors.nativeDoor))
        self.bedID = self:create(system,BED_TAG,'arrest_jail\\native_lab\\bed.ent',Layout.world(origin,Layout.anchors.nativeBed))
        self.requested = true
    end
    local body, door, bed = system:GetEntity(self.staticID), system:GetEntity(self.doorID), system:GetEntity(self.bedID)
    self.navigation = self.navigation or Game.GetScriptableServiceContainer():GetService(CName.new('AAJPrisonNavigation'))
    self.parts={body=body~=nil and body:IsAttached() and system:IsSpawned(self.staticID),
        door=door~=nil and door:IsAttached() and system:IsSpawned(self.doorID),
        bed=bed~=nil and bed:IsAttached() and system:IsSpawned(self.bedID)}
    self.reason='entities_not_attached_or_spawned'
    self.timer = self.timer + dt
    -- IsSpawned + attached and a grace period confirm the runtime spawn, not physics cooking.
    self.ready = self.timer >= 1 and body ~= nil and door ~= nil and bed ~= nil
        and body:IsAttached() and door:IsAttached() and bed:IsAttached()
        and system:IsSpawned(self.staticID) and system:IsSpawned(self.doorID) and system:IsSpawned(self.bedID)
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
    -- Establish device gameplay state before adding the new navigation layer.
    if self.navigation then
        if self.ready then self.navigationReady=self.navigation:Ensure(body)
        elseif not self.parts.body then self.navigation:Clear();self.navigationReady=false end
        self.navigationCount=self.navigation:Count()
    end
    if not self.ready then
        self.unreadyFor=(self.unreadyFor or 0)+dt
        if self.unreadyFor>=15 and not self.failed then
            self.failed=true
            self.api:notify('牢房床门暂未就绪，正在原位置继续检查；不会移动牢房。')
        end
        -- Re-request only missing entities, at most three times per session/reset.
        -- Never rebuild around a serving player or during a native sleep scene.
        if self.unreadyFor>=25 and (self.rebuilds or 0)<3 and (state.phase==0 or state.phase==3)
            and (not body or not door or not bed)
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
        local locked = state.phase == 1 and (state.remaining or 0) > 0
            or self.api.booking == true
        local confirmed = self.bridge:IsLocked(self.doorID) == locked
            and (not locked or not self.bridge:IsOpen(self.doorID))
        if self.lockRequested ~= locked or (not confirmed and self.lockTimer >= 1) then
            if not self.bridge:SetSentenceLocked(self.doorID,locked) then self.ready=false;self.reason='door_request_rejected'
            else self.lockRequested=locked; self.lockTimer=0 end
        end
    end
    return self.ready
end

function Prison:setDoor(open)
    -- The native device owns animation and collision. Releasing only unlocks it.
    if not self.ready or not self.bridge then return false end
    if not self.bridge:SetSentenceLocked(self.doorID,not open) then return false end
    self.lockRequested=not open; self.lockTimer=0
    return true
end

function Prison:secured()
    return self.ready and self.bridge:IsLocked(self.doorID) and not self.bridge:IsOpen(self.doorID)
end

function Prison:isDoorOpen()
    return self.ready and self.bridge:IsOpen(self.doorID) and not self.bridge:IsLocked(self.doorID)
end

function Prison:place()
    local allowed, reason = self.api:canAct()
    if not allowed then return self.api:notify(reason) end
    if self.api:readState().phase ~= 0 then return self.api:notify('请先完成当前刑期。') end
    if self.api.nativeSleep and self.api.nativeSleep:active() then return self.api:notify('请先结束或中止睡眠。') end
    local player = self.api:position()
    if self.origin and Core.distance(player,self.origin) < 8 then return self.api:notify('请先离开牢房范围再移动建筑。') end
    local origin = Layout.world(player,{x=0,y=12,z=.3,yaw=0})
    self.layout.origin = origin
    self.layout.previewReturn = player
    self:save()
    self:reset()
    self.api:notify('已将牢房固定在前方 12 米；请等待实体出现后进入检查。需要约 8×8 米的平坦空地。')
end

function Prison:visit()
    if self.api:readState().phase ~= 0 then return self.api:notify('服刑中不能使用参观传送。') end
    if not self.ready then return self.api:notify('牢房尚未就绪。') end
    local allowed, reason = self.api:canAct()
    if not allowed then return self.api:notify(reason) end
    self.layout.previewReturn = self.api:position()
    self:save()
    self.api:teleport(Layout.world(self.origin,Layout.anchors.jail))
end

function Prison:returnFromPreview()
    local allowed, reason = self.api:canAct()
    if not allowed then return self.api:notify(reason) end
    if self.api:readState().phase ~= 0 then return end
    if Core.validPosition(self.layout.previewReturn) then self.api:teleport(self.layout.previewReturn) end
end

return Prison
