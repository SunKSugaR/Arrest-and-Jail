-- A real inventory item in an AAJ-only attachment slot. Clothing and arm
-- cyberware slots are never displaced. REDscript owns equip/remove lifecycle.
local Item={}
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
        local flats={entityName=CName.new('aaj_handcuffs'),appearanceName=CName.new('default'),
            isGarment=false,useHeadgearGarmentAggregator=false,appearanceSuffixes={},
            displayName=LocKey(812400900001),localizedDescription=LocKey(812400900002),
            iconPath='AAJHandcuffs',
            equipArea=TweakDBID.new('EquipmentArea.Quest'),
            itemType=TweakDBID.new('ItemType.Gen_Misc'),
            itemCategory=TweakDBID.new('ItemCategory.General'),
            placementSlots={TweakDBID.new(slot)},
            tags={CName.new('Quest'),CName.new('AAJHandcuffs')},
            OnEquip={},OnAttach={},OnLooted={},equipPrereqs={},visualTags={},statModifiers={},statModifierGroups={},
            objectActions={},buyPrice={},sellPrice={}}
        for key,value in pairs(flats) do
            assert(TweakDB:SetFlat(id..'.'..key,value),'Cannot set cuff item '..key)
        end
        local keyId='Items.AAJHandcuffKey'
        if not TweakDB:GetRecord(keyId) then
            assert(TweakDB:CloneRecord(keyId,id),'Cannot create handcuff key')
        end
        for key,value in pairs({displayName=LocKey(812400900003),localizedDescription=LocKey(812400900004),
            placementSlots={},iconPath='AAJHandcuffKey',tags={CName.new('Quest'),CName.new('AAJHandcuffKey')}}) do
            assert(TweakDB:SetFlat(keyId..'.'..key,value),'Cannot set cuff key '..key)
        end
    end)
    Item.ready=ok;Item.error=not ok and tostring(err) or nil
    return ok,err
end

local messages={
    player_unavailable='请先载入存档，恢复角色控制后再操作。',
    invalid_action='无效的手铐操作。',scene_busy='请先结束当前剧情或床椅动作。',
    record_missing='物品资源未加载，请检查手铐诊断。',
    already_owned='已有该物品，已刷新背包显示。请重新打开背包「全部物品」或「任务物品」。',
    received='已领取并刷新背包显示。请在背包「全部物品」或「任务物品」中查看。',
    inventory_hidden='物品已持有，但背包显示检查未通过；请查看下方状态，勿重复领取。',
    give_failed='领取失败，请查看诊断。',need_cuffs='请先领取手铐。',
    already_equipped='手铐已经戴上。',slot_occupied='手铐挂点被其他物品占用，未替换它。',
    slot_pending='手铐挂点正在加载，请稍后重试。',
    slot_unavailable='手铐挂点未就绪，并非已确认被占用。请重新载入存档后再试。',
    equip_failed='手铐装备失败，已取消本次手动束缚。',
    unlock_failed='取下校验未通过，佩戴标志尚未清除；请使用应急取下并检查诊断。',
    equipped='已戴上手铐，可在背包中使用钥匙取下。',
    not_equipped='当前没有佩戴手铐。',
    equip_requested='已请求佩戴；下方状态会显示是否装备成功。',
    need_key='背包里没有手铐钥匙，无法解锁。',
    unlocked='已用钥匙解锁。手铐与钥匙均保留，本次刑期不会自动重新戴铐。',
    emergency_removed='已应急取下手铐，物品保留；没有改变刑期或释放角色。'
}

function Item.perform(api,action)
    if api.loading then api:notify('载入期间不能操作手铐。');return false end
    local allowed,reason=api:canAct(action==5)
    if not allowed then api:notify(reason or messages.player_unavailable);return false end
    if action~=5 and not Item.ready then
        api:notify('手铐物品资源未就绪：'..tostring(Item.error));return false
    end
    local bridge=api.restrictions:getBridge()
    if not bridge then api:notify('手铐桥接未加载，请检查 REDscript。');return false end
    local result=bridge:CuffAction(api:player(),action)
    -- Reconcile normal prison combat independently after a key unlock. The
    -- key removes cuffs; it is not a prison release or a bypass of that option.
    api.restrictions:sync()
    api:notify(messages[result] or ('手铐操作结果：'..tostring(result)))
    return result=='received' or result=='already_owned' or result=='already_equipped' or result=='equipped'
        or result=='equip_requested' or result=='unlocked' or result=='emergency_removed'
end

function Item.draw(api)
    ImGui.TextWrapped('领取后可直接从原生背包佩戴手铐，点击已佩戴手铐或使用钥匙即可解锁。钥匙可重复使用；下方按钮也可用于测试。')
    ImGui.TextWrapped('背包位置：全部物品 / 任务物品。旧存档已有物品但未显示时，再点一次对应的领取按钮可刷新显示，不会重复发放。')
    local bridge=api.restrictions:getBridge()
    ImGui.TextWrapped(bridge and bridge:CuffInventory(api:player()) or '手铐桥接未加载。')
    if not Item.ready then ImGui.TextWrapped('物品资源错误：'..tostring(Item.error)) end
    for _,entry in ipairs({{1,'领取手铐'},{2,'领取手铐钥匙'},{3,'佩戴手铐'},
        {4,'用钥匙解锁手铐'},{5,'应急取下手铐（测试）'}}) do
        if ImGui.Button(entry[2]) then Item.perform(api,entry[1]) end
    end
    ImGui.TextWrapped('手动佩戴独立于重刑手铐开关，存读档后恢复。应急取下不需要钥匙；这两个取下操作都不会结束刑期。服刑禁战开关仍独立生效。')
end
return Item
