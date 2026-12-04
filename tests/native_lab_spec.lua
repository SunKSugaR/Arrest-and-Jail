local Lab = require('modules/native_lab')
local values, sleep, entities, creates, deletes, requests = {}, {}, {}, 0, {}, {}
local core = {pending=nil}
local api={active=true,state={phase=0},loading=false,notices={}}
function api:canAct() return self.active,'blocked' end
function api:readState() return self.state end
function api:notify(m) self.notices[#self.notices+1]=m end
function api:position() return {x=0,y=0,z=0,yaw=0} end
function api:stars() return 0 end
function api:fact(k) return values[k] or 0 end
function api:setFact(k,v) values[k]=v end
function api:writePositionFact(k,v) values[k]=v end
function api:readPositionFact(k) return values[k] end
CName={new=function(v)return v end}
Vector4={new=function(x,y,z,w)return{x=x,y=y,z=z,w=w}end}
EulerAngles={new=function(_,_,yaw)return{yaw=yaw}end,ToQuat=function(v)return v end}
ResRef={FromString=function(v)return v end}
NewObject=function()return{}end
local system={}
function system:IsReady()return true end
function system:IsRestored()return true end
function system:GetTaggedIDs(tag)
    local ids={};for id,e in pairs(entities)do if e.tag==tag then ids[#ids+1]=id end end;return ids
end
function system:GetEntity(id)return entities[id]end
function system:IsSpawned(id)return entities[id]~=nil end
function system:CreateEntity(spec)
    creates=creates+1
    local e={point=spec.position,tag=spec.tags[1],path=spec.templatePath}
    function e:GetWorldPosition()return self.point end
    function e:IsAttached()return true end
    entities[creates]=e;return creates
end
function system:DeleteEntity(id)deletes[#deletes+1]=id;entities[id]=nil end
local bridge={}
local inScene, sceneQueryError = false, false
local sceneTier, finishCalls, finishReady = 1, 0, false
function bridge:SleepTier()return sceneTier end
function bridge:FinishSleepPose(id)
    assert(entities[id]);finishCalls=finishCalls+1
    assert(sceneTier<3 and sleep.aaj_lab_sleep_request==0 and sleep.aaj_lab_sleep_busy==0 and sleep.aaj_lab_sleep_done==1)
    if finishReady then sleep.aaj_lab_sleep_exitDone=1 end
    return finishReady
end
function bridge:IsReady(id)return entities[id]~=nil end
function bridge:IsBedReady(id)return entities[id]~=nil and not self.bedMissing end
function bridge:IsBedTagResolved()return not self.tagMissing end
function bridge:RepairBedTag()self.tagMissing=false;return true end
function bridge:RefreshBed(id)assert(entities[id]);self.refreshes=(self.refreshes or 0)+1;return true end
function bridge:BedDiagnostic()return 'Native input layers: 0' end
function bridge:IsLocked()return self.locked==true end
function bridge:IsOpen()return false end
function bridge:SetSentenceLocked(id,value)requests[#requests+1]={id=id,value=value};self.locked=value;return true end
Game={GetPlayer=function()return {IsAttached=function()return true end,GetEntityID=function()return 42 end}end,
    GetSceneSystem=function()return {GetScriptInterface=function()return {
        IsEntityInScene=function(_,id)assert(id==42);if sceneQueryError then error('unavailable') end;return inScene end}end}end,
    GetDynamicEntitySystem=function()return system end,
    GetScriptableServiceContainer=function()return {GetService=function(_,name)assert(name=='AAJNativeDoorProbe');return bridge end}end,
    GetQuestsSystem=function()return {
        GetFactStr=function(_,k)return sleep[k]or 0 end,
        SetFactStr=function(_,k,v)sleep[k]=v end}end,
    GetTransactionSystem=function()error('lab must not touch inventory or money')end,
    GetTimeSystem=function()error('lab must not skip world time')end}
local lab=Lab.new(api,core)
lab:update(1);assert(creates==0)
api.active=false;lab:place();assert(values.lab_enabled==nil)
api.active=true;api.state.phase=1;lab:place();assert(values.lab_enabled==nil)
api.state.phase=0;lab:place();lab:update(1)
assert(creates==2 and lab.ready)
assert(entities[lab.bedID].path=='arrest_jail\\native_lab\\bed.ent')
assert(entities[lab.bedID].point.x==14 and entities[lab.doorID].point.x==9.75)
lab:update(1);assert(creates==2)
lab:reset();lab:update(1);assert(creates==2 and lab.ready) -- own tag reuse after load
lab:setLocked(true);lab:setLocked(false);assert(#requests==2 and not bridge.locked)
bridge.tagMissing=true;lab:update(1);assert(lab.ready and not bridge.tagMissing)
lab:armSleep();assert(sleep.aaj_lab_sleep_enabled==1 and (sleep.aaj_lab_sleep_request or 0)==0 and sleep.aaj_lab_sleep_done==0)
local function tick(n)for _=1,n do lab:update(1)end end
local function sf(k,v)sleep['aaj_lab_sleep_'..k]=v end
local function f(k)return sleep['aaj_lab_sleep_'..k]or 0 end
local function press()sf('enabled',0);sf('request',1);sf('done',0);sf('phaseAck',0);sf('entered',0)end
press();tick(10);assert(f('request')==1 and f('retry')==0)
api.loading=true;tick(30);api.loading=false;tick(10)
assert(f('request')==1) -- loading discards accumulated timeout
api.active=false;tick(30);api.active=true;tick(10)
assert(f('request')==1) -- menu/restricted gameplay also discards it
inScene=true;tick(60);inScene=false;tick(10)
assert(f('request')==1 and f('abort')==0) -- don't cut even an unrelated scene
sceneQueryError=true;tick(60);assert(f('request')==1 and lab.sleepRecoveryError)
sceneQueryError=false;tick(15)
assert(f('retry')==1 and f('request')==0 and f('abort')==1 and f('enabled')==0)
tick(5);assert(f('enabled')==0) -- wait for real quest cancellation acknowledgement
lab:reset();lab:update(1);assert(f('retry')==1) -- recovery intent survives load
sf('abort',0);sf('busy',0);lab:update(1)
assert(f('retry')==0 and f('enabled')==1 and f('phaseAck')==0)
press();tick(10);sf('phaseAck',1);tick(30)
assert(f('request')==1 and f('retry')==0) -- progress gets the longer startup window
sf('entered',1);sf('busy',1);inScene=true;sceneTier=4;api.active=false;tick(90)
assert(f('request')==1 and f('busy')==1 and f('abort')==0) -- no animation timer cleanup
assert(f('tier4Seen')==1 and finishCalls==0)
sf('done',1);sf('request',0);sf('busy',0);lab:update(1)
assert(f('enabled')==0) -- graph completed but engine still owns the player
assert(finishCalls==0)
sceneTier=1;api.active=true;api.loading=true;lab:update(1);assert(finishCalls==0)
api.loading=false;lab:update(1);assert(f('enabled')==0 and finishCalls==1) -- wait for actual landing receipt
assert(lab:hasSleepSession()) -- still blocks relocation until the landing is confirmed
finishReady=true;lab:update(1);assert(f('enabled')==1 and finishCalls==2) -- ambient InScene=true doesn't block Tier1 landing
tick(3);assert(finishCalls==2) -- finished session never repositions again
inScene=false
sf('enabled',0);sf('tier4Seen',0);sf('exitDone',0);lab:reset();lab:update(1);lab:update(1)
assert(finishCalls==2 and f('enabled')==0) -- legacy saved done alone cannot trigger landing
lab:abortSleep();sf('abort',0)
press();sf('phaseAck',1);sf('request',0);tick(45)
assert(f('retry')==1 and f('abort')==1) -- phase exits without entering/completing the scene
lab:abortSleep();sf('abort',0);tick(60)
assert(f('enabled')==0 and f('retry')==0) -- explicit abort never automatically rearms
lab:armSleep()
-- Pressing the game's actual interaction is what writes request=1, not the CET button.
sleep.aaj_lab_sleep_enabled=0;sleep.aaj_lab_sleep_request=1
lab:place();assert(creates==2) -- no relocation while scene armed
sleep.aaj_lab_sleep_busy=1;api.active=false
lab:update(1);assert(lab.ready) -- only our own scene may continue probe readiness checks
lab:remove();assert(#deletes==0 and sleep.aaj_lab_sleep_abort==1)
assert(sleep.aaj_lab_sleep_request==0 and sleep.aaj_lab_sleep_busy==1)
assert(sleep.aaj_lab_sleep_enabled==0)
sleep.aaj_lab_sleep_busy=0;api.active=true;lab:remove()
assert(#deletes==2 and values.lab_enabled==0)
assert(api.state.phase==0 and core.pending==nil)
lab:reset();assert(sleep.aaj_lab_sleep_abort==1) -- lifecycle doesn't rewrite another save's facts
print('Native lab: placement/tags, sleep timeout and cancellation acknowledgement, load/menu/scene protection, completion rearm, explicit abort and no inventory/time calls passed')
