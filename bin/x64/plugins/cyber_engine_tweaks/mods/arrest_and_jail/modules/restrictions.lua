local L = require('modules/localization')
-- Own cloned effects only; never remove a vanilla/quest effect or a shared police lock.
local Restrictions={}
local HandcuffItem=require('modules/handcuff_item')
Restrictions.__index=Restrictions
Restrictions.effects={'NoCombat','NoWeapons','NoCyberware','NoGrenadeOrGadget','NoScanning'}

-- TweakXL owns the records. Read back the applied flats once for diagnostics.
function Restrictions.checkRecords()
    local ok,err=pcall(function()
        assert(TweakDB,'TweakDB unavailable')
        for _,name in ipairs(Restrictions.effects) do
            local target='AAJ.Prison'..name
            assert(TweakDB:GetRecord(target),'Missing restriction: '..target)
            assert(TweakDB:GetFlat(target..'.savable')==false,'Invalid savable flat: '..target)
            if name~='NoScanning' then
                for _,tag in ipairs(assert(TweakDB:GetFlat(target..'.gameplayTags'),target..'.gameplayTags')) do
                    local value=type(tag)=='string' and tag or tag.value
                    assert(value~='NoQuickHacks','Unexpected NoQuickHacks tag: '..target)
                end
            end
        end
    end)
    Restrictions.recordsReady=ok
    Restrictions.recordError=not ok and tostring(err) or nil
    return ok
end

function Restrictions.new(api,config)
    return setmetatable({api=api,config=config,elapsed=0,initialized=false},Restrictions)
end

function Restrictions:getBridge()
    if not self.bridge then
        local ok,bridge=pcall(function()
            return Game.GetScriptableServiceContainer():GetService(CName.new('AAJPrisonRestrictions'))
        end)
        if ok then self.bridge=bridge end
    end
    return self.bridge
end

function Restrictions:reset()
    local bridge=self:getBridge()
    if bridge then bridge:Reset(self.api:player()) end
    self.elapsed=0;self.initialized=false;self.error=nil;self.warned=nil
end

function Restrictions:sync()
    local bridge=self:getBridge()
    if not bridge then
        self.error=L("AAJ-UI-187")
        return false
    end
    local player=self.api:player()
    local wardrobe=player and not self.api.loading and bridge:WardrobeSync(player) or ''
    if wardrobe~='' then self.api:notify(wardrobe) end
    if self.api.loading or not player then bridge:Reset(player);self.error=nil;return true end
    local result=AAJSentenceRestrictions.Sync(bridge,player,self.config.prisonCombatRestriction==true,
        self.config.prisonPoliceSuppression==true,self.config.severeHandcuffsEnabled==true,tonumber(self.config.cellRadius) or 0,
        Restrictions.recordsReady==true,HandcuffItem.ready==true)
    if result=='idle' then self.error=nil;return true end
    if result=='radius' then self.error=L("AAJ-UI-188");return false end
    if bridge:ConsumeKeyNotice() then self.api:notify(L("AAJ-UI-189")) end
    local trace=bridge.PreviewTrace and bridge:PreviewTrace() or ''
    if trace~='' then print('[Arrest and Jail] Preview: '..trace) end
    if result=='records' then
        self.error=L("AAJ-UI-190")..tostring(Restrictions.recordError)
    elseif result=='item' then
        self.error=L("AAJ-UI-191")..tostring(HandcuffItem.error)
    elseif result=='pending' then self.error=L("AAJ-UI-192")
    else self.error=nil end
    if self.error and self.warned~=self.error then
        self.warned=self.error;self.api:notify(self.error)
    end
    return self.error==nil
end

function Restrictions:update(dt)
    self.elapsed=self.elapsed+math.max(0,dt)
    if self.initialized and self.elapsed<.25 then return end
    self.elapsed=0;self.initialized=true
    self:sync()
end

function Restrictions:status()
    local bridge=self:getBridge()
    local native=bridge and bridge:Diagnostic() or 'restriction_bridge_missing'
    return ('configuredCombat=%s configuredPolice=%s recordsReady=%s %s%s'):format(
        tostring(self.config.prisonCombatRestriction==true),tostring(self.config.prisonPoliceSuppression==true),
        tostring(Restrictions.recordsReady==true),native,self.error and (' error='..self.error) or '')
end

return Restrictions
