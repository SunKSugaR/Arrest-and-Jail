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
local b={Summary=function()return 'held' end,GearStatus=function()return 'complete' end,
    Audit=function()return {'original=test','returned=test'} end}
local api={custodyBridge=function()return b end,notify=function(self,text)self.message=text end}
local custody=Custody.new(api)
-- Resume an interrupted native return once, including old saves without policy facts.
do
    local facts={arrest_jail_v1_escapeCase=3,arrest_jail_v1_gearRecovery=1}
    local q={GetFact=function(_,k)return facts[k] or 0 end,SetFact=function(_,k,v)facts[k]=v end}
    local resumed,gearRetries,collect=false,0,false
    local ledger={Pending=function()return true end,Phase=function()return 3 end,
        StartGearReturn=function()return collect end,GearPending=function()return collect end,
        RetryGearReturn=function()gearRetries=gearRetries+1 end,
        RecoverLegacyReturn=function()if not resumed then resumed=true;return true end return false end}
    assert(AAJSentenceCheckout.PrepareRecovery(q,{},ledger)=='idle' and not resumed)
    facts.arrest_jail_v1_escapeCase=0
    assert(AAJSentenceCheckout.PrepareRecovery(q,{},ledger)=='legacy_return' and resumed)
    assert(facts.arrest_jail_v1_gearRecovery==1)
    collect=true
    assert(AAJSentenceCheckout.PrepareRecovery(q,{},ledger)=='return')
    assert(gearRetries==1 and facts.arrest_jail_v1_gearRecovery==0)
    ledger.BeginReturn=function()error('already returning')end
    for i,result in ipairs({2,-1,1}) do
        ledger.Return=function()return result end
        assert(AAJSentenceCheckout.ReturnProperty({},ledger)==({'returning','failed','returned'})[i])
    end
end
assert(custody:status()=='held checkout=complete')
assert(custody:capture('return_failed',true) and writes==2)
assert(custody:capture('return_failed',true) and writes==2)
local failedSnapshot=files['custody-error.txt']
assert(custody:capture('return_complete') and writes==3)
assert(files['custody-error.txt']==failedSnapshot)
failWrite=true
assert(not custody:capture('manual_export',false,true) and custody.auditWarned)
failWrite=false
custody:export();assert(files['custody-debug.txt']:find('manual_export',1,true))
b=nil;assert(not custody:capture('detached') and custody:status()=='custody_bridge_unavailable')
io=originalIO
Game=originalGame
print('Custody diagnostics: snapshots, deduplication, I/O failures and detach passed')
