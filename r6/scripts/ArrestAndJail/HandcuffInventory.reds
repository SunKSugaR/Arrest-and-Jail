// Backpack actions use the same inventory/key checks and saved wear intent as
// custody. Never send these private-slot items through vanilla clothing slots.

// Player-facing text for CuffAction results (backpack and wardrobe).
public func AAJCuffMessage(result: String) -> String {
  let message = GetLocalizedTextByKey(n"AAJ-UI-224") + result;
  switch result {
    case "equipped": message = GetLocalizedTextByKey(n"AAJ-UI-225"); break;
    case "already_equipped": message = GetLocalizedTextByKey(n"AAJ-UI-124"); break;
    case "equip_requested": message = GetLocalizedTextByKey(n"AAJ-UI-226"); break;
    case "unlocked": message = GetLocalizedTextByKey(n"AAJ-UI-227"); break;
    case "key_dropped": message = GetLocalizedTextByKey(n"AAJ-UI-135"); break;
    case "unlock_slipped": message = GetLocalizedTextByKey(n"AAJ-UI-136"); break;
    case "need_key": message = GetLocalizedTextByKey(n"AAJ-UI-228"); break;
    case "need_cuffs": message = GetLocalizedTextByKey(n"AAJ-UI-229"); break;
    case "not_equipped": message = GetLocalizedTextByKey(n"AAJ-UI-131"); break;
    case "scene_busy": message = GetLocalizedTextByKey(n"AAJ-UI-230"); break;
    case "slot_occupied": message = GetLocalizedTextByKey(n"AAJ-UI-231"); break;
    case "slot_pending": message = GetLocalizedTextByKey(n"AAJ-UI-126"); break;
    case "slot_unavailable": message = GetLocalizedTextByKey(n"AAJ-UI-232"); break;
    case "equip_failed": message = GetLocalizedTextByKey(n"AAJ-UI-233"); break;
  }
  return message;
}

@addField(BackpackMainGameController)
private let aajCuffHints: Bool;

@wrapMethod(BackpackMainGameController)
protected cb func OnItemDisplayClick(evt: ref<ItemDisplayClickEvent>) -> Bool {
  if IsDefined(evt.uiInventoryItem) {
    let id = evt.uiInventoryItem.GetTweakDBID();
    if id == t"Items.AAJHandcuffs" || id == t"Items.AAJHandcuffKey" {
      if evt.actionName.IsAction(n"click") || evt.actionName.IsAction(n"equip_item")
        || evt.actionName.IsAction(n"use_item") || evt.actionName.IsAction(n"unequip_item") {
        this.AAJUseCuffItem(evt.uiInventoryItem);
        return true;
      }
    }
  }
  return wrappedMethod(evt);
}

@addMethod(BackpackMainGameController)
private final func AAJUseCuffItem(item: wref<UIInventoryItem>) {
  let service = AAJPrisonRestrictions.Get();
  if !IsDefined(service) { this.SetWarningMessage(GetLocalizedTextByKey(n"AAJ-UI-234")); return; }
  let action = 3;
  if item.GetTweakDBID() == t"Items.AAJHandcuffKey" || AAJHandcuffEquipment.IsEquipped(this.m_player)
    || service.ManualRequested(this.m_player) { action = 4; }
  let result = service.CuffAction(this.m_player, action);
  this.SetWarningMessage(AAJCuffMessage(result));
  let previews = AAJHandcuffAnimation.Get();
  if IsDefined(previews) { previews.RefreshPreviews(this.m_player); }
  this.m_uiInventorySystem.FlushTempData();
  this.RefreshUINextFrame();
  this.NewShowItemHints(item);
}

@wrapMethod(BackpackMainGameController)
private final func NewShowItemHints(itemData: wref<UIInventoryItem>) {
  if this.aajCuffHints {
    this.m_buttonHintsController.RemoveButtonHint(n"equip_item");
    this.aajCuffHints = false;
  }
  wrappedMethod(itemData);
  if !IsDefined(itemData) { return; }
  let id = itemData.GetTweakDBID();
  if id != t"Items.AAJHandcuffs" && id != t"Items.AAJHandcuffKey" { return; }
  this.aajCuffHints = true;
  this.m_buttonHintsController.RemoveButtonHint(n"disassemble_item");
  if id == t"Items.AAJHandcuffs" && itemData.IsEquipped() { this.m_buttonHintsController.RemoveButtonHint(n"drop_item"); }
  this.m_buttonHintsController.RemoveButtonHint(n"preview_item");
  this.m_buttonHintsController.RemoveButtonHint(n"equip_item");
  this.m_buttonHintsController.RemoveButtonHint(n"use_item");
  let label = GetLocalizedTextByKey(n"AAJ-UI-153");
  let action = n"equip_item";
  let service = AAJPrisonRestrictions.Get();
  if id == t"Items.AAJHandcuffKey" {
    label = GetLocalizedTextByKey(n"AAJ-UI-154");
    action = n"use_item";
  } else if AAJHandcuffEquipment.IsEquipped(this.m_player)
    || (IsDefined(service) && service.ManualRequested(this.m_player)) {
    label = GetLocalizedTextByKey(n"AAJ-UI-235");
  }
  this.m_buttonHintsController.AddButtonHint(action, label);
  this.m_cursorData = new MenuCursorUserData();
  this.m_cursorData.AddAction(action);
  this.SetCursorContext(n"Hover", this.m_cursorData);
}

@wrapMethod(BackpackMainGameController)
private final func SetInventoryItemButtonHintsHoverOut() {
  if this.aajCuffHints {
    this.m_buttonHintsController.RemoveButtonHint(n"equip_item");
    this.aajCuffHints = false;
  }
  wrappedMethod();
}

@wrapMethod(UIInventoryItem)
public final func IsEquipped(opt force: Bool) -> Bool {
  if this.GetTweakDBID() == t"Items.AAJHandcuffs" {
    let player = GetPlayer(GetGameInstance());
    return this.GetItemData().GetID() == GameInstance.GetTransactionSystem(player.GetGame()).GetActiveItemInSlot(player, t"AttachmentSlots.AAJHandcuffs");
  }
  return wrappedMethod(force);
}

@wrapMethod(RPGManager)
public final static func CanItemBeDropped(puppet: ref<GameObject>, itemData: ref<gameItemData>) -> Bool {
  if IsDefined(itemData) && ItemID.GetTDBID(itemData.GetID()) == t"Items.AAJHandcuffs"
    && itemData.GetID() == GameInstance.GetTransactionSystem(puppet.GetGame()).GetActiveItemInSlot(puppet, t"AttachmentSlots.AAJHandcuffs") { return false; }
  return wrappedMethod(puppet, itemData);
}
