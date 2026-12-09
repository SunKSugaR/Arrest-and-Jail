local entities,created,deleted={},0,0
local system={}
function system:IsReady()return true end
function system:IsRestored()return true end
function system:GetTaggedIDs(tag)
    local ids={}
    for id,entity in pairs(entities) do if entity.tag==tag then ids[#ids+1]=id end end
    table.sort(ids)
    return ids
end
function system:IsManaged(id)return entities[id]~=nil end
function system:IsSpawning(id)return self.spawning==id end
function system:CreateEntity(spec)
    created=created+1
    local e={point=spec.position,rotation=spec.orientation,attached=true,path=spec.templatePath,tag=spec.tags[1]}
    function e:GetWorldPosition()return self.point end
    function e:GetWorldYaw()return self.rotation.yaw end
    function e:IsAttached()return self.attached end
    function e:SetWorldTransform()error('Native door must not be moved to open')end
    entities[created]=e;return created
end
function system:GetEntity(id)if self.spawning~=id then return entities[id] end end
function system:IsSpawned(id)return entities[id] and entities[id].attached end
function system:DeleteEntity(id)
    if entities[id] then entities[id].attached=false end
    entities[id]=nil;deleted=deleted+1;return true
end
local bridge={locked=false,open=false,requests=0}
function bridge:IsReady(id)return entities[id]~=nil and not self.missing and not self.dormant end
function bridge:IsBedReady(id)return entities[id]~=nil and not self.dormant end
function bridge:RequestInitialization(id)
    self.initRequests=self.initRequests or {};self.initRequests[id]=(self.initRequests[id] or 0)+1
    return true -- A queued request does not acknowledge initialization.
end
function bridge:DeviceDiagnostic(id)return self.dormant and 'logic=false visible=false' or 'logic=true' end
function bridge:IsBedTagResolved()return not self.tagMissing end
function bridge:RepairBedTag()self.tagMissing=false;return true end
function bridge:LockConfirmed(id,locked)return self:IsReady(id) and self.locked==locked and (not locked or not self.open) end
function bridge:CanWalkOut(id)return self:IsReady(id) and self.open and not self.locked end
function bridge:SetSentenceLocked(id,value,...)
    assert(select('#',...)==0,"Function 'SetSentenceLocked' requires 2 parameter(s).")
    assert(entities[id].path:find('single_door_1.ent',1,true))
    self.requests=self.requests+1;self.request=value;self.hack=value and self.escapeHack==1 or false
    return not self.reject
end
Game.GetDynamicEntitySystem=function()return system end
CName={new=function(v)return v end}
Vector4={new=function(x,y,z,w)return{x=x,y=y,z=z,w=w}end}
EulerAngles={new=function(_,_,yaw)return{yaw=yaw}end,ToQuat=function(v)return v end}
ResRef={FromString=function(p)return p end}
GameInstance.GetDynamicEntitySystem=Game.GetDynamicEntitySystem
EntityID={IsDefined=function(id)return id~=nil and id~=0 end}
Vector4.Distance=function(a,b)return math.sqrt((a.x-b.x)^2+(a.y-b.y)^2+(a.z-b.z)^2) end
EulerAngles.ToQuat=function(v)return {yaw=v.Yaw or v.yaw} end
NotEquals=function(a,b)return a~=b end
ArrayPush=table.insert
ArraySize=function(items)return #items end
ArrayClear=function(items)for i=#items,1,-1 do items[i]=nil end end
NewObject=function(name)
    if name=='AAJFacilityScan' then return setmetatable({stale={}}, {__index=AAJFacilityScan}) end
    if name=='DynamicEntitySpec' then return {tags={}} end
    return {}
end
local owner=setmetatable({retiring={}}, {__index=AAJFacilityDevices})
local origin=Vector4.new(1,2,3,1)
local door=Vector4.new(1,3,3,1)
local bed=Vector4.new(1,2,3,1)
local function ensure()return owner:Ensure(origin,1,true,origin,0,door,0,bed,0) end
local first=ensure()
assert(created==2,first)
ensure();assert(created==2)
assert(owner:CheckDevices(bridge)=='ready')
bridge.dormant=true
assert(owner:CheckDevices(bridge)=='native_device_not_ready')
assert(bridge.initRequests[owner.doorID] and bridge.initRequests[owner.bedID])
print('Native facility: device creation, reuse and deferred initialization passed')
