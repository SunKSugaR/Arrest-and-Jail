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
    local result
    for _=1,8 do result=b:Store(self.api:player());if result~=2 then break end end
    if result==2 then result=0 end
    if result<0 then return -1,'财物收存未完成：'..b:Problem()..'；正在尝试归还已收存物品。' end
    if result==0 then return 0,'正在清点并收存财物，请稍候。' end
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
    local result
    for _=1,8 do result=b:Return(self.api:player());if result~=2 then break end end
    if result==2 then result=0 end
    if result<0 then return false,'财物归还暂停：'..b:Problem()..'。可在“牢房与维护”重试；账本仍保留。' end
    if result==0 then return false,'正在归还原物，请稍候。' end
    return true
end
function Custody:update(state)
    local b=self:bridge()
    if not b or not b:Pending() then return end
    -- Recover interrupted cancellation/booking rollback even after a save reload.
    if state.phase==0 or (state.custodyPolicy or 0)==0 then
        local done,message=self:restore()
        if done then self:notice('暂管财物已全部归还；未恢复的武器槽可自行重新装备。')
        else self:notice(message) end
    end
end
function Custody:notice(message)
    if message and message~=self.lastNotice then self.lastNotice=message;self.api:notify(message) end
end
function Custody:retry()
    local state=self.api:readState()
    if state.phase~=0 and state.phase~=2 then
        return self.api:notify('请先完成刑期，或使用紧急释放；服刑中不领取保管物品。')
    end
    self.lastNotice=nil
    self:abort()
    local done,message=self:restore()
    self:notice(done and '暂管财物已归还。' or message)
end
function Custody:export()
    local b=self:bridge()
    if not b then return self.api:notify('财物保管系统未加载。') end
    local lines={b:Summary()}
    for _,line in ipairs(b:Audit()) do lines[#lines+1]=line end
    local file=assert(io.open('custody-debug.txt','w'))
    assert(file:write(table.concat(lines,'\n')));assert(file:close())
    self.api:notify('已导出 custody-debug.txt（诊断，不作为物品恢复来源）。')
end
return Custody
