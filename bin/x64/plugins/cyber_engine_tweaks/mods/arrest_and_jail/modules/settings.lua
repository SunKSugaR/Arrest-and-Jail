-- Mod Settings first, Native Settings second, CET fallback when neither is available.
local Settings = {}
Settings.__index = Settings
Settings.options = {
    {key='severeHandcuffsEnabled',label='重刑手铐',boolean=true,
        description='新重刑刑期装备手铐并禁止拔枪、攻击。睡觉时暂停背手动作，手铐仍装备；出狱、紧急释放或关闭本项卸下。使用独立附件槽，保留现有衣物和义体。旧刑期不补加手铐。'},
    {key='severeArrestEnabled',label='重刑收押（三至四星）',boolean=true,
        description='对新逮捕生效。先在牢房与维护中选择并测试固定重刑禁闭室，再开启。重刑收押暂管财物；缺少设施时不转送普通牢房。'},
    {key='prisonCombatRestriction',label='服刑期间禁战',boolean=true,
        description='立即生效。限制武器、拳击、投掷、主动义体和快速破解；保留移动、视角、扫描及床门交互。出狱／紧急释放后解除 AAJ 限制，不拆除义体。'},
    {key='prisonPoliceSuppression',label='服刑期间暂停警方追捕',boolean=true,
        description='立即生效。仅在当前牢房范围内服刑／等待出门时暂停警方追捕。离开范围、释放或关闭开关即撤销 AAJ 的暂停，不解除剧情或其他模组的限制。'},
    {key='custodyEnabled',label='收监暂存财物',boolean=true,
        description='对下次收监生效。收存武器、普通物品、手雷及回血药，出狱归还原物并恢复原快捷槽；保护任务物品、义体及已装备非武器。关闭仍归还已有财物。'},
    {key='knockdownArrest',label='倒地自动逮捕',boolean=true},
    {key='finePerStar', label='每星罚款', min=0, max=100000, step=100},
    {key='secondsPerStar', label='每星服刑秒数', min=10, max=3600, step=10},
    {key='gameHoursPerStar', label='每星游戏小时数', min=1, max=168, step=1},
    {key='officerDistance', label='投降警员距离（米）', min=3, max=30, step=1, float=true},
    {key='policeControlAI',label='警方警告与近战控制',boolean=true,
        description='可收押追捕中先给一次持枪投降窗口，随后尝试近战控制。需要配置牢房；默认关闭。'},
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
        else self.error='settings.json 无法读取，已使用 config.lua 默认值。' end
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
    if not ok then self.error='配置保存失败：'..tostring(err); return false end
    self.overrides=nextValues; self.config[option.key]=value; self.error=nil
    return true
end

function Settings:registerNative()
    local ok, result = pcall(function()
        local found, service = pcall(function()
            return Game.GetScriptableServiceContainer():GetService(CName.new('AAJSettingsBridge'))
        end)
        if found and service and service:IsAvailable() then
            self.bridge=service; self.backend='Mod Settings'
            self:sync()
            print('[Arrest and Jail] Settings: Mod Settings / AAJ 逮捕与服刑')
            return true
        end
        local native = GetMod and GetMod('nativeSettings')
        if not native then return false end
        native.addTab('/arrestAndJail','Arrest and Jail | 逮捕与服刑')
        native.addSubcategory('/arrestAndJail/gameplay','玩法设置')
        for _,option in ipairs(Settings.options) do
            local desc = '自动保存。罚款与刑期对下一次收监生效；距离设置立即生效。'
            local callback = function(value) self:set(option,value) end
            local default = self.defaults[option.key]
            local current = self.config[option.key]
            if not option.boolean then
                default=math.max(option.min,math.min(option.max,default))
                current=math.max(option.min,math.min(option.max,current))
            end
            if option.boolean then
                native.addSwitch('/arrestAndJail/gameplay',option.label,option.description or '有通缉且真实倒地时，5 米内有可见警员则受理逮捕。',current,default,callback)
            elseif option.float then
                native.addRangeFloat('/arrestAndJail/gameplay',option.label,desc,option.min,option.max,
                    option.step,'%.2f',current,default,callback)
            else
                native.addRangeInt('/arrestAndJail/gameplay',option.label,desc,option.min,option.max,
                    option.step,current,default,callback)
            end
        end
        self.backend='Native Settings'
        print('[Arrest and Jail] Settings: Native Settings / Arrest and Jail')
        return true
    end)
    self.native=ok and result==true
    if not ok then self.error='设置菜单接入失败，使用 CET 配置：'..tostring(result)
    elseif self.native then self.error=nil end
    return self.native
end

function Settings:sync()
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
        and '按键：游戏菜单 → 模组设置 → AAJ 逮捕与服刑 → 按键绑定，修改后应用。初次升级需重新设置；床和门沿用原版交互。'
        or '自定义按键需要 Mod Settings；当前可使用维护按钮投降、补缴和紧急释放。床和门沿用原版交互。')
    if self.native then
        ImGui.TextWrapped(self.backend=='Mod Settings' and '玩法参数：游戏菜单 → 模组设置 → AAJ 逮捕与服刑（修改后应用）。' or '玩法参数：游戏菜单 → 模组 → Arrest and Jail（Native Settings）。')
        return
    end
    ImGui.TextWrapped('未接入游戏内配置菜单，可在此修改。罚款和刑期对下一次收监生效。')
    for _,option in ipairs(Settings.options) do
        local value, changed
        if option.boolean then
            value,changed=ImGui.Checkbox(option.label,self.config[option.key])
        elseif option.float then
            value,changed=ImGui.SliderFloat(option.label,self.config[option.key],option.min,option.max,'%.2f')
        else value,changed=ImGui.SliderInt(option.label,self.config[option.key],option.min,option.max) end
        if changed then self:set(option,value) end
    end
end

return Settings
