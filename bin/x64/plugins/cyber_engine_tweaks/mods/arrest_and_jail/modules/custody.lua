local L = require('modules/localization')
-- CET reports on the native inventory ledger for the current save.
local Custody={}
Custody.__index=Custody
function Custody.new(api) return setmetatable({api=api},Custody) end
function Custody:bridge()
    -- Never cache a save-local ScriptableSystem across player/session changes.
    return self.api:custodyBridge()
end
function Custody:status()
    local b=self:bridge()
    return b and (b:Summary()..' checkout='..b:GearStatus()) or 'custody_bridge_unavailable'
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
