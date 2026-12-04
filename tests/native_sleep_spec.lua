local Sleep=require('modules/native_sleep')
local values, facts={},{}
local function f(k)return values['aaj_lab_sleep_'..k] or 0 end
local function set(k,v)values['aaj_lab_sleep_'..k]=v end
local api={state={phase=1,prisonMode=1,remaining=60,releaseTime=31600},allowed=true}
function api:fact(k)return facts[k]or 0 end
function api:setFact(k,v)facts[k]=v end
function api:readState()return self.state end
function api:canAct()return self.allowed end
function api:stars()return 0 end
function api:notify(v)self.message=v end
Game.GetQuestsSystem=function()return{
    GetFactStr=function(_,k)return values[k]or 0 end,
    SetFactStr=function(_,k,v)values[k]=v end}end
local tier,landed,finishCalls,settlements=1,false,0,0
local bridge={}
function bridge:SleepTier()return tier end
function bridge:RefreshBed()end
function bridge:FinishSleepPose()
    finishCalls=finishCalls+1
    assert(tier<3 and f('done')==1 and f('request')==0 and f('busy')==0)
    return landed
end
local core={}
function core:completeNativeRest(target)
    assert(target==api.state.releaseTime)
    settlements=settlements+1;api.state.remaining=0;return true
end
api.prison={ready=true,bedID=42,bridge=bridge}
local sleep=Sleep.new(api,core)
sleep:update(.25);assert(f('enabled')==1 and f('sentenceTarget')==31600)
local function press()
    set('enabled',0);set('request',1);set('done',0);set('settled',0)
    set('tier4Seen',0);set('exitDone',0)
end
press();assert(sleep:active());sleep:update(.25);assert(settlements==0)
tier=4;api.allowed=false;set('busy',1);sleep:update(20)
assert(f('tier4Seen')==1 and finishCalls==0)
set('busy',0);set('request',0);set('done',1);sleep:update(1)
assert(finishCalls==0 and settlements==0)
tier=1;api.allowed=true;api.loading=true;sleep:update(1);assert(finishCalls==0)
api.loading=false;sleep:update(.25);assert(settlements==0 and sleep:active())
-- A reload loses Lua state but retains the current sentence and scene receipts.
sleep=Sleep.new(api,core);landed=true;sleep:update(.25)
assert(settlements==1 and api.state.remaining==0 and f('settled')==1 and f('enabled')==0)
sleep:update(1);assert(settlements==1 and not sleep:active())
api.state.remaining=60;sleep:update(.25);press();sleep:abort()
assert(f('abort')==1 and f('sentenceTarget')==0 and api.state.remaining==60)
sleep:update(5);assert(f('enabled')==0 and settlements==1)
set('abort',0);sleep:update(.25);assert(f('enabled')==1)
press();for _=1,46 do sleep:update(1)end
assert(f('abort')==1 and settlements==1 and api.state.remaining==60)
set('abort',0);sleep:update(.25);press();set('request',0);set('done',1);set('tier4Seen',1)
api.state.releaseTime=50000;sleep:update(.25)
assert(settlements==1 and f('done')==0) -- stale scene cannot serve a different sentence
local removed={}
Game.GetDynamicEntitySystem=function()return{
    IsReady=function()return true end,IsRestored=function()return true end,
    GetTaggedIDs=function(_,tag)return{tag}end,DeleteEntity=function(_,id)removed[#removed+1]=id end}end
facts.lab_enabled=1;press();assert(not sleep:migrate() and #removed==0)
set('busy',0);set('request',0);set('abort',0);assert(sleep:migrate())
assert(#removed==2 and facts.lab_enabled==0)
print('Native sleep: native completion/landing, load resume, no repeat settlement, abort, timeout, stale sentence and legacy lab migration passed')
