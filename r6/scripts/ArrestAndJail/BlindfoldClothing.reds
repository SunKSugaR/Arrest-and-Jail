@if(ModuleExists("EquipmentEx"))
import EquipmentEx.OutfitSystem

// Everything worn before recapture is tracked in the same save as the sentence.
public class AAJPrisonGear extends ScriptableSystem {
  public persistent let maskItem: ItemID;

  public persistent let previousFace: ItemID;

  public persistent let previousOutfitEyes: TweakDBID;

  public persistent let outfitMaskApplied: Bool;

  public final func FitBlindfold(player: ref<PlayerPuppet>) -> Bool {
    let ts = GameInstance.GetTransactionSystem(player.GetGame());
    let equipment = EquipmentSystem.GetData(player);
    if !IsDefined(equipment) || !IsDefined(TweakDBInterface.GetItemRecord(t"Items.AAJBlindfold")) { return false; }
    if !ItemID.IsValid(this.maskItem) {
      this.previousFace = equipment.GetItemInEquipSlot(gamedataEquipmentArea.Face, 0);
      // A dedicated instance keeps a pre-owned visor, including the same model, intact.
      this.maskItem = ItemID.CreateFromSeedWithOffset(t"Items.AAJBlindfold", Cast<Uint32>(RandRange(1, 2147483646)), 0);
    }
    if !ts.HasItem(player, this.maskItem) && !ts.GiveItem(player, this.maskItem, 1, [n"Quest"]) { return false; }
    if !equipment.IsEquipped(this.maskItem) { equipment.EquipItem(this.maskItem); }
    return AAJSyncOutfitMask(this, player, true) && equipment.IsEquipped(this.maskItem);
  }

  public final func ReturnBlindfold(player: ref<PlayerPuppet>) -> Bool {
    let ts = GameInstance.GetTransactionSystem(player.GetGame());
    if ItemID.IsValid(this.maskItem) {
      let equipment = EquipmentSystem.GetData(player);
      if !IsDefined(equipment) { return false; }
      if !AAJSyncOutfitMask(this, player, false) { return false; }
      this.outfitMaskApplied = false;
      if equipment.IsEquipped(this.maskItem) {
        if ItemID.IsValid(this.previousFace) && ts.HasItem(player, this.previousFace) {
          equipment.EquipItem(this.previousFace);
        } else {
          let remove = new UnequipRequest();
          remove.areaType = gamedataEquipmentArea.Face;
          remove.slotIndex = 0;
          remove.force = true;
          equipment.OnUnequipRequest(remove);
        }
        if equipment.IsEquipped(this.maskItem) { return false; }
      }
      let data = ts.GetItemData(player, this.maskItem);
      if IsDefined(data) && data.GetQuantity() > 0 {
        // AAJ itself gave this exact item the dynamic Quest tag on admission.
        data.RemoveDynamicTag(n"Quest");
        ts.RemoveItem(player, this.maskItem, 1);
        if ts.GetItemQuantity(player, this.maskItem) > 0 { return false; }
      }
      this.maskItem = ItemID.None();
      this.previousFace = ItemID.None();
      this.previousOutfitEyes = TDBID.None();
      this.outfitMaskApplied = false;
    }
    return true;
  }
}

@if(ModuleExists("EquipmentEx"))
public func AAJSyncOutfitMask(gear: ref<AAJPrisonGear>, player: ref<PlayerPuppet>, wear: Bool) -> Bool {
  let outfits = OutfitSystem.GetInstance(player.GetGame());
  if !IsDefined(outfits) { return !gear.outfitMaskApplied; }
  if !outfits.IsActive() {
    if wear || !gear.outfitMaskApplied { return true; }
    // EquipmentEx retains inactive outfit parts. Restore the eyes and put the
    // outfit back into its original inactive state before returning.
    outfits.Reactivate();
    if !outfits.IsActive() { return false; }
    let restored = AAJSyncOutfitMask(gear, player, false);
    outfits.Deactivate();
    return restored;
  }
  let slot = t"OutfitSlots.Eyes";
  if wear {
    if outfits.IsEquipped(gear.maskItem) { return true; }
    if !gear.outfitMaskApplied {
      let current = GameInstance.GetTransactionSystem(player.GetGame()).GetItemInSlot(player, slot);
      if !IsDefined(current) && outfits.IsOccupied(slot) { return false; }
      if IsDefined(current) { gear.previousOutfitEyes = ItemID.GetTDBID(current.GetItemID()); }
    }
    if !outfits.EquipItem(gear.maskItem, slot) { return false; }
    gear.outfitMaskApplied = true;
  } else {
    if gear.outfitMaskApplied && outfits.IsEquipped(gear.maskItem) {
      if TDBID.IsValid(gear.previousOutfitEyes) {
        // A visual already owned by the outfit (including stash/wardrobe-only pieces).
        let owned = GameInstance.GetTransactionSystem(player.GetGame()).GetItemData(player, ItemID.CreateQuery(gear.previousOutfitEyes));
        let original = IsDefined(owned) ? owned.GetID() : ItemID.FromTDBID(gear.previousOutfitEyes);
        return outfits.EquipItem(original, slot);
      }
      return outfits.UnequipItem(gear.maskItem);
    }
  }
  return true;
}

@if(!ModuleExists("EquipmentEx"))
public func AAJSyncOutfitMask(gear: ref<AAJPrisonGear>, player: ref<PlayerPuppet>, wear: Bool) -> Bool { return true; }

@if(ModuleExists("EquipmentEx"))
public func AAJWithdrawOutfitCuffs(player: ref<PlayerPuppet>, item: ItemID) -> Bool {
  let outfits = OutfitSystem.GetInstance(player.GetGame());
  let mirrored = GameInstance.GetQuestsSystem(player.GetGame()).GetFact(n"aaj_wardrobe_cuffs") == 1;
  if !IsDefined(outfits) { return !mirrored; }
  let reactivate = mirrored && !outfits.IsActive();
  if reactivate {
    outfits.Reactivate();
    if !outfits.IsActive() { return false; }
  }
  if outfits.IsActive() && outfits.IsEquipped(item) { outfits.UnequipItem(item); }
  let removed = !outfits.IsActive() || !outfits.IsEquipped(item);
  if reactivate { outfits.Deactivate(); }
  return removed;
}

@if(!ModuleExists("EquipmentEx"))
public func AAJWithdrawOutfitCuffs(player: ref<PlayerPuppet>, item: ItemID) -> Bool { return true; }

public func AAJBlindfoldWorn(player: ref<PlayerPuppet>) -> Bool {
  if !IsDefined(player) || !player.IsAttached() { return false; }
  let ts = GameInstance.GetTransactionSystem(player.GetGame());
  let face = EquipmentSystem.GetData(player);
  return (IsDefined(face) && ItemID.GetTDBID(face.GetItemInEquipSlot(gamedataEquipmentArea.Face, 0)) == t"Items.AAJBlindfold")
    || (IsDefined(TweakDBInterface.GetAttachmentSlotRecord(t"OutfitSlots.Eyes"))
      && ItemID.GetTDBID(ts.GetActiveItemInSlot(player, t"OutfitSlots.Eyes")) == t"Items.AAJBlindfold");
}

// The vanilla wardrobe can render an active clothing set instead of the
// paperdoll equipment. Include the issued face piece on both preview paths.
public func AAJIssuedFaceForPreview(owner: ref<GameObject>) -> ItemID {
  let player = owner as PlayerPuppet;
  if !IsDefined(player) || player != GetPlayer(player.GetGame()) { return ItemID.None(); }
  let gear = GameInstance.GetScriptableSystemsContainer(player.GetGame()).Get(n"AAJPrisonGear") as AAJPrisonGear;
  if !IsDefined(gear) || !ItemID.IsValid(gear.maskItem) { return ItemID.None(); }
  let equipment = EquipmentSystem.GetData(player);
  if IsDefined(equipment) && equipment.GetItemInEquipSlot(gamedataEquipmentArea.Face, 0) == gear.maskItem {
    return gear.maskItem;
  }
  return ItemID.None();
}

@wrapMethod(EquipmentSystem)
public const final func GetActiveVisualItem(owner: ref<GameObject>, area: gamedataEquipmentArea) -> ItemID {
  if Equals(area, gamedataEquipmentArea.Face) {
    let face = AAJIssuedFaceForPreview(owner);
    if ItemID.IsValid(face) { return face; }
  }
  return wrappedMethod(owner, area);
}

@wrapMethod(WardrobeSetPreviewGameController)
public final func GetVisualItems() -> array<ItemID> {
  let items = wrappedMethod();
  let face = AAJIssuedFaceForPreview(GetPlayer(GetGameInstance()));
  if ItemID.IsValid(face) {
    let i = 0;
    while i < ArraySize(items) {
      if Equals(EquipmentSystem.GetEquipAreaType(items[i]), gamedataEquipmentArea.Face) {
        items[i] = face;
        return items;
      }
      i += 1;
    }
    ArrayPush(items, face);
  }
  return items;
}
