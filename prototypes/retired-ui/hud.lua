-- Presentation only: never writes sentence facts, money, equipment or inventory.
local Core = require('modules/core')
local HUD = {}
HUD.__index = HUD

function HUD.new(api, core, config)
    return setmetatable({api=api, core=core, config=config, ttl=0, retry=0, refresh=0.25}, HUD)
end

function HUD:notify(message)
    self.notice, self.ttl = message, 8
    self.refresh = 0.25
end

local function label(config, key, fallback)
    local labels = config.hudKeyLabels or {}
    local value = labels[key]
    return type(value) == 'string' and value ~= '' and value or fallback
end

function HUD:view()
    local api, state = self.api, self.api:readState()
    local debt = api:debt()
    local notice = self.ttl > 0 and self.notice or ''
    local pending = self.core.pending
    local interact = label(self.config, 'interact', '交互键')
    if self.fault then
        return {title='AAJ · 流程已暂停', status='请打开 CET 查看错误并重试', hint='', notice=self.fault}
    end
    if state.phase ~= 0 then
        local remaining = math.max(0, state.remaining)
        local status = ('剩余 %02d:%02d  |  罚款 %d / 已付 %d  |  欠款 %d')
            :format(math.floor(remaining/60), remaining%60, state.fine, state.paid, debt)
        local hint
        if state.phase == 2 then
            hint = state.prisonMode == 1 and state.emergency ~= 1
                and '牢门已开 · 走到门外走廊完成释放'
                or '正在释放 · 请等待转移确认'
        elseif state.prisonMode ~= 1 then
            hint = ('[%s] 跳过剩余刑期并释放'):format(interact)
        else
            local target = remaining > 0 and state.bed or state.gate
            local action = remaining > 0 and '休息至刑满' or '开门办理释放'
            local place = remaining > 0 and '床边' or '牢门内侧'
            if not api:prisonReady() then
                hint = '牢房正在加载 · 计时暂停'
            elseif Core.validPosition(target) then
                local distance = Core.distance(api:position(), target)
                hint = distance <= self.config.interactionDistance
                    and ('[%s] %s'):format(interact, action)
                    or ('前往%s · %.1f 米'):format(place, distance)
            else
                hint = '交互点无效 · 请使用紧急释放键'
            end
        end
        return {title=remaining > 0 and 'NCPD · 服刑中' or 'NCPD · 释放手续',
            status=status, hint=hint, notice=notice}
    end
    if pending then
        return {title='NCPD · 正在办理收监', status='确认到达牢房后结算罚款',
            hint=pending.kind == 'police' and '正在等待警方解除追捕' or '正在转移到牢房', notice=notice}
    end
    local stars = api:stars()
    if stars == 1 or stars == 2 then
        return {title='NCPD · 可以投降',
            status=('%d 星  |  预计罚款 %d  |  现有欠款 %d'):format(stars, stars*self.config.finePerStar, debt),
            hint=('面向 %d 米内的活警员 · [%s] 投降'):format(self.config.officerDistance,
                label(self.config, 'surrender', '投降键')), notice=notice}
    end
    if notice ~= '' then
        return {title='AAJ · 通知', status=('未缴罚款 %d'):format(debt),
            hint=debt > 0 and ('[%s] 补缴罚款'):format(label(self.config, 'pay', '补缴键')) or '', notice=notice}
    end
end

function HUD:hide()
    if self.service then pcall(function() self.service:Hide() end) end
end

function HUD:reset()
    if self.service then pcall(function() self.service:Release() end) end
    self.service, self.notice, self.error, self.fault = nil, nil, nil, nil
    self.ttl, self.retry, self.refresh = 0, 0, 0.25
end

function HUD:update(dt, allowed, overlay, fault)
    self.fault = fault
    if not allowed or overlay then self:hide(); self.refresh = 0.25; return end
    self.ttl = math.max(0, self.ttl - math.max(0, dt))
    self.retry = math.max(0, self.retry - math.max(0, dt))
    self.refresh = self.refresh + math.max(0, dt)
    if self.refresh < 0.25 then return end
    self.refresh = 0
    -- A failed HUD bridge must not pause imprisonment or prevent emergency release.
    local ok, err = pcall(function()
        local view = self:view()
        if not view then self:hide(); return end
        if not self.service then
            if self.retry > 0 then return end
            self.service = Game.GetScriptableServiceContainer():GetService(CName.new('AAJNativeHUD'))
            assert(self.service, 'AAJNativeHUD missing: install r6/scripts/ArrestAndJail and redscript; restart game')
        end
        if self.service:Present(view.title, view.status, view.hint, view.notice) then self.error = nil end
    end)
    if not ok then
        self:hide()
        if self.error ~= tostring(err) then print('[Arrest and Jail] HUD: ' .. tostring(err)) end
        self.error, self.service, self.retry = tostring(err), nil, 3
    end
end

return HUD
