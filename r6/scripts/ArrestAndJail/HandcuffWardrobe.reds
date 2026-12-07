// EquipmentEx integration. The cuffs list under its right-wrist outfit slot and
// the wardrobe mirrors AAJ's cuff state:
// - wearing them in the wardrobe is a wear request handled by AAJ, which owns
//   the pose, rings, key and custody rules;
// - removing them in the wardrobe is a key unlock attempt (same 50% slip);
// - an AAJ unlock clears the wardrobe entry.
// EquipmentEx's own copy of the mesh is detached so only AAJ's rings render.
// The wardrobe stays usable while cuffed; every torso outfit slot and outfit
// on/off are held by restoring them right after a change. Slots are compared
// by what is actually attached, so stash and wardrobe-store items count too.
// The compiler cannot wrap EquipmentEx methods, so this uses its public API.
@if(ModuleExists("EquipmentEx"))
import EquipmentEx.OutfitSystem

// EquipmentEx's torso outfit slots: its own list (OutfitConfig entries tied to
// the Torso or Chest attachment slots) plus the five built-in names, so a slot
// another mod adds to that list is held as well.
public func AAJWardrobeTorsoSlots(opt extra: array<TweakDBID>) -> array<TweakDBID> {
  let slots = [t"OutfitSlots.TorsoUnder", t"OutfitSlots.TorsoInner", t"OutfitSlots.TorsoMiddle",
    t"OutfitSlots.TorsoOuter", t"OutfitSlots.TorsoAux"];
  for slot in extra {
    if !ArrayContains(slots, slot) { ArrayPush(slots, slot); }
  }
  return slots;
}

@if(ModuleExists("EquipmentEx"))
public func AAJWardrobeListenSlots(player: ref<PlayerPuppet>) -> array<TweakDBID> {
  let outfits = OutfitSystem.GetInstance(player.GetGame());
  return IsDefined(outfits) ? AAJWardrobeTorsoSlots(outfits.GetTorsoOutfitSlots()) : AAJWardrobeTorsoSlots();
}

// Record attached in each torso slot, TDBID.None() for an empty one.
public func AAJWardrobeTorsoState(player: ref<PlayerPuppet>, slots: array<TweakDBID>) -> array<TweakDBID> {
  let ts = GameInstance.GetTransactionSystem(player.GetGame());
  let state: array<TweakDBID>;
  for slot in slots {
    let item = ts.GetItemInSlot(player, slot);
    ArrayPush(state, IsDefined(item) ? ItemID.GetTDBID(item.GetItemID()) : TDBID.None());
  }
  return state;
}

// Put the torso and outfit mode back as they were when the cuffs went on.
@if(ModuleExists("EquipmentEx"))
public func AAJHoldWardrobeTorso(player: ref<PlayerPuppet>, service: ref<AAJPrisonRestrictions>) -> Bool {
  let outfits = OutfitSystem.GetInstance(player.GetGame());
  if !IsDefined(outfits) || !service.wardrobeSnapshot || outfits.IsBlocked() { return false; }
  let ts = GameInstance.GetTransactionSystem(player.GetGame());
  let changed = false;
  if NotEquals(outfits.IsActive(), service.wardrobeActive) {
    if service.wardrobeActive { outfits.Reactivate(); } else { outfits.Deactivate(); }
    changed = true;
  }
  if !service.wardrobeActive || !outfits.IsActive() { return changed; }
  let current = AAJWardrobeTorsoState(player, service.wardrobeSlots);
  let i = 0;
  while i < ArraySize(service.wardrobeSlots) {
    let slot = service.wardrobeSlots[i];
    let wanted = service.wardrobeTorso[i];
    if current[i] != wanted {
      outfits.UnequipSlot(slot);
      if TDBID.IsValid(wanted) {
        let owned = ts.GetItemData(player, ItemID.CreateQuery(wanted));
        let id = IsDefined(owned) ? owned.GetID() : ItemID.FromTDBID(wanted);
        outfits.EquipItem(id, slot);
      }
      changed = true;
    }
    i += 1;
  }
  return changed;
}

// Remove EquipmentEx's preview copy from the wrist; its outfit entry stays.
@if(ModuleExists("EquipmentEx"))
public func AAJStripWardrobeCuffs(player: ref<PlayerPuppet>) {
  let ts = GameInstance.GetTransactionSystem(player.GetGame());
  let item = ts.GetItemInSlot(player, t"OutfitSlots.WristRight");
  if !IsDefined(item) || ItemID.GetTDBID(item.GetItemID()) != t"Items.AAJHandcuffs" { return; }
  let preview = item.GetItemID();
  ts.RemoveItemFromSlot(player, t"OutfitSlots.WristRight");
  if ItemID.HasFlag(preview, gameEItemIDFlag.Preview) { ts.RemoveItem(player, preview, 1); }
}

@if(ModuleExists("EquipmentEx"))
public func AAJSyncWardrobe(player: ref<PlayerPuppet>, service: ref<AAJPrisonRestrictions>) -> String {
  let outfits = OutfitSystem.GetInstance(player.GetGame());
  if !IsDefined(outfits) { return ""; }
  let quests = GameInstance.GetQuestsSystem(player.GetGame());
  let ts = GameInstance.GetTransactionSystem(player.GetGame());
  // 0.9.15 preview locked the whole wardrobe and could leave the cuffs in it.
  if quests.GetFact(n"aaj_wardrobe_locked") == 1 {
    if outfits.IsDisabled() { outfits.Enable(); }
    quests.SetFact(n"aaj_wardrobe_locked", 0);
    quests.SetFact(n"aaj_wardrobe_cuffs", 1);
  }
  let phase = quests.GetFactStr("arrest_jail_v1_phase");
  if (phase == 2 && quests.GetFactStr("arrest_jail_v1_releaseArrived") == 1) || phase == 0 {
    let custody = GameInstance.GetScriptableSystemsContainer(player.GetGame()).Get(n"AAJCustodySystem") as AAJCustodySystem;
    if phase == 2 || (IsDefined(custody) && custody.GearPending()) {
      service.wardrobeSnapshot = false;
      return "";
    }
  }
  let sentenceMask = (phase == 1 || phase == 2) && quests.GetFactStr("arrest_jail_v1_blindfolded") == 1
    && quests.GetFactStr("arrest_jail_v1_facilityId") == 2;
  if outfits.IsActive() && !sentenceMask { AAJReleaseDetachedOutfitMask(player); }
  let message = "";
  let locked = AAJHandcuffLocks.Active(player) || quests.GetFact(n"aaj_cuff_manual") == 1;
  // About 3 s of syncs after attaching, so the outfit restored from the save is
  // in place before it is recorded.
  if service.wardrobeWarmup < 12 { service.wardrobeWarmup += 1; }
  let settled = service.wardrobeWarmup >= 12;

  // Backstop for the slot listener (AAJTorsoSlotListener).
  if locked && settled && AAJHoldWardrobeTorso(player, service) { message = GetLocalizedTextByKey(n"AAJ-UI-240"); }

  let cuffs = ts.GetItemData(player, ItemID.CreateQuery(t"Items.AAJHandcuffs"));
  let mirrored = quests.GetFact(n"aaj_wardrobe_cuffs") == 1;
  let inWardrobe = IsDefined(cuffs) && outfits.IsEquipped(cuffs.GetID());
  if inWardrobe {
    AAJStripWardrobeCuffs(player);
    if !locked {
      if mirrored {
        // Unlocked through the backpack, a ripperdoc or custody.
        outfits.UnequipItem(cuffs.GetID());
        quests.SetFact(n"aaj_wardrobe_cuffs", 0);
      } else {
        quests.SetFact(n"aaj_cuff_manual", 1);
        quests.SetFact(n"aaj_wardrobe_cuffs", 1);
        locked = true;
        message = GetLocalizedTextByKey(n"AAJ-UI-241");
      }
    } else if !mirrored {
      quests.SetFact(n"aaj_wardrobe_cuffs", 1);
    }
  } else if outfits.IsActive() && locked && mirrored {
    // Taken off in the wardrobe: try the key. A failure is mirrored back on
    // the next sync.
    quests.SetFact(n"aaj_wardrobe_cuffs", 0);
    let result = service.CuffAction(player, 4);
    message = AAJCuffMessage(result);
    if Equals(result, "unlocked") { locked = false; }
  } else if outfits.IsActive() && locked && IsDefined(cuffs) {
    if outfits.EquipItem(cuffs.GetID()) {
      quests.SetFact(n"aaj_wardrobe_cuffs", 1);
      AAJStripWardrobeCuffs(player);
    }
  } else if !locked && mirrored && !IsDefined(cuffs) {
    quests.SetFact(n"aaj_wardrobe_cuffs", 0);
  }

  if locked {
    if !service.wardrobeSnapshot && settled {
      service.wardrobeSnapshot = true;
      service.wardrobeActive = outfits.IsActive();
      service.wardrobeSlots = AAJWardrobeListenSlots(player);
      service.wardrobeTorso = AAJWardrobeTorsoState(player, service.wardrobeSlots);
    }
  } else {
    service.wardrobeSnapshot = false;
    ArrayClear(service.wardrobeSlots);
    ArrayClear(service.wardrobeTorso);
  }
  return message;
}

@if(ModuleExists("EquipmentEx"))
public func AAJWardrobeAvailable() -> Bool { return true; }

@if(!ModuleExists("EquipmentEx"))
public func AAJSyncWardrobe(player: ref<PlayerPuppet>, service: ref<AAJPrisonRestrictions>) -> String { return ""; }

@if(!ModuleExists("EquipmentEx"))
public func AAJHoldWardrobeTorso(player: ref<PlayerPuppet>, service: ref<AAJPrisonRestrictions>) -> Bool { return false; }

@if(!ModuleExists("EquipmentEx"))
public func AAJWardrobeListenSlots(player: ref<PlayerPuppet>) -> array<TweakDBID> {
  let none: array<TweakDBID>;
  return none;
}

@if(!ModuleExists("EquipmentEx"))
public func AAJWardrobeAvailable() -> Bool { return false; }

// Reacts to the attach itself, so a quick click cannot slip a torso item past
// the periodic sync. The restore runs a frame later, outside the callback.
public class AAJTorsoSlotListener extends AttachmentSlotsScriptCallback {
  private let player: wref<PlayerPuppet>;
  private let slots: array<TweakDBID>;

  public static func Create(player: ref<PlayerPuppet>, slots: array<TweakDBID>) -> ref<AAJTorsoSlotListener> {
    let self = new AAJTorsoSlotListener();
    self.player = player;
    self.slots = slots;
    return self;
  }

  public func OnItemEquipped(slot: TweakDBID, item: ItemID) { this.Changed(slot); }

  public func OnItemUnequipped(slot: TweakDBID, item: ItemID) { this.Changed(slot); }

  private final func Changed(slot: TweakDBID) {
    if !ArrayContains(this.slots, slot) || !IsDefined(this.player) { return; }
    let service = AAJPrisonRestrictions.Get();
    if IsDefined(service) { service.QueueTorsoHold(this.player); }
  }
}

public class AAJTorsoHoldCallback extends DelayCallback {
  private let player: wref<PlayerPuppet>;

  public static func Create(player: ref<PlayerPuppet>) -> ref<AAJTorsoHoldCallback> {
    let self = new AAJTorsoHoldCallback();
    self.player = player;
    return self;
  }

  public func Call() {
    let service = AAJPrisonRestrictions.Get();
    if IsDefined(service) && IsDefined(this.player) { service.RunTorsoHold(this.player); }
  }
}
