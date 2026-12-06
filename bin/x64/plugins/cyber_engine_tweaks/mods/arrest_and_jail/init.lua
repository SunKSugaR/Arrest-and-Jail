local L = require('modules/localization')
local Core = require('modules/core')
local Adapter = require('modules/game')
local Prison = require('modules/prison')
local Sleep = require('modules/native_sleep')
local Settings = require('modules/settings')
local Police = require('modules/police')
local Trace = require('modules/arrest_trace')
local Custody = require('modules/custody')
local Restrictions = require('modules/restrictions')
local HandcuffItem = require('modules/handcuff_item')
local config = require('config')
local api, core, sleep, settings
local overlay, accumulator, fault = false, 0, nil
local settingsWait = 0
local stage='initializing'

local function safe(action)
    local ok,err=pcall(action)
    if not ok then
        if api and api.restrictions then pcall(function() api.restrictions:reset() end) end
        if api and api.police then pcall(function() api.police:reset() end) end
        local previous=fault
        fault=tostring(err)
        if fault~=previous then
            print('[Arrest and Jail] ERROR ['..stage..']: '..fault)
            if api and api.trace then api.trace:recordFault(stage,fault) end
        end
        if api then api.message=L("AAJ-UI-265") end
    end
end

local function reset()
    accumulator,fault=0,nil
    if core then core:reset() end
    if api and api.restrictions then api.restrictions:reset() end
    if api and api.custody then api.custody.lastNotice=nil;api.custody.lastAudit=nil;api.custody.auditWarned=nil end
    if api and api.police then api.police:reset(true) end
    if api and api.prison then api.prison:reset() end
    if sleep then sleep.wait=0 end
end

local function emergency()
    if sleep:active() then sleep:abort()
    elseif (api:readState().escapeCase or 0)>0 then core:startRelease(true)
    elseif api.custody and api:readState().phase==0 and api.custody:pending() then api.custody:retry()
    elseif api:readState().phase==0 and not core.pending and api.prison then api.prison:returnFromPreview()
    else core:startRelease(true) end
end

registerForEvent('onTweak',function() Restrictions.registerRecords();HandcuffItem.registerRecords() end)
registerForEvent('onInit',function()
    if not Restrictions.recordsReady then Restrictions.registerRecords() end
    if not HandcuffItem.ready then HandcuffItem.registerRecords() end
    settings=Settings.new(config)
    api=Adapter.new(); api.nativePrison=true; api.config=config
    api.restrictions=Restrictions.new(api,config)
    api.custody=Custody.new(api)
    api.police=Police.new(api,config)
    core=Core.new(api,config)
    api.trace=Trace.new(api,core,config)
    sleep=Sleep.new(api,core); api.nativeSleep=sleep
    safe(function() api.prison=Prison.new(api) end)
    Observe('AAJSettingsBridge','OnBinding',function(_,command)
        if command~=1 and command~=2 and command~=3 then return end
        if overlay or api.loading or (fault and command~=3) then return end
        safe(function()
            stage='key_binding'
            -- Only our own sleep may bypass the scene-tier gate for abort.
            if not api:canAct(command==3) then return end
            print('[Arrest and Jail] Input: '..({'surrender','pay','emergency'})[command])
            if command==1 then core:surrender()
            elseif command==2 then core:payDebt()
            elseif command==3 then emergency() end
        end)
    end)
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
    local localized,nativeTitle=pcall(function() return Game.GetLocalizedTextByKey(CName.new('AAJ-UI-253')) end)
    if localized and nativeTitle and nativeTitle~='' and nativeTitle~='AAJ-UI-253' then
        print('[Arrest and Jail] Native localization: '..nativeTitle)
    else
        print('[Arrest and Jail] Native localization not loaded; restart the game to load the text archive. Game-language fallback active.')
    end
    print('[Arrest and Jail] v0.10.0-preview.4 loaded. Handcuff inventory, manual wear and reusable key controls.')
end)

registerForEvent('onOverlayOpen',function() overlay=true end)
registerForEvent('onOverlayClose',function() overlay=false end)
registerForEvent('onShutdown',function()
    if api and api.prison then pcall(function() api.prison:reset() end) end
    if api and api.restrictions then pcall(function() api.restrictions:reset() end) end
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
        stage='prison_restrictions'
        api.restrictions:update(dt)
        stage='sleep_migration'
        if api.loading or not sleep:migrate() then api.police:reset();return end
        stage='sleep_update'
        sleep:update(dt) -- observes our Tier4 even while ordinary gameplay is gated
        stage='gameplay_gate'
        if not api:canAct() or fault then
            api.police:reset()
            core.escapePosition=nil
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
            if api.prison then api.prison:updateVisit(elapsed) end
            stage='arrest_poll'
            core:pollArrest()
            stage='police_update'
            api.police:update()
            stage='core_update'
            core:update(elapsed)
            api.restrictions:sync()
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
        local expanded=ImGui.Begin('Arrest and Jail | 0.10.0-preview.4')
        safe(function()
            if not expanded then return end
            local state=api:readState()
            ImGui.TextWrapped(L(api.message))
            if state.phase==3 then ImGui.Text(L("AAJ-UI-000"))
            elseif state.phase~=0 then ImGui.Text(L("AAJ-UI-001",state.remaining,state.paid))
            elseif (state.escapeCase or 0)>0 then ImGui.TextWrapped(state.escapeCase>=3 and L("AAJ-UI-280") or L("AAJ-UI-278")) end
            ImGui.Text(L("AAJ-UI-002",api:debt()))
            if ImGui.Button(L("AAJ-UI-023")) then core:surrender() end
            if ImGui.Button(L("AAJ-UI-022")) then core:payDebt() end
            if ImGui.Button(L("AAJ-UI-003")) then emergency() end
            if fault then ImGui.TextWrapped(L("AAJ-UI-265")) end
            if ImGui.CollapsingHeader(L("AAJ-UI-004")) then settings:draw() end
            if ImGui.CollapsingHeader(L("AAJ-UI-005")) then HandcuffItem.draw(api) end
            if ImGui.CollapsingHeader(L("AAJ-UI-006")) then
                ImGui.TextWrapped(L("AAJ-UI-266"))
                if api.prison then
                    ImGui.Text(L("AAJ-UI-015")..(api.prison:selectedFacility()==2 and L("AAJ-UI-016") or L("AAJ-UI-017")))
                    if ImGui.Button(L("AAJ-UI-018")) and not core.pending then api.prison:select(1) end
                    if ImGui.Button(L("AAJ-UI-019")) and not core.pending then api.prison:select(2) end
                    ImGui.Text(api.prison:statusText())
                    if ImGui.Button(L("AAJ-UI-020")) and not core.pending then api.prison:visit() end
                    if ImGui.Button(L("AAJ-UI-267")) then core:directJail(api.prison:selectedFacility()==2 and 3 or 1) end
                end
            end
            if ImGui.CollapsingHeader(L("AAJ-UI-268")) then
                if ImGui.Button(L("AAJ-UI-012")) then api.custody:retry() end
                if state.phase~=0 and state.prisonMode~=1 then
                    if ImGui.Button(L("AAJ-UI-024")) then core:interact() end
                end
                if ImGui.Button(L("AAJ-UI-269")) then
                    api.custody:export()
                    require('modules/diagnostics').export(api)
                    api:notify(L("AAJ-UI-270"))
                end
                if ImGui.Button(L("AAJ-UI-026")) then
                    if sleep:active() then api:notify(L("AAJ-UI-027"))
                    else api.loading=false;reset();if not api.prison then api.prison=Prison.new(api) end end
                end
            end
        end)
        ImGui.End()
    end)
end)
