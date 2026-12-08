local Custody=require('modules/custody')
local originalGame=Game
Game={}
local originalIO=io
local files,writes={},0
local failWrite=false
io={open=function(path)
    if failWrite then return nil,'injected disk failure' end
    return {write=function(_,text)files[path]=text;writes=writes+1;return true end,close=function()return true end}
end}
local function fixture()
    local b={phase=0,result=0,calls=0,returns=0,requests=0}
    function b:GearPending()return self.gear==true end
    function b:GearStatus()return self.gear and 'cuff_removal_pending' or 'complete' end
    function b:RetryGearReturn()self.gearRetries=(self.gearRetries or 0)+1 end
    function b:Phase()return self.phase end
    function b:Pending()return self.phase~=0 end
    function b:Store(player,...)
        assert(player and select('#',...)==0,"Function 'Store' requires 1 parameter(s).")
        self.calls=self.calls+1;return self.result
    end
    function b:Return()self.returns=self.returns+1;return self.result end
    function b:BeginReturn()self.requests=self.requests+1;self.phase=3 end
    function b:Problem()return 'injected_failure' end
    function b:Summary()return 'test' end
    function b:Audit()return {'original=test','returned=test'} end
    function b:WarningCount()return self.warnings or 0 end
    function b:HotkeyWarningCount()return self.hotkeyWarnings or 0 end
    function b:RecoverLegacyReturn()return false end
    local a={b=b,state={phase=0},notices=0}
    function a:custodyBridge()return self.b end
    function a:player()return {} end
    function a:notify(t)self.notices=self.notices+1;self.message=t end
    function a:readState()return self.state end
    local quests={}
    function quests:GetFact(key)return a.state[assert(key:match('^arrest_jail_v1_(.+)$'))] or 0 end
    function quests:SetFact(key,value)a.state[assert(key:match('^arrest_jail_v1_(.+)$'))]=value end
    function b:StartGearReturn()return a.ready==true end
    local c=Custody.new(a)
    function c:update(state)
        a.state=state
        Game.GetQuestsSystem=function()return quests end
        Custody.update(self)
    end
    Game.GetQuestsSystem=function()return quests end
    return c,a,b
end
do
    local c,a,b=fixture();b.result=2
    assert(c:store()==0 and b.calls==1) -- a native burst yields; never spin multiple bursts in one frame
    b.result=0;assert(c:store()==0 and b.calls==2) -- waiting never spins
    b.result=-1;assert(c:store()==-1 and b.calls==3)
    b.result=1;assert(c:store()==1 and c:store(true)==1)
    a.b=nil;assert(c:store()==-1);assert(not c:restore())
end
do
    local c,a,b=fixture();b.phase=2;b.result=2
    assert(not c:restore());assert(b.returns==1 and b.requests==1)
    b.result=-1;assert(not c:restore());assert(b.requests==1) -- don't silently clear latched errors
    b.result=1;assert(c:restore());assert(b.requests==1)
end
do
    local c,a,b=fixture();b.phase=2
    c:update({phase=1,custodyPolicy=1});assert(b.returns==0)
    c:update({phase=3,custodyPolicy=1});assert(b.returns==0)
    a.state={phase=0,escapeCase=1};c:update(a.state);c:retry()
    assert(b.returns==0 and b.requests==0)
    c:update({phase=0});assert(b.requests==1 and b.returns==1)
    local n=a.notices;c:update({phase=0});assert(a.notices==n)
end
do
    local c,a,b=fixture();b.phase=2
    c:update({phase=1,custodyPolicy=0});assert(b.requests==1) -- failed booking/old sentence
    a.state={phase=1};c:retry();assert(b.requests==1)
    a.state={phase=2};c:retry();assert(b.requests==1)
    a.state.releaseArrived=1;c:retry();assert(b.requests==2 and b.returns==1)
    c:update(a.state);assert(b.returns==1) -- checkout owns the next burst
end
do
    local c,a,b=fixture();b.phase=2;assert(c:pending())
    local _,a2,b2=fixture();a.b=b2
    assert(not c:pending());c:update({phase=0});assert(b2.returns==0 and b.returns==0)
end
do
    -- The observed preview.7 state: four items returned, one native return intent
    -- blocked by a legacy fingerprint error. Orchestration must resume that
    -- existing ledger, not call Store or create replacement inventory.
    local c,a,b=fixture();b.phase=3;b.legacy=true;b.warnings=1
    function b:RecoverLegacyReturn()
        if not self.legacy then return false end
        self.legacy=false;self.result=1;return true
    end
    function b:Return()self.returns=self.returns+1;self.phase=0;return 1 end
    c:update({phase=0})
    assert(b.phase==0 and b.returns==1 and b.calls==0 and b.requests==0)
    assert(a.message:find('custody-debug.txt',1,true))
    assert(files['custody-debug.txt']:find('return_complete',1,true))
    c:update({phase=0});assert(b.returns==1)
end
do
    local c,a,b=fixture();b.phase=3;b.result=-1
    local count=writes;c:update({phase=0});assert(writes==count+2)
    local errorSnapshot=files['custody-error.txt'];assert(errorSnapshot:find('return_failed',1,true))
    c:update({phase=0});assert(writes==count+2 and b.requests==0)
    b.result=1;c:restore()
    assert(files['custody-error.txt']==errorSnapshot)
    assert(files['custody-debug.txt']:find('return_complete',1,true))
end
do
    local c,a,b=fixture();failWrite=true;b.result=1
    assert(c:store()==1 and c:restore()) -- diagnostic I/O cannot strand inventory
    assert(c.auditWarned)
    failWrite=false;c:export();assert(files['custody-debug.txt']:find('manual_export',1,true))
end
do
    local c,a,b=fixture();b.warnings=2
    assert(c:returnNotice():find('2 件',1,true))
    b.warnings=0;assert(not c:returnNotice():find('不同',1,true))
end
do
    local c,a,b=fixture();b.phase=3;b.result=0
    -- Native inventory is returned before shortcut/equipment callbacks finish.
    -- Keep return pending until the bridge confirms the final audit.
    assert(not c:restore());assert(b.requests==0)
    b.result=1;b.hotkeyWarnings=1
    assert(c:restore());assert(c:returnNotice():find('1 个药品／手雷快捷槽未恢复',1,true))
    b.warnings=2
    local notice=c:returnNotice()
    assert(notice:find('2 件',1,true) and notice:find('1 个药品',1,true))
    b.hotkeyWarnings=0;b.warnings=0
    assert(not c:returnNotice():find('快捷槽未恢复',1,true))
end
do
    local c,a,b=fixture();b.gear=true
    c:update({phase=1,custodyPolicy=1});c:update({phase=0,escapeCase=1});c:update({phase=2})
    assert(not b.gearRetries)
    c:update({phase=2,releaseArrived=1});c:update({phase=0})
    assert(b.gearRetries==1 and b.returns==0)
    a.state.gearRecovery=1
    c:update(a.state);assert(a.state.gearRecovery==1)
    a.ready=true;c:update(a.state);assert(a.state.gearRecovery==0)
end
io=originalIO
do
    local c,a=fixture()
    c:notice('returned');local n=a.notices
    c:notice('returned');assert(a.notices==n)
    a:notify('second booking failed')
    c:notice('returned');assert(a.message=='returned' and a.notices==n+2)
end
Game=originalGame
print('Custody: bounded batching, explicit retry, preview.7 return recovery, diagnostic snapshots/deduplication/I/O isolation and save isolation passed; native transfers require gameplay testing')
