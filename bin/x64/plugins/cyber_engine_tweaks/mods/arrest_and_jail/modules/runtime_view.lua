-- JSON and diagnostics adapter for the native session. No gameplay polling.
local L = require('modules/localization')
local Settings = require('modules/settings')
local View = {}
View.__index = View

local function validPosition(p)
    if type(p) ~= 'table' then return false end
    for _, key in ipairs({'x', 'y', 'z', 'yaw'}) do
        local n = p[key]
        if type(n) ~= 'number' or n ~= n or math.abs(n) > 1000000 then return false end
    end
    return true
end

local function saved(point)
    if not validPosition(point) then return nil end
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

function View.new(session)
    local layout = {}
    local file = io.open('prison.json','r')
    if file then
        local text = file:read('*a'); file:close()
        local ok, data = pcall(json.decode,text)
        if not ok or type(data) ~= 'table' or (data.origin~=nil and not validPosition(data.origin))
            or (data.severeOrigin~=nil and not validPosition(data.severeOrigin)) then
            error('Invalid prison.json: restore a backup or remove this file and place the cell again')
        end
        layout = data
    end
    return setmetatable({layout=layout,session=session},View)
end

function View:import()
    local layout = self.layout
    local p = self.session:Preferences()
    p.selected = layout.selectedFacility==2 and 2 or 1
    local active = layout.activeFacility
    p.activeOrigin = active and active.id==p.selected and saved(active.origin) or nil
    p.previewReturn = saved(layout.previewReturn)
end

function View:persist(p)
    local layout = self.layout
    layout.selectedFacility = p.selected
    layout.activeFacility = p.activeOrigin and {id=p.selected,origin=unpackPosition(p.activeOrigin)} or nil
    layout.previewReturn = unpackPosition(p.previewReturn)
    local text = json.encode(layout)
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

function View.configure(service,config)
    local native=service:GetSettings()
    for _,k in ipairs({'cellRadius','pollInterval','policeTimeout','transferTimeout','interactionDistance',
        'knockdownDistance','policeApproachDistance','policeWarningSeconds','policeCommandSeconds','policeRetrySeconds'}) do
        native[k]=config[k]
    end
    local profiles={}
    for _,source in ipairs(config.offenderProfiles or {}) do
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
    native.customProfiles=config.offenderProfiles~=nil
    if not service:IsAvailable() then
        for _,opt in ipairs(Settings.options) do native[opt.key]=config[opt.key] end
    end
end
return View
