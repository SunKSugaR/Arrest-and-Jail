-- JSON and diagnostics adapter for the native session. No gameplay polling.
local L = require('modules/localization')
local Prison = require('modules/prison')
local Core = require('modules/core')
local Settings = require('modules/settings')
local View = {}
View.__index = View

local function saved(point)
    if not Core.validPosition(point) then return nil end
    local p = NewObject('AAJSavedPosition')
    for _,k in ipairs({'x','y','z','yaw'}) do
        local n = point[k]*1000
        p[k] = n>=0 and math.floor(n+.5) or math.ceil(n-.5)
    end
    return p
end

local function unpackPosition(p)
    if p then return {x=p.x/1000,y=p.y/1000,z=p.z/1000,yaw=p.yaw/1000} end
end

function View.new(api,session)
    return setmetatable({storage=Prison.new(api),session=session},View)
end

function View:import()
    local layout = self.storage.layout
    local p = self.session:Preferences()
    p.selected = self.storage:selectedFacility()
    local active = layout.activeFacility
    p.activeOrigin = active and active.id==p.selected and saved(active.origin) or nil
    p.previewReturn = saved(layout.previewReturn)
end

function View:persist(p)
    local layout = self.storage.layout
    layout.selectedFacility = p.selected
    layout.activeFacility = p.activeOrigin and {id=p.selected,origin=unpackPosition(p.activeOrigin)} or nil
    layout.previewReturn = unpackPosition(p.previewReturn)
    self.storage:save()
end

function View:selectedFacility() return self.session:Preferences().selected end
function View:getFacility(state)
    return state.prisonMode==1 and state.phase~=0 and (state.facilityId==2 and 2 or 1) or self:selectedFacility()
end

function View:statusText()
    local r=self.session.runtime
    return L(r and r.facility:Status().value or 'AAJ-UI-174')
end

function View:diagnostic()
    local r=self.session.runtime
    if not r then return {reason='detached'} end
    local f=r.facility
    return {ready=f.ready,reason=f.reason,facilityId=f.id,origin=unpackPosition(f.origin),
        fixedWorld=f.fixed,floorReady=f.floorReady,devicesReady=f.devicesReady,visiting=f.visiting,
        wallNPC=f.wallNPC,wallPlayer=f.wallPlayer,parts={body=f.bodyAttached,bed=f.bedAttached,door=f.doorAttached,
        doorLogic=f.owner and f.owner.doorLogic,bedInteraction=f.owner and f.owner.bedInteraction}}
end

function View.configure(service,config,recordsReady,itemsReady)
    local native=service:GetSettings()
    native.recordsReady=recordsReady
    native.itemsReady=itemsReady
    for _,k in ipairs({'cellRadius','pollInterval','policeTimeout','transferTimeout','interactionDistance',
        'knockdownDistance','policeApproachDistance','policeWarningSeconds','policeCommandSeconds','policeRetrySeconds'}) do
        native[k]=config[k]
    end
    local profiles={}
    for _,source in ipairs(config.offenderProfiles or require('modules/profiles').defaults) do
        local p=NewObject('AAJOffenderProfile')
        p.id=type(source.id)=='number' and source.id%1==0 and source.id or 0
        local stars={}
        for _,star in ipairs(source.stars or {}) do
            stars[#stars+1]=type(star)=='number' and star%1==0 and star or 0
        end
        p.stars=stars
        p.enabled=source.enabled==true
        for _,k in ipairs({'facility','restraint','custody'}) do
            p[k]=type(source[k])=='number' and source[k]%1==0 and source[k] or -1
        end
        for _,k in ipairs({'fineScale','sentenceScale'}) do
            p[k]=source[k]==nil and 1 or type(source[k])=='number' and source[k] or -1
        end
        profiles[#profiles+1]=p
    end
    native.profiles=profiles
    native.customProfiles=true
    if not service:IsAvailable() then
        for _,opt in ipairs(Settings.options) do native[opt.key]=config[opt.key] end
    end
end
return View
