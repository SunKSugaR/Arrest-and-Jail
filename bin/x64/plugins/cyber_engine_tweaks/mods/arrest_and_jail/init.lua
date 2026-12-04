local Core = require('modules/core')
local Adapter = require('modules/game')
local Prison = require('modules/prison')
local Sleep = require('modules/native_sleep')
local Settings = require('modules/settings')
local Police = require('modules/police')
local Trace = require('modules/arrest_trace')
local Custody = require('modules/custody')
local config = require('config')
local api, core, sleep, settings
local overlay, accumulator, fault = false, 0, nil
local settingsWait = 0
local stage='initializing'

local function safe(action)
    local ok,err=pcall(action)
    if not ok then
        if api and api.police then pcall(function() api.police:reset() end) end
        local previous=fault
        fault=tostring(err)
        if fault~=previous then
            print('[Arrest and Jail] ERROR ['..stage..']: '..fault)
            if api and api.trace then api.trace:recordFault(stage,fault) end
        end
        if api then api.message='API error: '..fault end
    end
end

local function reset()
    accumulator,fault=0,nil
    if core then core:reset() end
    if api and api.custody then api.custody.lastNotice=nil;api.custody.lastAudit=nil;api.custody.auditWarned=nil end
    if api and api.police then api.police:reset(true) end
    if api and api.prison then api.prison:reset() end
    if sleep then sleep.wait=0 end
end

local function emergency()
    if sleep:active() then sleep:abort()
    elseif api.custody and api:readState().phase==0 and api.custody:pending() then api.custody:retry()
    elseif api:readState().phase==0 and not core.pending and api.prison then api.prison:returnFromPreview()
    else core:startRelease(true) end
end

registerForEvent('onInit',function()
    settings=Settings.new(config)
    api=Adapter.new(); api.nativePrison=true
    api.custody=Custody.new(api)
    api.police=Police.new(api,config)
    core=Core.new(api,config)
    api.trace=Trace.new(api,core,config)
    sleep=Sleep.new(api,core); api.nativeSleep=sleep
    safe(function() api.prison=Prison.new(api) end)
    -- Registration at initialization makes the title-screen settings page available.
    settings:registerNative()
    Observe('PlayerPuppet','OnGameAttached',reset)
    Observe('PlayerPuppet','OnTakeControl',reset)
    Observe('PlayerPuppet','OnDetach',reset)
    Observe('LoadingScreenProgressBarController','SetProgress',function(_,progress)
        if type(progress)~='number' then progress=_ end
        api.loading=progress<1
        if api.loading then reset() end
    end)
    Observe('QuestTrackerGameController','OnInitialize',function() api.loading=false end)
    print('[Arrest and Jail] v0.6.0-preview.10 loaded. Custody silent native bursts, durable release arrival and settled return audit.')
end)

registerHotkey('arrest_jail_surrender','Arrest and Jail: Surrender (1-2 stars)',function()
    if core then safe(function() core:surrender() end) end
end)
-- Keep the binding ID for old saves, but native beds/doors use game interaction.
registerHotkey('arrest_jail_skip','Arrest and Jail: Legacy sentence / retry release',function()
    if core then safe(function() core:interact() end) end
end)
registerHotkey('arrest_jail_emergency','Arrest and Jail: Emergency release / abort sleep',function()
    if core then safe(emergency) end
end)
registerHotkey('arrest_jail_pay','Arrest and Jail: Pay outstanding fine',function()
    if core then safe(function() core:payDebt() end) end
end)
registerForEvent('onOverlayOpen',function() overlay=true end)
registerForEvent('onOverlayClose',function() overlay=false end)
registerForEvent('onShutdown',function()
    if api and api.police then safe(function() api.police:reset() end) end
end)

registerForEvent('onUpdate',function(dt)
    if not core then return end
    -- A latched fault pauses gameplay until reset, but never suppresses diagnostics.
    if fault then api.trace:sample(dt,stage,fault);return end
    -- Menu registration is independent of player attachment and gameplay gates.
    if not settings.native then
        settingsWait=settingsWait+math.max(0,dt)
        if settingsWait>=5 then settingsWait=0;settings:registerNative() end
    end
    safe(function()
        stage='settings_sync'
        settings:sync()
        stage='player_session'
        if not Game.GetPlayer() then reset();return end
        stage='sleep_migration'
        if api.loading or not sleep:migrate() then api.police:reset();return end
        stage='sleep_update'
        sleep:update(dt) -- observes our Tier4 even while ordinary gameplay is gated
        stage='gameplay_gate'
        if not api:canAct() or fault then
            api.police:reset()
            accumulator=0
            -- Recreate our scene anchor after load even while our sleep owns Tier4.
            if not fault and sleep:active() and api.prison and not api.prison.ready then
                local state=api:readState()
                if state.phase==1 and state.prisonMode==1 then api.prison:update(math.min(dt,1),state) end
            end
            return
        end
        accumulator=accumulator+math.max(0,dt)
        if accumulator>=config.pollInterval then
            local elapsed=accumulator;accumulator=0
            stage='state_read'
            local state=api:readState()
            stage='custody_recovery'
            api.custody:update(state)
            api.booking=core.pending and core.pending.prison~=nil and core.pending.kind~='release' or false
            stage='prison_update'
            if api.prison and (api.prison:configured() or state.prisonMode==1) then api.prison:update(elapsed,state) end
            stage='arrest_poll'
            core:pollArrest()
            stage='police_update'
            api.police:update()
            stage='core_update'
            core:update(elapsed)
            stage='update_complete'
        end
    end)
    if Game.GetPlayer() and not api.loading then api.trace:sample(dt,stage,fault) end
end)

registerForEvent('onDraw',function()
    if not overlay or not api or not core then return end
    safe(function()
        local player=Game.GetPlayer()
        if not player or not player:IsAttached() then return end
local expanded=ImGui.Begin('Arrest and Jail | 0.6.0-preview.10')
        safe(function()
            if not expanded then return end
            local state=api:readState()
            ImGui.TextWrapped(api.message)
            if state.phase==3 then ImGui.Text('已受理逮捕：等待安全转移，尚未收费。')
            elseif state.phase~=0 then ImGui.Text(('剩余刑期：%d 秒 | 已缴罚款：%d'):format(state.remaining,state.paid)) end
            ImGui.Text(('欠款：%d'):format(api:debt()))
            if ImGui.Button('紧急释放 / 中止睡眠 / 返回参观前') then emergency() end
            if fault then ImGui.TextWrapped(fault) end
            if ImGui.CollapsingHeader('玩法配置') then settings:draw() end
            if ImGui.CollapsingHeader('牢房与维护') then
                ImGui.Text(('近战控制：%s | 倒地逮捕：%s'):format(config.policeControlAI and '开' or '关',config.knockdownArrest and '开' or '关'))
                if core.arrestStatus then ImGui.TextWrapped('最近逮捕检查：'..core.arrestStatus) end
                ImGui.TextWrapped(api.custody:status())
                if ImGui.Button('重试归还暂管财物') then api.custody:retry() end
                if ImGui.Button('导出财物诊断') then api.custody:export() end
                ImGui.TextWrapped('床和门使用游戏原版交互。放置需要前方 8×8 米平坦空地。')
                if api.prison then
                    ImGui.Text('床门就绪：'..tostring(api.prison.ready))
                    if ImGui.Button('前方 12 米放置 / 移动牢房') and not core.pending then api.prison:place() end
                    if ImGui.Button('参观牢房') and not core.pending then api.prison:visit() end
                    if ImGui.Button('测试入狱（不罚款）') then core:directJail() end
                end
                if ImGui.Button('补缴罚款') then core:payDebt() end
                if ImGui.Button('导出执法单位诊断') then require('modules/diagnostics').export(api) end
                if ImGui.Button('重试初始化') then
                    if sleep:active() then api:notify('请先中止睡眠，等待控制恢复。')
                    else api.loading=false;reset();if not api.prison then api.prison=Prison.new(api) end end
                end
            end
        end)
        ImGui.End()
    end)
end)
