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

  public final func ReturnBlindfold(player: ref<PlayerPuppet>, opt panelRemoval: Bool) -> Bool {
    let ts = GameInstance.GetTransactionSystem(player.GetGame());
    let equipment = EquipmentSystem.GetData(player);
    if !IsDefined(equipment) { return false; }
    if !AAJSyncOutfitMask(this, player, false, panelRemoval) { return false; }
    this.outfitMaskApplied = false;
    if ItemID.IsValid(this.maskItem) {
      if equipment.GetItemInEquipSlot(gamedataEquipmentArea.Face, 0) == this.maskItem {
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
    return AAJClearDetachedMask(player, equipment);
  }
}

@if(ModuleExists("EquipmentEx"))
public func AAJSyncOutfitMask(gear: ref<AAJPrisonGear>, player: ref<PlayerPuppet>, wear: Bool, opt panelRemoval: Bool, opt faceItem: ItemID) -> Bool {
  let outfits = OutfitSystem.GetInstance(player.GetGame());
  if !IsDefined(outfits) { return !gear.outfitMaskApplied; }
  if !outfits.IsActive() {
    if wear || !gear.outfitMaskApplied { return true; }
    // EquipmentEx retains inactive outfit parts. Restore the eyes and put the
    // outfit back into its original inactive state before returning.
    outfits.Reactivate();
    if !outfits.IsActive() { return false; }
    let restored = AAJSyncOutfitMask(gear, player, false, panelRemoval);
    outfits.Deactivate();
    return restored;
  }
  let slot = t"OutfitSlots.Eyes";
  let occupied = outfits.IsOccupied(slot);
  let visual = AAJAttachedItem(player, slot);
  let item = ItemID.IsValid(faceItem) ? faceItem : gear.maskItem;
  let issued = ItemID.IsValid(item) && outfits.IsEquipped(item);
  if wear {
    if issued { return true; }
    if !gear.outfitMaskApplied {
      if occupied && !ItemID.IsValid(visual) { return false; }
      gear.previousOutfitEyes = occupied ? ItemID.GetTDBID(visual) : TDBID.None();
    }
    if !outfits.EquipItem(item, slot) { return false; }
    gear.outfitMaskApplied = true;
  } else {
    // A restored outfit can own a different instance of the same record.
    // Clear by slot only when the attached visual identifies it as the mask.
    if occupied && !issued && !ItemID.IsValid(visual) && (gear.outfitMaskApplied || panelRemoval) { return false; }
    if issued || (occupied && AAJIsMask(visual) && (gear.outfitMaskApplied || panelRemoval)) {
      if gear.outfitMaskApplied && TDBID.IsValid(gear.previousOutfitEyes)
        && (!panelRemoval || gear.previousOutfitEyes != t"Items.AAJBlindfold") {
        // A visual already owned by the outfit (including stash/wardrobe-only pieces).
        let owned = GameInstance.GetTransactionSystem(player.GetGame()).GetItemData(player, ItemID.CreateQuery(gear.previousOutfitEyes));
        let original = IsDefined(owned) && owned.GetID() != gear.maskItem ? owned.GetID() : ItemID.FromTDBID(gear.previousOutfitEyes);
        return outfits.EquipItem(original, slot);
      }
      if occupied && AAJIsMask(visual) {
        return outfits.UnequipSlot(slot) && !outfits.IsOccupied(slot);
      }
      if issued { return outfits.UnequipItem(gear.maskItem) && !outfits.IsEquipped(gear.maskItem); }
    }
  }
  return true;
}

@if(!ModuleExists("EquipmentEx"))
public func AAJSyncOutfitMask(gear: ref<AAJPrisonGear>, player: ref<PlayerPuppet>, wear: Bool, opt panelRemoval: Bool, opt faceItem: ItemID) -> Bool { return true; }

// Backpack and character-panel clicks both queue a GameplayEquipRequest.
// Mirror a successful Face equip once. Later wardrobe edits belong to the player.
@if(ModuleExists("EquipmentEx"))
@wrapMethod(EquipmentSystemPlayerData)
public final func OnGameplayEquipRequest(request: ref<GameplayEquipRequest>) {
  let previous = this.GetItemInEquipSlot(gamedataEquipmentArea.Face, 0);
  wrappedMethod(request);
  let player = request.owner as PlayerPuppet;
  if !IsDefined(player) || player != GetPlayer(player.GetGame()) { return; }
  let face = this.GetItemInEquipSlot(gamedataEquipmentArea.Face, 0);
  if AAJIsMask(request.itemID) && face == request.itemID {
    let gear = GameInstance.GetScriptableSystemsContainer(player.GetGame()).Get(n"AAJPrisonGear") as AAJPrisonGear;
    if IsDefined(gear) { AAJSyncOutfitMask(gear, player, true, false, request.itemID); }
  } else if AAJIsMask(previous) && !AAJIsMask(face) {
    AAJReleaseDetachedOutfitMask(player);
  }
}

@if(ModuleExists("EquipmentEx"))
@wrapMethod(EquipmentSystemPlayerData)
public final func OnUnequipRequest(request: ref<UnequipRequest>) {
  let removedMask = Equals(request.areaType, gamedataEquipmentArea.Face)
    && AAJIsMask(this.GetItemInEquipSlot(gamedataEquipmentArea.Face, 0));
  wrappedMethod(request);
  let player = this.m_owner as PlayerPuppet;
  if removedMask && IsDefined(player) && player == GetPlayer(player.GetGame()) {
    AAJReleaseDetachedOutfitMask(player);
  }
}

// The backpack can remove or replace the issued face item without calling
// ReturnBlindfold. Release only the outfit entry that AAJ added. The player
// keeps the unequipped item and any new choice in either slot.
public func AAJReleaseDetachedOutfitMask(player: ref<PlayerPuppet>) {
  let equipment = EquipmentSystem.GetData(player);
  if !IsDefined(equipment) || AAJIsMask(equipment.GetItemInEquipSlot(gamedataEquipmentArea.Face, 0)) { return; }
  let gear = GameInstance.GetScriptableSystemsContainer(player.GetGame()).Get(n"AAJPrisonGear") as AAJPrisonGear;
  if IsDefined(gear) && gear.outfitMaskApplied {
    if !AAJSyncOutfitMask(gear, player, false) { return; }
    gear.outfitMaskApplied = false;
    gear.previousOutfitEyes = TDBID.None();
  }
  AAJClearDetachedMask(player, equipment);
}

private func AAJIsMask(item: ItemID) -> Bool { return ItemID.GetTDBID(item) == t"Items.AAJBlindfold"; }

private func AAJAttachedItem(player: ref<PlayerPuppet>, slot: TweakDBID) -> ItemID {
  let object = GameInstance.GetTransactionSystem(player.GetGame()).GetItemInSlot(player, slot);
  return IsDefined(object) ? object.GetItemID() : ItemID.None();
}

public func AAJMaskVisibleOnPlayer(player: ref<PlayerPuppet>) -> Bool {
  return AAJIsMask(AAJAttachedItem(player, t"AttachmentSlots.Eyes"))
    || (IsDefined(TweakDBInterface.GetAttachmentSlotRecord(t"OutfitSlots.Eyes")) && AAJIsMask(AAJAttachedItem(player, t"OutfitSlots.Eyes")));
}

public func AAJMaskDiagnostic(player: ref<PlayerPuppet>) -> String {
  if !IsDefined(player) || !player.IsAttached() { return ""; }
  let equipment = EquipmentSystem.GetData(player);
  if !IsDefined(equipment) { return ""; }
  let face = equipment.GetItemInEquipSlot(gamedataEquipmentArea.Face, 0);
  let eyes = AAJAttachedItem(player, t"AttachmentSlots.Eyes");
  let slot = t"OutfitSlots.Eyes";
  let outfit = ItemID.None();
  if IsDefined(TweakDBInterface.GetAttachmentSlotRecord(slot)) { outfit = AAJAttachedItem(player, slot); }
  return s" face=\(TDBID.ToStringDEBUG(ItemID.GetTDBID(face))) eyes=\(TDBID.ToStringDEBUG(ItemID.GetTDBID(eyes))) outfitEyes=\(TDBID.ToStringDEBUG(ItemID.GetTDBID(outfit))) outfitEyesOccupied=\(AAJOutfitEyesOccupied(player))";
}

@if(ModuleExists("EquipmentEx"))
private func AAJOutfitEyesOccupied(player: ref<PlayerPuppet>) -> Bool {
  let outfits = OutfitSystem.GetInstance(player.GetGame());
  return !IsDefined(outfits) || outfits.IsOccupied(t"OutfitSlots.Eyes");
}

@if(!ModuleExists("EquipmentEx"))
private func AAJOutfitEyesOccupied(player: ref<PlayerPuppet>) -> Bool { return false; }

// EquipmentEx can queue a visual reattachment a frame after a Face change.
// Check the actual player even after the issued item ledger has been cleared.
private func AAJClearDetachedMask(player: ref<PlayerPuppet>, equipment: ref<EquipmentSystemPlayerData>) -> Bool {
  let ts = GameInstance.GetTransactionSystem(player.GetGame());
  let base = t"AttachmentSlots.Eyes";
  let outfit = t"OutfitSlots.Eyes";
  let slots = [base];
  if IsDefined(TweakDBInterface.GetAttachmentSlotRecord(outfit)) { ArrayPush(slots, outfit); }
  let ready = true;
  let detached = false;
  for slot in slots {
    if AAJIsMask(AAJAttachedItem(player, slot)) {
      let keep = slot == outfit ? AAJOutfitEyesOccupied(player)
        : AAJIsMask(equipment.GetItemInEquipSlot(gamedataEquipmentArea.Face, 0)) || AAJIsMask(equipment.GetVisualItemInSlot(gamedataEquipmentArea.Face));
      if !keep {
        ts.RemoveItemFromSlot(player, slot, true);
        ts.RefreshAttachment(player, slot);
        if AAJIsMask(AAJAttachedItem(player, slot)) { ready = false; } else { detached = true; }
      }
    }
  }
  if detached { GameInstance.GetUISystem(player.GetGame()).QueueEvent(new AAJMaskAttachmentCleared()); }
  return ready;
}

public class AAJMaskAttachmentCleared extends Event {}

@addMethod(gameuiInGameMenuGameController)
protected cb func OnAAJMaskAttachmentCleared(evt: ref<AAJMaskAttachmentCleared>) -> Bool {
  AAJSyncBlindfoldPreview(this.GetPuppet(n"inventory"), this.GetPlayerControlledObject() as PlayerPuppet);
}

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
// paperdoll equipment. Include a worn blindfold on both preview paths.
public func AAJEquippedBlindfoldForPreview(owner: ref<GameObject>) -> ItemID {
  let player = owner as PlayerPuppet;
  if !IsDefined(player) || player != GetPlayer(player.GetGame()) { return ItemID.None(); }
  let equipment = EquipmentSystem.GetData(player);
  if !IsDefined(equipment) { return ItemID.None(); }
  let face = equipment.GetItemInEquipSlot(gamedataEquipmentArea.Face, 0);
  return AAJIsMask(face) ? face : ItemID.None();
}

// EquipmentEx manages the outfit preview and may consume the underlying Face
// notification. Reconcile the base preview in both directions after that update.
private func AAJSyncBlindfoldPreview(puppet: ref<gamePuppet>, player: ref<PlayerPuppet>) {
  if !IsDefined(puppet) || !IsDefined(player) || puppet == player { return; }
  let equipment = EquipmentSystem.GetData(player);
  if !IsDefined(equipment) { return; }
  let ts = GameInstance.GetTransactionSystem(player.GetGame());
  let base = t"AttachmentSlots.Eyes";
  let outfit = t"OutfitSlots.Eyes";
  let outfitOwnsEyes = AAJOutfitEyesOccupied(player);
  if IsDefined(TweakDBInterface.GetAttachmentSlotRecord(outfit)) {
    let part = ts.GetItemInSlot(puppet, outfit);
    let currentOutfit = IsDefined(part) ? part.GetItemID() : ItemID.None();
    if outfitOwnsEyes {
      // EquipmentEx attaches a randomized preview copy to the real player.
      // A late eye-slot notification can reach the menu before that copy spawns.
      let worn = ts.GetActiveItemInSlot(player, outfit);
      if AAJIsMask(worn) && !AAJIsMask(currentOutfit) {
        let source = ItemID.FromTDBID(ItemID.GetTDBID(worn));
        AAJSetPreviewItem(ts, puppet, outfit, currentOutfit, source);
      }
    } else if AAJIsMask(currentOutfit) {
      AAJSetPreviewItem(ts, puppet, outfit, currentOutfit, ItemID.None());
    }
  }

  let visual = ts.GetItemInSlot(puppet, base);
  let current = IsDefined(visual) ? visual.GetItemID() : ItemID.None();
  let source = EquipmentSystem.GetInstance(player).GetActiveVisualItem(player, gamedataEquipmentArea.Face);
  if outfitOwnsEyes || equipment.IsSlotHidden(gamedataEquipmentArea.Face) { source = ItemID.None(); }
  if !AAJIsMask(current) && !AAJIsMask(source) { return; }
  if ItemID.IsValid(source) && current == ts.CreatePreviewItemID(source) { return; }
  AAJSetPreviewItem(ts, puppet, base, current, source);
}

private func AAJSetPreviewItem(ts: ref<TransactionSystem>, puppet: ref<gamePuppet>, slot: TweakDBID, current: ItemID, source: ItemID) {
  if ItemID.IsValid(current) {
    ts.RemoveItemFromSlot(puppet, slot, true);
    if ItemID.HasFlag(current, gameEItemIDFlag.Preview) { ts.RemoveItem(puppet, current, 1); }
  }
  if ItemID.IsValid(source) {
    let replacement = ts.CreatePreviewItemID(source);
    if !ts.HasItem(puppet, replacement) { ts.GivePreviewItemByItemID(puppet, source); }
    ts.AddItemToSlot(puppet, slot, replacement, true);
  }
}

@addField(gameuiInGameMenuGameController)
private let aajFaceChanged: ref<CallbackHandle>;

@wrapMethod(gameuiInGameMenuGameController)
private final func RegisterGlobalBlackboards() {
  wrappedMethod();
  let def = GetAllBlackboardDefs().UI_Equipment;
  let board = this.GetBlackboardSystem().Get(def);
  if IsDefined(board) {
    this.aajFaceChanged = board.RegisterDelayedListenerVariant(def.lastModifiedArea, this, n"OnAAJFaceChanged");
  }
}

@wrapMethod(gameuiInGameMenuGameController)
private final func UnregisterGlobalBlackboards() {
  let def = GetAllBlackboardDefs().UI_Equipment;
  let board = this.GetBlackboardSystem().Get(def);
  if IsDefined(board) && IsDefined(this.aajFaceChanged) {
    board.UnregisterDelayedListener(def.lastModifiedArea, this.aajFaceChanged);
    this.aajFaceChanged = null;
  }
  wrappedMethod();
}

@addMethod(gameuiInGameMenuGameController)
protected cb func OnAAJFaceChanged(value: Variant) -> Bool {
  let change = FromVariant<SPaperdollEquipData>(value);
  if Equals(change.equipArea.areaType, gamedataEquipmentArea.Face)
    || change.placementSlot == t"AttachmentSlots.Eyes" || change.placementSlot == t"OutfitSlots.Eyes" {
    AAJSyncBlindfoldPreview(this.GetPuppet(n"inventory"), this.GetPlayerControlledObject() as PlayerPuppet);
  }
}

@wrapMethod(gameuiInGameMenuGameController)
protected cb func OnPuppetReady(sceneName: CName, puppet: ref<gamePuppet>) -> Bool {
  let result = wrappedMethod(sceneName, puppet);
  if Equals(sceneName, n"inventory") {
    AAJSyncBlindfoldPreview(puppet, this.GetPlayerControlledObject() as PlayerPuppet);
  }
  return result;
}

@wrapMethod(EquipmentSystem)
public const final func GetActiveVisualItem(owner: ref<GameObject>, area: gamedataEquipmentArea) -> ItemID {
  if Equals(area, gamedataEquipmentArea.Face) {
    let face = AAJEquippedBlindfoldForPreview(owner);
    if ItemID.IsValid(face) { return face; }
  }
  return wrappedMethod(owner, area);
}

@wrapMethod(WardrobeSetPreviewGameController)
public final func RestorePuppetEquipment() {
  wrappedMethod();
  AAJSyncBlindfoldPreview(this.GetGamePuppet(), this.GetPlayerControlledObject() as PlayerPuppet);
}

@wrapMethod(WardrobeSetPreviewGameController)
public final func GetVisualItems() -> array<ItemID> {
  let items = wrappedMethod();
  let face = AAJEquippedBlindfoldForPreview(GetPlayer(GetGameInstance()));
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
