local L = require('modules/localization')
-- Own cloned effects only; never remove a vanilla/quest effect or a shared police lock.
local Restrictions={}
local HandcuffItem=require('modules/handcuff_item')
Restrictions.__index=Restrictions
Restrictions.effects={'NoCombat','NoWeapons','NoCyberware','NoGrenadeOrGadget','NoScanning'}

function Restrictions.registerRecords()
    local ok,err=pcall(function()
        assert(TweakDB,'TweakDB unavailable')
        for _,name in ipairs(Restrictions.effects) do
            local source='GameplayRestriction.'..name
            local target='AAJ.Prison'..name
            assert(TweakDB:GetRecord(source),'Missing restriction: '..source)
            if not TweakDB:GetRecord(target) then
                assert(TweakDB:CloneRecord(target,source),'Cannot create '..target)
            end
            assert(TweakDB:GetRecord(target),'Missing cloned restriction: '..target)
            if name~='NoScanning' then
                local tags={}
                for _,tag in ipairs(assert(TweakDB:GetFlat(source..'.gameplayTags'))) do
                    local value=type(tag)=='string' and tag or tag.value
                    if value~='NoQuickHacks' then tags[#tags+1]=tag end
                end
                assert(TweakDB:SetFlat(target..'.gameplayTags',tags),'Cannot configure '..target)
            end
            -- Rebuild from sentence facts after load. Never persist a transient
            -- restriction whose provider could be missing on the next session.
            assert(TweakDB:SetFlat(target..'.savable',false),'Cannot make restriction transient: '..target)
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

function Restrictions:sync(state)
    local bridge=self:getBridge()
    if not bridge then
        self.error=L("AAJ-UI-187")
        return false
    end
    local player=self.api:player()
    local wardrobe=player and not self.api.loading and bridge:WardrobeSync(player) or ''
    if wardrobe~='' then self.api:notify(wardrobe) end
    local unlocked=player and bridge:CustodyUnlocked(player) or false
    local manual=player and bridge:ManualRequested(player) or false
    state=state or self.api:readState()
    local serving=(state.phase==1 or state.phase==2) and state.emergency~=1 and state.releaseArrived~=1
    local handcuffs=serving and not unlocked and state.schema==2 and state.restraintPolicy==1 and self.config.severeHandcuffsEnabled==true
    local combat=serving and (self.config.prisonCombatRestriction==true or handcuffs)
    local police=serving and self.config.prisonPoliceSuppression==true
    local blindfold=(serving and state.facilityId==2 and state.blindfolded==1) or (player and bridge:WearingBlindfold(player))
    if self.api.loading or not player or (not combat and not police and not manual and not blindfold) then
        bridge:Reset(player);self.error=nil;return true
    end
    -- Native scope also verifies save facts, player identity and distance. Menu
    -- and AAJ sleep are intentionally not canAct gates: the lease must survive both.
    local radius=tonumber(self.config.cellRadius)
    if not radius or radius~=radius or radius<1 or radius>100 then
        bridge:Reset(player);self.error=L("AAJ-UI-188");return false
    end
    local ready=bridge:Pulse(player,combat,police,radius+2,handcuffs and HandcuffItem.ready==true)
    if bridge:ConsumeKeyNotice() then self.api:notify(L("AAJ-UI-189")) end
    local trace=bridge.PreviewTrace and bridge:PreviewTrace() or ''
    if trace~='' then print('[Arrest and Jail] Preview: '..trace) end
    if (combat or manual or blindfold) and not Restrictions.recordsReady then
        self.error=L("AAJ-UI-190")..tostring(Restrictions.recordError)
    elseif (handcuffs or manual) and not HandcuffItem.ready then
        self.error=L("AAJ-UI-191")..tostring(HandcuffItem.error)
    elseif not ready then self.error=L("AAJ-UI-192")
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
