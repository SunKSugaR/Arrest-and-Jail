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

local messages={
    player_unavailable="AAJ-UI-115",
    invalid_action="AAJ-UI-116",scene_busy="AAJ-UI-117",
    record_missing="AAJ-UI-275",
    already_owned="AAJ-UI-119",
    received="AAJ-UI-120",
    inventory_hidden="AAJ-UI-273",
    give_failed="AAJ-UI-274",need_cuffs="AAJ-UI-123",
    already_equipped="AAJ-UI-124",slot_occupied="AAJ-UI-125",
    slot_pending="AAJ-UI-126",
    slot_unavailable="AAJ-UI-127",
    equip_failed="AAJ-UI-128",
    unlock_failed="AAJ-UI-129",
    equipped="AAJ-UI-130",
    not_equipped="AAJ-UI-131",
    equip_requested="AAJ-UI-276",
    need_key="AAJ-UI-133",
    unlocked="AAJ-UI-134",
    key_dropped="AAJ-UI-135",
    unlock_slipped="AAJ-UI-136",
    ripperdoc_removed="AAJ-UI-137",need_money="AAJ-UI-138",
    emergency_removed="AAJ-UI-139"
}

function Item.perform(api,action)
    if api.loading then api:notify(L("AAJ-UI-140"));return false end
    local allowed,reason=api:canAct(action==5)
    if not allowed then api:notify(reason or L(messages.player_unavailable));return false end
    if action~=5 and not Item.ready then
        api:notify(L("AAJ-UI-271"));return false
    end
    local bridge=api.restrictions:getBridge()
    if not bridge then api:notify(L("AAJ-UI-142"));return false end
    local result=bridge:CuffAction(api:player(),action)
    -- Reconcile normal prison combat independently after a key unlock. The
    -- key removes cuffs; it is not a prison release or a bypass of that option.
    api.restrictions:sync()
    api:notify((messages[result] and L(messages[result])) or (L("AAJ-UI-143")..tostring(result)))
    return result=='received' or result=='already_owned' or result=='already_equipped' or result=='equipped'
        or result=='equip_requested' or result=='unlocked' or result=='emergency_removed'
end

local blindfoldMessages={
    mask_equipped="AAJ-UI-290", mask_removed="AAJ-UI-291", sentence_blindfold="AAJ-UI-292",
    gear_unavailable="AAJ-UI-293", mask_pending="AAJ-UI-294", checkout_busy="AAJ-UI-295",
    personal_mask="AAJ-UI-296", player_unavailable=messages.player_unavailable
}

local function setBlindfold(api,wear)
    local allowed,reason=api:canAct(false)
    if not allowed then api:notify(reason);return end
    local bridge=api.restrictions:getBridge()
    if not bridge then api:notify(L("AAJ-UI-142"));return end
    local result=bridge:SetPanelBlindfold(api:player(),wear)
    api.restrictions:sync()
    api:notify(L(blindfoldMessages[result] or "AAJ-UI-293"))
end

function Item.draw(api)
    ImGui.TextWrapped(L("AAJ-UI-144"))
    ImGui.TextWrapped(L("AAJ-UI-145")..(Item.wardrobe and '' or L("AAJ-UI-146")))
    ImGui.TextWrapped(L("AAJ-UI-148"))
    local bridge=api.restrictions:getBridge()
    ImGui.TextWrapped(bridge and bridge:CuffInventory(api:player()) or L("AAJ-UI-149"))
    if not Item.ready then ImGui.TextWrapped(L("AAJ-UI-271")) end
    for _,entry in ipairs({{1,L("AAJ-UI-151")},{2,L("AAJ-UI-152")},{3,L("AAJ-UI-153")},
        {4,L("AAJ-UI-154")},{5,L("AAJ-UI-272")}}) do
        if ImGui.Button(entry[2]) then Item.perform(api,entry[1]) end
    end
    ImGui.TextWrapped(L("AAJ-UI-156"))
    if bridge then
        ImGui.TextWrapped(L(bridge:WearingBlindfold(api:player()) and "AAJ-UI-288" or "AAJ-UI-289"))
    end
    if ImGui.Button(L("AAJ-UI-286")) then setBlindfold(api,true) end
    if ImGui.Button(L("AAJ-UI-287")) then setBlindfold(api,false) end
end
return Item
