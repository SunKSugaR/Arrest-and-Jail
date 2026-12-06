local Item=require('modules/handcuff_item')
local db,names,ids,loc,res=TweakDB,CName,TweakDBID,LocKey,ResRef
local ready,err=Item.ready,Item.error
local records={['AttachmentSlots.Chest']={},['Items.Glasses_01_basic_01']={},['UIIcon.Filter_QuestItems']={},
    ['OutfitSlots.WristRight']={},['Items.Visor_01_basic_01']={},['OutfitSlots.Eyes']={}}
-- Vendors: one drugstore, one clothing store. Only the drugstore stocks keys.
local vendorFlats={['Vendors.medic.vendorType']='VendorType.Market',['Vendors.medic.itemStock']={'Vendors.old'},
    ['Vendors.clothes.vendorType']='VendorType.Clothes',['Vendors.clothes.itemStock']={}}
local vendors={{GetID=function()return 'Vendors.medic' end},{GetID=function()return 'Vendors.clothes' end}}
local created=0
local flats,clones={},0
CName={new=function(s)return s end}
TweakDBID={new=function(a,b)return b and (a..b) or a end}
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
    CreateRecord=function(_,id,kind)
        assert(not records[id]);assert(id:match('^AAJ%.'))
        assert(kind=='gamedataConstantStatModifier_Record' or kind=='gamedataVendorItem_Record')
        records[id]={};created=created+1;return true
    end,
    GetRecords=function(_,kind)assert(kind=='gamedataVendor_Record');return vendors end,
    GetFlat=function(_,key)local v=vendorFlats[key];if type(v)=='table' then local c={} for i,x in ipairs(v) do c[i]=x end return c end;return v end,
    CloneRecord=function(_,target,source)
        assert(records[source]);assert(not records[target])
        assert(target=='Items.AAJBlindfold' or target=='Items.AAJHandcuffs' or target=='Items.AAJHandcuffKey' or target=='AttachmentSlots.AAJHandcuffs'
            or target=='UIIcon.AAJHandcuffs' or target=='UIIcon.AAJHandcuffKey')
        records[target]={};clones=clones+1;return true
    end,
    SetFlat=function(_,key,value)
        if key:match('^Vendors%.') then assert(key=='Vendors.medic.itemStock');vendorFlats[key]=value;return true end
        assert(key:match('^Items%.AAJHandcuffs%.') or key:match('^Items%.AAJHandcuffKey%.') or key:match('^AttachmentSlots%.AAJHandcuffs%.')
            or key:match('^AAJ%.Handcuff') or key:match('^Items%.AAJBlindfold%.')
            or key:match('^UIIcon%.AAJHandcuffs%.') or key:match('^UIIcon%.AAJHandcuffKey%.'))
        if key==fail then return false end
        if key:match('%.displayName$') or key:match('%.localizedDescription$') then
            if type(value)~='table' or getmetatable(value)~=locType then return false end
        end
        flats[key]=value;return true
    end}
assert(Item.registerRecords());assert(clones==6 and created==6)
assert(Item.registerRecords());assert(clones==6 and created==6)
-- Stocked once in the drugstore, idempotent, existing stock preserved.
local stock=vendorFlats['Vendors.medic.itemStock']
assert(#stock==3 and stock[3]=='AAJ.HandcuffVendorItem' and stock[1]=='Vendors.old' and stock[2]=='AAJ.HandcuffKeyVendorItem' and Item.keyVendors==1)
assert(#vendorFlats['Vendors.clothes.itemStock']==0)
assert(flats['AAJ.HandcuffKeyVendorItem.item']=='Items.AAJHandcuffKey')
assert(flats['AAJ.HandcuffKeyBuyPrice.value']==250 and flats['AAJ.HandcuffKeyBuyPrice.statType']=='BaseStats.Price')
-- Wardrobe: AAJ slot first, EquipmentEx right wrist last; clothing category.
assert(Item.wardrobe and flats['Items.AAJHandcuffs.placementSlots'][2]=='OutfitSlots.WristRight')
assert(flats['Items.AAJHandcuffs.itemCategory']=='ItemCategory.Clothing')
-- The key is an ordinary droppable item, without the Quest tag.
assert(#flats['Items.AAJHandcuffKey.tags']==1 and flats['Items.AAJHandcuffKey.tags'][1]=='AAJHandcuffKey')
assert(flats['Items.AAJHandcuffKey.objectActions'][1]=='ItemAction.Drop')
assert(flats['Items.AAJHandcuffKey.itemCategory']=='ItemCategory.General')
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
assert(flats['Items.AAJHandcuffs.objectActions'][1]=='ItemAction.Drop')
assert(#flats['Items.AAJHandcuffs.tags']==1 and flats['Items.AAJHandcuffs.tags'][1]=='AAJHandcuffs')
assert(flats['Items.AAJBlindfold.placementSlots'][2]=='OutfitSlots.Eyes')
assert(#flats['Items.AAJHandcuffs.OnLooted']==0)
assert(#flats['Items.AAJHandcuffKey.placementSlots']==0)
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
assert(Item.registerRecords());assert(clones==6)
fail='UIIcon.AAJHandcuffs.atlasResourcePath'
assert(not Item.registerRecords());assert(not Item.ready)
fail=nil;assert(Item.registerRecords())
fail='AttachmentSlots.AAJHandcuffs.entitySlotName'
assert(not Item.registerRecords());assert(not Item.ready)
fail=nil;assert(Item.registerRecords())
fail='Items.AAJHandcuffs.placementSlots'
assert(not Item.registerRecords());assert(not Item.ready and Item.error:find('placementSlots'))
-- Without EquipmentEx, AAJ's private slot remains sufficient and no wrist slot is referenced.
fail=nil;records['OutfitSlots.WristRight']=nil
assert(Item.registerRecords() and Item.ready and not Item.wardrobe)
assert(#flats['Items.AAJHandcuffs.placementSlots']==1)
assert(flats['Items.AAJHandcuffs.placementSlots'][1]=='AttachmentSlots.AAJHandcuffs')
TweakDB,CName,TweakDBID,LocKey,ResRef=db,names,ids,loc,res;Item.ready,Item.error=ready,err
print('Handcuff equipment records: isolated slot plus EquipmentEx wrist, droppable priced key stocked once, idempotent registration and failed registration reported')
