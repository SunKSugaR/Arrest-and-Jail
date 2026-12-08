local Restrictions=require('modules/restrictions')
local HandcuffItem=require('modules/handcuff_item')
local oldItemReady=HandcuffItem.ready
HandcuffItem.ready=true
local oldGame,oldCName,oldTweakDB=Game,CName,TweakDB
local oldReady,oldError=Restrictions.recordsReady,Restrictions.recordError
local function eq(a,b)assert(a==b,tostring(a)..' ~= '..tostring(b))end

-- Simulate TweakXL's completed startup. There is deliberately no write API.
local records,flats={},{}
for _,name in ipairs({'NoCombat','NoWeapons','NoCyberware','NoGrenadeOrGadget','NoScanning'}) do
    local id='AAJ.Prison'..name
    records[id]=true
    flats[id..'.savable']=false
    flats[id..'.gameplayTags']={{value='Keep'}}
end
flats['AAJ.PrisonNoScanning.gameplayTags']={'NoQuickHacks'}
TweakDB={GetRecord=function(_,name)return records[name]end,
    GetFlat=function(_,key)return flats[key]end}
assert(Restrictions.checkRecords())
for id in pairs(records) do
    records[id]=false
    assert(not Restrictions.checkRecords() and Restrictions.recordError:find(id,1,true))
    records[id]=true
    flats[id..'.savable']=true
    assert(not Restrictions.checkRecords() and Restrictions.recordError:find(id,1,true))
    flats[id..'.savable']=false
end
for _,badTag in ipairs({'NoQuickHacks',{value='NoQuickHacks'}}) do
    flats['AAJ.PrisonNoCombat.gameplayTags']={badTag}
    assert(not Restrictions.checkRecords() and Restrictions.recordError:find('NoQuickHacks',1,true))
end
flats['AAJ.PrisonNoCombat.gameplayTags']={}
assert(Restrictions.checkRecords())

local pulses,resets,notices=0,0,{}
local last,failed,missing,manual,unlocked,wardrobe,keyNotice
local player={}
local bridge={Pulse=function(_,p,combat,police,radius,handcuffs)
    eq(p,player);pulses=pulses+1;last={combat=combat,police=police,radius=radius,handcuffs=handcuffs};return not failed
end,Reset=function(_,p)assert(p==nil or p==player);resets=resets+1;last=nil end,
Diagnostic=function()return 'native diagnostic' end,
WearingBlindfold=function()return player.mask==true end,ManualRequested=function()return manual==true end,CustodyUnlocked=function()return unlocked==true end,
WardrobeSync=function(_,p)eq(p,player);local w=wardrobe;wardrobe=nil;return w or '' end,
ConsumeKeyNotice=function()local k=keyNotice;keyNotice=false;return k==true end}
Game={GetScriptableServiceContainer=function()return {GetService=function(_,name)
    eq(name,'AAJPrisonRestrictions');if not missing then return bridge end
end}end}
CName={new=function(v)return v end}
local state={phase=1}
local originalGameInstance=GameInstance
GameInstance={GetQuestsSystem=function()return {GetFact=function(_,key)
    return state[assert(key:match('^arrest_jail_v1_(.+)$'))] or 0
end}end}
function player:GetGame()return Game end
local api={player=function()return player end,readState=function()return state end,
    notify=function(_,message)notices[#notices+1]=message end,
    canAct=function()error('Menus and owned sleep must not interrupt the restriction lease')end}
local config={cellRadius=8,prisonCombatRestriction=false,prisonPoliceSuppression=false}
local r=Restrictions.new(api,config)
assert(r:sync());eq(pulses,0);eq(resets,1)
state={phase=1,facilityId=2,blindfolded=1}
assert(r:sync());assert(last and not last.combat and not last.police and not last.handcuffs)
state.releaseArrived=1;assert(r:sync());eq(last,nil)
state={phase=1}
config.prisonCombatRestriction=true
assert(r:sync());assert(last.combat and not last.police);eq(last.radius,10)
config.prisonCombatRestriction=false;config.prisonPoliceSuppression=true
assert(r:sync());assert(not last.combat and last.police)
config.prisonCombatRestriction=true
assert(r:sync());assert(last.combat and last.police)
state.phase=2;assert(r:sync());assert(last.combat and last.police) -- waiting to walk out
for _,s in ipairs({{phase=0},{phase=3},{phase=1,emergency=1},{phase=2,releaseArrived=1}}) do
    state=s;local before=pulses;assert(r:sync());eq(pulses,before);eq(last,nil)
end
state={phase=1};api.loading=true
assert(r:sync());eq(last,nil);api.loading=false
local savedPlayer=player;player=nil;assert(r:sync());eq(last,nil);player=savedPlayer
assert(r:sync());assert(last.combat)

-- Fresh saves, runtime toggles and explicit cleanup do not inherit an old lease.
r:reset();eq(last,nil);assert(not r.initialized)
state={phase=0};r:update(0);eq(last,nil)
state={phase=1};local before=pulses;r:update(.1);eq(pulses,before)
r:update(.15);eq(pulses,before+1)
config.prisonCombatRestriction=false;config.prisonPoliceSuppression=false
r:update(.25);eq(last,nil)

config.prisonCombatRestriction=true;config.prisonPoliceSuppression=true
Restrictions.recordsReady=false;Restrictions.recordError='injected missing effect'
assert(not r:sync());assert(last.combat and last.police);eq(#notices,1)
assert(not r:sync());eq(#notices,1)
Restrictions.recordsReady=true
failed=true;assert(not r:sync());eq(#notices,2);failed=false
assert(r:sync());eq(r.error,nil)
assert(r:status():find('configuredCombat=true configuredPolice=true recordsReady=true native diagnostic',1,true))
for _,radius in ipairs({0,-1,101,math.huge,0/0,'bad'}) do
    config.cellRadius=radius;assert(not r:sync());eq(last,nil)
end
config.cellRadius=8;assert(r:sync())
missing=true;r.bridge=nil
assert(not r:sync());assert(r.error:find('REDscript',1,true))
missing=false;assert(r:sync());eq(r.error,nil)

-- Handcuffs own combat even with the ordinary combat option off. Policy zero
-- from old saves is not upgraded, and release/load/toggle removes the lease.
config.prisonCombatRestriction=false;config.prisonPoliceSuppression=false
config.severeHandcuffsEnabled=true
state={phase=1,schema=2,restraintPolicy=1}
assert(r:sync());assert(last.handcuffs and last.combat and not last.police)
state.phase=2;assert(r:sync());assert(last.handcuffs)
state.releaseArrived=1;assert(r:sync());eq(last,nil)
state={phase=1,schema=2,restraintPolicy=1,emergency=1}
assert(r:sync());eq(last,nil)
state={phase=1,schema=2,restraintPolicy=1};api.loading=true
assert(r:sync());eq(last,nil);api.loading=false
assert(r:sync());assert(last.handcuffs)
config.severeHandcuffsEnabled=false;assert(r:sync());eq(last,nil)
config.severeHandcuffsEnabled=true
state.restraintPolicy=0;assert(r:sync());eq(last,nil)
state.restraintPolicy=2;assert(r:sync());eq(last,nil)
state.restraintPolicy=1;state.schema=0;assert(r:sync());eq(last,nil)
state.schema=2;Restrictions.recordsReady=false
assert(not r:sync());assert(last.combat)

Restrictions.recordsReady=true;HandcuffItem.ready=false;HandcuffItem.error='injected item failure'
assert(not r:sync());assert(last.combat and not last.handcuffs)
-- Personal wear survives ordinary prison policy resets and load recovery.
HandcuffItem.ready=true;manual=true;unlocked=false;state={phase=0}
assert(r:sync());assert(last and not last.police) -- Native fact selects personal cuffs.
r:reset();assert(r:sync());assert(last)
api.loading=true;assert(r:sync());eq(last,nil)
api.loading=false;assert(r:sync());assert(last)
manual=false;assert(r:sync());eq(last,nil)
player.mask=true;assert(r:sync());assert(last and not last.handcuffs and not last.combat and not last.police)
r:reset();assert(r:sync());assert(last)
player.mask=false;assert(r:sync());eq(last,nil)
-- A key unlock suppresses only forced cuffs, not the independent prison policy.
state={phase=1,schema=2,restraintPolicy=1};unlocked=true
assert(r:sync());eq(last,nil)
config.prisonCombatRestriction=true;assert(r:sync());assert(last.combat and not last.handcuffs)
config.prisonCombatRestriction=false;unlocked=false
assert(r:sync());assert(last.handcuffs)
-- Wardrobe wear requests and key confiscation each notify exactly once.
local before=#notices
wardrobe='已从衣柜戴上手铐，取下需要钥匙。';keyNotice=true;assert(r:sync())
assert(#notices==before+2 and notices[before+1]:find('衣柜',1,true) and notices[before+2]:find('没收',1,true))
assert(r:sync());assert(#notices==before+2)
HandcuffItem.ready=oldItemReady;HandcuffItem.error=nil
GameInstance=originalGameInstance
Game,CName,TweakDB=oldGame,oldCName,oldTweakDB
Restrictions.recordsReady,Restrictions.recordError=oldReady,oldError
print('Restrictions: read-only record checks, independent policies, release/load cleanup, sleep/menu lease, throttling and resource failure passed; native effects/lock/watchdog require runtime verification')
