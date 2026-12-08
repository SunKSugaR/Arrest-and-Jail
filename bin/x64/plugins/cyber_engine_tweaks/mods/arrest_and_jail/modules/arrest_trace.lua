-- Bounded diagnostic history only; never authoritative for save state.
local Trace={}
Trace.__index=Trace
function Trace.new(api,core,config)
    return setmetatable({api=api,core=core,config=config,history={},checkpoints={},timer=0,serial=0,clock=0},Trace)
end
local function checkpointKey(row)
    local prison=type(row.prison)=='table' and row.prison or {}
    return json.encode({kind=row.kind,phase=row.phase,message=row.message,fault=row.fault,error=row.error,custody=row.custody,restrictions=row.restrictions,
        prison={ready=prison.ready,failed=prison.failed,reason=prison.reason,parts=prison.parts,facilityId=prison.facilityId},
        downEntries=type(row.player)=='string' and row.player:match('entries=(%d+)') or nil,
        warning=type(row.ai)=='string' and row.ai:match('warningReason=([^ ]+)') or nil})
end
function Trace:append(row)
    local signature=json.encode(row)
    if signature==self.last then return end
    self.serial=self.serial+1;row.event=self.serial;row.elapsed=self.clock
    self.history[#self.history+1]=row
    if #self.history>80 then table.remove(self.history,1) end
    local key=checkpointKey(row)
    if key~=self.lastCheckpoint then
        self.checkpoints[#self.checkpoints+1]=row
        if #self.checkpoints>40 then table.remove(self.checkpoints,1) end
        self.lastCheckpoint=key
    end
    local file,err=io.open('arrest-debug.json','w')
    if not file then error(err) end
    local ok,writeErr=file:write(json.encode({schema=3,version='0.8.1',events=self.history,checkpoints=self.checkpoints}))
    local closed,closeErr=file:close();assert(ok,writeErr);assert(closed,closeErr)
    self.last=signature
end
function Trace:recordFault(stage,err)
    local row={kind='runtime_error',stage=stage,error=tostring(err),
        aiEnabled=self.config.policeControlAI,autoArrest=self.config.knockdownArrest}
    -- This path deliberately calls no game API, including canAct().
    pcall(function() self:append(row) end)
end
function Trace:update(dt,stage,fault)
    self.clock=self.clock+math.max(0,dt)
    self.timer=self.timer+math.max(0,dt)
    if self.timer<.5 then return end
    self.timer=0
    local row={stage=stage or 'unknown',fault=fault,heartbeat=math.floor(self.clock/5),
        aiEnabled=self.config.policeControlAI,autoArrest=self.config.knockdownArrest,
        arrest=self.core.arrestStatus,message=self.api.message,errors={}}
    local function probe(name,fn)
        local ok,value,reason=pcall(fn)
        if ok then row[name]=value;return value,reason end
        row.errors[name]=tostring(value)
    end
    local allowed,reason=probe('allowed',function()return self.api:canAct()end)
    row.gate=reason
    local phase=probe('phase',function()return self.api:readState().phase end)
    local stars=probe('stars',function()return self.api:stars()end)
    probe('prison',function()return self.api.prison and self.api.prison:diagnostic() or 'no_prison_adapter' end)
    probe('custody',function()return self.api.custody and self.api.custody:status() or 'no_custody_adapter' end)
    probe('restrictions',function()return self.api.restrictions and self.api.restrictions:status() or 'no_restriction_adapter' end)
    if stars==0 and phase~=3 and not self.tracking and not fault and not next(row.errors) then
        -- Preserve startup facility failures even before the first pursuit.
        local key=checkpointKey(row)
        if key==self.idleCheckpoint then return end
        self.idleCheckpoint=key
        self:append(row);return
    end
    if stars==0 then self.idleCheckpoint=checkpointKey(row) end
    -- Keep collecting independent evidence even when the gameplay gate throws.
    probe('player',function()
        local bridge=self.api:arrestBridge()
        return bridge and bridge:Diagnostic(self.api:player(),self.config.knockdownDistance) or 'arrest_bridge_missing'
    end)
    probe('ai',function()
        local ai=self.api:policeBridge()
        return ai and ai:Diagnostic() or 'police_bridge_missing'
    end)
    probe('clearWanted',function()
        local bridge=self.api:arrestBridge()
        return bridge and bridge:ClearDiagnostic() or 'arrest_bridge_missing'
    end)
    local pending=self.core.pending
    if pending then row.transaction={kind=pending.kind,elapsed=pending.elapsed,
        clearRequests=pending.transfer and pending.transfer.clearRequests,facilityWait=pending.transfer and pending.transfer.facilityWait} end
    self:append(row)
    self.tracking=(stars or 0)>0 or phase==3
end
function Trace:sample(dt,stage,fault)
    local ok,err=pcall(function() self:update(dt,stage,fault) end)
    -- Diagnostics must not disable the arrest loop if writing fails.
    if not ok and not self.warned then
        self.warned=true;print('[Arrest and Jail] diagnostic write/read failed: '..tostring(err))
    end
end
return Trace
