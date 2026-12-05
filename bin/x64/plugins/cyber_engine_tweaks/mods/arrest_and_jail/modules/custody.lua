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
    return b and b:Summary() or 'custody_bridge_unavailable'
end
function Custody:store()
    local b=self:bridge()
    if not b then return -1,'财物保管系统未加载，已停止收监。' end
    -- The native bridge owns the bounded burst and per-item journal.
    local result=b:Store(self.api:player())
    if result==2 then result=0 end
    if result<0 then
        self:capture('store_failed',true)
        return -1,'财物收存未完成：'..b:Problem()..'；正在尝试归还已收存物品。'
    end
    if result==0 then return 0,'正在清点并收存财物，请稍候。' end
    self:capture('store_complete')
    return 1
end
function Custody:abort()
    local b=self:bridge()
    if b then b:BeginReturn() end
end
function Custody:restore()
    local b=self:bridge()
    if not b then return false,'财物保管系统未加载，保留待归还状态。' end
    if b:Phase()~=3 and b:Pending() then b:BeginReturn() end
    local result=b:Return(self.api:player())
    if result==2 then result=0 end
    if result<0 then
        self:capture('return_failed',true)
        return false,'财物归还暂停：'..b:Problem()..'。可在“牢房与维护”重试；账本仍保留。'
    end
    if result==0 then return false,'正在归还原物，请稍候。' end
    self:capture('return_complete')
    return true
end
function Custody:update(state)
    local b=self:bridge()
    if not b or not b:Pending() then return end
    if b:Phase()==3 then
        -- Keep preview.7's existing ledger and container; repair only its known latch.
        if b:RecoverLegacyReturn() then self:capture('legacy_return_resumed') end
    end
    -- Recover interrupted cancellation/booking rollback even after a save reload.
    if state.phase==0 or (state.custodyPolicy or 0)==0 then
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
    if state.phase~=0 and state.phase~=2 then
        return self.api:notify('请先完成刑期，或使用紧急释放；服刑中不领取保管物品。')
    end
    self.lastNotice=nil
    self:abort()
    local done,message=self:restore()
    self:notice(done and self:returnNotice() or message)
end
function Custody:returnNotice()
    local b=self:bridge()
    local message='暂管财物已归还；未恢复的武器槽可自行重新装备。'
    if b and b:WarningCount()>0 then
        message=('暂管财物已全部归还；%d 件装备的属性或配件与收存前不同，请核对，详情见 custody-debug.txt。'):format(b:WarningCount())
    end
    if b and b:HotkeyWarningCount()>0 then
        message=message..(' %d 个药品／手雷快捷槽未恢复，请核对当前选择并重新绑定。'):format(b:HotkeyWarningCount())
    end
    return message
end
function Custody:capture(reason,isError,force)
    local b=self:bridge()
    if not b then return false end
    local signature=reason..' '..b:Summary()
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
        and '已导出 custody-debug.txt（诊断，不作为物品恢复来源）。'
        or '财物诊断导出失败，请检查桥接和日志；暂管流程未清空。')
end
return Custody
