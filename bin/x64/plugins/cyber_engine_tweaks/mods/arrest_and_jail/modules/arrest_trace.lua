-- Bounded diagnostic history only; never authoritative for save state.
local Trace={}
Trace.__index=Trace
function Trace.new(api,core,config)
    return setmetatable({api=api,core=core,config=config,history={},timer=0,serial=0},Trace)
end
function Trace:update(dt)
    self.timer=self.timer+math.max(0,dt)
    if self.timer<.5 then return end
    self.timer=0
    local allowed,reason=self.api:canAct()
    local state=self.api:readState()
    local stars=self.api:stars()
    if stars==0 and state.phase~=3 and not self.tracking then return end
    local row={stars=stars,phase=state.phase,allowed=allowed,gate=reason,
        aiEnabled=self.config.policeControlAI,autoArrest=self.config.knockdownArrest,
        arrest=allowed and self.core.arrestStatus or reason}
    if allowed then
        local bridge=self.api:arrestBridge()
        row.player=bridge and bridge:Diagnostic(self.api:player(),self.config.knockdownDistance) or 'arrest_bridge_missing'
        local ai=self.api:policeBridge()
        row.ai=ai and ai:Diagnostic() or 'police_bridge_missing'
    end
    local signature=json.encode(row)
    if signature~=self.last then
        self.last=signature
        self.serial=self.serial+1;row.event=self.serial
        self.history[#self.history+1]=row
        if #self.history>80 then table.remove(self.history,1) end
        local file,err=io.open('arrest-debug.json','w')
        if not file then error(err) end
        local ok,writeErr=file:write(json.encode({schema=1,version='0.6.0-preview.3',events=self.history}))
        local closed,closeErr=file:close();assert(ok,writeErr);assert(closed,closeErr)
    end
    self.tracking=stars>0 or state.phase==3
end
function Trace:sample(dt)
    local ok,err=pcall(function() self:update(dt) end)
    -- Diagnostics must not disable the arrest loop if writing fails.
    if not ok and not self.warned then
        self.warned=true;print('[Arrest and Jail] diagnostic write/read failed: '..tostring(err))
    end
end
return Trace
