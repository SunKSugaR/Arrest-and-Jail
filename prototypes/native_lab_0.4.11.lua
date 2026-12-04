-- Opt-in integration probe. Isolated from sentencing, money, inventory and the cell.
local Core = require('modules/core')
local Layout = require('modules/layout')
local Prison = require('modules/prison')
local Lab = {}
Lab.__index = Lab
local DOOR_TAG, BED_TAG = 'aaj_native_door_probe_v1', 'aaj_lab_bed_anchor_v1'
local function fact(name) return Game.GetQuestsSystem():GetFactStr('aaj_lab_sleep_' .. name) end
local function setFact(name, value) Game.GetQuestsSystem():SetFactStr('aaj_lab_sleep_' .. name, value) end

function Lab.new(api, core)
    local self = setmetatable({api=api, core=core, status='Not placed'}, Lab)
    self:reset()
    return self
end

function Lab:reset()
    self.doorID, self.bedID, self.bridge = nil, nil, nil
    self.timer, self.ready, self.requested, self.poll = 0, false, false, 0
    self.doorReady, self.bedReady, self.tagResolved = false, false, false
    self.lastStatus, self.lastProgress = nil, nil
    self.completedNotified, self.failed = false, false
    self.sleepWait, self.sleepStage, self.sleepRecoveryError = 0, nil, nil
end

function Lab:hasSleepSession()
    return fact('enabled') == 1 or fact('request') == 1 or fact('busy') == 1 or fact('retry') == 1
        or (fact('done') == 1 and fact('tier4Seen') == 1 and fact('exitDone') ~= 1)
end

function Lab:updateSleep(dt, allowed, player)
    -- Only count ordinary gameplay, never menus/loading, frame stalls or a
    -- scene (including unrelated scenes). A failed query must not permit cleanup.
    if not allowed then self.sleepWait, self.sleepStage = 0, nil; return end
    if fact('done') == 1 and fact('request') == 0 and fact('busy') == 0 and fact('abort') == 0 and fact('enabled') == 0 then
        -- IsEntityInScene is true even during normal Tier1 play on this save;
        -- it cannot prove the cinematic still owns the player. The native
        -- bridge checks Tier, our receipts and the post-animation landing.
        if self.ready and not self.core.pending and self.api:readState().phase == 0 and self.api:stars() == 0
            and fact('tier4Seen') == 1 and self.bridge:FinishSleepPose(self.bedID) then
            setFact('enabled',1)
            self.bridge:RefreshBed(self.bedID)
        end
        return
    end
    local pending = fact('request') == 1 or fact('busy') == 1
        or (fact('phaseAck') == 1 and fact('done') == 0 and fact('enabled') == 0)
    if not pending and fact('retry') ~= 1 and not (fact('done') == 1 and fact('enabled') == 0) then
        self.sleepWait, self.sleepStage = 0, nil
        return
    end
    local ok, inScene = pcall(function()
        return Game.GetSceneSystem():GetScriptInterface():IsEntityInScene(player:GetEntityID())
    end)
    if not ok or type(inScene) ~= 'boolean' then
        self.sleepRecoveryError = 'Scene-state query unavailable; automatic retry paused'
        self.sleepWait, self.sleepStage = 0, nil
        return
    end
    self.sleepRecoveryError = nil
    if inScene then self.sleepWait, self.sleepStage = 0, nil; return end
    if fact('retry') == 1 then
        -- The phase must consume abort and finish its cleanup before another
        -- press is accepted. Do not clear a real scene's busy/control state in Lua.
        if fact('abort') == 0 and fact('request') == 0 and fact('busy') == 0
            and self.ready and not self.core.pending and self.api:readState().phase == 0 and self.api:stars() == 0 then
            setFact('retry',0); setFact('done',0); setFact('phaseAck',0); setFact('entered',0); setFact('enabled',1)
            self.completedNotified = false
            self.bridge:RefreshBed(self.bedID)
            self.api:notify('睡眠场景未正常启动，已取消旧请求并恢复“睡觉”交互，可直接重试。')
        end
        return
    end
    if pending then
        if fact('done') ~= 1 then self.completedNotified = false end
        local stage = ('%d/%d/%d'):format(fact('phaseAck'),fact('entered'),fact('busy'))
        if stage ~= self.sleepStage then self.sleepWait, self.sleepStage = 0, stage end
        self.sleepWait = self.sleepWait + math.min(math.max(0,dt),1)
        local timeout = fact('phaseAck') == 1 and 45 or 15
        if self.sleepWait >= timeout then
            setFact('retry',1); setFact('enabled',0); setFact('request',0); setFact('abort',1)
            self.sleepWait, self.sleepStage = 0, nil
            self.api:notify('睡眠请求超时，已请求任务阶段取消；待取消回执后自动恢复床交互。')
        end
    else self.sleepWait, self.sleepStage = 0, nil end
end

function Lab:place()
    local allowed, reason = self.api:canAct()
    if not allowed then return self.api:notify(reason) end
    if self.core.pending or self.api:readState().phase ~= 0 then return self.api:notify('请先结束当前刑期。') end
    if self:hasSleepSession() then return self.api:notify('请先中止试验区睡眠，再移动。') end
    local origin = Layout.world(self.api:position(), {x=12,y=0,z=.05,yaw=0})
    self.api:writePositionFact('lab_origin', origin)
    self.api:setFact('lab_enabled', 1)
    self:reset()
    self.api:notify('原版床门试验区设在右侧 12 米。请确认那里约 10×6 米平坦空旷；本区不扣款、不跳世界时间。')
end

function Lab:update(dt)
    if self.api:fact('lab_enabled') ~= 1 or self.api.loading then
        self.sleepWait, self.sleepStage, self.poll = 0, nil, 0
        return
    end
    local player = Game.GetPlayer()
    if not player or not player:IsAttached() then return end
    local allowed = self.api:canAct()
    self:updateSleep(dt, allowed, player)
    if self.failed or (not allowed and fact('busy') ~= 1) then self.poll=0; return end
    self.poll = self.poll + math.max(0, dt)
    if self.poll < .25 then return end
    local elapsed = self.poll; self.poll = 0
    local origin = self.api:readPositionFact('lab_origin')
    if not Core.validPosition(origin) then self.status='Invalid saved probe origin'; return end
    local system = Game.GetDynamicEntitySystem()
    if not system or not system:IsReady() or not system:IsRestored() then return end
    if not self.requested then
        -- Reuse the same tag-scoped creation helper as the cell. No other entities touched.
        self.doorID = Prison.create(self, system, DOOR_TAG,
            'base\\gameplay\\devices\\doors\\single_door\\single_door_1.ent',
            Layout.world(origin, {x=-2.25,y=0,z=0,yaw=0}))
        self.bedID = Prison.create(self, system, BED_TAG, 'arrest_jail\\native_lab\\bed.ent',
            Layout.world(origin, {x=2,y=0,z=0,yaw=0}))
        self.requested = true
    end
    self.timer = self.timer + elapsed
    local door, bed = system:GetEntity(self.doorID), system:GetEntity(self.bedID)
    self.ready, self.bedReady, self.tagResolved = false, false, false
    if door and bed and door:IsAttached() and bed:IsAttached()
        and system:IsSpawned(self.doorID) and system:IsSpawned(self.bedID) and self.timer >= 1 then
        self.bridge = self.bridge or Game.GetScriptableServiceContainer():GetService(CName.new('AAJNativeDoorProbe'))
        if not self.bridge then self.status='Door script missing: install matching r6 scripts and restart'
        elseif self.bridge:IsReady(self.doorID) then
            self.doorReady = true
            self.bedReady = self.bridge:IsBedReady(self.bedID)
            self.tagResolved = self.bridge:IsBedTagResolved(self.bedID)
            if self.bedReady and not self.tagResolved and fact('busy') ~= 1 and fact('request') ~= 1 then
                self.tagResolved = self.bridge:RepairBedTag(self.bedID)
            end
            self.ready = self.bedReady and self.tagResolved
            if fact('busy') == 1 and self.bridge:SleepTier(self.bedID) == 4 then setFact('tier4Seen',1) end
            if self.bedReady then self.bridge:RefreshBed(self.bedID) end
            local diagnostic = self.bridge:BedDiagnostic(self.bedID)
            self.status = ('Door ready | Locked: %s | Open: %s | Bed component: %s | Scene tag: %s | Distance: %.1f m | %s | Launcher: %d | Sleep enabled/request/ack/entered/busy/done: %d/%d/%d/%d/%d/%d | Retry/abort: %d/%d%s')
                :format(tostring(self.bridge:IsLocked(self.doorID)), tostring(self.bridge:IsOpen(self.doorID)),
                    tostring(self.bedReady), tostring(self.tagResolved), Core.distance(self.api:position(),
                        {x=bed:GetWorldPosition().x,y=bed:GetWorldPosition().y,z=bed:GetWorldPosition().z}),
                    diagnostic, fact('launcherVersion'), fact('enabled'), fact('request'), fact('phaseAck'), fact('entered'), fact('busy'), fact('done'),
                    fact('retry'), fact('abort'), self.sleepRecoveryError and (' | '..self.sleepRecoveryError) or '')
        end
    end
    if self.status ~= self.lastStatus then
        -- Log state transitions, not walking distance every quarter second.
        local progress = ('%s/%s/%d/%d/%d/%d/%d/%d/%s/%d/%d/%d/%s'):format(tostring(self.bedReady),tostring(self.tagResolved),
            fact('enabled'),fact('request'),fact('phaseAck'),fact('entered'),fact('busy'),fact('done'),
            self.bridge and self.bedReady and self.bridge:BedDiagnostic(self.bedID) or '',
            fact('launcherVersion'),fact('retry'),fact('abort'),self.sleepRecoveryError or '')
        if progress ~= self.lastProgress then print('[Arrest and Jail] LAB: ' .. self.status); self.lastProgress=progress end
        self.lastStatus = self.status
    end
    if not self.ready and self.timer >= 15 then
        self.status = 'Probe not ready after 15 seconds; check archive / redscript / Codeware logs'
        self.failed = true
        self.api:notify(self.status)
    end
    if fact('done') == 1 and not self.completedNotified then
        self.completedNotified = true
        self.api:notify('原版睡眠试验场景已走到完成节点。请核对提示、躺下/起床、镜头及对齐；未改变世界时间或金钱。')
    end
end

function Lab:setLocked(locked)
    local allowed, reason = self.api:canAct()
    if not allowed then return self.api:notify(reason) end
    if not self.doorReady or not self.bridge then return self.api:notify('原版门设备尚未就绪。') end
    if not self.bridge:SetSentenceLocked(self.doorID, locked) then return self.api:notify('门控请求未接受。') end
    self.api:notify(locked and '已请求原版门关闭并锁定；请检查两侧交互。'
        or '已请求解锁；请用原版交互键打开门，观察动画和碰撞。')
end

function Lab:armSleep()
    local allowed, reason = self.api:canAct()
    if not allowed then return self.api:notify(reason) end
    if self.core.pending or self.api:readState().phase ~= 0 then return self.api:notify('请先结束当前刑期再测试睡眠。') end
    if self.api:stars() ~= 0 then return self.api:notify('请先消除通缉，再测试原版睡眠。') end
    if not self.ready then return self.api:notify('试验区尚未就绪。') end
    if self:hasSleepSession() then return self.api:notify('睡眠试验已经启用；请到原版床旁交互，或中止试验。') end
    self.completedNotified = false
    self.sleepWait, self.sleepStage = 0, nil
    setFact('retry',0); setFact('done',0); setFact('abort',0); setFact('phaseAck',0); setFact('entered',0); setFact('enabled',1)
    setFact('tier4Seen',0); setFact('exitRequested',0); setFact('exitDone',0)
    self.bridge:RefreshBed(self.bedID)
    self.api:notify('床自身的原版交互已启用：关闭 CET，靠近并看向床，选择“睡觉”。按下后才请求场景；本轮不跳时间。')
end

function Lab:abortSleep()
    -- Available even during OUR cinematic. The independent quest phase handles cleanup.
    self.sleepWait, self.sleepStage = 0, nil
    setFact('retry',0); setFact('done',0); setFact('phaseAck',0); setFact('entered',0)
    setFact('tier4Seen',0); setFact('exitRequested',0); setFact('exitDone',0)
    setFact('enabled',0); setFact('abort',1); setFact('request',0)
    if self.bridge and self.bedID then self.bridge:RefreshBed(self.bedID) end
    self.api:notify('已请求中止原版睡眠试验，等待场景交还控制。')
end

function Lab:remove()
    if self:hasSleepSession() then return self:abortSleep() end
    local allowed, reason = self.api:canAct()
    if not allowed then return self.api:notify(reason) end
    local system = Game.GetDynamicEntitySystem()
    if not system or not system:IsReady() then return end
    for _,tag in ipairs({DOOR_TAG, BED_TAG}) do
        for _,id in ipairs(system:GetTaggedIDs(CName.new(tag))) do system:DeleteEntity(id) end
    end
    self.api:setFact('lab_enabled',0)
    self:reset(); self.status='Removed'
    self.api:notify('已移除原版床门试验区。')
end

return Lab
