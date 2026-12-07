local Item=require('modules/handcuff_item')
local oldDB,oldID=TweakDB,TweakDBID
local ready,err,wardrobe=Item.ready,Item.error,Item.wardrobe
local wrist='OutfitSlots.WristRight'
local slot='AttachmentSlots.AAJHandcuffs'
local slots={slot}
local records={}
for _,id in ipairs({'Items.AAJHandcuffs','Items.AAJHandcuffKey','Items.AAJBlindfold',slot,
    'UIIcon.AAJHandcuffs','UIIcon.AAJHandcuffKey','AAJ.HandcuffKeyVendorItem','AAJ.HandcuffVendorItem'}) do
    records[id]=true
end
TweakDBID={new=function(name)return name end}
TweakDB={GetRecord=function(_,name)return records[name]end,
    GetFlat=function(_,name)assert(name=='Items.AAJHandcuffs.placementSlots');return slots end}

assert(Item.checkRecords() and Item.ready and not Item.wardrobe)
records[wrist]=true
assert(not Item.checkRecords() and Item.error:find('wardrobe slot'))
slots={slot,wrist}
assert(Item.checkRecords() and Item.wardrobe)
slots={wrist,slot}
assert(not Item.checkRecords() and Item.error:find('private cuff slot'))
slots={slot,wrist}
records['Items.AAJHandcuffKey']=nil
assert(not Item.checkRecords() and Item.error:find('Items.AAJHandcuffKey',1,true))
records['Items.AAJHandcuffKey']=true
assert(Item.checkRecords() and Item.ready and not Item.error)

TweakDB,TweakDBID=oldDB,oldID
Item.ready,Item.error,Item.wardrobe=ready,err,wardrobe
print('Handcuff item diagnostics: read-only startup, private slot order, wardrobe integration and missing records passed')
