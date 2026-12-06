// Backpack actions use the same inventory/key checks and saved wear intent as
// custody. Never send these private-slot items through vanilla clothing slots.

// Player-facing text for CuffAction results (backpack and wardrobe).
public func AAJCuffMessage(result: String) -> String {
  let message = "手铐操作未完成：" + result;
  switch result {
    case "equipped": message = "已戴上手铐。使用手铐钥匙可解锁。"; break;
    case "already_equipped": message = "手铐已经戴上。"; break;
    case "equip_requested": message = "正在佩戴手铐，关闭背包后完成。"; break;
    case "unlocked": message = "已用钥匙取下手铐。手铐与钥匙均保留。"; break;
    case "key_dropped": message = "手在背后够不准，钥匙掉到了脚边。捡起来再试。"; break;
    case "unlock_slipped": message = "钥匙没能插进锁孔，再试一次。"; break;
    case "need_key": message = "需要手铐钥匙才能取下手铐。"; break;
    case "need_cuffs": message = "背包中没有手铐。"; break;
    case "not_equipped": message = "当前没有佩戴手铐。"; break;
    case "scene_busy": message = "请先结束剧情或床椅动作，再操作手铐。"; break;
    case "slot_occupied": message = "手铐挂点确有其他物品，已保留原物品。"; break;
    case "slot_pending": message = "手铐挂点正在加载，请稍后重试。"; break;
    case "slot_unavailable": message = "手铐挂点未就绪，请重新载入存档。"; break;
    case "equip_failed": message = "手铐装备失败，未启用手动束缚。"; break;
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
  if !IsDefined(service) { this.SetWarningMessage("手铐服务未就绪，请重新载入存档。"); return; }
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
  // The key is an ordinary droppable item; the cuffs are not.
  if id == t"Items.AAJHandcuffs" { this.m_buttonHintsController.RemoveButtonHint(n"drop_item"); }
  this.m_buttonHintsController.RemoveButtonHint(n"preview_item");
  this.m_buttonHintsController.RemoveButtonHint(n"equip_item");
  this.m_buttonHintsController.RemoveButtonHint(n"use_item");
  let label = "佩戴手铐";
  let action = n"equip_item";
  let service = AAJPrisonRestrictions.Get();
  if id == t"Items.AAJHandcuffKey" {
    label = "用钥匙解锁手铐";
    action = n"use_item";
  } else if AAJHandcuffEquipment.IsEquipped(this.m_player)
    || (IsDefined(service) && service.ManualRequested(this.m_player)) {
    label = "取下手铐（需要钥匙）";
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
    return AAJHandcuffEquipment.IsEquipped(GetPlayer(GetGameInstance()));
  }
  return wrappedMethod(force);
}
