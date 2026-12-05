local Item=require('modules/handcuff_item')
local db,names,ids,loc,res=TweakDB,CName,TweakDBID,LocKey,ResRef
local ready,err=Item.ready,Item.error
local records={['AttachmentSlots.Chest']={},['Items.Glasses_01_basic_01']={},['UIIcon.Filter_QuestItems']={}}
local flats,clones={},0
CName={new=function(s)return s end};TweakDBID=CName
ResRef={FromString=function(s)return {path=s}end}
-- Verified against the installed tweakdb.bin: both text fields are
-- gamedataLocKeyWrapper. A permissive string mock hid the 0.9.3 failure.
local locType={}
local function makeLocKey(id)
    assert(type(id)=='number' and id>0 and id<2^53 and id==math.floor(id))
    return setmetatable({id=id},locType)
end
LocKey=makeLocKey
local fail
TweakDB={GetRecord=function(_,key)return records[key]end,
    CloneRecord=function(_,target,source)
        assert(records[source]);assert(not records[target])
        assert(target=='Items.AAJHandcuffs' or target=='Items.AAJHandcuffKey' or target=='AttachmentSlots.AAJHandcuffs'
            or target=='UIIcon.AAJHandcuffs' or target=='UIIcon.AAJHandcuffKey')
        records[target]={};clones=clones+1;return true
    end,
    SetFlat=function(_,key,value)
        assert(key:match('^Items%.AAJHandcuffs%.') or key:match('^Items%.AAJHandcuffKey%.') or key:match('^AttachmentSlots%.AAJHandcuffs%.')
            or key:match('^UIIcon%.AAJHandcuffs%.') or key:match('^UIIcon%.AAJHandcuffKey%.'))
        if key==fail then return false end
        if key:match('%.displayName$') or key:match('%.localizedDescription$') then
            if type(value)~='table' or getmetatable(value)~=locType then return false end
        end
        flats[key]=value;return true
    end}
assert(Item.registerRecords());assert(clones==5)
assert(Item.registerRecords());assert(clones==5)
assert(flats['Items.AAJHandcuffs.iconPath']=='AAJHandcuffs')
assert(flats['Items.AAJHandcuffKey.iconPath']=='AAJHandcuffKey')
assert(flats['UIIcon.AAJHandcuffs.atlasPartName']=='handcuffs')
assert(flats['UIIcon.AAJHandcuffKey.atlasPartName']=='handcuff_key')
assert(flats['UIIcon.AAJHandcuffs.atlasResourcePath'].path=='aaj\\restraints\\inventory_icons.inkatlas')
assert(flats['UIIcon.AAJHandcuffKey.atlasResourcePath'].path==flats['UIIcon.AAJHandcuffs.atlasResourcePath'].path)
assert(flats['Items.AAJHandcuffs.equipArea']=='EquipmentArea.Quest')
assert(flats['Items.AAJHandcuffs.placementSlots'][1]=='AttachmentSlots.AAJHandcuffs')
assert(#flats['Items.AAJHandcuffs.equipPrereqs']==0)
assert(flats['Items.AAJHandcuffs.isGarment']==false)
assert(flats['Items.AAJHandcuffs.useHeadgearGarmentAggregator']==false)
assert(#flats['Items.AAJHandcuffs.appearanceSuffixes']==0)
assert(#flats['Items.AAJHandcuffs.objectActions']==0)
assert(#flats['Items.AAJHandcuffs.OnLooted']==0)
assert(#flats['Items.AAJHandcuffKey.placementSlots']==0)
assert(flats['Items.AAJHandcuffKey.tags'][2]=='AAJHandcuffKey')
assert(flats['Items.AAJHandcuffs.displayName'].id==812400900001)
assert(flats['Items.AAJHandcuffs.localizedDescription'].id==812400900002)
assert(flats['Items.AAJHandcuffKey.displayName'].id==812400900003)
assert(flats['Items.AAJHandcuffKey.localizedDescription'].id==812400900004)
assert(not TweakDB:SetFlat('Items.AAJHandcuffs.displayName','AAJ Handcuffs'))
assert(not TweakDB:SetFlat('Items.AAJHandcuffKey.localizedDescription','Reusable handcuff key'))
-- Reproduce the bad conversion, then verify a retry repairs existing partial
-- records without cloning duplicates or leaving ready=true after a failure.
LocKey=function(id)return tostring(id)end
assert(not Item.registerRecords());assert(not Item.ready)
LocKey=makeLocKey
assert(Item.registerRecords());assert(clones==5)
fail='UIIcon.AAJHandcuffs.atlasResourcePath'
assert(not Item.registerRecords());assert(not Item.ready)
fail=nil;assert(Item.registerRecords())
fail='AttachmentSlots.AAJHandcuffs.entitySlotName'
assert(not Item.registerRecords());assert(not Item.ready)
fail=nil;assert(Item.registerRecords())
fail='Items.AAJHandcuffs.placementSlots'
assert(not Item.registerRecords());assert(not Item.ready and Item.error:find('placementSlots'))
TweakDB,CName,TweakDBID,LocKey,ResRef=db,names,ids,loc,res;Item.ready,Item.error=ready,err
print('Handcuff equipment records: isolated slot, idempotent registration, no inherited actions/prerequisites and failed registration reported')
