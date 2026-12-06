local L = require('modules/localization')
-- Uses the 0.4.11 bed scene unchanged; only a confirmed completed rest serves time.
local Sleep = {}
Sleep.__index = Sleep
local function fact(k) return Game.GetQuestsSystem():GetFactStr('aaj_lab_sleep_'..k) end
local function set(k,v) Game.GetQuestsSystem():SetFactStr('aaj_lab_sleep_'..k,v) end

function Sleep.new(api,core)
    return setmetatable({api=api,core=core,wait=0},Sleep)
end

function Sleep:active()
    return fact('request')==1 or fact('busy')==1 or fact('abort')==1
        or (fact('done')==1 and fact('settled')~=1 and fact('sentenceTarget')>0)
end

function Sleep:abort()
    set('enabled',0);set('done',0);set('request',0);set('abort',1)
    set('sentenceTarget',0);set('settled',1)
    set('tier4Seen',0);set('exitRequested',0);set('exitDone',0)
    self.wait=0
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
    if self.api.loading or not self:migrate() then return end
    local prison=self.api.prison
    if not prison or not prison.ready then return end
    local bridge=prison.bridge
    local tier=bridge:SleepTier(prison.bedID)
    if fact('busy')==1 and tier==4 then set('tier4Seen',1) end
    local allowed=self.api:canAct()
    if not allowed then self.wait=0;return end
    local state=self.api:readState()
    local eligible=state.phase==1 and state.prisonMode==1 and not self.core.pending and self.api:stars()==0
    if fact('abort')==1 or fact('busy')==1 or fact('request')==1 then
        -- Tier1 may report IsEntityInScene=true even in ordinary gameplay.
        -- Only our own request/receipts are cancelled; never force the engine's tier.
        if tier<0 or tier>=3 then self.wait=0;return end
        if fact('abort')~=1 then
            self.wait=self.wait+math.min(math.max(dt,0),1)
            if self.wait>=45 then self:abort() end
        end
        return
    end
    self.wait=0
    if fact('done')==1 and fact('settled')~=1 and fact('sentenceTarget')>0 then
        if not eligible or state.releaseTime~=fact('sentenceTarget') then
            set('done',0);set('sentenceTarget',0);set('settled',1)
        elseif fact('tier4Seen')==1 and bridge:FinishSleepPose(prison.bedID) then
            -- Absolute world-time target and remaining=0 are idempotent after load.
            if self.core:completeNativeRest(fact('sentenceTarget')) then
                set('settled',1);set('enabled',0)
                state=self.api:readState()
            end
        end
    end
    local enabled=eligible and state.remaining>0 and not self:active()
    if enabled then
        set('sentenceTarget',state.releaseTime)
        set('done',0);set('retry',0)
    end
    local value=enabled and 1 or 0
    if fact('enabled')~=value then set('enabled',value) end
    bridge:RefreshBed(prison.bedID)
end

return Sleep
