local values={}
local function f(k)return values['aaj_lab_sleep_'..k] or 0 end
local function set(k,v)values['aaj_lab_sleep_'..k]=v end
local api={state={phase=1,prisonMode=1,remaining=60,releaseTime=31600}}
local quests={}
function quests:GetFact(k)
    local key=k:match('^arrest_jail_v1_(.+)')
    return key and api.state[key] or values[k] or 0
end
function quests:SetFact(k,v)
    if self.failReceipt and k=='aaj_lab_sleep_settled' then error('interrupted wake receipt') end
    local key=k:match('^arrest_jail_v1_(.+)')
    if key then api.state[key]=v else values[k]=v end
end
quests.GetFactStr,quests.SetFactStr=quests.GetFact,quests.SetFact
Game.GetQuestsSystem=function()return quests end
local tier,landed,finishCalls,settlements=1,false,0,0
local player={attached=true,GetGame=function()return Game end}
function player:IsAttached()return self.attached end
function player:GetPreventionSystem()return {GetHeatStageAsInt=function()return 0 end} end
local controlled=player
GetPlayer=function()return controlled end
local time={now=10000}
function time:GetGameTime()return self.now end
function time:SetGameTimeBySeconds(n)self.now=n;settlements=settlements+1 end
GameInstance.GetQuestsSystem=function()return quests end
GameInstance.GetTimeSystem=function()return time end
ClampF=function(v,min,max)return math.min(max,math.max(v,min))end
NewObject=function(name)return setmetatable({wait=0},{__index=assert(_G[name])})end
local bridge={}
function bridge:SleepTier()return tier end
function bridge:RefreshBed()end
function bridge:FinishSleepPose()
    finishCalls=finishCalls+1
    assert(tier<3 and f('done')==1 and f('request')==0 and f('busy')==0)
    return landed
end
local monitor=NewObject('AAJSleepMonitor')
local allowed=true
local function update(dt) return monitor:Update(player,bridge,42,allowed,false,dt) end
local function active() return AAJOwnedSleep.Active(quests) end
update(.25);assert(f('enabled')==1 and f('sentenceTarget')==31600)
local function press()
    set('enabled',0);set('request',1);set('done',0);set('settled',0)
    set('tier4Seen',0);set('exitDone',0)
end
press();assert(active());update(.25);assert(settlements==0)
tier=4;allowed=false;set('busy',1);update(20)
assert(f('tier4Seen')==1 and finishCalls==0)
set('busy',0);set('request',0);set('done',1);update(1)
assert(finishCalls==0 and settlements==0)
tier=1;allowed=false;update(1);assert(finishCalls==0)
allowed=true;update(.25);assert(settlements==0 and active())
-- A reload recreates the native monitor but retains the current sentence and scene receipts.
monitor=NewObject('AAJSleepMonitor');landed=true;update(.25)
assert(settlements==1 and api.state.remaining==0 and f('settled')==1 and f('enabled')==0)
update(1);assert(settlements==1 and not active())
api.state.remaining=60;update(.25);press();AAJOwnedSleep.Abort(quests)
assert(f('abort')==1 and f('sentenceTarget')==0 and api.state.remaining==60)
update(5);assert(f('enabled')==0 and settlements==1)
set('abort',0);update(.25);assert(f('enabled')==1)
press();for _=1,46 do update(1)end
assert(f('abort')==1 and settlements==1 and api.state.remaining==60)
set('abort',0);update(.25);press();set('request',0);set('done',1);set('tier4Seen',1)
api.state.releaseTime=50000;update(.25)
assert(settlements==1 and f('done')==0) -- stale scene cannot serve a different sentence
press();set('request',0);set('done',1);set('tier4Seen',1)
controlled={};update(.25);assert(settlements==1 and api.state.remaining==60)
controlled=player;player.attached=false;update(.25);assert(settlements==1)
player.attached=true;quests.failReceipt=true
assert(not pcall(function()update(.25)end))
assert(time.now==50000 and settlements==2 and api.state.remaining==0 and f('settled')==0)
quests.failReceipt=false;monitor=NewObject('AAJSleepMonitor');update(.25);update(.25)
assert(settlements==2 and f('settled')==1 and not active())
local removed={}
local labEntities={aaj_native_door_probe_v1=true,aaj_lab_bed_anchor_v1=true}
GameInstance.GetDynamicEntitySystem=function()return{
    IsReady=function()return true end,IsRestored=function()return true end,
    IsManaged=function(_,id)return labEntities[id] end,GetEntity=function()return nil end,
    GetTaggedIDs=function(_,tag)return labEntities[tag] and {tag} or {} end,
    DeleteEntity=function(_,id)removed[#removed+1]=id;return true end}end
local deviceOwner=setmetatable({retiring={}}, {__index=AAJFacilityDevices})
assert(not deviceOwner:RetireLegacyLab() and #removed==2)
assert(not deviceOwner:RetireLegacyLab() and #removed==2)
labEntities={};assert(deviceOwner:RetireLegacyLab() and #removed==2)
print('Native sleep: completion, load recovery, abort, timeout and legacy device retirement passed')
