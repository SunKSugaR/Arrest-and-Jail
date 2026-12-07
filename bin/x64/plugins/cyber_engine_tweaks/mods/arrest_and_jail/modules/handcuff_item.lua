local L = require('modules/localization')
-- A real inventory item in an AAJ-only attachment slot. Clothing and arm
-- cyberware slots are never displaced. REDscript owns equip/remove lifecycle.
-- With EquipmentEx the cuffs also list under its right-wrist outfit slot; its
-- equip/unequip calls are routed back into AAJ, never attached a second time.
local Item={}
Item.wristSlot='OutfitSlots.WristRight'
-- General stores and junk shops stock the key. Ripperdoc screens list cyberware only.
Item.keyVendorTypes={'VendorType.Market','VendorType.Junk'}

local function price(id,value)
    if not TweakDB:GetRecord(id) then
        assert(TweakDB:CreateRecord(id,'gamedataConstantStatModifier_Record'),'Cannot create '..id)
    end
    assert(TweakDB:SetFlat(id..'.statType',TweakDBID.new('BaseStats.Price')),'Cannot set price stat')
    assert(TweakDB:SetFlat(id..'.modifierType',CName.new('Additive')),'Cannot set price modifier')
    assert(TweakDB:SetFlat(id..'.value',value),'Cannot set price value')
    return TweakDBID.new(id)
end

local function stockItem(ware,item)
    if not TweakDB:GetRecord(ware) then
        assert(TweakDB:CreateRecord(ware,'gamedataVendorItem_Record'),'Cannot create key stock')
    end
    assert(TweakDB:SetFlat(ware..'.item',TweakDBID.new(item)),'Cannot set stock item')
    local wareID,types,count=TweakDBID.new(ware),{},0
    for _,name in ipairs(Item.keyVendorTypes) do types[#types+1]=TweakDBID.new(name) end
    for _,vendor in ipairs(TweakDB:GetRecords('gamedataVendor_Record') or {}) do
        local id=vendor:GetID()
        local kind=TweakDB:GetFlat(TweakDBID.new(id,'.vendorType'))
        local matched=false
        for _,wanted in ipairs(types) do if kind==wanted then matched=true end end
        if matched then
            local stock=TweakDB:GetFlat(TweakDBID.new(id,'.itemStock')) or {}
            local present=false
            for _,entry in ipairs(stock) do if entry==wareID then present=true end end
            if not present then
                stock[#stock+1]=wareID
                assert(TweakDB:SetFlat(TweakDBID.new(id,'.itemStock'),stock),'Cannot stock key')
            end
            count=count+1
        end
    end
    return count
end

function Item.registerRecords()
    local ok,err=pcall(function()
        for _,icon in ipairs({{'AAJHandcuffs','handcuffs'},{'AAJHandcuffKey','handcuff_key'}}) do
            local record='UIIcon.'..icon[1]
            if not TweakDB:GetRecord(record) then
                assert(TweakDB:CloneRecord(record,'UIIcon.Filter_QuestItems'),'Cannot create '..record)
            end
            assert(TweakDB:SetFlat(record..'.atlasPartName',CName.new(icon[2])),'Cannot set icon part')
            assert(TweakDB:SetFlat(record..'.atlasResourcePath',ResRef.FromString('aaj\\restraints\\inventory_icons.inkatlas')),'Cannot set icon atlas')
        end
        local slot='AttachmentSlots.AAJHandcuffs'
        if not TweakDB:GetRecord(slot) then
            assert(TweakDB:CloneRecord(slot,'AttachmentSlots.Chest'))
        end
        assert(TweakDB:SetFlat(slot..'.entitySlotName','aaj_handcuffs'))
        local id='Items.AAJHandcuffs'
        if not TweakDB:GetRecord(id) then
            assert(TweakDB:CloneRecord(id,'Items.Glasses_01_basic_01'))
        end
        -- These flats are gamedataLocKeyWrapper, not CString. IDs resolve via
        -- the ArchiveXL onscreen resources built from resources/handcuffs/text.json.
        -- The AAJ slot stays first; EquipmentEx reads the last slot as its outfit slot.
        local placement={TweakDBID.new(slot)}
        Item.wardrobe=TweakDB:GetRecord(Item.wristSlot) and true or false
        if Item.wardrobe then placement[2]=TweakDBID.new(Item.wristSlot) end
        local flats={entityName=CName.new('aaj_handcuffs'),appearanceName=CName.new('default'),
            isGarment=false,useHeadgearGarmentAggregator=false,appearanceSuffixes={},
            displayName=LocKey(812400900001),localizedDescription=LocKey(812400900002),
            iconPath='AAJHandcuffs',
            equipArea=TweakDBID.new('EquipmentArea.Quest'),
            itemType=TweakDBID.new('ItemType.Gen_Misc'),
            itemCategory=TweakDBID.new('ItemCategory.Clothing'),
            placementSlots=placement,
            tags={CName.new('AAJHandcuffs')},
            OnEquip={},OnAttach={},OnLooted={},equipPrereqs={},visualTags={},statModifiers={},statModifierGroups={},
            objectActions={TweakDBID.new('ItemAction.Drop')},
            buyPrice={price('AAJ.HandcuffBuyPrice',500)},sellPrice={price('AAJ.HandcuffSellPrice',80)}}
        for key,value in pairs(flats) do
            assert(TweakDB:SetFlat(id..'.'..key,value),'Cannot set cuff item '..key)
        end
        local keyId='Items.AAJHandcuffKey'
        if not TweakDB:GetRecord(keyId) then
            assert(TweakDB:CloneRecord(keyId,id),'Cannot create handcuff key')
        end
        -- An ordinary droppable, sellable item: no Quest tag, so prison custody
        -- and the vanilla drop action both treat it like any loose belonging.
        for key,value in pairs({displayName=LocKey(812400900003),localizedDescription=LocKey(812400900004),
            placementSlots={},iconPath='AAJHandcuffKey',tags={CName.new('AAJHandcuffKey')},
            itemCategory=TweakDBID.new('ItemCategory.General'),
            objectActions={TweakDBID.new('ItemAction.Drop')},
            buyPrice={price('AAJ.HandcuffKeyBuyPrice',250)},sellPrice={price('AAJ.HandcuffKeySellPrice',40)}}) do
            assert(TweakDB:SetFlat(keyId..'.'..key,value),'Cannot set cuff key '..key)
        end
        Item.keyVendors=stockItem('AAJ.HandcuffKeyVendorItem',keyId)
        stockItem('AAJ.HandcuffVendorItem',id)

        -- Inherit the visor's gendered garment appearances and native paperdoll support.
        local mask='Items.AAJBlindfold'
        if not TweakDB:GetRecord(mask) then assert(TweakDB:CloneRecord(mask,'Items.Visor_01_basic_01')) end
        assert(TweakDB:SetFlat(mask..'.displayName',LocKey(812400900005)))
        assert(TweakDB:SetFlat(mask..'.localizedDescription',LocKey(812400900006)))
        if TweakDB:GetRecord('OutfitSlots.Eyes') then
            assert(TweakDB:SetFlat(mask..'.placementSlots',{TweakDBID.new('AttachmentSlots.Eyes'),TweakDBID.new('OutfitSlots.Eyes')}))
        end
    end)
    Item.ready=ok;Item.error=not ok and tostring(err) or nil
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
