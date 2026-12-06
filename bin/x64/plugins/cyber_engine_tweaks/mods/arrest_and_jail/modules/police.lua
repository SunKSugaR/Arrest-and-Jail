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
    local accepted=state.phase==3
    local heat=self.api:stars()
    local policy=heat>0 and Profiles.forPursuit(self.config,heat,state.escapeCase)
    local jail=policy and self.api:locations(policy.facilityId)
    local pursuit=self.config.policeControlAI and self.config.knockdownArrest and state.phase==0
        and policy~=nil and policy~=false and Core.validPosition(jail)
    if not accepted and not pursuit then self:reset(heat==0 and state.phase==0);return end
    self.bridge=self.bridge or self.api:policeBridge()
    if not self.bridge then
        if not self.warned then self.api:notify(L("AAJ-UI-159"));self.warned=true end
        return
    end
    if pursuit and not self.bridge:KnockdownReady() and not self.warned then
        self.api:notify(L("AAJ-UI-160"))
        self.warned=true
    end
    self.bridge:Tick(self.api:player(),pursuit,accepted,self.config.policeApproachDistance,
        self.config.policeCommandSeconds,self.config.policeRetrySeconds,self.config.policeWarningSeconds or 8)
end
return Police
