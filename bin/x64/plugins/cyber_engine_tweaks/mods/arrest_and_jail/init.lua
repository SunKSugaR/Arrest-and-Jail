local L = require('modules/localization')
local Adapter = require('modules/game')
local Settings = require('modules/settings')
local Trace = require('modules/arrest_trace')
local Custody = require('modules/custody')
local Restrictions = require('modules/restrictions')
local HandcuffItem = require('modules/handcuff_item')
local View = require('modules/runtime_view')
local Panel = require('modules/panel')
local config = require('config')
local api,settings,session,service
local status={}
local lastSession,settingsWait,registrationWait=0,0,0
local overlay,fault=false,nil

local function safe(stage,fn)
    local ok,err=pcall(fn)
    if not ok and fault~=tostring(err) then
        fault=tostring(err)
        print('[Arrest and Jail] ERROR ['..stage..']: '..fault)
        if api and api.trace then api.trace:recordFault(stage,fault) end
    end
    return ok
end

local function syncSession()
    local current=session:CurrentSession()
    api.loading=current==0
    if current~=lastSession then
        fault=nil
        status.pending,status.arrestStatus=nil,nil
        api.custody.lastAudit=nil
        lastSession=current
    end
    return current
end

local function connect()
    local services=Game.GetScriptableServiceContainer()
    session=services:GetService(CName.new('AAJSession'))
    service=services:GetService(CName.new('AAJSettingsBridge'))
    if not session or not service then return false end
    if not api.prison then
        api.prison=View.new(api,session)
        api.prison:import()
    end
    View.configure(service,config,Restrictions.recordsReady==true,HandcuffItem.ready==true)
    return true
end

registerForEvent('onInit',function()
    Restrictions.checkRecords()
    HandcuffItem.checkRecords()
    settings=Settings.new(config)
    api=Adapter.new()
    api.config,api.loading,api.nativePrison=config,true,true
    api.restrictions=Restrictions.new(api,config)
    api.custody=Custody.new(api)
    api.trace=Trace.new(api,status,config)
    settings:registerNative()
    safe('configuration',connect)
    Observe('AAJSession','CheckCommand',function(owner,context,command,origin,fromOverlay)
        context.blocked=origin==0 or owner:CurrentSession()~=origin or (overlay and not fromOverlay)
        context.controllerReady=true
        context.itemsUnavailable=not HandcuffItem.ready
    end)
    Observe('AAJSession','OnControllerCommand',function(_,command,origin)
        if session:CurrentSession()~=origin then return end
        safe(command,function()
            if command=='export' then
                api.custody:export()
                require('modules/diagnostics').export(api)
                api:notify(L('AAJ-UI-270'))
            elseif command=='reset' then
                fault=nil
                connect()
            end
        end)
    end)
    Observe('AAJSession','OnFacilityPreferences',function(_,pref)
        safe('save_facility',function() api.prison:persist(pref) end)
    end)
    Observe('AAJSession','OnCustodyAudit',function(_,reason,isError)
        safe('custody_audit',function() api.custody:capture(reason,isError) end)
    end)
    Observe('AAJSession','OnActionNotice',function(_,key,paid,remaining)
        api.message=key=='AAJ-UI-068' and L(key,paid,remaining) or L(key)
        print('[Arrest and Jail] '..api.message)
    end)
    Observe('AAJSession','OnGameplayText',function(_,message)
        api.message=message
        print('[Arrest and Jail] '..message)
    end)
    Observe('AAJSession','CheckPanel',function(_,panel) panel.available=api~=nil and ImGui~=nil end)
    print('[Arrest and Jail] v'..require('modules/version')..' CET panel loaded.')
end)

registerForEvent('onOverlayOpen',function() overlay=true end)
registerForEvent('onOverlayClose',function() overlay=false end)
registerForEvent('onUpdate',function(dt)
    if not api then return end
    settingsWait=settingsWait+math.max(0,dt)
    registrationWait=registrationWait+math.max(0,dt)
    if settingsWait>=.5 then
        settingsWait=0
        safe('settings_sync',function()
            if not settings.native and registrationWait>=5 then
                registrationWait=0
                settings:registerNative()
            end
            settings:sync()
            if not service or not api.prison then connect()
            elseif not service:IsAvailable() then
                local values=service:GetSettings()
                for _,opt in ipairs(Settings.options) do
                    if values[opt.key]~=config[opt.key] then values[opt.key]=config[opt.key] end
                end
            end
        end)
    end
    if not session or syncSession()==0 then return end
    local r=session.runtime
    if r then
        status.arrestStatus=r.arrestStatus and L(r.arrestStatus.value) or nil
        local kind=r.releasing and 'release' or r.transfer and (api:fact('transferEntered')==1 and 'booking' or 'police')
        status.pending=kind and {kind=kind,elapsed=r.elapsed,transfer=r.transfer} or nil
    end
    api.trace:sample(dt,'native_session',fault)
end)

registerForEvent('onDraw',function()
    if not overlay or not api or not session then return end
    safe('panel',function()
        if syncSession()==0 then return end
        local player=Game.GetPlayer()
        if player and player:IsAttached() then
            Panel.draw(api,settings,function(command) session:Execute(command,lastSession,true) end,fault)
        end
    end)
end)
