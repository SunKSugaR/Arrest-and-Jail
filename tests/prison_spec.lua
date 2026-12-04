local Layout=require('modules/layout')
local Prison=require('modules/prison')
local function near(a,b)assert(math.abs(a-b)<.0001,tostring(a)..' != '..tostring(b))end
local function point(x,y,z,yaw)return{x=x,y=y or 0,z=z or 0,yaw=yaw or 0}end
local entities,tags,created,deleted={},{},0,0
local system={}
function system:IsReady()return true end
function system:IsRestored()return true end
function system:GetTaggedIDs(tag)return tags[tag] and {tags[tag]} or {} end
function system:CreateEntity(spec)
    created=created+1
    local e={point=spec.position,rotation=spec.orientation,attached=true,path=spec.templatePath,tag=spec.tags[1]}
    function e:GetWorldPosition()return self.point end
    function e:IsAttached()return self.attached end
    function e:SetWorldTransform()error('Native door must not be moved to open')end
    entities[created]=e;tags[e.tag]=created;return created
end
function system:GetEntity(id)return entities[id]end
function system:IsSpawned(id)return entities[id] and entities[id].attached end
function system:DeleteEntity(id)
    if entities[id] then tags[entities[id].tag]=nil end
    entities[id]=nil;deleted=deleted+1
end
local bridge={locked=false,open=false,requests=0}
function bridge:IsReady(id)return entities[id]~=nil and not self.missing end
function bridge:IsBedReady(id)return entities[id]~=nil end
function bridge:IsBedTagResolved()return not self.tagMissing end
function bridge:RepairBedTag()self.tagMissing=false;return true end
function bridge:IsLocked()return self.locked end
function bridge:IsOpen()return self.open end
function bridge:SetSentenceLocked(id,value)
    assert(entities[id].path:find('single_door_1.ent',1,true))
    self.requests=self.requests+1;self.request=value
    return not self.reject
end
Game.GetDynamicEntitySystem=function()return system end
Game.GetScriptableServiceContainer=function()return{GetService=function()return bridge end}end
CName={new=function(v)return v end}
Vector4={new=function(x,y,z,w)return{x=x,y=y,z=z,w=w}end}
EulerAngles={new=function(_,_,yaw)return{yaw=yaw}end,ToQuat=function(v)return v end}
ResRef={FromString=function(p)return p end}
NewObject=function()return{}end
local api={}
function api:notify(t)self.message=t end
local p=setmetatable({api=api,layout={origin=point(100)},timer=0,ready=false},Prison)
assert(not p:update(.25,{phase=0}) and created==3)
assert(p:update(.75,{phase=0}) and bridge.request==false)
assert(entities[p.bedID].path=='arrest_jail\\native_lab\\bed.ent')
near(entities[p.bedID].point.x,97.85)
near(entities[p.bedID].rotation.yaw,180)
near(entities[p.doorID].point.x,100.75)
p:update(.25,{phase=1,remaining=60});assert(bridge.request and not p:secured())
bridge.locked=true;bridge.open=true;assert(not p:secured())
bridge.open=false;assert(p:secured())
local n=bridge.requests;p:update(1,{phase=1,remaining=60});assert(bridge.requests==n)
p:update(1,{phase=1,remaining=0});assert(not bridge.request and not p:isDoorOpen())
bridge.locked=false;bridge.open=true;assert(p:isDoorOpen())
p:reset();p:update(1,{phase=0});assert(created==3)
p.layout.origin=point(200,50,12,90);p:update(1,{phase=0});assert(created==6 and deleted==3)
local bed=Layout.world(p.origin,Layout.anchors.nativeBed)
near(entities[p.bedID].point.x,bed.x);near(entities[p.bedID].point.y,bed.y)
local landing=Layout.world(bed,point(-1.15,.10,0,-90))
local expected=Layout.world(p.origin,point(-1,.9,.04,90))
near(landing.x,expected.x);near(landing.y,expected.y)
bridge.tagMissing=true;p:reset();assert(p:update(1,{phase=0}) and not bridge.tagMissing)
api.booking=true;p:update(1,{phase=0});assert(bridge.request)
api.booking=false
p:update(1,{phase=1,prisonMode=1,remaining=60,roomOrigin=point(300)})
near(p.origin.x,300)
entities[p.bedID].attached=false;assert(not p:update(16,{phase=1,prisonMode=1,roomOrigin=point(300)}))
assert(p.failed and api.message)
assert(p:diagnostic().reason=='entities_not_attached_or_spawned' and not p:diagnostic().parts.bed)
entities[p.bedID].attached=true
local previousCreated=created
-- A late stream/device recovery is detected automatically in the saved location.
assert(not p:update(1,{phase=1,prisonMode=1,roomOrigin=point(300)}))
assert(p:update(1,{phase=1,prisonMode=1,roomOrigin=point(300)}))
assert(not p.failed and created==previousCreated)
-- Time spent ready does not count towards a later failure timeout.
p:update(100,{phase=1,prisonMode=1,roomOrigin=point(300)})
entities[p.bedID].attached=false
assert(not p:update(.25,{phase=1,prisonMode=1,roomOrigin=point(300)}) and not p.failed)
entities[p.bedID].attached=true
p:retry();assert(not p.failed)
assert(p:update(1,{phase=3,prisonMode=1,roomOrigin=point(300)}))
assert(created==previousCreated and p:diagnostic().reason=='ready')
-- Only missing entities are rebuilt, at the same origin; healthy entities stay.
p:update(1,{phase=0})
local oldBody,oldDoor=p.staticID,p.doorID
system:DeleteEntity(p.bedID)
p:update(25,{phase=0});local beforeRebuild=created
p:update(2,{phase=0})
assert(p.ready and created==beforeRebuild+1 and p.staticID==oldBody and p.doorID==oldDoor)
near(p.origin.x,p.layout.origin.x)
local stableCreated=created
system:DeleteEntity(p.bedID)
p:update(25,{phase=1,prisonMode=1,roomOrigin=p.origin})
p:update(2,{phase=1,prisonMode=1,roomOrigin=p.origin})
assert(created==stableCreated,'Never rebuild entities around a serving player')
api.nativeSleep={active=function()return true end}
p:update(25,{phase=0});p:update(2,{phase=0})
assert(created==stableCreated,'Never rebuild a bed during sleep')
api.nativeSleep=nil
print('Prison: three native entities, tag reuse, rotated bed landing, booking lock, asynchronous lock/open receipts and missing-bed gate passed')
