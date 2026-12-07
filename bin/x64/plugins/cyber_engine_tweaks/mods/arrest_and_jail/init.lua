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
local session, lastSession = nil, 0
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

local function syncSession()
    session=session or Game.GetScriptableServiceContainer():GetService(CName.new('AAJSession'))
    local current=session and session:CurrentSession() or 0
    api.loading=current==0
    if current~=lastSession then
        if lastSession~=0 or fault then reset() end
        lastSession=current
    end
    return current
end

registerForEvent('onInit',function()
    Restrictions.checkRecords()
    local itemsReady,itemError=HandcuffItem.checkRecords()
    if not itemsReady then print('[Arrest and Jail] Item records: '..tostring(itemError)) end
    settings=Settings.new(config)
    api=Adapter.new(); api.nativePrison=true; api.config=config; api.loading=true
    api.restrictions=Restrictions.new(api,config)
    api.custody=Custody.new(api)
    api.police=Police.new(api,config)
    core=Core.new(api,config)
    api.trace=Trace.new(api,core,config)
    sleep=Sleep.new(api,core); api.nativeSleep=sleep
    safe(function() api.prison=Prison.new(api) end)
    Observe('AAJSession','OnCommand',function(_,command,origin)
        if command~=1 and command~=3 then return end
        if overlay then return end
        safe(function()
            if origin==0 or syncSession()~=origin or (fault and command~=3) then return end
            stage='key_binding'
            -- Only our own sleep may bypass the scene-tier gate for abort.
            if not api:canAct(command==3) then return end
            print('[Arrest and Jail] Input: '..(command==1 and 'surrender' or 'emergency'))
            if command==1 then core:surrender()
            else emergency() end
        end)
    end)
    Observe('AAJSession','CheckPaymentContext',function(_,context,origin,keyPress)
        context.blocked=true
        safe(function()
            if syncSession()~=origin or (keyPress and (overlay or fault)) then return end
            context.transferPending=core.pending~=nil
            context.releaseAttemptFinished=core.releaseAttempted and not core.pending or false
            context.blocked=false
        end)
    end)
    Observe('AAJSession','OnPaymentNotice',function(_,key,paid,remaining)
        api.message=key=='AAJ-UI-068' and L(key,paid,remaining) or L(key)
        print('[Arrest and Jail] '..api.message)
    end)
    -- Registration at initialization makes the title-screen settings page available.
    settings:registerNative()
    local localized,nativeTitle=pcall(function() return Game.GetLocalizedTextByKey(CName.new('AAJ-UI-253')) end)
    if localized and nativeTitle and nativeTitle~='' and nativeTitle~='AAJ-UI-253' then
        print('[Arrest and Jail] Native localization: '..nativeTitle)
    else
        print('[Arrest and Jail] Native localization not loaded; restart the game to load the text archive. Game-language fallback active.')
    end
    print('[Arrest and Jail] v0.10.2 loaded. Handcuff inventory, manual wear and reusable key controls.')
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
    safe(syncSession)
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
        if api.loading then return end
        stage='prison_restrictions'
        api.restrictions:update(dt)
        stage='sleep_migration'
        if not sleep:migrate() then api.police:reset();return end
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
        if syncSession()==0 then return end
        local player=Game.GetPlayer()
        if not player or not player:IsAttached() then return end
        local expanded=ImGui.Begin('Arrest and Jail | 0.10.2')
        safe(function()
            if not expanded then return end
            local state=api:readState()
            ImGui.TextWrapped(L(api.message))
            if state.phase==3 then ImGui.Text(L("AAJ-UI-000"))
            elseif state.phase~=0 then ImGui.Text(L("AAJ-UI-001",state.remaining,state.paid))
            elseif (state.escapeCase or 0)>0 then ImGui.TextWrapped(state.escapeCase>=3 and L("AAJ-UI-280") or L("AAJ-UI-278")) end
            ImGui.Text(L("AAJ-UI-002",api:debt()))
            if ImGui.Button(L("AAJ-UI-023")) then core:surrender() end
            if ImGui.Button(L("AAJ-UI-022")) then session:PayDebt(lastSession,false) end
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
                    else reset();if not api.prison then api.prison=Prison.new(api) end end
                end
            end
        end)
        ImGui.End()
    end)
end)
