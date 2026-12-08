local L = require('modules/localization')
-- Lifecycle orchestration only. The authoritative inventory ledger is save-local REDscript.
local Custody={}
Custody.__index=Custody
function Custody.new(api) return setmetatable({api=api},Custody) end
function Custody:bridge()
    -- Never cache a save-local ScriptableSystem across player/session changes.
    return self.api:custodyBridge()
end
function Custody:pending()
    local b=self:bridge()
    return b and b:Pending() or false
end
function Custody:status()
    local b=self:bridge()
    return b and (b:Summary()..' checkout='..b:GearStatus()) or 'custody_bridge_unavailable'
end
function Custody:store(recapture)
    local b=self:bridge()
    if not b then return -1,L("AAJ-UI-085") end
    -- The native bridge owns the bounded burst and per-item journal.
    local result=b:Store(self.api:player())
    if result==2 then result=0 end
    if result<0 then
        self:capture('store_failed',true)
        local nextStep=recapture and (' '..L("AAJ-UI-278")) or L("AAJ-UI-087")
        return -1,L("AAJ-UI-086")..b:Problem()..nextStep
    end
    if result==0 then return 0,L("AAJ-UI-088") end
    self:capture('store_complete')
    return 1
end
function Custody:abort()
    local b=self:bridge()
    if b then b:BeginReturn() end
end
function Custody:endRecaptureAttempt()
    local bridge=self:bridge()
    if bridge then bridge:EndRecaptureAttempt() end
end
function Custody:restore()
    local b=self:bridge()
    if not b then return false,L("AAJ-UI-089") end
    if b:Phase()~=3 and b:Pending() then b:BeginReturn() end
    local result=b:Return(self.api:player())
    if result==2 then result=0 end
    if result<0 then
        self:capture('return_failed',true)
        return false,L("AAJ-UI-090")..b:Problem()..L("AAJ-UI-091")
    end
    if result==0 then return false,L("AAJ-UI-092") end
    self:capture('return_complete')
    return true
end
function Custody:checkoutNotice(result, showReturn)
    if result=='returned' then
        self:capture('return_complete')
        if showReturn then self:notice(self:returnNotice()) end
    elseif result=='failed' then
        self:capture('return_failed',true)
        local bridge=self:bridge()
        self:notice(bridge and L("AAJ-UI-090")..bridge:Problem()..L("AAJ-UI-091") or L("AAJ-UI-089"))
    else
        self:notice(L("AAJ-UI-092"))
    end
end
function Custody:update(state)
    if (state.escapeCase or 0)>0 then return end
    local b=self:bridge()
    if not b then return end
    if state.gearRecovery==1 then
        -- Snapshot retries belong to the emergency checkout that requested them.
        if state.phase~=0 or self.api:collectPrisonGear() then self.api:setFact('gearRecovery',0) end
    end
    if state.phase==0 and b:GearPending() then
        b:RetryGearReturn(self.api:player())
    end
    if not b:Pending() then return end
    if b:Phase()==3 then
        -- Keep preview.7's existing ledger and container; repair only its known latch.
        if b:RecoverLegacyReturn() then self:capture('legacy_return_resumed') end
    end
    -- Recover interrupted cancellation/booking rollback even after a save reload.
    if state.phase==0 or (state.phase~=2 and (state.custodyPolicy or 0)==0) then
        local done,message=self:restore()
        if done then self:notice(self:returnNotice())
        else self:notice(message) end
    end
end
function Custody:notice(message)
    -- A different gameplay notice may have replaced our last message between
    -- transactions. Always show the current return outcome in that case.
    if message and (message~=self.lastNotice or self.api.message~=message) then self.lastNotice=message;self.api:notify(message) end
end
function Custody:retry()
    local state=self.api:readState()
    if (state.escapeCase or 0)>0 or (state.phase~=0 and (state.phase~=2 or state.releaseArrived~=1)) then
        return self.api:notify(L("AAJ-UI-093"))
    end
    self.lastNotice=nil
    self:abort()
    if state.phase==2 then return self:notice(L("AAJ-UI-092")) end
    local done,message=self:restore()
    self:notice(done and self:returnNotice() or message)
end
function Custody:returnNotice()
    local b=self:bridge()
    local message=L("AAJ-UI-094")
    if b and b:WarningCount()>0 then
        message=L("AAJ-UI-095",b:WarningCount())
    end
    if b and b:HotkeyWarningCount()>0 then
        message=message..L("AAJ-UI-096",b:HotkeyWarningCount())
    end
    return message
end
function Custody:capture(reason,isError,force)
    local b=self:bridge()
    if not b then return false end
    local signature=reason..' '..b:Summary()..' checkout='..b:GearStatus()
    if not force and signature==self.lastAudit then return true end
    local ok,err=pcall(function()
        local lines={'AAJ custody diagnostics (not a recovery source)',signature}
        for _,line in ipairs(b:Audit()) do lines[#lines+1]=line end
        local content=table.concat(lines,'\n')
        local function write(path)
            local file=assert(io.open(path,'w'))
            local written,why=file:write(content)
            local closed,closeWhy=file:close()
            assert(written,why);assert(closed,closeWhy)
        end
        write('custody-debug.txt')
        if isError then write('custody-error.txt') end
    end)
    if ok then self.lastAudit=signature
    elseif not self.auditWarned then self.auditWarned=true;print('[Arrest and Jail] custody audit write failed: '..tostring(err)) end
    return ok
end
function Custody:export()
    self.api:notify(self:capture('manual_export',false,true)
        and L("AAJ-UI-097")
        or L("AAJ-UI-098"))
end
return Custody
