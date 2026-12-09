-- These are bridge contract tests, not a simulation of the REDengine ABI.
local Adapter = require('modules/game')
local facts, cash, clock, requests = {}, 2300, 9000, {}
local writes = {}
local function eq(a,b) assert(a==b,tostring(a)..' ~= '..tostring(b)) end
local quests={}
function quests:GetFactStr(k) return facts[k] or 0 end
function quests:SetFactStr(k,v) facts[k]=v; writes[#writes+1]={k,v} end
quests.GetFact, quests.SetFact = quests.GetFactStr, quests.SetFactStr
local prevention={}
function prevention:GetHeatStageAsInt() return 2 end
function prevention:QueueRequest(r) requests[#requests+1]=r end
local player={}
function player:GetGame() return Game end
function player:GetPreventionSystem() return prevention end
local transactions={}
function transactions:GetItemQuantity() return cash end
function transactions:RemoveItem(_,_,n) cash=cash-n; return true end
function transactions:GiveItem(_,_,n) cash=cash+n; return true end
local time={}
function time:GetGameTime() return clock end
function time:SetGameTimeBySeconds(n) clock=n end
Game={GetQuestsSystem=function() return quests end, GetPlayer=function() return player end,
    GetTransactionSystem=function() return transactions end, GetTimeSystem=function() return time end}
TweakDBID={new=function(x) return x end}; ItemID={FromTDBID=function(x) return x end}
GameTime={GetSeconds=function(x) return x end}
EPreventionSystemInstruction={Safe=0}; EPreventionHeatStage={Heat_0=0}
NewObject=function(name) return setmetatable({}, {__index=_G[name]}) end
GameInstance={GetQuestsSystem=function(game) return game.GetQuestsSystem() end}
IsDefined=function(value) return value~=nil end
local a=setmetatable({points={}},Adapter)
local state={phase=1, remaining=120, releaseTime=52200, stars=2, fine=2000, paid=2000,
    jail={x=-1234.567,y=350.1,z=10.5,yaw=-95.7},release={x=400,y=-20,z=5,yaw=10}}
a:writeState(state)
eq(writes[#writes][1],'arrest_jail_v1_phase')
eq(facts.arrest_jail_v1_cell_x,-1234567); eq(facts.arrest_jail_v1_cell_yaw,-95700)
local markers={}
for _,write in ipairs(writes) do
    if write[1]:match('^arrest_jail_v1_cell_') then markers[#markers+1]=write end
end
eq(markers[1][1],'arrest_jail_v1_cell_valid');eq(markers[1][2],0)
eq(markers[#markers][1],'arrest_jail_v1_cell_valid');eq(markers[#markers][2],1)
assert(#RESTRICTION_FACT_KEYS>0,'Native restriction fact reads were not found')
for _,key in ipairs(RESTRICTION_FACT_KEYS) do
    assert(facts[key]~=nil,'Native restriction reads an unwritten save fact: '..key)
end
local read=a:readState()
eq(read.phase,1); eq(read.remaining,120); eq(read.jail.x,-1234.567); eq(read.jail.yaw,-95.7)
state.blindfolded=1;a:writeState(state);eq(a:readState().blindfolded,1)
facts.arrest_jail_v1_blindfolded=nil;eq(a:readState().blindfolded,0)
state.releaseArrived=1;a:writeState(state);eq(a:readState().releaseArrived,1)
state.releaseArrived=nil;a:writeState(state);eq(a:readState().releaseArrived,0)
local timer=NewObject('AAJSentenceClock');timer.fraction=0
eq(a:tickSentence(timer,93),27);eq(a:readState().remaining,27)
a:setFact('debt',700); a:clearState(); eq(a:readState().phase,0); eq(a:debt(),700)
local saved=facts; facts={}; eq(a:readState().phase,0); eq(a:debt(),0); facts=saved
eq(a:stars(),2); a:clearWanted(); eq(#requests,0)
a:setFact('phase',3); a:clearWanted(); eq(#requests,1); eq(requests[1].instruction,0)
-- The native entry must see all staged fields while phase 3 still protects them.
local commits=0
local rejectRecapture=false
AAJDebtPayment={CommitBooking=function(who,free)
    eq(who,player);eq(free,false);eq(a:fact('phase'),3);eq(a:fact('fine'),2000)
    eq(a:readState().jail.x,state.jail.x)
    if rejectRecapture then
        eq(a:fact('escapeCase'),2);eq(a:fact('blindfolded'),1);return -1
    end
    commits=commits+1;a:setFact('paid',2000);a:setFact('escapeCase',0);a:setFact('phase',1);return 2000
end}
a:setFact('phase',3);eq(a:commitBooking(state,false),2000)
local beforeRepeat=#writes
eq(a:commitBooking(state,false),-2);eq(commits,1);a:clearState()
eq(#writes,beforeRepeat+1)
-- A failed recapture must keep the case available to the existing property ledger.
rejectRecapture=true;state.facilityId=2;state.escapeCase=0
a:setFact('phase',3);a:setFact('escapeCase',2)
eq(a:commitBooking(state,false),-1);eq(a:fact('phase'),3);eq(a:fact('escapeCase'),2)
rejectRecapture=false
eq(a:commitBooking(state,false),2000);eq(a:fact('phase'),1);eq(a:fact('blindfolded'),1)
eq(a:fact('escapeCase'),0);state.escapeCase=nil;state.facilityId=nil
a:setFact('phase',2);a:setFact('releaseArrived',1)
a:setFact('releaseTime',8000);eq(AAJSentenceClock.SettleCheckout(quests,time),true);eq(clock,9000)
a:setFact('releaseTime',10000);eq(AAJSentenceClock.SettleCheckout(quests,time),true);eq(clock,10000);a:clearState()
print('Adapter: fact round-trip, save isolation, money, request and time contracts passed')

local policy=require('modules/profiles').resolve(require('config'),2)
local arrest={policy=policy,stars=2,jail=state.jail,release=state.release,
    origin={x=10,y=20,z=30,yaw=45},automatic=true,
    prison={roomOrigin=state.jail,bed=state.jail,gate=state.jail}}
a:saveArrest(arrest)
eq(a:readState().phase,3)
local restored=a:restoreArrest(a:readState())
eq(restored.policy.fine,2000);eq(restored.policy.profileId,1);eq(restored.stars,2)
eq(restored.origin.z,30);eq(restored.prison.roomOrigin.x,state.jail.x);eq(restored.automatic,true)
local invalid=a:readState();invalid.facilityId=3;eq(a:restoreArrest(invalid),nil)
invalid=a:readState();invalid.origin=nil;eq(a:restoreArrest(invalid),nil)
arrest.staged=true;arrest.staged=true;arrest.policy.custodyPolicy=1;arrest.testFree=true;a:saveArrest(arrest)
restored=a:restoreArrest(a:readState());eq(restored.policy.custodyPolicy,1);eq(restored.testFree,true);eq(restored.staged,true);eq(restored.staged,true)
invalid=a:readState();invalid.custodyPolicy=99;eq(a:restoreArrest(invalid),nil)
a:clearState();eq(a:readState().phase,0)
-- Accepted severe arrests retain their saved facility/coordinates independently
-- of the feature toggle and the user's later placement choices.
arrest.policy.facilityId=2;arrest.policy.profileId=2;arrest.stars=4;arrest.policy.stars=4
a:saveArrest(arrest);restored=a:restoreArrest(a:readState())
eq(restored.policy.facilityId,2);eq(restored.policy.custodyPolicy,1);eq(restored.stars,4)
eq(restored.prison.roomOrigin.x,arrest.prison.roomOrigin.x)
eq(restored.policy.restraintPolicy,0) -- pre-handcuff sentence remains unchanged
facts.aaj_cuff_unlocked=1;facts.aaj_cuff_manual=1
arrest.policy.restraintPolicy=1;a:saveArrest(arrest)
eq(facts.aaj_cuff_unlocked,0);eq(facts.aaj_cuff_manual,1)
restored=a:restoreArrest(a:readState());eq(restored.policy.restraintPolicy,1)
invalid=a:readState();invalid.restraintPolicy=2;eq(a:restoreArrest(invalid),nil)
invalid=a:readState();invalid.prisonMode=0;eq(a:restoreArrest(invalid),nil)
a:clearState()
local actualPrison=require('modules/prison')
a.prison=setmetatable({layout={origin=state.jail,severeOrigin=state.release},facilityId=1,ready=true},actualPrison)
local severeJail,_,severeSnapshot=a:locations(2)
eq(severeSnapshot.facilityId,2);eq(severeSnapshot.roomOrigin.x,state.release.x)
eq(a:prisonReady(2),false);eq(a:prisonReady(1),true)
eq(a:prisonReady(1,state.jail),false)
a.prison.origin=state.jail;eq(a:prisonReady(1,state.jail),true);eq(a:prisonReady(1,state.release),false)
a.prison.layout.severeOrigin=nil;eq(a:locations(2),nil)
a.prison=nil
-- Exercise the real staged-transfer adapter, including durable intent before
-- movement, wrong-facility gates, and no repeated exterior teleport.
local worldLayout=require('modules/world_layout')
a.prison=setmetatable({world=worldLayout,devicesReady=true,fixedWorld=true,facilityId=2},actualPrison)
arrest.prison.roomOrigin=worldLayout.origins[2];arrest.staged=nil
local moves={}
Vector4={new=function(x,y,z,w)return {x=x,y=y,z=z,w=w} end}
GameInstance.GetTeleportationFacility=function(game)
    eq(game, Game)
    return {Teleport=function(_,who,target,rotation)
        eq(who,player)
        moves[#moves+1]={target=target, yaw=rotation.Yaw, staged=a:fact('transferStaged'), entered=a:fact('transferEntered')}
    end}
end
function a:notify()end
a:saveArrest(arrest)
a.prison.facilityId=1;eq(a:canStageTransfer(arrest),false)
a.prison.facilityId=2;a.prison.devicesReady=false;eq(a:canStageTransfer(arrest),false)
a.prison.devicesReady=true;eq(a:canStageTransfer(arrest),true)
local oldSet=quests.SetFact
function quests:SetFact(k,v)
    if k=='arrest_jail_v1_transferStaged' then error('injected stage persistence failure') end
    oldSet(self,k,v)
end
eq(pcall(function()a:stageTransfer(arrest)end),false);eq(#moves,0);eq(arrest.staged,nil)
quests.SetFact=oldSet
eq(a:stageTransfer(arrest),true);eq(#moves,1);eq(moves[1].staged,1)
eq(moves[1].target.x,worldLayout.approach.x);eq(moves[1].yaw,worldLayout.approach.yaw)
local staged=a:restoreArrest(a:readState());eq(staged.staged,true);eq(staged.origin.x,10)
eq(a:stageTransfer(staged),true);eq(#moves,1)
eq(a:enterCell(staged),true);eq(#moves,2);eq(moves[2].entered,1)
eq(moves[2].target.x,arrest.jail.x);eq(moves[2].yaw,arrest.jail.yaw)
for _=1,2 do
    local entered=a:restoreArrest(a:readState())
    eq(entered.kind,'booking');eq(a:stageTransfer(entered),false);eq(a:enterCell(entered),true);eq(#moves,2)
end
eq(a:returnArrestOrigin(),true);eq(#moves,3);eq(moves[3].target.x,arrest.origin.x)
a:clearState()
eq(a:enterCell(staged),false);eq(a:returnArrestOrigin(),false);eq(a:stageTransfer(staged),false);eq(#moves,3)
a.notify=nil;a.prison=nil
print('Adapter: accepted arrest fact snapshot, recovery and invalid-data rejection passed')

-- Load a checkout from legacy facts, switch saves and resume it twice.
local legacy={arrest_jail_v1_phase=2, arrest_jail_v1_releaseArrived=1,
    arrest_jail_v1_exit_valid=1, arrest_jail_v1_exit_x=-987654321, arrest_jail_v1_exit_yaw=-155555,
    arrest_jail_v1_releaseTime=50001, arrest_jail_v1_paid=1200, arrest_jail_v1_debt=800,
    arrest_jail_v1_gearRecovery=1}
local original=facts
local transfer={arrest_jail_v1_phase=3, arrest_jail_v1_schema=2,
    arrest_jail_v1_profileId=1, arrest_jail_v1_facilityId=1, arrest_jail_v1_stars=2,
    arrest_jail_v1_sentenceSeconds=120, arrest_jail_v1_sentenceHours=12, arrest_jail_v1_fine=2000,
    arrest_jail_v1_testFree=1, arrest_jail_v1_transferStaged=1, arrest_jail_v1_escapeCase=2,
    arrest_jail_v1_cell_valid=1, arrest_jail_v1_exit_valid=1, arrest_jail_v1_arrestOrigin_valid=1,
    arrest_jail_v1_arrestOrigin_x=-13579, arrest_jail_v1_arrestOrigin_yaw=179125}
for _=1,2 do
    facts=legacy
    local checkout=a:readState()
    eq(checkout.phase,2);eq(checkout.releaseArrived,1);eq(checkout.jail,nil);eq(checkout.origin,nil)
    eq(checkout.release.x,-987654.321);eq(checkout.release.yaw,-155.555)
    local beforeResume=#writes
    eq(a:beginCheckout(false,false,false),'arrived')
    eq(a:confirmCheckoutArrival(-1,false),true)
    eq(#writes,beforeResume)
    eq(facts.arrest_jail_v1_exit_x,-987654321);eq(a:fact('releaseTime'),50001)
    eq(a:fact('paid'),1200);eq(a:debt(),800);eq(a:fact('gearRecovery'),1)
    facts=transfer
    local pending=a:restoreArrest(a:readState())
    eq(pending.testFree,true);eq(pending.staged,true);eq(pending.origin.x,-13.579);eq(pending.origin.yaw,179.125)
    a:saveArrest(pending)
    eq(a:fact('escapeCase'),2);eq(a:fact('arrestOrigin_x'),-13579)
    facts={};eq(a:readState().phase,0);eq(a:readState().release,nil)
end
facts=transfer
facts.arrest_jail_v1_arrestOrigin_valid=2
eq(a:restoreArrest(a:readState()),nil)
local beforeInvalid=#writes
eq(pcall(function() a:writeState({phase=2}) end),false)
eq(#writes,beforeInvalid);eq(a:fact('phase'),3)
facts=original

-- A legacy checkout with a held item and no policy flag still uses the ledger.
-- The missing bridge and an unfinished return both preserve the checkout.
local function checkoutRecovery()
    facts={arrest_jail_v1_phase=1, arrest_jail_v1_prisonMode=1,
        arrest_jail_v1_returnPoint_valid=1, arrest_jail_v1_returnPoint_x=-987654321,
        arrest_jail_v1_returnPoint_yaw=-155555}
    eq(a:beginCheckout(true,false,false),'teleport')
    eq(a:fact('exit_x'),-987654321);eq(a:fact('exit_yaw'),-155555)
    local beforeResume=#writes
    eq(a:beginCheckout(false,false,false),'teleport');eq(#writes,beforeResume)
    local ledger=nil
    a.custodyBridge=function() return ledger end
    eq(a:settleCheckout(),'inactive');eq(a:confirmCheckoutArrival(2.1,false),false)
    eq(a:confirmCheckoutArrival(2,false),true);eq(a:settleCheckout(),'unavailable')
    eq(a:fact('phase'),2)
    local collections,bursts,started=0,0,false
    ledger={
        StartGearReturn=function() collections=collections+1;return true end,
        GearPending=function() return false end,
        Phase=function() return started and 3 or 2 end,
        Pending=function() return true end,
        BeginReturn=function() assert(not started);started=true end,
        Return=function() bursts=bursts+1;return ({2,-1,1})[bursts] end
    }
    eq(a:settleCheckout(),'returning');eq(a:fact('phase'),2)
    eq(a:settleCheckout(),'failed');eq(a:fact('phase'),2)
    eq(a:settleCheckout(),'returned');eq(a:fact('phase'),0)
    eq(a:settleCheckout(),'inactive');eq(collections,1);eq(bursts,3)
    a.custodyBridge=nil;facts=original
end
checkoutRecovery()

local flags={attached=true,highLevel=1,sceneTier=1}
local defs={}
for group,keys in pairs({UI_System={'IsInMenu','CircularBlurEnabled'},PhotoMode={'IsActive'},
    Braindance={'IsActive'},UI_ActiveVehicleData={'IsPlayerMounted'},
    PlayerStateMachine={'HighLevel','SceneTier'}}) do
    defs[group]={}; for _,key in ipairs(keys) do defs[group][key]=group .. '.' .. key end
end
local bb={}
function bb:GetBool(key) assert(key); return flags[key] or false end
function bb:GetInt(key)
    assert(key)
    if key=='PlayerStateMachine.HighLevel' then return flags.highLevel end
    if key=='PlayerStateMachine.SceneTier' then return flags.sceneTier end
    return 0
end
local boardSystem={}
function boardSystem:Get() return bb end
function boardSystem:GetLocalInstanced() if flags.missingPSM then return nil end; return bb end
Game.GetAllBlackboardDefs=function() return defs end
Game.GetBlackboardSystem=function() return boardSystem end
function player:IsAttached() return flags.attached end
function player:IsDeadNoStatPool() return flags.dead end
function player:IsReplacer() return flags.replacer end
function player:IsJohnnyReplacer() return flags.johnny end
function player:GetEntityID() return 1 end
VehicleComponent={IsMountedToVehicle=function() error('CET must not call overloaded mount API') end}
local arrestBridge={IsPlayerMounted=function(_,p) eq(p,player);return flags.actualMounted or false end,
    IsKnockedDown=function() return false end}
Game.GetScriptableServiceContainer=function() return {GetService=function()
    if not flags.missingBridge then return arrestBridge end
end} end
function time:IsTimeDilationActive() return flags.tutorial end
Game.GetPlayerSystem=function() return {GetPossessedByJohnnyFactName=function() return 'johnny' end} end
GetSingleton=function()
    return {GetSystemRequestsHandler=function() return {IsPreGame=function() return flags.pregame end} end}
end
CName={new=function(x) return x end}
StatusEffectSystem={ObjectHasStatusEffectWithTag=function() return flags.cyberspace end}
eq(a:canAct(),true)
for _,key in ipairs({'dead','replacer','johnny','tutorial','pregame','cyberspace','missingPSM','missingBridge',
    'UI_System.IsInMenu','UI_System.CircularBlurEnabled','PhotoMode.IsActive',
    'Braindance.IsActive','actualMounted'}) do
    flags[key]=true; eq(a:canAct(),false); flags[key]=nil
end
flags['UI_ActiveVehicleData.IsPlayerMounted']=true;eq(a:canAct(),true)
flags['UI_ActiveVehicleData.IsPlayerMounted']=nil
flags.attached=false; eq(a:canAct(),false); flags.attached=true
flags.highLevel=2; eq(a:canAct(),false); flags.highLevel=1
flags.sceneTier=3; eq(a:canAct(),false); flags.sceneTier=1
facts.johnny=1; eq(a:canAct(),false); facts.johnny=0
a.loading=true; eq(a:canAct(),false); a.loading=false
eq(a:canAct(),true)
local target={}
function target:IsA() return true end
function target:IsCharacterPolice() return not flags.civilian end
function target:IsDeadNoStatPool() return flags.targetDead end
function target:IsIncapacitated() return flags.incapacitated end
function target:GetWorldPosition() return {x=flags.distance or 10,y=0,z=0} end
function player:GetWorldPosition() return {x=0,y=0,z=0} end
Game.GetTargetingSystem=function() return {GetLookAtObject=function(_,_,withLOS)
    eq(withLOS,true); if not flags.hidden then return target end
end} end
eq(a:officerNearby(15),true)
for _,key in ipairs({'civilian','targetDead','incapacitated','hidden'}) do
    flags[key]=true; eq(a:officerNearby(15),false); flags[key]=nil
end
flags.distance=16; eq(a:officerNearby(15),false); flags.distance=15; eq(a:officerNearby(15),true)
function player:GetWorldOrientation() return {testQuaternion=true} end
Quaternion={ToEulerAngles=function(q) assert(q.testQuaternion); return {yaw=-95} end}
eq(a:position().yaw,-95)
Vector4={new=function(x,y,z,w) return {x=x,y=y,z=z,w=w} end}
EulerAngles={new=function(roll,pitch,yaw) return {roll=roll,pitch=pitch,yaw=yaw} end}
Game.GetTeleportationFacility=function() return {Teleport=function(_,p,location,angle)
    eq(p,player); eq(location.x,-10); eq(location.w,1); eq(angle.yaw,-95)
end} end
a:teleport({x=-10,y=20,z=5,yaw=-95})
print('Adapter: gameplay gates and officer line-of-sight/distance contracts passed')

local callbacks, hotkeys, observers={},{},{}
local sessionID=0
local prefs={selected=1}
local session={CurrentSession=function()return sessionID end,Preferences=function()return prefs end}
local nativeValues={}
local settingsService={GetSettings=function()return nativeValues end,IsAvailable=function()return false end}
-- Fixed facilities are configured immediately. Before world restoration the
-- real adapter must safely wait, rather than relying on an unplaced cell.
Game.GetDynamicEntitySystem=function()return{IsReady=function()return false end}end
Game.GetScriptableSystemsContainer=function()return{Get=function(_,name)
    eq(name,'AAJCustodySystem');return nil
end}end
Game.GetScriptableServiceContainer=function() return {GetService=function(_,name)
    assert(name~='AAJHudService','Retired custom HUD must not be accessed')
    if name=='AAJSession' then return session end
    if name=='AAJSettingsBridge' then return settingsService end
    if name=='AAJArrestBridge' then return arrestBridge end
    return nil
end} end
registerForEvent=function(k,f) callbacks[k]=f end
registerHotkey=function(k,_,f) hotkeys[k]=f end
Observe=function(class,method,f) observers[class .. '.' .. method]=f end
dofile(MOD_PATH .. '/init.lua')
assert(callbacks.onInit and callbacks.onUpdate and callbacks.onDraw and callbacks.onOverlayOpen)
local n=0; for _ in pairs(hotkeys) do n=n+1 end; eq(n,0)
callbacks.onInit()
-- No ImGui access at all during normal gameplay.
callbacks.onDraw()
assert(not observers['PlayerPuppet.OnGameAttached'] and not observers['LoadingScreenProgressBarController.SetProgress'])
callbacks.onUpdate(60)
sessionID=1
callbacks.onUpdate(.25)
print('CET entry: initialization, lifecycle, loading and no legacy hotkey registrations passed')
-- Exercise the synchronous handoff. Gameplay gates and wallet operations run
-- in redscript; these bridge tests cover the transient state supplied by CET.
local contextHandler=assert(observers['AAJSession.CheckCommand'])
local dispatch=assert(observers['AAJSession.OnControllerCommand'])
local function check(command,origin,fromOverlay)
    local context={}
    contextHandler(session,context,command,origin,fromOverlay)
    return context
end
-- The CET observer must never start an arrest, checkout or property transfer.
local Core=require('modules/core')
local oldSurrender,oldRelease=Core.surrender,Core.startRelease
Core.surrender=function()error('duplicate Lua admission')end
Core.startRelease=function()error('duplicate Lua checkout')end
for _,command in ipairs({'surrender','emergency','property','visit','admitFree'}) do
    dispatch(session,command,sessionID)
end
eq(check('pay',sessionID,false).transferPending,nil)
eq(check('pay',sessionID,true).releaseAttemptFinished,nil)
callbacks.onOverlayOpen()
eq(check('pay',sessionID,false).blocked,true)
eq(check('pay',sessionID,true).blocked,false)
callbacks.onOverlayClose()
sessionID=0;callbacks.onUpdate(0);eq(check('pay',0,true).blocked,true)
sessionID=3;eq(check('pay',2,false).blocked,true);callbacks.onUpdate(0)
eq(nativeValues.customProfiles,true);eq(nativeValues.profiles[2].facility,2)
Core.surrender,Core.startRelease=oldSurrender,oldRelease
a:setFact('phase',0)
print('Session handoff: configuration import, overlay capture and native command ownership passed')
assert(package.loaded['modules/hud']==nil, 'Retired HUD must not be loaded')
print('UI regression: normal gameplay never loads the retired HUD or calls ImGui')
-- Drive one page per frame, including collapsed windows and short screens.
local begins,ends,children,tabs,colors=0,0,0,0,0
local selected='AAJ-UI-303'
local expanded,screenW,screenH=true,1920,1080
local width,height,maxWidth,maxHeight
local buttonWidths={}
local shown=false
local function noop()end
local function checkReleaseText(message)
    assert(not tostring(message):find('slotItem=',1,true),tostring(message))
    assert(not tostring(message):find('configuredCombat=',1,true),tostring(message))
    assert(message~=require('modules/localization')("AAJ-UI-265"),tostring(message))
    if message==require('modules/localization')('AAJ-UI-298') then shown=true end
end
GetDisplayResolution=function()return screenW,screenH end
ImGuiCond={FirstUseEver=4}
ImGuiCol=setmetatable({},{__index=function(_,name)return name end})
ImGui={Begin=function(title)
        eq(title,require('modules/localization')('AAJ-UI-253')..'  /  '..require('modules/version')..'###AAJControlPanel')
        begins=begins+1
        return expanded
    end,
    End=function()ends=ends+1 end,
    SetNextWindowSize=function(w,h,cond)eq(cond,4);width,height=w,h end,
    SetNextWindowSizeConstraints=function(w,h,mw,mh)assert(w<=mw and h<=mh);maxWidth,maxHeight=mw,mh end,
    PushStyleColor=function(k)assert(k);colors=colors+1 end,PopStyleColor=function(n)colors=colors-n;assert(colors>=0)end,
    GetContentRegionAvail=function()return width-20,220 end,
    CalcTextSize=function(label)return #label*8,16 end,SameLine=noop,Spacing=noop,Separator=noop,
    BeginTabBar=function()tabs=tabs+1;return true end,EndTabBar=function()tabs=tabs-1 end,
    BeginTabItem=function(label)return label:find('###'..selected,1,true)~=nil end,EndTabItem=noop,
    BeginChild=function()children=children+1;return true end,EndChild=function()children=children-1 end,
    Checkbox=function(_,value)return value,false end,Text=checkReleaseText,TextWrapped=checkReleaseText,
    Button=function(_,w)buttonWidths[#buttonWidths+1]=w or false;return false end,CollapsingHeader=function()return true end,
    SliderInt=function(_,value)return value,false end,SliderFloat=function(_,value)return value,false end}
local panel={}
local checkPanel=assert(observers['AAJSession.CheckPanel'])
checkPanel(session,panel);eq(panel.available,true)
local ui=ImGui;ImGui=nil;checkPanel(session,panel);eq(panel.available,false);ImGui=ui
callbacks.onOverlayOpen()
for _,page in ipairs({{'AAJ-UI-303',3},{'AAJ-UI-255',4},{'AAJ-UI-304',7},{'AAJ-UI-004',0},{'AAJ-UI-306',3}}) do
    selected=page[1];buttonWidths={};callbacks.onDraw()
    eq(#buttonWidths,page[2])
    for _,w in ipairs(buttonWidths) do eq(w,width-20) end
    eq(children,0);eq(colors,0);eq(tabs,0)
end
assert(shown and begins==5 and ends==5);eq(width,540);eq(height,320)
selected='AAJ-UI-303'
screenW,screenH=480,360;expanded=false;callbacks.onDraw()
assert(height<=screenH*.8 and width<=screenW*.94 and maxWidth<=screenW and maxHeight<=screenH*.8)
eq(ends,6);eq(colors,0)
expanded=true
local payments=0
function session:Execute(command,origin,fromOverlay)
    eq(command,'pay');eq(origin,sessionID);eq(fromOverlay,true)
    eq(check(command,origin,true).blocked,false)
    payments=payments+1
    observers['AAJSession.OnActionNotice'](self,'AAJ-UI-068',700,800)
end
ImGui.Button=function(label)return label==require('modules/localization')('AAJ-UI-022') end
callbacks.onDraw();eq(payments,1)
ImGui.Button=function()return false end
AAJ_TEST_LANGUAGE='en-us';callbacks.onDraw();assert(begins==8 and ends==8 and colors==0)
AAJ_TEST_LANGUAGE='zh-cn'
callbacks.onOverlayClose();callbacks.onDraw();assert(begins==8)
local priorContainer=Game.GetScriptableServiceContainer
local checks,toggles=0,0
local updates={
    Available=function()return true end, Enabled=function()return false end,
    Check=function()checks=checks+1 end, Toggle=function()toggles=toggles+1 end,
    StatusText=function()return 'Nexus status' end,
}
Game.GetScriptableServiceContainer=function()
    local container=priorContainer()
    local priorGet=container.GetService
    container.GetService=function(self,name)
        if name=='AAJUpdateCheck' then return updates end
        return priorGet(self,name)
    end
    return container
end
callbacks.onOverlayOpen()
selected='AAJ-UI-306'
callbacks.onDraw();eq(checks,0);eq(toggles,0)
ImGui.Button=function(label,w,h)
    eq(w,width-20)
    eq(h,0)
    return label==require('modules/localization')('AAJ-UI-318')
end
ImGui.Checkbox=function(label,value)return not value,label==require('modules/localization')('AAJ-UI-319') end
callbacks.onDraw();eq(checks,1);eq(toggles,1)
updates.Available=function()return false end
callbacks.onDraw();eq(checks,1);eq(toggles,1)
Game.GetScriptableServiceContainer=priorContainer
callbacks.onOverlayClose()
ImGui=nil
print('CET panel: five pages, saved-size policy, small displays, collapsed window and balanced ImGui scopes')

-- An unavailable configuration frontend cannot acquire or stop the native loop.
local oldGet=settingsService.GetSettings
settingsService.GetSettings=function()error('injected settings failure')end
callbacks.onUpdate(1)
eq(check('surrender',sessionID,false).blocked,false)
settingsService.GetSettings=oldGet
sessionID=sessionID+1
callbacks.onUpdate(1)
eq(check('surrender',sessionID,false).blocked,false)
print('Configuration failure leaves native command handling available')
