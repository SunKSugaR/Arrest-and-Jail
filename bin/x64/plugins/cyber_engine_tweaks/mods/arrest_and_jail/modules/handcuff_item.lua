local L = require('modules/localization')
-- A real inventory item in an AAJ-only attachment slot. Clothing and arm
-- cyberware slots are never displaced. REDscript owns equip/remove lifecycle.
-- With EquipmentEx the cuffs also list under its right-wrist outfit slot; its
-- equip/unequip calls are routed back into AAJ, never attached a second time.
local Item={}
-- TweakXL has finished applying database records by CET onInit.
function Item.checkRecords()
    Item.wardrobe=false
    local ok,err=pcall(function()
        for _,id in ipairs({'Items.AAJHandcuffs','Items.AAJHandcuffKey','Items.AAJBlindfold',
            'AttachmentSlots.AAJHandcuffs','UIIcon.AAJHandcuffs','UIIcon.AAJHandcuffKey',
            'AAJ.HandcuffKeyVendorItem','AAJ.HandcuffVendorItem'}) do
            assert(TweakDB:GetRecord(id),'Missing '..id)
        end
        local slots=TweakDB:GetFlat('Items.AAJHandcuffs.placementSlots')
        assert(slots and slots[1]==TweakDBID.new('AttachmentSlots.AAJHandcuffs'),'Invalid private cuff slot')
        if TweakDB:GetRecord('OutfitSlots.WristRight') then
            assert(slots[#slots]==TweakDBID.new('OutfitSlots.WristRight'),'Missing cuff wardrobe slot')
            Item.wardrobe=true
        end
    end)
    Item.ready=ok
    Item.error=not ok and tostring(err) or nil
    return ok,err
end

function Item.draw(api,execute)
    local bridge=api.restrictions:getBridge()
    ImGui.TextWrapped(bridge and bridge:CuffInventory(api:player()) or L("AAJ-UI-149"))
    if not Item.ready then ImGui.TextWrapped(L("AAJ-UI-271")) end
    for _,entry in ipairs({{'giveCuffs',L("AAJ-UI-151")},{'giveKey',L("AAJ-UI-152")},{'wearCuffs',L("AAJ-UI-153")},
        {'unlock',L("AAJ-UI-154")},{'removeCuffs',L("AAJ-UI-272")}}) do
        if ImGui.Button(entry[2],ImGui.GetContentRegionAvail(),0) then execute(entry[1]) end
    end
    if bridge then
        ImGui.TextWrapped(L(bridge:WearingBlindfold(api:player()) and "AAJ-UI-288" or "AAJ-UI-289"))
    end
    if ImGui.Button(L("AAJ-UI-286"),ImGui.GetContentRegionAvail(),0) then execute('wearMask') end
    if ImGui.Button(L("AAJ-UI-287"),ImGui.GetContentRegionAvail(),0) then execute('removeMask') end
    if ImGui.CollapsingHeader(L("AAJ-UI-307")) then
        ImGui.TextWrapped(L("AAJ-UI-144"))
        ImGui.TextWrapped(L("AAJ-UI-145")..(Item.wardrobe and '' or L("AAJ-UI-146")))
        ImGui.TextWrapped(L("AAJ-UI-148"))
        ImGui.TextWrapped(L("AAJ-UI-156"))
    end
end
return Item
