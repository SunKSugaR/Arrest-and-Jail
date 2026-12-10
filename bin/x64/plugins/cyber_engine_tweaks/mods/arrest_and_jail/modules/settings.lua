local L = require('modules/localization')
-- Mod Settings first, Native Settings second, CET fallback when neither is available.
local Settings = {}
Settings.__index = Settings
Settings.options = {
    {key='severeHandcuffsEnabled',label="AAJ-UI-193",boolean=true,
        description="AAJ-UI-194"},
    {key='severeArrestEnabled',label="AAJ-UI-195",boolean=true,
        description="AAJ-UI-196"},
    {key='prisonCombatRestriction',label="AAJ-UI-197",boolean=true,
        description="AAJ-UI-198"},
    {key='prisonPoliceSuppression',label="AAJ-UI-199",boolean=true,
        description="AAJ-UI-200"},
    {key='custodyEnabled',label="AAJ-UI-201",boolean=true,
        description="AAJ-UI-202"},
    {key='knockdownArrest',label="AAJ-UI-203",boolean=true},
    {key='finePerStar', label="AAJ-UI-204", min=0, max=100000, step=100},
    {key='secondsPerStar', label="AAJ-UI-205", min=10, max=3600, step=10},
    {key='gameHoursPerStar', label="AAJ-UI-206", min=1, max=168, step=1},
    {key='blindfoldRange', label="AAJ-UI-331", description="AAJ-UI-332", min=0, max=10, step=0.5, float=true},
    {key='officerDistance', label="AAJ-UI-207", min=3, max=30, step=1, float=true},
    {key='policeControlAI',label="AAJ-UI-208",boolean=true,
        description="AAJ-UI-209"},
}

local function valid(option, value)
    if option.boolean then return type(value)=='boolean' end
    return type(value)=='number' and value==value and value>=option.min and value<=option.max
        and (option.float or value==math.floor(value))
end

function Settings.new(config)
    local self = setmetatable({config=config, defaults={}, overrides={}, native=false}, Settings)
    for _,option in ipairs(Settings.options) do self.defaults[option.key]=config[option.key] end
    local file = io.open('settings.json','r')
    if file then
        local text = file:read('*a'); file:close()
        local ok, data = pcall(json.decode,text)
        if ok and type(data)=='table' then
            for _,option in ipairs(Settings.options) do
                if valid(option,data[option.key]) then
                    self.overrides[option.key]=data[option.key]
                    config[option.key]=data[option.key]
                end
            end
        else self.error=L("AAJ-UI-210") end
    end
    return self
end

function Settings:set(option, value)
    if not valid(option,value) then return false end
    local nextValues = {}
    for k,v in pairs(self.overrides) do nextValues[k]=v end
    nextValues[option.key]=value
    local ok, err = pcall(function()
        local encoded = json.encode(nextValues)
        local file, openError = io.open('settings.json','w')
        assert(file,openError)
        local written, writeError = file:write(encoded)
        local closed, closeError = file:close()
        assert(written,writeError); assert(closed,closeError)
    end)
    if not ok then self.error=L("AAJ-UI-211")..tostring(err); return false end
    self.overrides=nextValues; self.config[option.key]=value; self.error=nil
    return true
end

function Settings:registerNative()
    self.caption=L("AAJ-UI-214")
    local ok, result = pcall(function()
        local found, service = pcall(function()
            return Game.GetScriptableServiceContainer():GetService(CName.new('AAJSettingsBridge'))
        end)
        if found and service and service:IsAvailable() then
            self.bridge=service; self.backend='Mod Settings'
            self:sync()
            print(L("AAJ-UI-212"))
            return true
        end
        local native = GetMod and GetMod('nativeSettings')
        if not native then return false end
        native.addTab('/arrestAndJail',L("AAJ-UI-213"))
        native.addSubcategory('/arrestAndJail/gameplay',L("AAJ-UI-214"))
        for _,option in ipairs(Settings.options) do
            local desc = L(option.description or "AAJ-UI-215")
            local callback = function(value) self:set(option,value) end
            local default = self.defaults[option.key]
            local current = self.config[option.key]
            if not option.boolean then
                default=math.max(option.min,math.min(option.max,default))
                current=math.max(option.min,math.min(option.max,current))
            end
            if option.boolean then
                native.addSwitch('/arrestAndJail/gameplay',L(option.label),(option.description and L(option.description)) or L("AAJ-UI-216"),current,default,callback)
            elseif option.float then
                native.addRangeFloat('/arrestAndJail/gameplay',L(option.label),desc,option.min,option.max,
                    option.step,'%.2f',current,default,callback)
            else
                native.addRangeInt('/arrestAndJail/gameplay',L(option.label),desc,option.min,option.max,
                    option.step,current,default,callback)
            end
        end
        self.backend='Native Settings'
        print('[Arrest and Jail] Settings: Native Settings / Arrest and Jail')
        return true
    end)
    self.native=ok and result==true
    if not ok then self.error=L("AAJ-UI-217")..tostring(result)
    elseif self.native then self.error=nil end
    return self.native
end

function Settings:sync()
    if self.native and self.backend=='Native Settings' and self.caption~=L("AAJ-UI-214") then self:registerNative() end
    if not self.bridge then return end
    local values=self.bridge:GetSettings()
    for _,option in ipairs(Settings.options) do
        local value=values[option.key]
        if not option.boolean then value=tonumber(value) end
        if valid(option,value) then self.config[option.key]=value end
    end
end

function Settings:draw()
    if self.error then ImGui.TextWrapped(self.error) end
    ImGui.TextWrapped(self.backend=='Mod Settings'
        and L("AAJ-UI-218")
        or L("AAJ-UI-219"))
    if self.native then
        ImGui.TextWrapped(self.backend=='Mod Settings' and L("AAJ-UI-220") or L("AAJ-UI-221"))
        return
    end
    ImGui.TextWrapped(L("AAJ-UI-222"))
    for _,option in ipairs(Settings.options) do
        local value, changed
        if option.boolean then
            value,changed=ImGui.Checkbox(L(option.label),self.config[option.key])
        elseif option.float then
            value,changed=ImGui.SliderFloat(L(option.label),self.config[option.key],option.min,option.max,'%.2f')
        else value,changed=ImGui.SliderInt(L(option.label),self.config[option.key],option.min,option.max) end
        if changed then self:set(option,value) end
    end
end

return Settings
