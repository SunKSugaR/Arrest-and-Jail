local Layout=require('modules/layout')
local Prison=require('modules/prison')
local function near(a,b)assert(math.abs(a-b)<.0001,tostring(a)..' != '..tostring(b))end
local function point(x,y,z,yaw)return{x=x,y=y or 0,z=z or 0,yaw=yaw or 0}end
for i,key in ipairs({'x','y','z','yaw'}) do
    near(Layout.severeAnchors.nativeBed[key],SEVERE_BED_ANCHOR[i])
    near(Layout.severeAnchors.nativeDoor[key],SEVERE_DOOR_ANCHOR[i])
end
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
local navigation={count=0,cleared=0}
function navigation:Ensure(owner,id)self.owner=owner;self.facilityId=id;self.count=owner and owner.attached and (id==2 and 60 or 86) or 0;return self.count>0 end
function navigation:Count()return self.count end
function navigation:Clear()self.owner=nil;self.count=0;self.cleared=self.cleared+1 end
Game.GetScriptableServiceContainer=function()return{GetService=function(_,name)
    return name=='AAJPrisonNavigation' and navigation or bridge
end}end
CName={new=function(v)return v end}
Vector4={new=function(x,y,z,w)return{x=x,y=y,z=z,w=w}end}
EulerAngles={new=function(_,_,yaw)return{yaw=yaw}end,ToQuat=function(v)return v end}
ResRef={FromString=function(p)return p end}
GameInstance.GetDynamicEntitySystem=Game.GetDynamicEntitySystem
EntityID={IsDefined=function(id)return id~=nil and id~=0 end}
Vector4.Distance=require('modules/core').distance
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
Game.GetScriptableSystemsContainer=function()return {Get=function(_,name)
    assert(name=='AAJFacilityDevices');return owner
end}end
local api={}
function api:position()return self.point or point(-999)end
local liveState,quests={},{}
function quests:GetFact(key)
    local name=assert(key:match('^arrest_jail_v1_(.+)$'))
    if name=='confinementCompleted' then return api.completed or 0 end
    return liveState[name] or 0
end
function quests:SetFact(key,value)
    assert(key=='arrest_jail_v1_escapeHack')
    bridge.escapeHack=value
end
Game.GetQuestsSystem=function()return quests end
function api:notify(t)self.message=t end
local p=setmetatable({api=api,layout={origin=point(100)},timer=0,ready=false},Prison)
function p:save()self.saved=(self.saved or 0)+1 end
function p:update(dt,state)
    liveState=state
    return Prison.update(self,dt,state)
end
assert(not p:update(.25,{phase=0}) and created==3)
assert(p:update(.75,{phase=0}) and bridge.request==false)
assert(p:diagnostic().navigationReady and navigation.owner==entities[p.staticID])
assert(entities[p.bedID].path=='arrest_jail\\native_lab\\bed.ent')
near(entities[p.bedID].point.x,97.85)
near(entities[p.bedID].rotation.yaw,180)
near(entities[p.doorID].point.x,100.75)
p:update(.25,{phase=1,remaining=60});assert(bridge.request and not bridge:LockConfirmed(p.doorID,true))
bridge.locked=true;bridge.open=true;assert(not bridge:LockConfirmed(p.doorID,true))
bridge.open=false;assert(bridge:LockConfirmed(p.doorID,true))
local n=bridge.requests;p:update(1,{phase=1,remaining=60});assert(bridge.requests==n)
p:update(1,{phase=1,remaining=0});assert(not bridge.request and not p:isDoorOpen())
bridge.locked=false;bridge.open=true;assert(p:isDoorOpen())
p:reset();assert(navigation.count==0);p:update(1,{phase=0});assert(created==3)
p.layout.origin=point(200,50,12,90);assert(not p:update(1,{phase=0}));p:update(1,{phase=0});assert(created==6 and deleted==3)
local bed=Layout.world(p.origin,Layout.anchors.nativeBed)
near(entities[p.bedID].point.x,bed.x);near(entities[p.bedID].point.y,bed.y)
local landing=Layout.world(bed,point(-1.15,.10,0,-90))
local expected=Layout.world(p.origin,point(-1,.9,.04,90))
near(landing.x,expected.x);near(landing.y,expected.y)
bridge.tagMissing=true;p:reset();assert(p:update(1,{phase=0}) and not bridge.tagMissing)
p:update(1,{phase=3,prisonMode=1,roomOrigin=p.origin});assert(bridge.request and not bridge.hack)
-- A queued close is not confirmation. Retry after one second and recover a rejected request.
local attempts=bridge.requests
p:update(.5,liveState);assert(bridge.requests==attempts)
bridge.reject=true;assert(not p:update(.5,liveState) and p.reason=='door_request_rejected')
bridge.reject=false;assert(p:update(.25,liveState) and bridge.requests==attempts+2)
assert(not p:unlockForCheckout() and bridge.requests==attempts+2)
liveState={phase=2};assert(p:unlockForCheckout() and not bridge.request and not bridge.hack)
assert(not p:update(1,{phase=1,prisonMode=1,remaining=60,roomOrigin=point(300)}))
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
p.layout.activeFacility=nil
assert(not p:update(1,{phase=0}));assert(p:update(1,{phase=0}))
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
-- Rotating an existing placement must replace the old oriented entities too.
local beforeRotation=created
p.layout.activeFacility=nil
p.layout.origin.yaw=p.layout.origin.yaw+90
assert(not p:update(1,{phase=0}))
p:update(1,{phase=0})
assert(created==beforeRotation+3)
near(entities[p.staticID]:GetWorldYaw(),p.layout.origin.yaw)
assert(navigation.owner==entities[p.staticID] and p.navigationReady)
entities[p.staticID].attached=false
p:update(1,{phase=0})
assert(not p.navigationReady and p.navigationCount==0)
-- Existing, attached devices can wait forever for a visibility event. Recovery
-- requests native initialization in place, and waits for actual receipts.
entities[p.staticID].attached=true
p:reset();bridge.dormant=true;bridge.initRequests={}
local beforeInitCreated,beforeInitDeleted=created,deleted
assert(not p:update(1,{phase=0}))
assert(bridge.initRequests[p.bedID]==1 and bridge.initRequests[p.doorID]==1)
assert(p.parts.bed and p.parts.door and not p.parts.bedInteraction and not p.parts.doorLogic)
assert(p.parts.bedDiagnostic=='logic=false visible=false')
assert(navigation.count==0,'Do not add navigation before device readiness')
assert(not p:update(26,{phase=0}))
assert(created==beforeInitCreated and deleted==beforeInitDeleted,'Do not delete attached devices to initialize them')
bridge.dormant=false
assert(p:update(2,{phase=0}) and p.navigationCount==86 and not p.failed)
assert(created==beforeInitCreated and deleted==beforeInitDeleted)
local initRequests=bridge.initRequests[p.bedID]+bridge.initRequests[p.doorID]
p:update(3,{phase=0})
assert(bridge.initRequests[p.bedID]+bridge.initRequests[p.doorID]==initRequests,'Do not reinitialize ready devices')
-- Keep independent placements while only one native scene anchor is live.
function api:player()return {GetVelocity=function()return {z=api.verticalSpeed or 0} end} end
function api:readState()return self.state or {phase=0}end
function api:canAct()return true end
function p:save()self.saved=(self.saved or 0)+1 end -- Never write user placement in tests.
local ordinaryOrigin=p.layout.origin
p.layout.severeOrigin=point(700,30,12,90)
p:select(2)
assert(p:selectedFacility()==2 and not p.ready)
local beforeSwitch=created
assert(not p:update(1,{phase=0}) and p.reason=='switching_facility')
assert(created==beforeSwitch,'Wait for old native bed removal before spawning its replacement')
assert(p:update(1,{phase=0}) and p.facilityId==2)
assert(p.layout.origin==ordinaryOrigin and created==beforeSwitch+3)
assert(entities[p.staticID].path=='arrest_jail\\cell\\severe_static.ent')
assert(navigation.facilityId==2)
local severeBed=Layout.world(p.origin,Layout.severeAnchors.nativeBed)
near(entities[p.bedID].point.x,severeBed.x);near(entities[p.bedID].point.y,severeBed.y)
local severeLanding=Layout.world(severeBed,point(-1.15,.1,0,-90))
local severeExpected=Layout.world(p.origin,point(.15,.35,.04,90))
near(severeLanding.x,severeExpected.x);near(severeLanding.y,severeExpected.y)
local countBeds=0
for _,entity in pairs(entities) do if entity.tag=='aaj_lab_bed_anchor_v1' then countBeds=countBeds+1 end end
assert(countBeds==1)
-- A serving snapshot overrides subsequent configuration, even when feature is off.
local snapshot=point(800,60,20,180)
assert(not p:update(1,{phase=1,prisonMode=1,facilityId=2,roomOrigin=snapshot,remaining=100}))
p:update(1,{phase=1,prisonMode=1,facilityId=2,roomOrigin=snapshot,remaining=100})
near(p.origin.x,800);assert(p.facilityId==2)
api.state={phase=1};p:select(1);assert(p:selectedFacility()==2)
api.state={phase=0};api.point=p.origin;p:select(1);assert(p:selectedFacility()==2)
api.point=point(-999)
-- After release the active building must not switch under the player.
local configuredSevere=p.layout.severeOrigin
p:update(1,{phase=0});assert(p.facilityId==2);near(p.origin.x,800)
assert(p.layout.severeOrigin==configuredSevere)
p:reset();p:update(1,{phase=0});near(p.origin.x,800)
p:select(1);assert(not p:update(1,{phase=0}));assert(p:update(1,{phase=0}))
assert(p.facilityId==1 and p.layout.origin==ordinaryOrigin and p.layout.severeOrigin==configuredSevere)
-- Simulate asynchronous deletion: old devices must vanish before a new tagged
-- bed is created, even if the body is already removed from the tag index.
local realDelete=system.DeleteEntity
local queued={}
function system:DeleteEntity(id)queued[#queued+1]=id;return true end
p:select(2);local beforeAsync=created
assert(not p:update(1,{phase=0}));assert(not p:update(1,{phase=0}))
assert(created==beforeAsync and p.reason=='waiting_facility_detach')
local oldBed=entities[p.bedID or owner.bedID]
for _,id in ipairs(queued) do realDelete(system,id) end
-- Removing the ID from Codeware precedes scene detach. A reset must still wait.
oldBed.attached=true;p:reset()
assert(not p:update(1,{phase=0}) and created==beforeAsync and p.reason=='waiting_facility_detach')
oldBed.attached=false
system.DeleteEntity=realDelete
assert(p:update(1,{phase=0}) and created==beforeAsync+3)
-- Recover a duplicated tag, then restore during a pending spawn without churning devices.
local originalBed=p.bedID
local copy=entities[originalBed]
local duplicate=system:CreateEntity({position=copy.point,orientation=copy.rotation,templatePath=copy.path,tags={copy.tag}})
local beforeRepair=created
p:reset();assert(not p:update(1,{phase=0}));assert(p:update(1,{phase=0}))
assert(p.bedID==originalBed and not entities[duplicate] and created==beforeRepair)
system.spawning=originalBed;p:reset()
assert(not p:update(1,{phase=0}) and p.reason=='waiting_facility_spawn' and created==beforeRepair)
system.spawning=nil;assert(p:update(1,{phase=0}) and p.bedID==originalBed and created==beforeRepair)
-- Resetting Lua does not permit switching a live building under the player.
api.point=p.origin;p:reset();p.layout.selectedFacility=1;p.layout.activeFacility=nil
local beforeNear=created
assert(not p:update(1,{phase=0}) and p.reason=='leave_current_facility_before_switch')
assert(created==beforeNear)
print('Prison: three native entities, tag reuse, rotated bed landing, booking lock, asynchronous lock/open receipts and missing-bed gate passed')

-- Fixed-world migration: the sector owns both building anchors. Codeware owns
-- only the active native devices; missing physical walls must stop admission.
api.point=point(-999);p.world=require('modules/world_layout');p:reset()
local oldOrdinary,oldSevere=p.layout.origin,p.layout.severeOrigin
local worldBodies={}
for id,origin in pairs(p.world.origins) do
    local body={attached=true,origin=origin}
    function body:IsAttached()return self.attached end
    function body:GetWorldPosition()return self.origin end
    function body:GetWorldYaw()return self.origin.yaw end
    worldBodies[id]=body
end
local worldBridge={npc=5,player=5,floor=true}
function worldBridge:SupportsLanding(point)self.lastLanding=point;return self.floor end
function worldBridge:CanEnter(player,id,target)
    return self:Registered(id) and require('modules/core').distance(api:position(),target)<=32
        and math.abs(player:GetVelocity().z)<0.5 and self:SupportsLanding(target) and self.npc==5 and self.player==5
end
function worldBridge:Registered(id)return worldBodies[id].attached end
function worldBridge:Body()error("World scene must not require an entity lookup")end
function worldBridge:WallHits(_,group)return group=='NPCBlocker' and self.npc or self.player end
Game.GetScriptableServiceContainer=function()return{GetService=function(_,name)
    if name=='AAJPrisonNavigation' then return navigation end
    if name=='AAJPrisonWorld' then return worldBridge end
    return bridge
end}end
local beforeWorld=created
assert(not p:update(1,{phase=0})) -- retires legacy body and devices
assert(p:update(2,{phase=0}) and p.fixedWorld and p.staticID==nil)
assert(created==beforeWorld+2,'World shells must never be dynamically spawned')
assert(navigation.owner==entities[p.doorID],'Fixed navigation uses a device lifetime, not a missing world entity')
assert(p.layout.origin==oldOrdinary and p.layout.severeOrigin==oldSevere,'Keep old placements intact')
near(p.origin.x,p.world.origins[1].x)
local cell=Layout.world(p.origin,Layout.forFacility(1).jail)
assert(not p:entryReady(cell),'Remote wall and floor hits cannot authorize direct entry')
api.point=p.world.approach
api.verticalSpeed=-3;assert(not p:entryReady(cell));api.verticalSpeed=0
assert(p:entryReady(cell))
worldBridge.floor=false
assert(not p:entryReady(cell),'The floor can unload between the readiness poll and the click')
assert(not p:update(.25,{phase=0}) and p.devicesReady and not p.failed)
assert(p:statusText()==require('modules/localization')('AAJ-UI-299'))
near(worldBridge.lastLanding.x,cell.x);near(worldBridge.lastLanding.z,cell.z)
api.point=point(-999);worldBridge.floor=true
worldBridge.npc=4
assert(not p:update(2,{phase=0}) and p.reason=='world_collision_not_ready')
assert(p:diagnostic().wallNPC==4 and p:diagnostic().wallPlayer==5)
worldBridge.npc=5;assert(p:update(2,{phase=0}))
worldBodies[1].attached=false
assert(not p:update(2,{phase=0}))
worldBodies[1].attached=true;assert(p:update(2,{phase=0}))
local beforeDevices=created
local serving={phase=1,remaining=40,profileId=1,facilityId=1,prisonMode=1,roomOrigin=p.world.origins[1]}
api.config={severeArrestEnabled=true,finePerStar=1000,secondsPerStar=60,gameHoursPerStar=6}
assert(p:update(1,serving) and bridge.request and not bridge.hack)
api.completed=1
assert(p:update(1,serving) and bridge.request and bridge.hack)
worldBodies[2].attached=false
assert(p:update(1,serving) and not bridge.hack)
worldBodies[2].attached=true
api.config.severeArrestEnabled=false
assert(p:update(1,serving) and not bridge.hack)
api.config.severeArrestEnabled=true
api.config.offenderProfiles={}
assert(p:update(1,serving) and not bridge.hack)
api.config.offenderProfiles=nil
assert(p:update(1,serving) and bridge.hack)
assert(not owner:CanOfferBreach(quests,p.bedID),'Only the active door can offer a breach')
serving.breached=1
assert(p:update(1,serving) and not bridge.request and not bridge.hack)
p:reset();assert(p:update(2,serving) and not bridge.request)
p:select(2);assert(not p:update(1,{phase=0}))
assert(p:update(2,{phase=0}) and p.facilityId==2 and created==beforeDevices+2)
assert(worldBodies[1].attached and worldBodies[2].attached,'Switching cannot delete world buildings')
-- Reset/restore a fixed sentence: reuse devices and retain the world origin.
local fixedSnapshot=p.world.origins[2];local beforeReload=created
p:reset();assert(p:update(2,{phase=1,remaining=100,prisonMode=1,facilityId=2,roomOrigin=fixedSnapshot}))
assert(created==beforeReload and p.fixedWorld)
local confinement={phase=1,remaining=100,prisonMode=1,facilityId=2,profileId=2,roomOrigin=fixedSnapshot}
api.completed=0
assert(p:update(1,confinement) and bridge.request and bridge.hack)
confinement.blindfolded=1
assert(p:update(1,confinement) and bridge.request and not bridge.hack)
p:reset();assert(p:update(2,confinement) and not bridge.hack)
confinement.remaining=0
assert(p:update(1,confinement) and not bridge.request and not bridge.hack)
-- Pre-migration saves retain old serving position and keep their floor after
-- release until the player leaves. New bookings use the fixed facility.
local legacySnapshot=point(1200,40,10,30)
api.point=legacySnapshot
p:reset()
assert(not p:update(2,{phase=1,remaining=100,prisonMode=1,facilityId=2,roomOrigin=legacySnapshot}))
assert(p:update(2,{phase=1,remaining=100,prisonMode=1,facilityId=2,roomOrigin=legacySnapshot}))
assert(not p.fixedWorld and p.origin.x==1200)
p:update(2,{phase=0});assert(p.origin.x==1200)
near(p:placement(2).x,p.world.origins[2].x)
api.point=point(-999)
assert(not p:update(2,{phase=0}));assert(p:update(2,{phase=0}) and p.fixedWorld)
local saved=p.saved;p:place();assert(p.saved==saved and p.layout.severeOrigin==oldSevere)
print('Fixed world: owned-device switching, five-wall collision gate, reload and old-sentence migration passed')

-- Remote devices stay usable for staged transfer when the physics region is
-- absent. No healthy device churn, no false ready, and no navigation receipts.
worldBridge.npc,worldBridge.player=0,0
local stable=created
assert(not p:update(30,{phase=0}))
assert(p.devicesReady and not p.ready and not p.failed)
assert(p.reason=='world_collision_not_ready' and p.navigationCount==0)
assert(not p:update(30,{phase=0}) and created==stable and not p.failed)
function api:teleport(target)self.point=target;self.teleports=(self.teleports or 0)+1 end
local visitOrigin=api:position()
p:visit();assert(p.visitPending and api.point==p.world.approach)
local selected=p:selectedFacility();p:select(selected==1 and 2 or 1)
assert(p:selectedFacility()==selected,'Do not switch during a visit transfer')
p:updateVisit(5);assert(p.visitPending and api.point==p.world.approach)
worldBridge.npc,worldBridge.player=5,5
p:update(2,{phase=0});p:updateVisit(1)
assert(not p.visitPending and p.ready)
near(api.point.x,Layout.world(p.origin,Layout.forFacility(p.facilityId).jail).x)
p:returnFromPreview();assert(api.point==visitOrigin)
-- A failed physics load and manual return both cancel the pending visit.
worldBridge.npc,worldBridge.player=0,0;p:update(2,{phase=0})
p:visit();p:updateVisit(30);assert(not p.visitPending and api.point==visitOrigin)
p:visit();p:returnFromPreview();local before=api.teleports
worldBridge.npc,worldBridge.player=5,5;p:update(2,{phase=0});p:updateVisit(1)
assert(api.teleports==before,'Cancelled visit must not teleport later')
print('Fixed world: registered-node readiness, remote device initialization, staged visits, timeout and cancellation passed')

-- The adapter gives each restored booking its own native observation sequence.
local adapter=setmetatable({prison=p},require('modules/game'))
local owner={}
function adapter:player()return owner end
local attempt={jail=cell,policy={facilityId=p.facilityId},prison={roomOrigin=p.origin}}
local previousNewObject=NewObject
NewObject=function(name)
    assert(name=='AAJBookingArrival')
    return {Observe=function(self,player,target,probe,id,facility,fixed)
        assert(player==owner and target.x==cell.x and probe==bridge and id==p.doorID)
        assert(facility==p.facilityId and fixed)
        local seen=self.seen;self.seen=true;return seen==true
    end}
end
assert(not adapter:bookingArrived(attempt))
p.ready=false;assert(not adapter:bookingArrived(attempt) and attempt.arrival==nil)
p.ready=true;assert(not adapter:bookingArrived(attempt));assert(adapter:bookingArrived(attempt))
attempt.policy.facilityId=0;assert(not adapter:bookingArrived(attempt) and attempt.arrival==nil)
NewObject=previousNewObject
