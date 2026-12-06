// While cuffed, the hands are behind the back: the upper-body clothing cannot
// change and cyberware cannot be activated. Legs, feet, head and accessories
// stay free. Forced (quest) removals are never blocked.
public abstract class AAJHandcuffLocks {
  public static func Active(owner: ref<GameObject>) -> Bool {
    if !IsDefined(owner) { return false; }
    let service = AAJPrisonRestrictions.Get();
    return AAJHandcuffEquipment.IsEquipped(owner) || (IsDefined(service) && service.CuffsLocked(owner));
  }

  public static func TorsoArea(area: gamedataEquipmentArea) -> Bool {
    return Equals(area, gamedataEquipmentArea.OuterChest) || Equals(area, gamedataEquipmentArea.InnerChest)
      || Equals(area, gamedataEquipmentArea.Outfit);
  }
}

// Every inventory, paperdoll, quick-equip and quest equip path ends here.
@wrapMethod(EquipmentSystemPlayerData)
private final func EquipItem(itemID: ItemID, slotIndex: Int32, opt blockActiveSlotsUpdate: Bool, opt forceEquipWeapon: Bool) {
  if AAJHandcuffLocks.TorsoArea(EquipmentSystem.GetEquipAreaType(itemID)) && AAJHandcuffLocks.Active(this.m_owner) { return; }
  wrappedMethod(itemID, slotIndex, blockActiveSlotsUpdate, forceEquipWeapon);
}

@wrapMethod(EquipmentSystemPlayerData)
private final func UnequipItem(equipAreaIndex: Int32, slotIndex: Int32, opt forceRemove: Bool) {
  if !forceRemove && equipAreaIndex >= 0 && equipAreaIndex < ArraySize(this.m_equipment.equipAreas)
    && AAJHandcuffLocks.TorsoArea(this.m_equipment.equipAreas[equipAreaIndex].areaType)
    && AAJHandcuffLocks.Active(this.m_owner) { return; }
  wrappedMethod(equipAreaIndex, slotIndex, forceRemove);
}

// Transmog and wardrobe sets change what the torso shows; hold them too.
// UnequipVisuals/ClearVisuals stay open: EquipmentEx hides and shows the base
// clothing through them, and its torso is held in HandcuffWardrobe.reds.
@wrapMethod(EquipmentSystemPlayerData)
private final func EquipVisuals(item: ItemID) {
  if AAJHandcuffLocks.TorsoArea(EquipmentSystem.GetEquipAreaType(item)) && AAJHandcuffLocks.Active(this.m_owner) { return; }
  wrappedMethod(item);
}

@wrapMethod(EquipmentSystemPlayerData)
public final func EquipWardrobeSet(setID: gameWardrobeClothingSetIndex) {
  if AAJHandcuffLocks.Active(this.m_owner) { return; }
  wrappedMethod(setID);
}

@wrapMethod(EquipmentSystemPlayerData)
public final func UnequipWardrobeSet() {
  if AAJHandcuffLocks.Active(this.m_owner) { return; }
  wrappedMethod();
}

// Sandevistan, Berserk, Optical Camo, Blood Pump and other activated cyberware
// all pass this check. Deactivation stays possible so a running ability ends.
@wrapMethod(UseAction)
public func IsPossible(target: wref<GameObject>, opt actionRecord: wref<ObjectAction_Record>, opt objectActionsCallbackController: wref<gameObjectActionsCallbackController>) -> Bool {
  let data = this.GetItemData();
  if IsDefined(data) && Equals(RPGManager.GetItemCategory(data.GetID()), gamedataItemCategory.Cyberware)
    && AAJHandcuffLocks.Active(this.GetExecutor()) {
    let record = this.GetObjectActionRecord();
    if !IsDefined(record) || !StrBeginsWith(NameToString(record.ActionName()), "Disable") { return false; }
  }
  return wrappedMethod(target, actionRecord, objectActionsCallbackController);
}

@wrapMethod(KerenzikovDecisions)
protected const final func EnterCondition(const stateContext: ref<StateContext>, const scriptInterface: ref<StateGameScriptInterface>) -> Bool {
  if AAJHandcuffLocks.Active(scriptInterface.executionOwner) { return false; }
  return wrappedMethod(stateContext, scriptInterface);
}

// A ripperdoc can cut the cuffs off for a fee. Arm cyberware and weapons are
// already blocked by the custody gates; installing cyberware is not.
@addField(RipperDocGameController)
private let aajCuffToken: ref<inkGameNotificationToken>;

@wrapMethod(RipperDocGameController)
protected cb func OnInitialize() -> Bool {
  let result = wrappedMethod();
  if Equals(this.m_screen, CyberwareScreenType.Ripperdoc) && AAJHandcuffLocks.Active(this.m_player) {
    let message = StrReplace(GetLocalizedTextByKey(n"AAJ-UI-236"), "{price}", IntToString(AAJPrisonRestrictions.RipperdocFee()));
    this.aajCuffToken = GenericMessageNotification.Show(this, GetLocalizedTextByKey(n"AAJ-UI-237"), message, GenericMessageNotificationType.ConfirmCancel);
    this.aajCuffToken.RegisterListener(this, n"AAJOnCuffRemoval");
  }
  return result;
}

@addMethod(RipperDocGameController)
protected cb func AAJOnCuffRemoval(data: ref<inkGameNotificationData>) -> Bool {
  this.aajCuffToken = null;
  let result = data as GenericMessageNotificationCloseData;
  if !IsDefined(result) || NotEquals(result.result, GenericMessageNotificationResult.Confirm) { return false; }
  let service = AAJPrisonRestrictions.Get();
  let outcome = "service_missing";
  if IsDefined(service) { outcome = service.CuffAction(this.m_player, 6); }
  let text = GetLocalizedTextByKey(n"AAJ-UI-238") + outcome;
  if Equals(outcome, "ripperdoc_removed") { text = GetLocalizedTextByKey(n"AAJ-UI-239"); }
  if Equals(outcome, "need_money") { text = GetLocalizedTextByKey(n"AAJ-UI-138"); }
  GenericMessageNotification.Show(this, GetLocalizedTextByKey(n"AAJ-UI-237"), text);
  return true;
}
