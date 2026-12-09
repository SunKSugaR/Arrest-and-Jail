-- Exercise the REDscript encounter directly with fake prevention and police services.
local phase,heat=0,2
local quests={GetFact=function(_,key) assert(key=='arrest_jail_v1_phase');return phase end}
local player={GetGame=function()return {quests=quests} end}
function player:GetPreventionSystem() return {GetHeatStageAsInt=function()return heat end} end
local calls,resets,ended={},0,0
local bridge={ready=true}
function bridge:Tick(who,enabled,accepted,radius,duration,cooldown,warning)
    assert(who==player and radius==20 and duration==4 and cooldown==6 and warning==8)
    calls[#calls+1]={enabled=enabled,accepted=accepted}
end
function bridge:KnockdownReady() return self.ready end
function bridge:Reset() resets=resets+1 end
function bridge:EndEncounter() ended=ended+1 end
local function update(service,wasActive,canPursue)
    return AAJPoliceEncounter.Update(player,service,wasActive,canPursue,20,4,6,8)
end
assert(update(bridge,false,false)=='idle' and #calls==0 and resets==0)
assert(update(nil,false,true)=='missing')
assert(update(bridge,false,true)=='active' and calls[1].enabled and not calls[1].accepted)
bridge.ready=false
assert(update(bridge,true,true)=='unsupported')
assert(update(bridge,true,false)=='idle' and resets==1)
for _,serving in ipairs({1,2}) do
    phase=serving
    assert(update(bridge,false,true)=='idle' and #calls==2)
end
phase,heat=3,0
assert(update(bridge,false,false)=='active' and calls[3].accepted and not calls[3].enabled)
phase=0
assert(update(bridge,true,true)=='idle' and ended==1 and #calls==3)
print('Police: native pursuit, surrender, cleanup and unavailable services passed')
