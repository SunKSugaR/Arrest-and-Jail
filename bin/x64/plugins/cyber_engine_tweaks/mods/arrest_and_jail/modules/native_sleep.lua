local L = require('modules/localization')
-- Uses the 0.4.11 bed scene unchanged; only a confirmed completed rest serves time.
local Sleep = {}
Sleep.__index = Sleep
local function fact(k) return Game.GetQuestsSystem():GetFactStr('aaj_lab_sleep_'..k) end
local function set(k,v) Game.GetQuestsSystem():SetFactStr('aaj_lab_sleep_'..k,v) end

function Sleep.new(api,core)
    return setmetatable({api=api,core=core},Sleep)
end

function Sleep:active()
    return AAJOwnedSleep.Active(Game.GetQuestsSystem())
end

function Sleep:abort()
    AAJOwnedSleep.Abort(Game.GetQuestsSystem())
    self.monitor=nil
    self.api:notify(L("AAJ-UI-157"))
end

function Sleep:migrate()
    if self.api:fact('lab_enabled')~=1 then return true end
    if fact('request')==1 or fact('busy')==1 or fact('abort')==1 then
        if fact('abort')~=1 then self:abort() end
        return false
    end
    if not self.api:canAct() then return false end
    local system=Game.GetDynamicEntitySystem()
    if not system or not system:IsReady() or not system:IsRestored() then return false end
    for _,tag in ipairs({'aaj_native_door_probe_v1','aaj_lab_bed_anchor_v1'}) do
        for _,id in ipairs(system:GetTaggedIDs(CName.new(tag))) do system:DeleteEntity(id) end
    end
    for _,k in ipairs({'enabled','done','phaseAck','entered','tier4Seen','exitRequested','exitDone','retry','sentenceTarget'}) do set(k,0) end
    set('settled',1);self.api:setFact('lab_enabled',0)
    self.api:notify(L("AAJ-UI-158"))
    return true
end

function Sleep:update(dt)
    if self.api.loading then return end
    local prison=self.api.prison
    if not prison or not prison.ready then return end
    self.monitor=self.monitor or NewObject('AAJSleepMonitor')
    local result=self.monitor:Update(self.api:player(), prison.bridge, prison.bedID,
        self.api:canAct(), self.core.pending~=nil, dt)
    if result=='settled' then self.api:notify(L("AAJ-UI-065"))
    elseif result=='aborted' then self.api:notify(L("AAJ-UI-157")) end
end

return Sleep
