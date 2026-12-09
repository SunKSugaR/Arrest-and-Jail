local facts={}
local player={GetGame=function()return {quests={GetFact=function(_,key)return facts[key] or 0 end}} end}
local manual,unlocked=false,false
local pulse
local bridge={ManualRequested=function()return manual end,CustodyUnlocked=function()return unlocked end,
    WearingBlindfold=function()return false end,Reset=function()pulse=nil end,
    Pulse=function(_,_,combat,police,radius,cuffs)pulse={combat=combat,police=police,cuffs=cuffs};return true end}
local function sync(records,item)
    return AAJSentenceRestrictions.Sync(bridge,player,false,true,true,8,records,item)
end
assert(sync(true,true)=='idle' and not pulse)
facts.arrest_jail_v1_phase=1
facts.arrest_jail_v1_schema=2
facts.arrest_jail_v1_restraintPolicy=1
assert(sync(true,true)=='ready' and pulse.cuffs and pulse.combat and pulse.police)
assert(sync(false,true)=='records')
assert(sync(true,false)=='item' and not pulse.cuffs)
unlocked=true
assert(sync(true,true)=='ready' and not pulse.cuffs and not pulse.combat)
facts.arrest_jail_v1_releaseArrived=1
assert(sync(true,true)=='idle' and not pulse)
facts.arrest_jail_v1_phase=0
manual=true
assert(sync(true,true)=='ready' and not pulse.police)
print('Native restriction sync: sentence policy, failed records, checkout and personal cuffs passed')
