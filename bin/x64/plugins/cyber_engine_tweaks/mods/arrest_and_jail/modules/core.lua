-- Pure Lua domain logic. The adapter owns all game, persistence and UI calls.
local Core = {}
Core.__index = Core
local Profiles = require('modules/profiles')

function Core.validPosition(p)
    if type(p) ~= 'table' then return false end
    for _, key in ipairs({'x', 'y', 'z', 'yaw'}) do
        local n = p[key]
        if type(n) ~= 'number' or n ~= n or math.abs(n) > 1000000 then return false end
    end
    return true
end

function Core.distance(a, b)
    return math.sqrt((a.x-b.x)^2 + (a.y-b.y)^2 + (a.z-b.z)^2)
end

function Core.new(api, config)
    return setmetatable({api = api, config = config, pending = nil, fraction = 0}, Core)
end

function Core:reset()
    -- Called on every load/detach; facts, money and positions come from THAT save.
    self.pending, self.fraction, self.releaseAttempted, self.readyNotified = nil, 0, false, false
    self.knockdownAccepted = false
end

function Core:message(text) self.api:notify(text) end

function Core:requestPoliceClear(p)
    p.clearRequests=(p.clearRequests or 0)+1
    p.clearRetry=0
    self.api:clearWanted()
end

function Core:surrender(automatic)
    if self.api.prison and self.api.prison.visitPending then return self:message('请先完成或取消牢房参观转移。') end
    if self.api.nativeSleep and self.api.nativeSleep:active() then return self:message('请先结束或中止睡眠。') end
    if self.pending or self.api:readState().phase ~= 0 then
        return self:message('已有逮捕或服刑流程。')
    end
    if self.api.custody and self.api.custody:pending() then return self:message('上次暂管财物尚未归还，暂不接受新收监。') end
    local allowed, reason = self.api:canAct()
    if not allowed then return self:message(reason) end
    local stars = self.api:stars()
    local policy, problem = Profiles.resolve(self.config, stars)
    if not policy then
        if not automatic then self:message(problem) end
        return
    end
    local jail, release, prison = self.api:locations(policy.facilityId)
    if not Core.validPosition(jail) then return self:message('收押设施坐标不可用，请检查安装并在“牢房与维护”中选择设施。') end
    if release ~= nil and not Core.validPosition(release) then return self:message('释放点无效，请重新标定。') end
    local warningOfficer = self.api.warningOfficerNearby and self.api:warningOfficerNearby()
    if not automatic and not warningOfficer and not self.api:officerNearby(self.config.officerDistance) then
        return self:message(('请面向 %g 米内的一名活着的 NCPD 警员后投降。'):format(self.config.officerDistance))
    end
    local origin = self.api:position()
    self.pending = {
        kind = 'police', elapsed = 0, stars = stars, jail = jail,
        origin = origin, release = release or origin, prison = prison, policy = policy,
        automatic = automatic == true,
    }
    -- Persist the accepted snapshot BEFORE clearing heat. No item or money mutation here.
    if self.api.saveArrest then
        local ok,err=pcall(function() self.api:saveArrest(self.pending) end)
        if not ok then self.pending=nil; error(err) end
    end
    self.knockdownAccepted = automatic == true
    if self.api.onArrestAccepted then self.api:onArrestAccepted() end
    self:requestPoliceClear(self.pending)
    self:message(automatic and '倒地逮捕已受理，等待警方解除追捕及起身后转移。' or '已请求投降，正在等待警方解除追捕……')
end

function Core:pollArrest()
    if not self.config.knockdownArrest or not self.api.isKnockedDown then self.arrestStatus='倒地自动逮捕已关闭';return end
    local allowed,reason=self.api:canAct()
    if not allowed then self.arrestStatus=reason;return end
    local down = self.api:isKnockedDown()
    if not down then self.knockdownAccepted=false; self.arrestStatus='未检测到真实倒地';return end
    if self.knockdownAccepted or self.pending or self.api:readState().phase~=0 then self.arrestStatus='已有逮捕或刑期';return end
    if self.api:stars()<1 then self.arrestStatus='没有通缉';return end
    local profile,problem=Profiles.resolve(self.config,self.api:stars())
    if not profile then self.arrestStatus=problem;return end
    if not self.api:arrestOfficerNearby(self.config.knockdownDistance) then self.arrestStatus='5 米内没有符合资格且可见的下车警员';return end
    self:surrender(true)
    self.arrestStatus=self.pending and '已受理' or self.api.message or '收监前置条件未通过'
end

function Core:cancelArrest()
    -- A staged transfer has left the arrest position, but has not committed a
    -- sentence. Roll it back on every cancellation path, including reloads.
    if self.pending and self.pending.staged and Core.validPosition(self.pending.origin)
        and Core.distance(self.api:position(),self.pending.origin)>2 then
        self.api:teleport(self.pending.origin)
    end
    if self.api.custody then self.api.custody:abort() end
    if self.api:readState().phase==3 then self.api:clearState() end
    self.pending=nil
end

function Core:directJail(stars)
    if self.api.prison and self.api.prison.visitPending then return self:message('请先完成或取消牢房参观转移。') end
    stars=stars or 1
    local policy,problem=Profiles.resolve(self.config,stars,true)
    if not policy then return self:message(problem) end
    if self.api.nativeSleep and self.api.nativeSleep:active() then return self:message('请先结束或中止睡眠。') end
    if self.pending or self.api:readState().phase ~= 0 then
        return self:message('已有逮捕或服刑流程，不能重复测试入狱。')
    end
    if self.api.custody and self.api.custody:pending() then return self:message('请先领回上次暂管财物。') end
    local allowed, reason = self.api:canAct()
    if not allowed then return self:message(reason) end
    local jail, release, prison = self.api:locations(policy.facilityId)
    if not Core.validPosition(jail) then return self:message('收押设施坐标不可用，请检查安装并选择设施。') end
    if release ~= nil and not Core.validPosition(release) then return self:message('释放点无效，请重新标定。') end
    if prison and not self.api:prisonReady(policy.facilityId,prison.roomOrigin)
        and not (self.api.canPreparePrison and self.api:canPreparePrison(policy.facilityId,prison.roomOrigin)) then
        return self:message('目标牢房尚未就绪，请选择对应设施并等待初始化。')
    end
    local origin = self.api:position()
    self.pending = {kind='police', elapsed=0, stars=stars, jail=jail,
        origin=origin, release=release or origin, prison=prison, testFree=true,
        policy=policy}
    if self.api.saveArrest then self.api:saveArrest(self.pending) end
    -- No officer or heat requirement; outstanding pursuit must still end before transfer.
    if self.api:stars() == 0 and (not prison or self.api:prisonReady(policy.facilityId,prison.roomOrigin)) then
        self.pending.kind = 'booking'
        self.api:teleport(jail)
    else
        self:requestPoliceClear(self.pending)
    end
    self:message(('测试入狱已开始：%d 星时长，不罚款、不新增欠款。'):format(stars))
end

function Core:startRelease(emergency)
    if self.pending and not emergency then return self:message('正在处理转移，请稍候。') end
    local allowed, reason = self.api:canAct()
    if not allowed then return self:message(reason) end
    local state = self.api:readState()
    if state.phase == 3 then
        if not emergency then return self:message('逮捕正在转移，取消请使用紧急释放。') end
        if self.api.restoreArrest then
            local accepted = self.api:restoreArrest(state)
            if accepted and Core.validPosition(accepted.origin)
                and not (self.api.isKnockedDown and self.api:isKnockedDown()) then self.api:teleport(accepted.origin) end
        end
        self:cancelArrest()
        return self:message('已取消待转移逮捕；未扣款。若有暂管财物，将继续办理归还。')
    end
    if state.phase == 0 then
        if emergency and self.api.custody and self.api.custody:pending() then return self.api.custody:retry() end
        if emergency and self.pending and self.pending.origin then
            self.api:teleport(self.pending.origin)
            self.pending = nil
            return self:message('已取消转移并请求返回被捕前的位置。')
        end
        return self:message('当前没有刑期。')
    end
    if self.api.nativeSleep and self.api.nativeSleep:active() then return self:message('请先结束或中止睡眠。') end
    if state.prisonMode == 1 and not emergency then
        if not self.api:prisonReady() then return self:message('牢房实体未就绪；可用紧急释放返回被捕位置。') end
        if state.remaining > 0 then return self:message('刑期未满，请到床边休息。') end
        if state.phase ~= 2 and not (self.api.nativePrison and self.api.prison:isDoorOpen()) and (not Core.validPosition(state.gate)
            or Core.distance(self.api:position(),state.gate) > self.config.interactionDistance) then
            return self:message('请走到牢门内侧办理释放。')
        end
    end
    if emergency and state.prisonMode == 1 and Core.validPosition(state.returnPoint) then
        state.release = state.returnPoint
    end
    if not Core.validPosition(state.release) then return self:message('释放坐标损坏；请读入逮捕前的存档。') end
    -- Persist release intent BEFORE advancing time, making a reload idempotent.
    state.phase = 2
    state.emergency = emergency and 1 or state.emergency
    self.api:writeState(state)
    if emergency and self.api.custody then self.api.custody:abort() end
    if state.releaseArrived == 1 then
        -- Arrival already committed in this save; continue returning anywhere.
    elseif state.prisonMode == 1 and not emergency then
        self.api:openPrisonDoor()
        self:message(self.api.nativePrison and '牢门已解锁，请使用原版交互开门，再走到门外走廊。' or '牢门已打开，请走到门外走廊完成释放。')
    else
        self.api:teleport(state.release)
    end
    self.pending = {kind = 'release', elapsed = 0}
    self.releaseAttempted = true
end

function Core:interact()
    local allowed, reason = self.api:canAct()
    if not allowed then return self:message(reason) end
    local state = self.api:readState()
    if state.prisonMode ~= 1 then return self:startRelease(false) end
    if self.api.nativePrison then return self:message(state.remaining>0 and '请看向床，使用游戏原版“睡觉”交互。' or '刑期已满，请使用原版交互打开牢门并走到门外。') end
    if self.pending then return self:message('正在处理转移，请稍候。') end
    if state.phase == 2 or state.remaining <= 0 then return self:startRelease(false) end
    if not self.api:prisonReady() then return self:message('牢房实体尚未就绪。') end
    if not Core.validPosition(state.bed)
        or Core.distance(self.api:position(),state.bed) > self.config.interactionDistance then
        return self:message('请靠近床边休息点，再按交互键跳过剩余刑期。')
    end
    -- World-time target and remaining=0 survive reload without adding hours again.
    self.api:advanceTimeTo(state.releaseTime)
    self.api:writeRemaining(0)
    self.fraction = 0
    self:message('休息结束，刑期已满。请走到牢门内侧办理释放。')
end

function Core:completeNativeRest(target)
    local state=self.api:readState()
    if self.pending or state.phase~=1 or state.prisonMode~=1 or state.releaseTime~=target then return false end
    if not self.api:canAct() then return false end
    self.api:advanceTimeTo(target)
    self.api:writeRemaining(0)
    self.fraction=0
    self:message('休息结束，刑期已满。请打开牢门并走到门外走廊。')
    return true
end

function Core:payDebt()
    local allowed, reason = self.api:canAct()
    if not allowed then return self:message(reason) end
    if self.pending then return self:message('转移完成后再缴纳欠款。') end
    local debt = self.api:debt()
    local paid = math.min(debt, self.api:money())
    if paid > 0 and not self.api:takeMoney(paid) then return self:message('扣款失败，欠款未变。') end
    self.api:setDebt(debt - paid)
    self:message(('已补缴 %d 欧元，剩余欠款 %d。'):format(paid, debt-paid))
end

function Core:finishBooking(p)
    local policy = p.policy or assert(Profiles.resolve(self.config,p.stars))
    if policy.custodyPolicy==1 then
        if not self.api.custody then
            self.api:teleport(p.origin);self:cancelArrest()
            return self:message('财物保管模块不可用，未扣款、未开始刑期。')
        end
        local result,message=self.api.custody:store()
        if result<0 then
            self.api:teleport(p.origin);self:cancelArrest()
            return self:message(message)
        end
        if result==0 then self.api.custody:notice(message);return end
    end
    local fine = p.testFree and 0 or policy.fine
    local paid = p.testFree and 0 or math.min(fine, self.api:money())
    local oldDebt = self.api:debt()
    if paid > 0 and not self.api:takeMoney(paid) then
        self.api:teleport(p.origin)
        self:cancelArrest()
        return self:message('扣款失败，已取消收监并请求返回原位。')
    end
    local state = {
        phase = 1, remaining = policy.sentenceSeconds,
        releaseTime = self.api:gameTime() + policy.sentenceHours * 3600,
        stars = p.stars, fine = fine, paid = paid, emergency = 0,
        jail = p.jail, release = p.release,
        schema=policy.schema, profileId=policy.profileId, facilityId=policy.facilityId,
        custodyPolicy=policy.custodyPolicy, restraintPolicy=policy.restraintPolicy,
    }
    if p.prison then
        state.prisonMode = 1
        state.roomOrigin, state.bed, state.gate = p.prison.roomOrigin, p.prison.bed, p.prison.gate
        state.returnPoint = p.origin
    end
    -- No yielding between payment and facts. Restore payment if persistence fails.
    local ok, err = pcall(function()
        if not p.testFree then self.api:setDebt(oldDebt + fine - paid) end
        self.api:writeState(state)
    end)
    if not ok then
        if not p.testFree then self.api:setDebt(oldDebt) end
        if paid > 0 then self.api:giveMoney(paid) end
        if self.api.custody then self.api.custody:abort() end
        self.api:clearState()
        self.api:teleport(p.origin)
        self.pending = nil
        error(err)
    end
    self.pending, self.fraction = nil, 0
    if p.testFree then return self:message('测试收监成功：罚款 0，原有余额和欠款保留。') end
    self:message(('已收监：%d 星，罚款 %d，已付 %d，新增欠款 %d。请按提示服刑。')
        :format(p.stars, fine, paid, fine-paid))
end

function Core:update(dt)
    local allowed = self.api:canAct()
    if not allowed then return end
    if self.api.nativeSleep and self.api.nativeSleep:active() then return end
    local state = self.api:readState()
    if not self.pending and state.phase==3 and self.api.restoreArrest then
        self.pending = self.api:restoreArrest(state)
        if not self.pending then return self:message('逮捕快照损坏，请使用紧急释放取消。') end
        self.knockdownAccepted = self.pending.automatic
        self:requestPoliceClear(self.pending)
    end
    local p = self.pending
    if p then
        p.elapsed = p.elapsed + dt
        if p.kind == 'police' then
            local stars = self.api:stars()
            if stars > p.stars and not p.testFree then
                self:cancelArrest()
                return self:message('通缉升级，投降取消。')
            end
            if stars == 0 then
                if self.api.isKnockedDown and self.api:isKnockedDown() then return end
                if self.api.canTransferAfterKnockdown and not self.api:canTransferAfterKnockdown() then return end
                if p.prison and not self.api:prisonReady(p.policy.facilityId,p.prison.roomOrigin) then
                    if self.api.preparePrisonTransfer then self.api:preparePrisonTransfer(p) end
                    p.facilityWait=(p.facilityWait or 0)+dt
                    self.arrestStatus=p.staged and '已抵达监狱外，等待场景碰撞检查' or '已受理，等待牢房床门就绪后转移'
                    if p.facilityWait>=(p.staged and math.max(30,self.config.transferTimeout) or self.config.transferTimeout) then
                        self:cancelArrest();self:message('牢房未就绪，已取消逮捕并返回原位；未扣款。')
                    end
                    return
                end
                p.kind, p.elapsed = 'booking', 0
                self.api:teleport(p.jail)
            else
                p.clearRetry=(p.clearRetry or 0)+dt
                if p.elapsed >= self.config.policeTimeout then
                    self:cancelArrest()
                    self:message('警方解除追捕超时，已取消逮捕；未扣款、未收监。')
                elseif p.clearRetry>=1 and (p.clearRequests or 0)<5 then
                    self:requestPoliceClear(p)
                end
            end
        elseif p.kind == 'booking' then
            if Core.distance(self.api:position(), p.jail) <= 2
                and (not p.prison or self.api:prisonReady(p.policy.facilityId,p.prison.roomOrigin))
                and (not p.prison or not self.api.nativePrison or self.api.prison:secured()) then
                self:finishBooking(p)
            elseif p.elapsed >= self.config.transferTimeout then
                self.api:teleport(p.origin)
                self:cancelArrest()
                self:message('牢房转移未确认，未扣款，已请求返回原位。')
            end
        elseif p.kind == 'release' then
            if state.phase == 0 then self:reset(); return end
            local releaseRadius = state.prisonMode == 1 and state.emergency ~= 1 and .9 or 2
            if state.releaseArrived == 1 or (Core.distance(self.api:position(), state.release) <= releaseRadius
                and (not self.api.nativePrison or state.prisonMode~=1 or state.emergency==1 or self.api.prison:isDoorOpen())) then
                if state.releaseArrived ~= 1 then
                    state.releaseArrived = 1
                    self.api:writeState(state) -- Persist before time or inventory changes.
                end
                -- Release owned weapon restrictions BEFORE custody restores equipment.
                -- This also runs when an unfinished return is resumed from a save.
                if self.api.restrictions then self.api.restrictions:sync(state) end
                if state.emergency ~= 1 then
                    -- Absolute target prevents adding the sentence again after reload/failure.
                    self.api:advanceTimeTo(state.releaseTime)
                end
                if state.custodyPolicy==1 or (self.api.custody and self.api.custody:pending()) then
                    if not self.api.custody then return self:message('财物保管模块未加载，保留待归还和释放状态。') end
                    local done,message=self.api.custody:restore()
                    if not done then self.api.custody:notice(message);return end
                end
                self.api:clearState()
                self.pending = nil
                self:message('已释放。未缴清的罚款可通过“补缴罚款”支付。')
                if state.custodyPolicy==1 and self.api.custody.returnNotice then self:message(self.api.custody:returnNotice()) end
            elseif p.elapsed >= self.config.transferTimeout then
                self.pending = nil
                self:message('释放转移未确认，保留释放状态；请用“重试释放 / 紧急释放”。')
            end
        end
        return
    end
    if state.phase == 2 then
        -- A load resumes release exactly once. A runtime timeout needs a manual retry.
        if not self.releaseAttempted or (self.api.nativePrison and state.prisonMode==1 and state.emergency~=1) then
            self.releaseAttempted = true
            self:startRelease(state.emergency == 1)
        end
        return
    end
    self.releaseAttempted = false
    if state.phase ~= 1 then return end
    if state.prisonMode == 1 and not self.api:prisonReady() then return end
    if not Core.validPosition(state.jail) then
        return self:message('牢房数据损坏，请使用紧急释放。')
    end
    -- Soft confinement; never disable player controls or give persistent invulnerability.
    if Core.distance(self.api:position(), state.jail) > self.config.cellRadius then
        self.api:teleport(state.jail)
    end
    self.fraction = self.fraction + dt
    if self.fraction >= 1 then
        local elapsed = math.floor(self.fraction)
        self.fraction = self.fraction - elapsed
        state.remaining = math.max(0, state.remaining-elapsed)
        self.api:writeRemaining(state.remaining)
    end
    if state.remaining <= 0 then
        if state.prisonMode == 1 then
            self.api:advanceTimeTo(state.releaseTime)
            if not self.readyNotified then
                self.readyNotified = true
                self:message('刑期已满，请到牢门使用交互开门，再走到门外走廊。')
            end
            if self.api.nativePrison and self.api.prison:isDoorOpen() then
                self:startRelease(false)
            end
        else
            self:startRelease(false)
        end
    end
end

return Core
