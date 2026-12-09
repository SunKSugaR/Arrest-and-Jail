// Inventory and attachment ownership belong to this equipment controller.
// Pose suspension is independent of removal (sleep must not unlock weapons).
public class AAJHandcuffEquipment extends IScriptable {
  private let player: wref<PlayerPuppet>;
  private let enabled: Bool;
  private let spawnDeadline: Float;
  private let attempted: Bool;
  private let failed: Bool;
  public let status: String;

  public static func HasWardrobeSlot() -> Bool {
    return IsDefined(TweakDBInterface.GetAttachmentSlotRecord(t"OutfitSlots.WristRight"));
  }

  public static func RecordsReady() -> Bool {
    let required: array<TweakDBID> = [t"Items.AAJHandcuffs", t"Items.AAJHandcuffKey", t"Items.AAJBlindfold",
      t"AttachmentSlots.AAJHandcuffs", t"UIIcon.AAJHandcuffs", t"UIIcon.AAJHandcuffKey",
      t"AAJ.HandcuffKeyVendorItem", t"AAJ.HandcuffVendorItem"];
    for id in required {
      if !IsDefined(TweakDBInterface.GetRecord(id)) { return false; }
    }
    let slots = TweakDBInterface.GetForeignKeyArray(t"Items.AAJHandcuffs.placementSlots");
    return ArraySize(slots) > 0 && slots[0] == t"AttachmentSlots.AAJHandcuffs"
      && (!AAJHandcuffEquipment.HasWardrobeSlot() || ArrayLast(slots) == t"OutfitSlots.WristRight");
  }

  public static func SlotState(player: ref<PlayerPuppet>) -> String {
    let ts = GameInstance.GetTransactionSystem(player.GetGame());
    if !IsDefined(TweakDBInterface.GetAttachmentSlotRecord(t"AttachmentSlots.AAJHandcuffs")) {
      return "record_missing";
    }
    // Read only. InitializeSlots replaces the player's complete slot inventory.
    // The additional slot is registered on the character record before spawning.
    let id = ts.GetActiveItemInSlot(player, t"AttachmentSlots.AAJHandcuffs");
    if ItemID.IsValid(id) {
      if ItemID.GetTDBID(id) == t"Items.AAJHandcuffs" { return "already_equipped"; }
      return "slot_occupied";
    }
    let item = ts.GetItemInSlot(player, t"AttachmentSlots.AAJHandcuffs");
    if IsDefined(item) {
      if ItemID.GetTDBID(item.GetItemID()) == t"Items.AAJHandcuffs" { return "already_equipped"; }
      return "slot_occupied";
    }
    if ts.IsSlotSpawningAnyItem(player, t"AttachmentSlots.AAJHandcuffs") { return "slot_pending"; }
    if !ts.IsSlotEmpty(player, t"AttachmentSlots.AAJHandcuffs") { return "slot_unavailable"; }
    return "ready";
  }

  public static func SlotDiagnostic(player: ref<PlayerPuppet>) -> String {
    let ts = GameInstance.GetTransactionSystem(player.GetGame());
    let id = ts.GetActiveItemInSlot(player, t"AttachmentSlots.AAJHandcuffs");
    let occupant = "none";
    let item = ts.GetItemInSlot(player, t"AttachmentSlots.AAJHandcuffs");
    if !ItemID.IsValid(id) && IsDefined(item) { id = item.GetItemID(); }
    if ItemID.IsValid(id) { occupant = TDBID.ToStringDEBUG(ItemID.GetTDBID(id)); }
    let empty = ts.IsSlotEmpty(player, t"AttachmentSlots.AAJHandcuffs");
    let spawning = ts.IsSlotSpawningAnyItem(player, t"AttachmentSlots.AAJHandcuffs");
    return s"slotItem=\(occupant) slotEmpty=\(empty) slotSpawning=\(spawning)";
  }

  public static func IsEquipped(player: ref<GameObject>) -> Bool {
    if !IsDefined(player) { return false; }
    let ts = GameInstance.GetTransactionSystem(player.GetGame());
    let id = ts.GetActiveItemInSlot(player, t"AttachmentSlots.AAJHandcuffs");
    if ItemID.IsValid(id) { return ItemID.GetTDBID(id) == t"Items.AAJHandcuffs"; }
    let item = ts.GetItemInSlot(player, t"AttachmentSlots.AAJHandcuffs");
    return IsDefined(item) && ItemID.GetTDBID(item.GetItemID()) == t"Items.AAJHandcuffs";
  }

  public static func Cleanup(player: ref<PlayerPuppet>) {
    if !IsDefined(player) { return; }
    let ts = GameInstance.GetTransactionSystem(player.GetGame());
    if AAJHandcuffEquipment.IsEquipped(player)
      || ts.IsSlotSpawningAnyItem(player, t"AttachmentSlots.AAJHandcuffs") {
      ts.RemoveItemFromSlot(player, t"AttachmentSlots.AAJHandcuffs", true);
    }
    AAJHandcuffEquipment.SetRingsVisible(player, false);
    AAJHandcuffEquipment.SetHingeVisible(player, false);
    // Unequip retains the inventory item, including across load/release.
    // Never delete a loose item or another occupant of our slot.
    if AAJHandcuffAnimation.LivePoseSupported() {
      AnimationControllerComponent.SetInputFloat(player, n"aaj_back_cuffs", 0.0);
    }
  }

  private static func SetRingsVisible(player: ref<PlayerPuppet>, visible: Bool) {
    let left = player.FindComponentByName(n"aaj_cuff_left") as MeshComponent;
    let right = player.FindComponentByName(n"aaj_cuff_right") as MeshComponent;
    if IsDefined(left) && NotEquals(left.isEnabled, visible) { left.Toggle(visible); }
    if IsDefined(right) && NotEquals(right.isEnabled, visible) { right.Toggle(visible); }
  }

  private static func SetHingeVisible(player: ref<PlayerPuppet>, visible: Bool) {
    let hinge = player.FindComponentByName(n"aaj_cuff_hinge") as MeshComponent;
    if IsDefined(hinge) && NotEquals(hinge.isEnabled, visible) { hinge.Toggle(visible); }
  }

  public final func SuspendPose() {
    if IsDefined(this.player) && this.enabled {
      AAJHandcuffEquipment.SetHingeVisible(this.player, false);
      AnimationControllerComponent.SetInputFloat(this.player, n"aaj_back_cuffs", 0.0);
    }
    this.enabled = false;
  }

  public final func Reset() {
    this.SuspendPose();
    AAJHandcuffEquipment.Cleanup(this.player);
    this.player = null;
    this.spawnDeadline = 0.0;
    this.attempted = false;
    this.failed = false;
    this.status = "inactive";
  }

  public final func Update(player: ref<PlayerPuppet>, suspended: Bool) -> Bool {
    if IsDefined(this.player) && this.player != player { this.Reset(); }
    this.player = player;
    let ts = GameInstance.GetTransactionSystem(player.GetGame());
    let item: ref<ItemObject>;
    let data: wref<gameItemData>;
    let query = ItemID.CreateQuery(t"Items.AAJHandcuffs");
    let now = EngineTime.ToFloat(GameInstance.GetSimTime(player.GetGame()));
    if this.failed { return false; }
    let left = player.FindComponentByName(n"aaj_cuff_left") as MeshComponent;
    let right = player.FindComponentByName(n"aaj_cuff_right") as MeshComponent;
    if !AAJHandcuffEquipment.IsEquipped(player) {
      this.SuspendPose();
      // One asynchronous request per wear action. Never restart a failed spawn
      // in the watchdog, even when the engine returns the slot to empty.
      AAJHandcuffEquipment.SetRingsVisible(player, false);
      if this.attempted { return this.WaitForMeshes(player, now); }
      let slotState = AAJHandcuffEquipment.SlotState(player);
      if NotEquals(slotState, "ready") && NotEquals(slotState, "already_equipped") {
        this.status = slotState;
        return false;
      }
      this.attempted = true;
      this.spawnDeadline = now + 5.0;
      if !IsDefined(TweakDBInterface.GetItemRecord(t"Items.AAJHandcuffs")) {
        this.status = "item_record_missing";
        return false;
      }
      if !ts.HasItem(player, query) {
        let issued = ItemID.CreateFromSeedWithOffset(t"Items.AAJHandcuffs", Cast<Uint32>(RandRange(1, 2147483646)), 0);
        if !ts.GiveItem(player, issued, 1) {
          this.status = "item_creation_failed";
          return false;
        }
      }
      data = ts.GetItemData(player, query);
      if !IsDefined(data) { this.status = "item_pending"; return false; }
      if !ts.AddItemToSlot(player, t"AttachmentSlots.AAJHandcuffs", data.GetID()) {
        this.status = "equip_failed";
        return false;
      }
    }
    item = ts.GetItemInSlot(player, t"AttachmentSlots.AAJHandcuffs");
    if !IsDefined(item) || ItemID.GetTDBID(item.GetItemID()) != t"Items.AAJHandcuffs"
      || !IsDefined(left) || !IsDefined(right) {
      AAJHandcuffEquipment.SetRingsVisible(player, false);
      return this.WaitForMeshes(player, now);
    }
    AAJHandcuffEquipment.SetRingsVisible(player, true);
    if !IsDefined(left.meshResource) || !IsDefined(right.meshResource) {
      return this.WaitForMeshes(player, now);
    }
    this.spawnDeadline = 0.0;
    if !AAJHandcuffAnimation.LivePoseSupported() {
      AAJHandcuffEquipment.SetHingeVisible(player, false);
      this.status = "equipped_pose_layer_unavailable";
      return true;
    }
    if suspended { this.SuspendPose(); } else {
      AnimationControllerComponent.SetInputFloat(player, n"aaj_back_cuffs", 1.0);
      this.enabled = true;
      AAJHandcuffEquipment.SetHingeVisible(player, true);
    }
    this.status = "equipped_pose_requested";
    if suspended { this.status = "equipped_pose_suspended"; }
    return true;
  }

  private final func WaitForMeshes(player: ref<PlayerPuppet>, now: Float) -> Bool {
    this.SuspendPose();
    if this.spawnDeadline == 0.0 { this.spawnDeadline = now + 5.0; }
    if now >= this.spawnDeadline {
      AAJHandcuffEquipment.Cleanup(player);
      this.failed = true;
      this.status = "spawn_failed";
    } else {
      this.status = "equipped_mesh_pending";
    }
    return false;
  }

  public final func Failed() -> Bool { return this.failed; }
}

// A held item and a backpack entry are separate engine states. Reconcile only
// AAJ's two items against the actual transaction inventory, without re-granting
// them, replacing ItemIDs, or changing the game's global inventory filters.
@addMethod(UIInventoryScriptableSystem)
public final func AAJRefreshCuffItem(player: ref<PlayerPuppet>, data: wref<gameItemData>) -> Bool {
  if !IsDefined(data) || this.m_attachedPlayer != player || !this.m_itemsRestored { return false; }
  let record = ItemID.GetTDBID(data.GetID());
  if record != t"Items.AAJHandcuffs" && record != t"Items.AAJHandcuffKey" { return false; }
  if ItemID.HasFlag(data.GetID(), gameEItemIDFlag.Preview) { return false; }
  // Repair persisted hidden dynamic tags on these inventory items only.
  // EquipmentEx could copy the old Quest record tag onto pre-upgrade cuffs.
  if record == t"Items.AAJHandcuffs" { data.RemoveDynamicTag(n"Quest"); }
  data.RemoveDynamicTag(n"HideInUI");
  data.RemoveDynamicTag(n"HideInBackpackUI");
  if InventoryDataManagerV2.IsItemBlacklisted(data) || data.HasTag(n"HideInBackpackUI") { return false; }
  let item = UIInventoryItem.Make(player, data, this.m_inventoryItemsManager);
  if item.IsJunk() || item.HasAnyTag([n"HideInBackpackUI", n"SoftwareShard"]) { return false; }
  let hash = ItemID.GetCombinedHash(data.GetID());
  this.m_playerItems.Set(hash, item);
  this.m_cachedNonInventoryItems.Remove(hash);
  this.NotifyItemAdded(data.GetID(), hash);
  return IsDefined(this.GetPlayerItem(data.GetID()));
}

// Direct attachment-slot operations can notify the UI of extraction even while
// the transaction system still owns the item. Keep those held AAJ items listed;
// a genuine removal (no remaining inventory data) still follows vanilla logic.
@wrapMethod(UIInventoryScriptableSystem)
private final func OnInventoryItemRemoved(request: ref<UIInventoryScriptableSystemInventoryRemoveItem>) {
  let id = ItemID.GetTDBID(request.itemID);
  if id == t"Items.AAJHandcuffs" || id == t"Items.AAJHandcuffKey" {
    let data = this.m_transactionSystem.GetItemData(this.m_attachedPlayer, request.itemID);
    if IsDefined(data) && data.GetQuantity() > 0 {
      if this.AAJRefreshCuffItem(this.m_attachedPlayer, data) { return; }
    }
  }
  wrappedMethod(request);
}

// Rebuild entries for pre-existing items on load as well as on manual receipt.
@wrapMethod(UIInventoryScriptableSystem)
private final func SetupInstance() {
  wrappedMethod();
  let items: array<wref<gameItemData>>;
  this.m_transactionSystem.GetItemList(this.m_attachedPlayer, items);
  let i = 0;
  while i < ArraySize(items) {
    let id = ItemID.GetTDBID(items[i].GetID());
    if id == t"Items.AAJHandcuffs" || id == t"Items.AAJHandcuffKey" {
      this.AAJRefreshCuffItem(this.m_attachedPlayer, items[i]);
    }
    i += 1;
  }
}
