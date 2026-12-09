-- A confinement escape carries the pair actually worn at the exit into free roam.
local original=AAJHandcuffEquipment
local origin={x=0,y=0,z=0,yaw=0}
local function vector(y) return {X=0,Y=y,Z=0} end
AbsF,SinF,CosF,Deg2Rad=math.abs,math.sin,math.cos,math.rad
Vector4={new=function(x,y,z) return {X=x,Y=y,Z=z} end,Distance=function(a,b)return math.abs(a.Y-b.Y) end}
for _,case in ipairs({{true,0,1},{false,0,0},{true,1,0}}) do
    local facts={arrest_jail_v1_phase=1,arrest_jail_v1_facilityId=2,arrest_jail_v1_profileId=2,
        arrest_jail_v1_prisonMode=1,arrest_jail_v1_remaining=45,arrest_jail_v1_breached=1,
        arrest_jail_v1_cell_valid=1,arrest_jail_v1_roomOrigin_valid=1,aaj_cuff_unlocked=case[2]}
    local q={GetFact=function(_,k)return facts[k] or 0 end,SetFact=function(_,k,v)facts[k]=v end}
    q.GetFactStr,q.SetFactStr=q.GetFact,q.SetFact
    local position=vector(-2.9)
    local player={GetGame=function() return {quests=q} end,GetWorldPosition=function() return position end}
    NewObject=function(name) return setmetatable({}, {__index=_G[name]}) end
    AAJHandcuffEquipment={IsEquipped=function()return case[1] end}
    local monitor=NewObject('AAJConfinement')
    assert(monitor:Observe(player,8,true,-3.15)==0)
    position=vector(-3.4)
    assert(monitor:Observe(player,8,true,-3.15)==2)
    assert(q:GetFact('aaj_cuff_manual')==case[3] and facts.arrest_jail_v1_escapeCase==4 and facts.arrest_jail_v1_phase==0)
end
AAJHandcuffEquipment=original
-- Preserve signed thousandths and publish the phase only after a complete stage.
do
    local facts={arrest_jail_v1_phase=1,arrest_jail_v1_debt=700}
    local q={GetFact=function(_,k)return facts[k] or 0 end,SetFact=function(_,k,v)facts[k]=v end}
    q.GetFactStr,q.SetFactStr=q.GetFact,q.SetFact
    local state=NewObject('AAJSentenceSnapshot')
    state.phase=3
    assert(not state:Save(q) and facts.arrest_jail_v1_phase==1)
    state.release={x=-987654321,y=0,z=0,yaw=-155555}
    local fail=q.SetFact
    q.SetFact=function(self,k,v)
        if k=='arrest_jail_v1_remaining' then error('interrupted snapshot') end
        fail(self,k,v)
    end
    assert(not pcall(state.Save,state,q) and facts.arrest_jail_v1_phase==1)
    q.SetFact=fail
    assert(state:Save(q) and facts.arrest_jail_v1_phase==3)
    local loaded=AAJSentenceSnapshot.Read(q)
    assert(loaded.release.x==-987654321 and loaded.release.yaw==-155555)
    AAJSentenceSnapshot.Clear(q)
    assert(facts.arrest_jail_v1_phase==0 and facts.arrest_jail_v1_debt==700)
end
assert(not AAJConfinement.CrossedExit(origin,vector(1),vector(-5),-3.85))
print('Native confinement: outward crossing, worn, loose and unlocked cuffs passed')
