local L = require('modules/localization')
local Police={}
local Profiles=require('modules/profiles')
local Core=require('modules/core')
Police.__index=Police
function Police.new(api,config)
    return setmetatable({api=api,config=config},Police)
end
function Police:reset(endEncounter)
    local bridge=self.bridge or (endEncounter and self.api:policeBridge())
    if bridge then
        if endEncounter then bridge:EndEncounter() else bridge:Reset() end
    end
    self.bridge=nil
    self.warned=false
end
function Police:update()
    if not self.api:canAct() or (self.api.nativeSleep and self.api.nativeSleep:active()) then self:reset();return end
    local state=self.api:readState()
    local config=self.config
    local heat=self.api:stars()
    local policy=config.policeControlAI and config.knockdownArrest and heat>0
        and Profiles.forPursuit(config,heat,state.escapeCase)
    local destination=policy and self.api:locations(policy.facilityId)
    local bridge=self.bridge or self.api:policeBridge()
    local result=AAJPoliceEncounter.Update(self.api:player(),bridge,self.bridge~=nil,Core.validPosition(destination),
        config.policeApproachDistance,config.policeCommandSeconds,config.policeRetrySeconds,config.policeWarningSeconds or 8)
    if result=='idle' then self.bridge=nil;self.warned=false;return end
    self.bridge=bridge
    if not self.warned and (result=='missing' or result=='unsupported') then
        self.api:notify(result=='missing' and L("AAJ-UI-159") or L("AAJ-UI-160"))
        self.warned=true
    end
end
return Police
