public class AAJCustodyHotkey extends IScriptable {
  public persistent let key: EHotkey;
  public persistent let original: ItemID;
  public persistent let observed: ItemID;
  public persistent let managed: Bool;
  public persistent let warning: Bool;
}

public class AAJCustodyProtected extends IScriptable {
  public persistent let item: ItemID;
  public persistent let reason: CName;
  public persistent let itemName: CName;
  public persistent let itemType: gamedataItemType;
}

public class AAJCustodyPart extends IScriptable {
  public persistent let item: ItemID;
  public persistent let slot: TweakDBID;
}

// Compare the same player-facing RPG values on both sides of custody.
// Bare values remain diagnostic: engine attachment/cache state can change them.
public class AAJCustodyStats extends IScriptable {
  public persistent let quality: Float;
  public persistent let itemLevel: Float;
  public persistent let upgraded: Float;
  public persistent let plus: Float;
  public persistent let tier: Float;

  public final func Describe() -> String {
    return s"quality=\(this.quality) itemLevel=\(this.itemLevel) upgraded=\(this.upgraded) plus=\(this.plus) tier=\(this.tier)";
  }

  public final func Differences(other: ref<AAJCustodyStats>) -> String {
    if !IsDefined(other) { return "unavailable"; }
    let result = "";
    if AbsF(this.quality - other.quality) > 0.001 { result += "Quality "; }
    if AbsF(this.itemLevel - other.itemLevel) > 0.001 { result += "ItemLevel "; }
    if AbsF(this.upgraded - other.upgraded) > 0.001 { result += "WasItemUpgraded "; }
    if AbsF(this.plus - other.plus) > 0.001 { result += "IsItemPlus "; }
    if AbsF(this.tier - other.tier) > 0.001 { result += "EffectiveTier "; }
    return result;
  }
}

// Save-local ledger. Never reconstruct items or use the player's shared stash.
public class AAJCustodyEntry extends IScriptable {
  public persistent let item: ItemID;
  public persistent let quantity: Int32;
  public persistent let playerBefore: Int32;
  public persistent let vaultBefore: Int32;
  // 0 untouched, 1 deposit intent, 2 held, 3 return intent, 4 returned, 5 never moved.
  public persistent let state: Int32;
  public persistent let fingerprint: CName;
  public persistent let slot: Int32;
  public persistent let area: gamedataEquipmentArea;
  public persistent let unequipRequested: Bool;
  public persistent let equipRestored: Bool;
  public persistent let observedPlayer: Int32;
  public persistent let observedVault: Int32;
  public persistent let parts: array<ref<AAJCustodyPart>>;
  public persistent let partsRecorded: Bool;
  public persistent let itemName: CName;
  public persistent let chargeConsumable: Bool;
  public persistent let sourceFingerprint: CName;
  public persistent let targetFingerprint: CName;
  public persistent let returnSourceFingerprint: CName;
  public persistent let returnedFingerprint: CName;
  public persistent let attributeWarning: Bool;
  public persistent let structureWarning: Bool;
  public persistent let statsRecorded: Bool;
  public persistent let originalStats: CName;
  public persistent let sourceStats: CName;
  public persistent let vaultStats: CName;
  public persistent let returnedStats: CName;
  public persistent let receivedStats: CName;
  public persistent let receivedParts: array<ref<AAJCustodyPart>>;
  public persistent let equippedAfterReturn: Bool;
  public persistent let originalGameplayStats: ref<AAJCustodyStats>;
  public persistent let returnedGameplayStats: ref<AAJCustodyStats>;
  public persistent let originalInHands: Bool;
  public persistent let returnedInHands: Bool;
  public persistent let vaultParts: array<ref<AAJCustodyPart>>;
  public persistent let returnedParts: array<ref<AAJCustodyPart>>;
}

public class AAJCustodySystem extends ScriptableSystem {
  private persistent let schema: Int32;
  private persistent let serial: Int32;
  private persistent let collectionStart: Int32;
  private persistent let recaptureCollected: Bool;
  private persistent let vaultID: EntityID;
  private persistent let ownerID: EntityID;
  private persistent let entries: array<ref<AAJCustodyEntry>>;
  // 0 idle, 1 collecting, 2 held, 3 returning. Errors never erase ownership.
  private persistent let phase: Int32;
  private persistent let problem: CName;
  private persistent let protectedItems: array<ref<AAJCustodyProtected>>;
  private let waitTicks: Int32;
  private persistent let legacyRecoveryApplied: Bool;
  private persistent let returnSettleTicks: Int32;
  private persistent let hotkeys: array<ref<AAJCustodyHotkey>>;
  private persistent let originalChargePools: CName;
  private persistent let returnedChargePools: CName;
  private persistent let cleanupGuards: Int32;
  private persistent let checkoutCuffs: array<ItemID>;
  private persistent let checkoutPending: Bool;
  private let checkoutStatus: CName;

  // A save can already be part-way through a manual property return. Any cuff
  // instance on that ledger belongs to the player, even if it is now in hand.
  private final func DepositedCuffs(id: ItemID) -> Bool {
    for entry in this.entries {
      if entry.item == id && entry.state != 5 { return true; }
    }
    return false;
  }

  private final func RememberCuff(id: ItemID, protectLedger: Bool) {
    if ItemID.IsValid(id) && ItemID.GetTDBID(id) == t"Items.AAJHandcuffs"
      && !ItemID.HasFlag(id, gameEItemIDFlag.Preview) && (!protectLedger || !this.DepositedCuffs(id))
      && !ArrayContains(this.checkoutCuffs, id) { ArrayPush(this.checkoutCuffs, id); }
  }

  public static func PersonalCuffPolicy(q: ref<QuestsSystem>) -> Bool {
    return q.GetFact(n"arrest_jail_v1_facilityId") == 1 && q.GetFact(n"arrest_jail_v1_restraintPolicy") == 0;
  }

  // Ordinary booking releases the wear request before inventory or outfit callbacks.
  public final func UncuffPersonalGear(player: ref<PlayerPuppet>) -> Bool {
    let q = GameInstance.GetQuestsSystem(player.GetGame());
    q.SetFact(n"aaj_cuff_manual", 0);
    let restrictions = AAJPrisonRestrictions.Get();
    if AAJHandcuffEquipment.IsEquipped(player) || restrictions.CuffsLocked(player) {
      restrictions.Reset(player);
    }
    // An earlier build may have already moved the worn instance into the vault.
    if this.Pending() {
      for entry in this.entries {
        if ItemID.GetTDBID(entry.item) == t"Items.AAJHandcuffs" && !AAJWithdrawOutfitCuffs(player, entry.item) { return false; }
      }
    }
    let ts = GameInstance.GetTransactionSystem(player.GetGame());
    let items: array<wref<gameItemData>>;
    if !ts.GetItemList(player, items) { return false; }
    for data in items {
      let item = data.GetID();
      if ItemID.GetTDBID(item) == t"Items.AAJHandcuffs" && !ItemID.HasFlag(item, gameEItemIDFlag.Preview)
        && !AAJWithdrawOutfitCuffs(player, item) { return false; }
    }
    q.SetFact(n"aaj_wardrobe_cuffs", 0);
    return !AAJHandcuffEquipment.IsEquipped(player);
  }

  public final func StartGearReturn(player: ref<PlayerPuppet>) -> Bool {
    if !IsDefined(player) || !player.IsAttached() { return false; }
    let ts = GameInstance.GetTransactionSystem(player.GetGame());
    let items: array<wref<gameItemData>>;
    if !ts.GetItemList(player, items) { return false; }
    let quests = GameInstance.GetQuestsSystem(player.GetGame());
    let protectLedger = this.Pending() || quests.GetFactStr("arrest_jail_v1_custodyPolicy") == 1
      || quests.GetFactStr("arrest_jail_v1_gearRecovery") == 1;
    if !AAJCustodySystem.PersonalCuffPolicy(quests) {
      for data in items { this.RememberCuff(data.GetID(), protectLedger); }
      this.RememberCuff(ts.GetActiveItemInSlot(player, t"AttachmentSlots.AAJHandcuffs"), protectLedger);
    }
    this.checkoutPending = true;
    quests.SetFact(n"aaj_cuff_manual", 0);
    this.RetryGearReturn(player);
    return true;
  }

  public final func GearPending() -> Bool { return this.checkoutPending; }
  public final func GearStatus() -> String { return NameToString(this.checkoutStatus); }

  public final func RetryGearReturn(player: ref<PlayerPuppet>) {
    if !this.checkoutPending || !IsDefined(player) || !player.IsAttached() { return; }
    let ts = GameInstance.GetTransactionSystem(player.GetGame());
    let q = GameInstance.GetQuestsSystem(player.GetGame());
    if AAJCustodySystem.PersonalCuffPolicy(q) {
      // Older saves may already have queued personal pairs for deletion.
      ArrayClear(this.checkoutCuffs);
      if q.GetFact(n"arrest_jail_v1_phase") == 0 && !this.UncuffPersonalGear(player) {
        this.checkoutStatus = n"cuff_removal_pending";
        return;
      }
    }
    let i = ArraySize(this.checkoutCuffs) - 1;
    while i >= 0 {
      let id = this.checkoutCuffs[i];
      if AAJWithdrawOutfitCuffs(player, id) {
        if ts.GetActiveItemInSlot(player, t"AttachmentSlots.AAJHandcuffs") == id {
          AAJHandcuffEquipment.Cleanup(player);
        }
        let count = ts.GetItemQuantity(player, id);
        if count > 0 {
          let data = ts.GetItemData(player, id);
          if IsDefined(data) { data.RemoveDynamicTag(n"Quest"); }
          ts.RemoveItem(player, id, count);
        }
        if ts.GetItemQuantity(player, id) == 0 { ArrayErase(this.checkoutCuffs, i); }
      }
      i -= 1;
    }
    let gear = GameInstance.GetScriptableSystemsContainer(player.GetGame()).Get(n"AAJPrisonGear") as AAJPrisonGear;
    let maskReady = IsDefined(gear) && gear.ReturnBlindfold(player);
    if ArraySize(this.checkoutCuffs) > 0 { this.checkoutStatus = n"cuff_removal_pending"; }
    else if !maskReady { this.checkoutStatus = n"blindfold_removal_pending"; }
    else {
      this.checkoutPending = false;
      this.checkoutStatus = n"complete";
      GameInstance.GetQuestsSystem(player.GetGame()).SetFact(n"aaj_wardrobe_cuffs", 0);
    }
  }

  public final func Phase() -> Int32 { return this.phase; }
  public final func Problem() -> String { return NameToString(this.problem); }
  public final func Pending() -> Bool { return this.phase != 0; }
  public final func WarningCount() -> Int32 {
    let count = 0;
    let i = 0;
    while i < ArraySize(this.entries) {
      let entry = this.entries[i];
      // Older ledgers can contain wardrobe preview instances. Their generated
      // stats can change across a load. Keep the raw comparison in Audit().
      if entry.structureWarning || (entry.attributeWarning && !ItemID.HasFlag(entry.item, gameEItemIDFlag.Preview)) {
        count += 1;
      }
      i += 1;
    }
    return count;
  }
  public final func HotkeyWarningCount() -> Int32 {
    let count = 0;
    let i = 0;
    while i < ArraySize(this.hotkeys) {
      if this.hotkeys[i].warning { count += 1; }
      i += 1;
    }
    return count;
  }
  // Only the known preview.7 attribute-check deadlock is resumed automatically.
  // Quantity/owner/container failures still require explicit investigation.
  public final func RecoverLegacyReturn() -> Bool {
    if this.schema == 1 && this.phase == 3 && !this.legacyRecoveryApplied
      && (Equals(this.problem, n"source_fingerprint_mismatch")
        || Equals(this.problem, n"target_fingerprint_mismatch")
        || Equals(this.problem, n"returned_item_fingerprint_mismatch")) {
      this.legacyRecoveryApplied = true;
      this.BeginReturn();
      return true;
    }
    return false;
  }
  public final func Summary() -> String {
    let held = 0;
    let returned = 0;
    let returnPending = 0;
    let i = 0;
    while i < ArraySize(this.entries) {
      if this.entries[i].state == 2 { held += 1; }
      if this.entries[i].state == 4 { returned += 1; }
      if this.entries[i].state == 3 { returnPending += 1; }
      i += 1;
    }
    return s"custody schema=\(this.schema) serial=\(this.serial) phase=\(this.phase) entries=\(ArraySize(this.entries)) held=\(held) returnPending=\(returnPending) returned=\(returned) warnings=\(this.WarningCount()) hotkeyWarnings=\(this.HotkeyWarningCount()) protected=\(ArraySize(this.protectedItems)) legacyRecovery=\(this.legacyRecoveryApplied) error=\(this.problem)";
  }
  public final func Audit() -> array<String> {
    let result: array<String>;
    ArrayPush(result, s"chargePools before=\(this.originalChargePools) after=\(this.returnedChargePools) policy=native_recharge_no_refill cleanupGuards=\(this.cleanupGuards)");
    let i = 0;
    while i < ArraySize(this.hotkeys) {
      let h = this.hotkeys[i];
      ArrayPush(result, s"hotkey=\(h.key) managed=\(h.managed) original=\(h.original) observed=\(h.observed) warning=\(h.warning)");
      i += 1;
    }
    i = 0;
    while i < ArraySize(this.entries) {
      let e = this.entries[i];
      ArrayPush(result, s"item=\(e.item) name=\(e.itemName) chargeConsumable=\(e.chargeConsumable) quantity=\(e.quantity) state=\(e.state) slot=\(e.slot) beforePlayer=\(e.playerBefore) beforeVault=\(e.vaultBefore) observedPlayer=\(e.observedPlayer) observedVault=\(e.observedVault) partsRecorded=\(e.partsRecorded) attributeWarning=\(e.attributeWarning) structureWarning=\(e.structureWarning)");
      ArrayPush(result, s"  original=\(e.fingerprint)\n  depositSource=\(e.sourceFingerprint)\n  vaultDestination=\(e.targetFingerprint)\n  returnSource=\(e.returnSourceFingerprint)\n  returned=\(e.returnedFingerprint)");
      ArrayPush(result, s"  statsRecorded=\(e.statsRecorded) originalStats=\(e.originalStats) sourceStats=\(e.sourceStats) vaultStats=\(e.vaultStats) receivedStats=\(e.receivedStats) returnedStats=\(e.returnedStats) equippedAfterReturn=\(e.equippedAfterReturn)");
      if IsDefined(e.originalGameplayStats) {
        ArrayPush(result, "  originalGameplayStats " + e.originalGameplayStats.Describe());
        if IsDefined(e.returnedGameplayStats) {
          ArrayPush(result, "  returnedGameplayStats " + e.returnedGameplayStats.Describe());
          ArrayPush(result, "  gameplayDifferences=" + e.originalGameplayStats.Differences(e.returnedGameplayStats));
        }
      }
      ArrayPush(result, s"  originalInHands=\(e.originalInHands) returnedInHands=\(e.returnedInHands) bareStatsDiffer=\(e.statsRecorded && NotEquals(e.originalStats, e.returnedStats))");
      this.AppendPartsAudit(result, "originalPart", e.parts);
      this.AppendPartsAudit(result, "vaultPart", e.vaultParts);
      this.AppendPartsAudit(result, "receivedPart", e.receivedParts);
      this.AppendPartsAudit(result, "returnedPart", e.returnedParts);
      i += 1;
    }
    i = 0;
    while i < ArraySize(this.protectedItems) {
      let p = this.protectedItems[i];
      ArrayPush(result, s"protected=\(p.item) reason=\(p.reason) name=\(p.itemName) type=\(p.itemType)");
      i += 1;
    }
    return result;
  }

  private final func Fail(reason: String) -> Int32 {
    this.problem = StringToName(reason);
    return -1;
  }

  private final func Vault(player: ref<GameObject>, create: Bool) -> ref<GameObject> {
    let system = GameInstance.GetDynamicEntitySystem();
    if !system.IsReady() || !system.IsRestored() { return null; }
    if !EntityID.IsDefined(this.vaultID) {
      if !create || this.phase != 0 { return null; }
      // An unexplained existing vault is not adopted or destroyed.
      let tagged = system.GetTaggedIDs(n"aaj_custody_vault_v1");
      if ArraySize(tagged) > 0 {
        this.Fail("unowned_vault_requires_recovery");
        return null;
      }
      let spec = new DynamicEntitySpec();
      spec.templatePath = r"arrest_jail\\cell\\custody_vault.ent";
      spec.position = player.GetWorldPosition();
      spec.position.Z -= 30.0;
      spec.orientation = player.GetWorldOrientation();
      spec.persistState = true;
      spec.persistSpawn = true;
      spec.alwaysSpawned = true;
      spec.spawnInView = true;
      spec.active = true;
      ArrayPush(spec.tags, n"aaj_custody_vault_v1");
      this.vaultID = system.CreateEntity(spec);
      // Creation/registration may complete on the following engine tick.
      return null;
    }
    // Never respawn an absent container: it may still own the original items.
    if !system.IsManaged(this.vaultID) || !system.IsTagged(this.vaultID, n"aaj_custody_vault_v1") {
      this.Fail("persistent_vault_missing_no_replacement_created");
      return null;
    }
    let vault = system.GetEntity(this.vaultID) as GameObject;
    if !IsDefined(vault) || !vault.IsAttached() || !system.IsSpawned(this.vaultID) { return null; }
    return vault;
  }

  private final func Fingerprint(data: wref<gameItemData>) -> CName {
    let parts: array<InnerItemData>;
    if !IsDefined(data) { return n"missing"; }
    let result = s"\(data.GetID())|\(data.GetBareStatValueByType(gamedataStatType.Quality))|\(data.GetBareStatValueByType(gamedataStatType.ItemLevel))|\(data.GetBareStatValueByType(gamedataStatType.WasItemUpgraded))|\(data.GetBareStatValueByType(gamedataStatType.IsItemPlus))";
    data.GetItemParts(parts);
    let i = 0;
    while i < ArraySize(parts) {
      result += s"|\(InnerItemData.GetSlotID(parts[i])):\(InnerItemData.GetItemID(parts[i]))";
      i += 1;
    }
    return StringToName(result);
  }

  private final func StatsFingerprint(data: wref<gameItemData>) -> CName {
    if !IsDefined(data) { return n"missing"; }
    // A bounded stats-only signature; internal part counters are not attributes.
    return StringToName(s"\(data.GetBareStatValueByType(gamedataStatType.Quality))|\(data.GetBareStatValueByType(gamedataStatType.ItemLevel))|\(data.GetBareStatValueByType(gamedataStatType.WasItemUpgraded))|\(data.GetBareStatValueByType(gamedataStatType.IsItemPlus))");
  }

  private final func PlayerStats(player: ref<GameObject>, data: wref<gameItemData>) -> ref<AAJCustodyStats> {
    if !IsDefined(data) { return null; }
    // Vanilla storage UI uses this to evaluate an item's stats for the player.
    // Only call while the original item belongs to this player; never rewrite
    // modifiers, force levels or refresh vault items against a fabricated owner.
    data.ReinitializePlayerStats(player.GetGame(), player.GetEntityID());
    let stats = new AAJCustodyStats();
    stats.quality = data.GetStatValueByType(gamedataStatType.Quality);
    stats.itemLevel = data.GetStatValueByType(gamedataStatType.ItemLevel);
    stats.upgraded = data.GetStatValueByType(gamedataStatType.WasItemUpgraded);
    stats.plus = data.GetStatValueByType(gamedataStatType.IsItemPlus);
    stats.tier = data.GetStatValueByType(gamedataStatType.EffectiveTier);
    return stats;
  }

  private final func InHands(player: ref<GameObject>, item: ItemID) -> Bool {
    let weapon = GameObject.GetActiveWeapon(player);
    return IsDefined(weapon) && weapon.GetItemID() == item;
  }

  private final func AppendPartsAudit(out result: array<String>, label: String, parts: array<ref<AAJCustodyPart>>) -> Void {
    let i = 0;
    while i < ArraySize(parts) {
      // One line per part: CName's length limit must not truncate weapon audits.
      ArrayPush(result, s"  \(label)[\(i)] slot=\(parts[i].slot) item=\(parts[i].item)");
      i += 1;
    }
  }

  private final func SnapshotParts(data: wref<gameItemData>) -> array<ref<AAJCustodyPart>> {
    let result: array<ref<AAJCustodyPart>>;
    let parts: array<InnerItemData>;
    if !IsDefined(data) { return result; }
    data.GetItemParts(parts);
    let i = 0;
    while i < ArraySize(parts) {
      let part = new AAJCustodyPart();
      part.item = InnerItemData.GetItemID(parts[i]);
      part.slot = InnerItemData.GetSlotID(parts[i]);
      ArrayPush(result, part);
      i += 1;
    }
    return result;
  }

  private final func RecordParts(e: ref<AAJCustodyEntry>, data: wref<gameItemData>) -> Void {
    let parts: array<InnerItemData>;
    data.GetItemParts(parts);
    let i = 0;
    while i < ArraySize(parts) {
      let part = new AAJCustodyPart();
      part.item = InnerItemData.GetItemID(parts[i]);
      part.slot = InnerItemData.GetSlotID(parts[i]);
      ArrayPush(e.parts, part);
      i += 1;
    }
    e.partsRecorded = true;
  }

  private final func SameParts(e: ref<AAJCustodyEntry>, data: wref<gameItemData>) -> Bool {
    let parts: array<InnerItemData>;
    let matched: array<Bool>;
    if !IsDefined(data) || data.GetID() != e.item { return false; }
    if !e.partsRecorded { return true; } // Legacy return: no fabricated baseline.
    data.GetItemParts(parts);
    if ArraySize(parts) != ArraySize(e.parts) { return false; }
    ArrayResize(matched, ArraySize(parts));
    let i = 0;
    while i < ArraySize(e.parts) {
      let j = 0;
      let found = false;
      while j < ArraySize(parts) {
        // Native inventory transfer can reassign nested uniqueCounter values.
        // Use vanilla's effective identity (record + seed) ONLY for nested parts.
        // The parent ItemID, quantity, slot and part multiplicity remain strict.
        if !matched[j] && RPGManager.IsItemEffectivelyIdentical(e.parts[i].item, InnerItemData.GetItemID(parts[j]))
          && e.parts[i].slot == InnerItemData.GetSlotID(parts[j]) {
          matched[j] = true;
          found = true;
          break;
        }
        j += 1;
      }
      if !found { return false; }
      i += 1;
    }
    return true;
  }

  private final func IsChargeConsumable(kind: gamedataItemType) -> Bool {
    return Equals(kind, gamedataItemType.Gad_Grenade)
      || Equals(kind, gamedataItemType.Con_Inhaler) || Equals(kind, gamedataItemType.Con_Injector);
  }

  private final func HasEntry(item: ItemID) -> Bool {
    if !ItemID.IsValid(item) { return false; }
    let i = 0;
    while i < ArraySize(this.entries) {
      if this.entries[i].item == item { return true; }
      i += 1;
    }
    return false;
  }

  private final func ChargePools(player: ref<GameObject>) -> CName {
    let pools = GameInstance.GetStatPoolsSystem(player.GetGame());
    let owner = Cast<StatsObjectID>(player.GetEntityID());
    return StringToName(s"healing=\(pools.GetStatPoolValue(owner, gamedataStatPoolType.HealingItemsCharges, false)) grenades=\(pools.GetStatPoolValue(owner, gamedataStatPoolType.GrenadesCharges, false))");
  }

  private final func CaptureHotkey(player: ref<GameObject>, key: EHotkey) -> Void {
    let h = new AAJCustodyHotkey();
    h.key = key;
    h.original = EquipmentSystem.GetInstance(player).GetItemIDFromHotkey(player, key);
    h.observed = h.original;
    // A protected cyberware/quest assignment is not owned by this transaction.
    // Remember empty slots too, so a return callback cannot fill them permanently.
    h.managed = !ItemID.IsValid(h.original) || this.HasEntry(h.original);
    ArrayPush(this.hotkeys, h);
  }

  private final func ClearCustodyHotkeys(player: ref<GameObject>) -> Bool {
    let changed = false;
    let equipment = EquipmentSystem.GetData(player);
    let i = 0;
    while i < ArraySize(this.hotkeys) {
      let h = this.hotkeys[i];
      let current = equipment.GetItemIDFromHotkey(h.key);
      if h.managed && this.HasEntry(current) {
        // Unlike ClearItemFromHotkey, this also sends the native slot detach
        // notifications and removes consumable equip packages.
        equipment.AssignItemToHotkey(ItemID.None(), h.key);
        changed = true;
      }
      h.observed = equipment.GetItemIDFromHotkey(h.key);
      i += 1;
    }
    return changed;
  }

  private final func RestoreHotkeys(player: ref<GameObject>) -> Void {
    let equipment = EquipmentSystem.GetData(player);
    let ts = GameInstance.GetTransactionSystem(player.GetGame());
    let i = 0;
    while i < ArraySize(this.hotkeys) {
      let h = this.hotkeys[i];
      let current = equipment.GetItemIDFromHotkey(h.key);
      if h.managed && current != h.original {
        // Replace native auto-selection of another returned item; preserve an
        // unrelated item the player equipped during custody or recovery.
        if (!ItemID.IsValid(current) || this.HasEntry(current))
          && (!ItemID.IsValid(h.original) || ts.HasItem(player, h.original)) {
          equipment.AssignItemToHotkey(h.original, h.key);
        }
      }
      h.observed = equipment.GetItemIDFromHotkey(h.key);
      h.warning = h.managed && h.observed != h.original;
      i += 1;
    }
  }

  // Vanilla's pickup cleanup deletes lower-quality members of a consumable
  // group. While returning original owned items, preserve the entire group.
  // Outside this save-local return window the wrapper calls vanilla unchanged.
  public final func GuardConsumableCleanup(player: ref<GameObject>, tag: CName) -> Bool {
    if !IsDefined(player) || this.phase != 3 || this.ownerID != player.GetEntityID()
      || Equals(tag, n"None") || Equals(tag, n"") { return false; }
    let i = 0;
    while i < ArraySize(this.entries) {
      let e = this.entries[i];
      if e.chargeConsumable && (e.state == 3 || e.state == 4)
        && Equals(ConsumablesChargesHelper.GetConsumableTag(RPGManager.GetItemRecord(e.item).Tags()), tag) {
        this.cleanupGuards += 1;
        return true;
      }
      i += 1;
    }
    return false;
  }

  private final func Protection(player: ref<GameObject>, data: wref<gameItemData>, opt enrolling: Bool) -> String {
    let id = data.GetID();
    // Apply admission policy when building the ledger. Older saves must still
    // finish transfers they journaled before these exclusions existed.
    if enrolling {
      if ItemID.HasFlag(id, gameEItemIDFlag.Preview) { return "preview_instance"; }
      let record = ItemID.GetTDBID(id);
      // Lizzie's Braindances watches the player's inventory count for these
      // consumables. Moving the last chip can launch its Extended Reality UI.
      if record == t"Items.chip_LizziesBDs" || record == t"Items.braindances_LizziesBDs" { return "braindance_access_item"; }
    }
    let category = RPGManager.GetItemCategory(id);
    let kind = data.GetItemType();
    if ItemID.GetTDBID(id) == ItemID.GetTDBID(MarketSystem.Money()) { return "money"; }
    if ItemID.GetTDBID(id) == t"Items.AAJHandcuffKey" {
      return GameInstance.GetQuestsSystem(player.GetGame()).GetFact(n"arrest_jail_v1_facilityId") == 1 ? "" : "confiscated_key";
    }
    if data.HasTag(n"Quest") || data.HasTag(n"UnequipBlocked") || data.HasTag(n"QuestItem") { return "quest_or_locked"; }
    if Equals(category, gamedataItemCategory.Cyberware) || data.HasTag(n"Cyberware") || data.HasTag(n"CyberwareWeapon") || data.HasTag(n"Fists") || data.HasTag(n"BaseFists") { return "cyberware_or_body"; }
    if Equals(EquipmentSystem.GetEquipAreaType(id), gamedataEquipmentArea.ArmsCW)
      || Equals(EquipmentSystem.GetEquipAreaType(id), gamedataEquipmentArea.BaseFists)
      || Equals(kind, gamedataItemType.Wea_Fists) { return "arms_cyberware_or_fists"; }
    // Explicitly supported rechargeables now have save-local hotkey recovery.
    // Quest/locked/body protection above still takes priority.
    if this.IsChargeConsumable(kind) { return ""; }
    // Keep worn clothing until prison clothing / EquipmentEx restoration is available.
    if EquipmentSystem.GetInstance(player).IsEquipped(player, id) && NotEquals(category, gamedataItemCategory.Weapon) { return "equipped_nonweapon"; }
    if EquipmentSystem.GetInstance(player).IsItemInHotkey(player, id) { return "assigned_hotkey"; }
    if Equals(category, gamedataItemCategory.Weapon) || Equals(category, gamedataItemCategory.Clothing)
      || Equals(category, gamedataItemCategory.Consumable) || Equals(category, gamedataItemCategory.Gadget)
      || Equals(category, gamedataItemCategory.Part) || Equals(category, gamedataItemCategory.WeaponMod) || Equals(kind, gamedataItemType.Gen_CraftingMaterial)
      || Equals(kind, gamedataItemType.Gen_Junk) || Equals(kind, gamedataItemType.Gen_Jewellery)
      || Equals(kind, gamedataItemType.Con_Ammo) { return ""; }
    return "unsupported_category";
  }

  public final func EndRecaptureAttempt() {
    if this.phase == 2 { this.recaptureCollected = false; }
  }

  public final func Store(player: ref<GameObject>) -> Int32 {
    let items: array<wref<gameItemData>>;
    let emptyItems: array<wref<gameItemData>>;
    if !IsDefined(player) { return 0; }
    let recapture = GameInstance.GetQuestsSystem(player.GetGame()).GetFactStr("arrest_jail_v1_escapeCase") > 0;
    if this.phase != 0 && this.schema != 2 { return this.Fail("legacy_collection_requires_return"); }
    if NotEquals(this.problem, n"") { return -1; }
    if this.phase == 3 { return this.Fail("return_in_progress"); }
    if this.phase != 0 && this.ownerID != player.GetEntityID() { return this.Fail("owner_mismatch"); }
    let vault = this.Vault(player, true);
    if !IsDefined(vault) {
      this.waitTicks += 1;
      if this.waitTicks > 80 { return this.Fail("vault_not_ready"); }
      return 0;
    }
    let ts = GameInstance.GetTransactionSystem(player.GetGame());
    if this.phase == 0 || (recapture && this.phase == 2 && !this.recaptureCollected) {
      if this.phase == 0 && (!ts.GetItemList(vault, emptyItems) || ArraySize(emptyItems) != 0) { return this.Fail("vault_not_empty_or_unavailable"); }
      if !ts.GetItemList(player, items) { return this.Fail("player_inventory_unavailable"); }
      let equipment = EquipmentSystem.GetInstance(player).GetPlayerData(player);
      if !IsDefined(equipment) { return this.Fail("equipment_not_ready"); }
      if this.phase == 0 {
        ArrayClear(this.entries);
        ArrayClear(this.protectedItems);
      }
      this.collectionStart = ArraySize(this.entries);
      this.recaptureCollected = recapture;
      let i = 0;
      while i < ArraySize(items) {
        let reason = this.Protection(player, items[i], true);
        if Equals(reason, "") {
          let entry = new AAJCustodyEntry();
          entry.item = items[i].GetID();
          entry.quantity = ts.GetItemQuantity(player, entry.item);
          entry.playerBefore = entry.quantity;
          // A newly acquired stack can share an ItemID with a held stack.
          // Journal its delta separately and unwind later deposits first.
          entry.vaultBefore = ts.GetItemQuantity(vault, entry.item);
          entry.fingerprint = this.Fingerprint(items[i]);
          entry.originalStats = this.StatsFingerprint(items[i]);
          entry.statsRecorded = true;
          entry.originalInHands = this.InHands(player, entry.item);
          entry.originalGameplayStats = this.PlayerStats(player, items[i]);
          entry.itemName = items[i].GetName();
          entry.chargeConsumable = this.IsChargeConsumable(items[i].GetItemType());
          this.RecordParts(entry, items[i]);
          entry.slot = equipment.GetSlotIndex(entry.item);
          entry.area = EquipmentSystem.GetEquipAreaType(entry.item);
          if entry.quantity > 0 { ArrayPush(this.entries, entry); }
        } else {
          let excluded = new AAJCustodyProtected();
          excluded.item = items[i].GetID();
          excluded.reason = StringToName(reason);
          excluded.itemName = items[i].GetName();
          excluded.itemType = items[i].GetItemType();
          ArrayPush(this.protectedItems, excluded);
        }
        i += 1;
      }
      if this.phase == 0 {
        ArrayClear(this.hotkeys);
        this.CaptureHotkey(player, EHotkey.RB);
        this.CaptureHotkey(player, EHotkey.DPAD_UP);
        this.originalChargePools = this.ChargePools(player);
      }
      this.returnedChargePools = n"";
      this.cleanupGuards = 0;
      this.returnSettleTicks = 0;
      this.schema = 2;
      this.serial += 1;
      this.ownerID = player.GetEntityID();
      this.phase = 1;
      this.waitTicks = 0;
    }
    // The baseline above is durable before removing a shortcut. Wait one tick
    // for slot/package callbacks before transferring the original consumables.
    if this.ClearCustodyHotkeys(player) {
      this.waitTicks += 1;
      if this.waitTicks > 40 { return this.Fail("hotkey_detach_timeout"); }
      return 0;
    }
    // Queue all weapon unequips first. Engine requests need a frame; do not
    // interleave them with a visible trickle of inventory transfers.
    let equipment = EquipmentSystem.GetInstance(player);
    let waiting = false;
    let requested = false;
    let i = this.collectionStart;
    while i < ArraySize(this.entries) {
      let e = this.entries[i];
      if e.state < 2 && equipment.IsEquipped(player, e.item) {
        let current = ts.GetItemData(player, e.item);
        if !IsDefined(current) || NotEquals(this.Protection(player, current), "") {
          return this.Fail("item_became_protected");
        }
        waiting = true;
        if !e.unequipRequested {
          let request = new UnequipRequest();
          request.owner = player;
          request.areaType = e.area;
          request.slotIndex = e.slot;
          request.force = false;
          equipment.QueueRequest(request);
          e.unequipRequested = true;
          requested = true;
        }
      }
      i += 1;
    }
    if waiting {
      if requested { this.waitTicks = 0; }
      this.waitTicks += 1;
      if this.waitTicks > 40 { return this.Fail("unequip_timeout"); }
      return 0;
    }
    this.waitTicks = 0;
    // One native burst, bounded for very large modded inventories. Every item
    // still commits intent and verifies both owners before the next transfer.
    let moved = 0;
    i = this.collectionStart;
    while i < ArraySize(this.entries) {
      let e = this.entries[i];
      if e.state < 2 {
        if ts.GetItemQuantity(player, e.item) == e.playerBefore && ts.GetItemQuantity(vault, e.item) == e.vaultBefore {
          let current = ts.GetItemData(player, e.item);
          if !IsDefined(current) || NotEquals(this.Protection(player, current), "") {
            return this.Fail("item_became_protected");
          }
        }
        if e.state == 0 { e.state = 1; }
        let result = this.Move(player, vault, e, false);
        if result != 2 { return result; }
        moved += 1;
        if moved >= 128 { return 2; }
      }
      if e.state != 2 || ts.GetItemQuantity(vault, e.item) != e.vaultBefore + e.quantity
        || !this.SameParts(e, ts.GetItemData(vault, e.item)) { return this.Fail("held_item_verification_failed"); }
      i += 1;
    }
    this.phase = 2;
    return 1;
  }

  private final func Move(player: ref<GameObject>, vault: ref<GameObject>, e: ref<AAJCustodyEntry>, returning: Bool) -> Int32 {
    let ts = GameInstance.GetTransactionSystem(player.GetGame());
    let pq = ts.GetItemQuantity(player, e.item);
    let vq = ts.GetItemQuantity(vault, e.item);
    let expectedP = returning ? e.playerBefore + e.quantity : e.playerBefore - e.quantity;
    let expectedV = returning ? e.vaultBefore - e.quantity : e.vaultBefore + e.quantity;
    if pq == e.playerBefore && vq == e.vaultBefore {
      let source = returning ? vault : player;
      let target = returning ? player : vault;
      let data = ts.GetItemData(source, e.item);
      if !IsDefined(data) || data.GetID() != e.item { return this.Fail("source_identity_mismatch"); }
      let sourceFingerprint = this.Fingerprint(data);
      if returning { e.returnSourceFingerprint = sourceFingerprint; }
      else { e.sourceFingerprint = sourceFingerprint; }
      let stats = this.StatsFingerprint(data);
      if !returning { e.sourceStats = stats; }
      if e.statsRecorded && NotEquals(stats, e.originalStats) { e.attributeWarning = true; }
      if !this.SameParts(e, data) {
        e.structureWarning = true;
        if !returning { return this.Fail("source_parts_mismatch"); }
      }
      // Silence native pickup/removal presentation without bypassing inventory
      // callbacks, forcing protected items or fabricating replacements.
      let tags: array<CName>;
      ts.TransferItem(source, target, e.item, e.quantity, tags, false, true);
      pq = ts.GetItemQuantity(player, e.item);
      vq = ts.GetItemQuantity(vault, e.item);
    }
    e.observedPlayer = pq;
    e.observedVault = vq;
    if pq != expectedP || vq != expectedV { return this.Fail("transfer_quantity_mismatch"); }
    // Persist actual ownership even if a subsequent structure check fails.
    e.state = returning ? 4 : 2;
    let target = returning ? player : vault;
    let data = ts.GetItemData(target, e.item);
    let targetFingerprint = this.Fingerprint(data);
    if returning { e.returnedFingerprint = targetFingerprint; }
    else { e.targetFingerprint = targetFingerprint; }
    let stats = this.StatsFingerprint(data);
    if returning {
      e.returnedStats = stats;
      e.returnedParts = this.SnapshotParts(data);
      e.receivedStats = stats;
      e.receivedParts = e.returnedParts;
    } else {
      e.vaultStats = stats;
      e.vaultParts = this.SnapshotParts(data);
    }
    if e.statsRecorded && NotEquals(stats, e.originalStats) { e.attributeWarning = true; }
    // Owner-dependent stats and part enumeration order are diagnostics, not proof
    // of lost identity. Never deny return of a positively identified owned item.
    if !this.SameParts(e, data) {
      e.structureWarning = true;
      if !returning { return this.Fail("target_parts_mismatch"); }
    }
    return 2; // Progress; caller may perform another bounded step this tick.
  }

  public final func BeginReturn() -> Void {
    if this.phase != 0 { this.phase = 3; }
    this.problem = n"";
    this.waitTicks = 0;
    this.returnSettleTicks = 0;
  }

  public final func Return(player: ref<GameObject>) -> Int32 {
    let items: array<wref<gameItemData>>;
    if this.phase == 0 { return 1; }
    if !IsDefined(player) { return 0; }
    if this.schema != 1 && this.schema != 2 { return this.Fail("unsupported_ledger_schema"); }
    if NotEquals(this.problem, n"") { return -1; }
    if this.phase != 3 { return this.Fail("return_not_requested"); }
    if this.ownerID != player.GetEntityID() { return this.Fail("owner_mismatch"); }
    let vault = this.Vault(player, false);
    if !IsDefined(vault) { return 0; }
    let ts = GameInstance.GetTransactionSystem(player.GetGame());
    let moved = 0;
    let i = ArraySize(this.entries) - 1;
    while i >= 0 {
      let e = this.entries[i];
      if e.state == 1 {
        // Reconcile a saved deposit intent; never complete a fresh deposit on rollback.
        let pq = ts.GetItemQuantity(player, e.item);
        let vq = ts.GetItemQuantity(vault, e.item);
        if pq == e.playerBefore && vq == e.vaultBefore { e.state = 5; }
        else if pq == e.playerBefore - e.quantity && vq == e.vaultBefore + e.quantity { e.state = 2; }
        else { return this.Fail("deposit_intent_ambiguous"); }
      }
      if e.state == 0 { e.state = 5; }
      if e.state == 2 {
        if ts.GetItemQuantity(vault, e.item) != e.vaultBefore + e.quantity { return this.Fail("return_inventory_mismatch"); }
        e.playerBefore = ts.GetItemQuantity(player, e.item);
        e.vaultBefore += e.quantity;
        e.state = 3;
      }
      if e.state == 3 {
        let result = this.Move(player, vault, e, true);
        if result != 2 { return result; }
        moved += 1;
        if moved >= 128 { return 2; }
      }
      i -= 1;
    }
    if !ts.GetItemList(vault, items) || ArraySize(items) != 0 { return this.Fail("unexpected_vault_contents"); }
    // Inventory return is authoritative; equipment restoration is best effort only.
    let equipment = EquipmentSystem.GetInstance(player);
    i = 0;
    while i < ArraySize(this.entries) {
      let e = this.entries[i];
      if ItemID.GetTDBID(e.item) != t"Items.AAJHandcuffs" && e.slot >= 0 && e.unequipRequested && !e.equipRestored && ts.HasItem(player, e.item) {
        e.equipRestored = true;
        if !ItemID.IsValid(equipment.GetItemInEquipSlot(player, e.area, e.slot))
          && equipment.IsEquippable(player, ts.GetItemData(player, e.item)) {
          let request = new EquipRequest();
          request.owner = player;
          request.itemID = e.item;
          request.slotIndex = e.slot;
          request.addToInventory = false;
          equipment.QueueRequest(request);
        }
      }
      i += 1;
    }
    // Let queued inventory/equipment callbacks settle before the final audit.
    // This is save-local and bounded; unavailable weapon slots never block release.
    this.returnSettleTicks += 1;
    if this.returnSettleTicks <= 2 { return 0; }
    if ArraySize(this.hotkeys) > 0 {
      // Run after pickup auto-assignment, then let native attach events settle.
      if this.returnSettleTicks == 3 { this.RestoreHotkeys(player); return 0; }
      let j = 0;
      let eqData = EquipmentSystem.GetData(player);
      while j < ArraySize(this.hotkeys) {
        let h = this.hotkeys[j];
        h.observed = eqData.GetItemIDFromHotkey(h.key);
        h.warning = h.managed && h.observed != h.original;
        j += 1;
      }
      this.returnedChargePools = this.ChargePools(player);
    }
    i = 0;
    while i < ArraySize(this.entries) {
      let e = this.entries[i];
      if e.state == 4 {
        // Detect asynchronous vanilla/mod cleanup after the synchronous transfer.
        // Never recreate missing originals or silently claim a complete return.
        if e.chargeConsumable && ts.GetItemQuantity(player, e.item) < e.playerBefore + e.quantity {
          return this.Fail("returned_consumable_missing_after_callbacks");
        }
        let data = ts.GetItemData(player, e.item);
        e.returnedFingerprint = this.Fingerprint(data);
        e.returnedStats = this.StatsFingerprint(data);
        e.returnedParts = this.SnapshotParts(data);
        e.equippedAfterReturn = equipment.IsEquipped(player, e.item);
        // Final player-to-player comparison, not a latched unequip/vault warning.
        // Preserve legacy warnings where no independent baseline was recorded.
        e.returnedInHands = this.InHands(player, e.item);
        if IsDefined(e.originalGameplayStats) {
          e.returnedGameplayStats = this.PlayerStats(player, data);
          e.attributeWarning = NotEquals(e.originalGameplayStats.Differences(e.returnedGameplayStats), "");
        } else if e.statsRecorded {
          // Old saves have no player-facing baseline. Do not invent one or
          // retroactively label a completed old warning as a verified match.
          e.attributeWarning = NotEquals(e.returnedStats, e.originalStats);
        }
        if e.partsRecorded { e.structureWarning = !this.SameParts(e, data); }
      }
      i += 1;
    }
    this.phase = 0;
    this.problem = n"";
    // Keep the completed audit until the next transaction; phase=0 prevents re-return.
    return 1;
  }
}

@wrapMethod(ConsumablesChargesHelper)
public final static func LeaveTheBestQualityConsumable(gameInstance: GameInstance, tag: CName) -> Bool {
  let custody = GameInstance.GetScriptableSystemsContainer(gameInstance).Get(n"AAJCustodySystem") as AAJCustodySystem;
  if IsDefined(custody) && custody.GuardConsumableCleanup(GetPlayer(gameInstance), tag) {
    GameInstance.GetUISystem(gameInstance).QueueEvent(new ForceRadialWheelRebuild());
    return false;
  }
  return wrappedMethod(gameInstance, tag);
}
