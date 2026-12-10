// A nonpersistent lease, rebuilt from the loaded save and current settings.
// Unique effect IDs and a named police lock preserve other mods' ownership.
public class AAJRestrictionWatchdog extends DelayCallback {
  public let service: wref<AAJPrisonRestrictions>;
  public let generation: Int32;

  public func Call() {
    if IsDefined(this.service) { this.service.Watchdog(this.generation); }
  }
}

public class AAJPrisonRestrictions extends ScriptableService {
  private let player: wref<PlayerPuppet>;
  private let combat: Bool;
  private let police: Bool;
  private let radius: Float;
  private let pulseUntil: Float;
  private let generation: Int32;
  private let pending: Bool;
  private let delay: DelayID;
  private let ready: Bool;
  private let effectDeadline: Float;
  private let lastScopeReason: String;
  private let blindfold: ref<AAJBlindfold>;
  private let blindfoldDeadline: Float;
  private let blindfoldStatus: CName;
  private let handcuffs: Bool;
  private let manualCuffs: Bool;
  private let cuffs: ref<AAJHandcuffEquipment>;
  private let nextHolster: Float;
  private let cuffError: String;
  private let keyNotice: Bool;
  public let wardrobeSnapshot: Bool;
  public let wardrobeActive: Bool;
  public let wardrobeSlots: array<TweakDBID>;
  public let wardrobeTorso: array<TweakDBID>;
  private let torsoListener: ref<AttachmentSlotsScriptListener>;
  private let torsoListenerOwner: wref<PlayerPuppet>;
  private let torsoPending: Bool;
  private let torsoNotice: Bool;
  // Syncs since the player attached; the torso snapshot waits for EquipmentEx
  // to finish restoring the outfit after a load.
  public let wardrobeWarmup: Int32;

  public static func Get() -> ref<AAJPrisonRestrictions> {
    return GameInstance.GetScriptableServiceContainer().GetService(n"AAJPrisonRestrictions") as AAJPrisonRestrictions;
  }

  private final func Now() -> Float {
    return EngineTime.ToFloat(GameInstance.GetSimTime(GetGameInstance()));
  }

  private final func Effects() -> array<TweakDBID> {
    return [t"AAJ.PrisonNoCombat", t"AAJ.PrisonNoWeapons", t"AAJ.PrisonNoCyberware", t"AAJ.PrisonNoGrenadeOrGadget"];
  }

  private final func ScopeReason() -> String {
    if !IsDefined(this.player) || !this.player.IsAttached() || this.player.IsDeadNoStatPool()
      || this.player.IsReplacer() || this.player.IsJohnnyReplacer() { return "player_unavailable"; }
    let quests = GameInstance.GetQuestsSystem(this.player.GetGame());
    let phase = quests.GetFactStr("arrest_jail_v1_phase");
    if phase != 1 && phase != 2 { return "not_serving"; }
    if quests.GetFactStr("arrest_jail_v1_emergency") == 1 { return "emergency_release"; }
    if quests.GetFactStr("arrest_jail_v1_releaseArrived") == 1 { return "release_arrived"; }
    // Lua exposes state.jail, but the persisted coordinate prefix is cell.
    // Read the existing save schema; no migration or replacement facts needed.
    if quests.GetFactStr("arrest_jail_v1_cell_valid") != 1 { return "missing_cell_position"; }
    let jail = new Vector4(Cast<Float>(quests.GetFactStr("arrest_jail_v1_cell_x")) / 1000.0,
      Cast<Float>(quests.GetFactStr("arrest_jail_v1_cell_y")) / 1000.0,
      Cast<Float>(quests.GetFactStr("arrest_jail_v1_cell_z")) / 1000.0, 1.0);
    if this.radius < 3.0 || this.radius > 102.0 { return "invalid_radius"; }
    if Vector4.Distance(this.player.GetWorldPosition(), jail) > this.radius { return "outside_cell_radius"; }
    return "eligible";
  }

  private final func InScope() -> Bool {
    return Equals(this.ScopeReason(), "eligible");
  }

  private final func PlayerAvailable() -> Bool {
    return IsDefined(this.player) && this.player.IsAttached() && !this.player.IsDeadNoStatPool()
      && !this.player.IsReplacer() && !this.player.IsJohnnyReplacer();
  }

  public final func CombatBlocked(target: ref<GameObject>) -> Bool {
    return AAJHandcuffEquipment.IsEquipped(target)
      || (target == this.player && this.combat && this.Now() <= this.pulseUntil
        && (this.InScope() || (this.manualCuffs && this.PlayerAvailable())));
  }

  // Cuffs this service holds on (worn, or a pending wear request/sentence).
  public final func CuffsLocked(target: ref<GameObject>) -> Bool {
    return IsDefined(target) && target == this.player && this.handcuffs && this.Now() <= this.pulseUntil;
  }

  public static func RipperdocFee() -> Int32 { return 500; }

  // Confinement takes the key for good. Keys are ordinary items, so this also
  // catches one bought or picked up while still inside the cell radius.
  private final func ConfiscateKeys(player: ref<PlayerPuppet>) {
    let ts = GameInstance.GetTransactionSystem(player.GetGame());
    let data = ts.GetItemData(player, ItemID.CreateQuery(t"Items.AAJHandcuffKey"));
    if !IsDefined(data) { return; }
    let quantity = ts.GetItemQuantity(player, data.GetID());
    if quantity > 0 && ts.RemoveItemByTDBID(player, t"Items.AAJHandcuffKey", quantity, true) {
      this.keyNotice = true;
    }
  }

  // Mirrors cuff state into the EquipmentEx wardrobe and holds the torso while
  // cuffed. Returns a notice for the player, or an empty string.
  public final func WardrobeSync(player: ref<PlayerPuppet>) -> String {
    if !IsDefined(player) || !player.IsAttached() { return ""; }
    let q = GameInstance.GetQuestsSystem(player.GetGame());
    let phase = q.GetFactStr("arrest_jail_v1_phase");
    if phase == 0 || (phase == 1 && q.GetFactStr("arrest_jail_v1_blindfolded") == 0) {
      AAJReleaseDetachedOutfitMask(player);
    }
    this.ListenTorso(player);
    let previews = AAJHandcuffAnimation.Get();
    if IsDefined(previews) { previews.RefreshPreviews(player); }
    let message = AAJSyncWardrobe(player, this);
    if this.torsoNotice && Equals(message, "") { message = GetLocalizedTextByKey(n"AAJ-UI-240"); }
    this.torsoNotice = false;
    return message;
  }

  // EquipmentEx changes slots without going through the vanilla equip paths;
  // watch the torso attachment slots and restore on the next frame.
  private final func ListenTorso(player: ref<PlayerPuppet>) {
    if IsDefined(this.torsoListener) && this.torsoListenerOwner == player { return; }
    let slots = AAJWardrobeListenSlots(player);
    if ArraySize(slots) == 0 { return; }
    let ts = GameInstance.GetTransactionSystem(player.GetGame());
    if IsDefined(this.torsoListener) && IsDefined(this.torsoListenerOwner) {
      ts.UnregisterAttachmentSlotListener(this.torsoListenerOwner, this.torsoListener);
    }
    this.torsoListener = ts.RegisterAttachmentSlotListener(player, AAJTorsoSlotListener.Create(player, slots));
    this.torsoListenerOwner = player;
  }

  public final func QueueTorsoHold(player: ref<PlayerPuppet>) {
    if this.torsoPending || !this.wardrobeSnapshot { return; }
    this.torsoPending = true;
    GameInstance.GetDelaySystem(player.GetGame()).DelayCallbackNextFrame(AAJTorsoHoldCallback.Create(player));
  }

  public final func RunTorsoHold(player: ref<PlayerPuppet>) {
    this.torsoPending = false;
    if AAJHoldWardrobeTorso(player, this) { this.torsoNotice = true; }
  }

  // Menu preview puppet events since the last call (written to the CET log).
  public final func PreviewTrace() -> String {
    let previews = AAJHandcuffAnimation.Get();
    return IsDefined(previews) ? previews.ConsumeTrace() : "preview_service_missing";
  }

  public final func ConsumeKeyNotice() -> Bool {
    let notice = this.keyNotice;
    this.keyNotice = false;
    return notice;
  }

  public final func PoliceBlocked() -> Bool {
    return this.police && this.Now() <= this.pulseUntil && this.InScope();
  }

  private final func SetPolice(player: ref<PlayerPuppet>, suppress: Bool) {
    if !IsDefined(player) { return; }
    let system = player.GetPreventionSystem();
    if !IsDefined(system) || Equals(system.AAJHasPrisonLock(), suppress) { return; }
    let request = new TogglePreventionSystem();
    request.sourceName = n"AAJ.PrisonCustody";
    request.isActive = !suppress;
    system.QueueRequest(request);
  }

  private final func RemoveEffects(player: ref<PlayerPuppet>) {
    let effects = this.Effects();
    let i = 0;
    if !IsDefined(player) { return; }
    while i < ArraySize(effects) {
      if StatusEffectSystem.ObjectHasStatusEffect(player, effects[i]) {
        StatusEffectHelper.RemoveStatusEffect(player, effects[i]);
      }
      i += 1;
    }
  }

  public final func Reset(player: ref<PlayerPuppet>) {
    if IsDefined(this.blindfold) { this.blindfold.Remove(); this.blindfold = null; }
    this.blindfoldDeadline = 0.0;
    this.blindfoldStatus = n"inactive";
    this.handcuffs = false;
    this.manualCuffs = false;
    if IsDefined(this.cuffs) { this.cuffs.Reset(); }
    AAJHandcuffEquipment.Cleanup(player);
    this.nextHolster = 0.0;
    this.combat = false;
    this.police = false;
    this.ready = false;
    this.effectDeadline = 0.0;
    this.pulseUntil = -1.0;
    this.generation += 1;
    // A snapshot from the previous session would strip the new one's torso.
    this.wardrobeSnapshot = false;
    this.wardrobeWarmup = 0;
    this.torsoPending = false;
    ArrayClear(this.wardrobeSlots);
    ArrayClear(this.wardrobeTorso);
    if this.pending {
      GameInstance.GetDelaySystem(GetGameInstance()).CancelCallback(this.delay);
      this.pending = false;
    }
    this.RemoveEffects(this.player);
    this.SetPolice(this.player, false);
    if player != this.player {
      this.RemoveEffects(player);
      this.SetPolice(player, false);
    }
    this.player = null;
  }

  private final func SyncCombatEffects() -> Bool {
    if !this.combat {
      this.RemoveEffects(this.player);
      this.ready = false;
      this.effectDeadline = 0.0;
      return true;
    }
    let effects = this.Effects();
    for effect in effects {
      if !IsDefined(TweakDBInterface.GetStatusEffectRecord(effect)) {
        this.RemoveEffects(this.player);
        this.ready = false;
        this.effectDeadline = 0.0;
        return false;
      }
    }
    this.ready = true;
    for effect in effects {
      if !StatusEffectSystem.ObjectHasStatusEffect(this.player, effect) {
        StatusEffectHelper.ApplyStatusEffect(this.player, effect);
        this.ready = false;
      }
    }
    if this.ready { this.effectDeadline = 0.0; return true; }
    // Applications become visible on later ticks. Leave active effects in
    // place and report a fault only if the set stays incomplete.
    let now = this.Now();
    if this.effectDeadline == 0.0 { this.effectDeadline = now + 1.0; }
    return now < this.effectDeadline;
  }

  private final func SyncBlindfold() -> Bool {
    let forcedMask = this.BlindfoldRequired();
    this.blindfoldStatus = n"ready";
    if forcedMask {
      let custody = GameInstance.GetScriptableSystemsContainer(this.player.GetGame()).Get(n"AAJPrisonGear") as AAJPrisonGear;
      if !IsDefined(custody) || !IsDefined(TweakDBInterface.GetItemRecord(t"Items.AAJBlindfold")) {
        this.blindfoldStatus = n"unavailable";
      } else if !custody.FitBlindfold(this.player) {
        this.blindfoldStatus = n"equipping";
      }
    }
    if forcedMask || AAJBlindfoldWorn(this.player) {
      if !IsDefined(this.blindfold) { this.blindfold = new AAJBlindfold(); }
      if !this.blindfold.Update(this.player, !this.PoseSuspended()) && Equals(this.blindfoldStatus, n"ready") {
        this.blindfoldStatus = n"waiting_for_hud";
      }
    } else {
      if IsDefined(this.blindfold) { this.blindfold.Remove(); this.blindfold = null; }
      this.blindfoldStatus = n"inactive";
    }
    if Equals(this.blindfoldStatus, n"equipping") || Equals(this.blindfoldStatus, n"waiting_for_hud") {
      // Face, outfit and HUD attachments can settle on different frames.
      let now = this.Now();
      if this.blindfoldDeadline == 0.0 { this.blindfoldDeadline = now + 2.0; }
      return now < this.blindfoldDeadline;
    }
    this.blindfoldDeadline = 0.0;
    return NotEquals(this.blindfoldStatus, n"unavailable");
  }

  private final func Reconcile() -> Bool {
    let valid = this.SyncCombatEffects();
    if !this.SyncBlindfold() { valid = false; }
    this.SetPolice(this.player, this.police);
    if this.handcuffs {
      if !IsDefined(this.cuffs) { this.cuffs = new AAJHandcuffEquipment(); }
      if NotEquals(this.cuffError, "") {
        valid = false;
      } else {
        if !this.cuffs.Update(this.player, this.PoseSuspended()) && NotEquals(this.cuffs.status, "equipped_mesh_pending") { valid = false; }
        if this.cuffs.Failed() {
          this.cuffError = "spawn_failed";
          GameInstance.GetQuestsSystem(this.player.GetGame()).SetFactStr("aaj_cuff_manual", 0);
          this.manualCuffs = false;
          this.handcuffs = false;
          // A failed personal wear request must not leave combat locked.
          // Prison combat restrictions remain owned by their existing scope.
          if !this.InScope() { this.combat = false; this.RemoveEffects(this.player); }
        }
      }
    } else {
      if IsDefined(this.cuffs) { this.cuffs.Reset(); }
    }
    this.EnforceEmptyHands();
    return valid;
  }

  public final func WearingBlindfold(player: ref<PlayerPuppet>) -> Bool { return AAJBlindfoldWorn(player); }

  public final func SetPanelBlindfold(player: ref<PlayerPuppet>, wear: Bool) -> String {
    if !IsDefined(player) || !player.IsAttached() { return "player_unavailable"; }
    let systems = GameInstance.GetScriptableSystemsContainer(player.GetGame());
    let gear = systems.Get(n"AAJPrisonGear") as AAJPrisonGear;
    if !IsDefined(gear) { return "gear_unavailable"; }
    let quests = GameInstance.GetQuestsSystem(player.GetGame());
    let phase = quests.GetFactStr("arrest_jail_v1_phase");
    if (phase == 1 || phase == 2) && quests.GetFactStr("arrest_jail_v1_facilityId") == 2
      && quests.GetFactStr("arrest_jail_v1_blindfolded") == 1
      && quests.GetFactStr("arrest_jail_v1_emergency") == 0 && quests.GetFactStr("arrest_jail_v1_releaseArrived") == 0 {
      return "sentence_blindfold";
    }
    if wear {
      let custody = systems.Get(n"AAJCustodySystem") as AAJCustodySystem;
      if phase == 3 || (phase == 2 && quests.GetFactStr("arrest_jail_v1_releaseArrived") == 1)
        || (IsDefined(custody) && custody.GearPending()) { return "checkout_busy"; }
      if !IsDefined(TweakDBInterface.GetItemRecord(t"Items.AAJBlindfold")) { return "gear_unavailable"; }
      return gear.FitBlindfold(player) ? "mask_equipped" : "mask_pending";
    }
    let equipment = EquipmentSystem.GetData(player);
    if !IsDefined(equipment) { return "gear_unavailable"; }
    if !ItemID.IsValid(gear.maskItem) && ItemID.GetTDBID(equipment.GetItemInEquipSlot(gamedataEquipmentArea.Face, 0)) == t"Items.AAJBlindfold" { return "personal_mask"; }
    if !gear.ReturnBlindfold(player, true) { return "mask_pending"; }
    if ItemID.GetTDBID(equipment.GetItemInEquipSlot(gamedataEquipmentArea.Face, 0)) == t"Items.AAJBlindfold" { return "personal_mask"; }
    return (AAJBlindfoldWorn(player) || AAJMaskVisibleOnPlayer(player)) ? "mask_pending" : "mask_removed";
  }

  public final func BlindfoldRequired() -> Bool {
    if !this.InScope() { return false; }
    let q = GameInstance.GetQuestsSystem(this.player.GetGame());
    return q.GetFactStr("arrest_jail_v1_blindfolded") == 1 && q.GetFactStr("arrest_jail_v1_facilityId") == 2;
  }

  public final func SuspendHandcuffs() {
    if IsDefined(this.cuffs) { this.cuffs.SuspendPose(); }
  }

  private final func EnforceEmptyHands() {
    if !this.CombatBlocked(this.player) || this.Now() < this.nextHolster { return; }
    let ts = GameInstance.GetTransactionSystem(this.player.GetGame());
    if !ts.IsSlotEmpty(this.player, t"AttachmentSlots.WeaponRight")
      || !ts.IsSlotEmpty(this.player, t"AttachmentSlots.WeaponLeft") {
      let request = new EquipmentSystemWeaponManipulationRequest();
      request.requestType = EquipmentManipulationAction.UnequipAll;
      request.equipAnimType = gameEquipAnimationType.Instant;
      EquipmentSystem.GetData(this.player).OnEquipmentSystemWeaponManipulationRequest(request);
      this.nextHolster = this.Now() + 0.5;
    }
  }

  private final func PoseSuspended() -> Bool {
    let bb = GameInstance.GetBlackboardSystem(this.player.GetGame()).GetLocalInstanced(this.player.GetEntityID(), GetAllBlackboardDefs().PlayerStateMachine);
    if !IsDefined(bb) || bb.GetInt(GetAllBlackboardDefs().PlayerStateMachine.SceneTier) >= 3 { return true; }
    if GameInstance.GetWorkspotSystem(this.player.GetGame()).IsActorInWorkspot(this.player) { return true; }
    return AAJOwnedSleep.Active(GameInstance.GetQuestsSystem(this.player.GetGame()));
  }

  private final func Schedule() {
    if this.pending { return; }
    let callback = new AAJRestrictionWatchdog();
    callback.service = this;
    callback.generation = this.generation;
    this.delay = GameInstance.GetDelaySystem(this.player.GetGame()).DelayCallback(callback, 0.1, false);
    this.pending = true;
  }

  public final func Pulse(player: ref<PlayerPuppet>, combat: Bool, police: Bool, radius: Float, handcuffs: Bool) -> Bool {
    if this.player != player { this.Reset(player); }
    this.player = player;
    this.radius = radius;
    this.lastScopeReason = this.ScopeReason();
    this.manualCuffs = this.ManualRequested(player);
    let prisonScope = this.InScope();
    if prisonScope && GameInstance.GetQuestsSystem(player.GetGame()).GetFact(n"arrest_jail_v1_facilityId") == 2 && this.PlayerAvailable() { this.ConfiscateKeys(player); }
    if !this.PlayerAvailable() || (!prisonScope && !this.manualCuffs && !AAJBlindfoldWorn(player)) { this.Reset(player); return true; }
    this.combat = (combat && prisonScope) || this.manualCuffs;
    this.police = police && prisonScope;
    let quests = GameInstance.GetQuestsSystem(player.GetGame());
    this.handcuffs = this.manualCuffs || (handcuffs && prisonScope && combat
      && !this.CustodyUnlocked(player) && quests.GetFactStr("arrest_jail_v1_schema") == 2
      && quests.GetFactStr("arrest_jail_v1_restraintPolicy") == 1);
    if !this.combat && !this.police && !this.handcuffs && !this.BlindfoldRequired() && !AAJBlindfoldWorn(player) { this.Reset(player); return true; }
    this.pulseUntil = this.Now() + 1.5;
    let valid = this.Reconcile();
    this.Schedule();
    return valid;
  }

  public final func Watchdog(generation: Int32) {
    if generation != this.generation { return; }
    this.pending = false;
    this.lastScopeReason = this.ScopeReason();
    if this.Now() > this.pulseUntil || !this.PlayerAvailable() { this.Reset(this.player); return; }
    if !this.InScope() {
      if !this.manualCuffs && !AAJBlindfoldWorn(this.player) { this.Reset(this.player); return; }
      // Personal cuffs must never extend the prison police lock beyond its radius.
      this.police = false;
    }
    this.Reconcile();
    this.Schedule();
  }

  // Personal ownership lives in inventory; only the wear intent and the current
  // sentence's unlock override are saved as facts. No global cross-save state.
  public final func ManualRequested(player: ref<PlayerPuppet>) -> Bool {
    if !IsDefined(player) { return false; }
    return GameInstance.GetQuestsSystem(player.GetGame()).GetFact(n"aaj_cuff_manual") == 1
      && GameInstance.GetTransactionSystem(player.GetGame()).HasItem(player, ItemID.CreateQuery(t"Items.AAJHandcuffs"));
  }

  public final func CustodyUnlocked(player: ref<PlayerPuppet>) -> Bool {
    if !IsDefined(player) { return false; }
    let quests = GameInstance.GetQuestsSystem(player.GetGame());
    let phase = quests.GetFactStr("arrest_jail_v1_phase");
    if (phase != 1 && phase != 2) || quests.GetFactStr("arrest_jail_v1_emergency") == 1
      || quests.GetFactStr("arrest_jail_v1_releaseArrived") == 1 {
      quests.SetFact(n"aaj_cuff_unlocked", 0);
      return false;
    }
    return quests.GetFact(n"aaj_cuff_unlocked") == 1;
  }

  public final func CuffInventory(player: ref<PlayerPuppet>) -> String {
    if !IsDefined(player) { return GetLocalizedTextByKey(n"AAJ-UI-102"); }
    let ts = GameInstance.GetTransactionSystem(player.GetGame());
    let cuffs = ts.HasItem(player, ItemID.CreateQuery(t"Items.AAJHandcuffs"));
    let key = ts.HasItem(player, ItemID.CreateQuery(t"Items.AAJHandcuffKey"));
    let text = GetLocalizedTextByKey(n"AAJ-UI-243");
    if cuffs { text = GetLocalizedTextByKey(n"AAJ-UI-244"); }
    if AAJHandcuffEquipment.IsEquipped(player) { text = GetLocalizedTextByKey(n"AAJ-UI-245"); }
    if this.ManualRequested(player) && !AAJHandcuffEquipment.IsEquipped(player) { text = GetLocalizedTextByKey(n"AAJ-UI-246"); }
    text += GetLocalizedTextByKey(n"AAJ-UI-247");
    if key { text += GetLocalizedTextByKey(n"AAJ-UI-248"); } else { text += GetLocalizedTextByKey(n"AAJ-UI-249"); }
    if this.CustodyUnlocked(player) { text += GetLocalizedTextByKey(n"AAJ-UI-250"); }
    if NotEquals(this.cuffError, "") { text += GetLocalizedTextByKey(n"AAJ-UI-277"); }
    return text;
  }

  public final func CuffAction(player: ref<PlayerPuppet>, action: Int32) -> String {
    if !IsDefined(player) || !player.IsAttached() || player.IsDeadNoStatPool()
      || player.IsReplacer() || player.IsJohnnyReplacer() { return "player_unavailable"; }
    if action < 1 || action > 6 { return "invalid_action"; }
    let quests = GameInstance.GetQuestsSystem(player.GetGame());
    let ts = GameInstance.GetTransactionSystem(player.GetGame());
    let id = t"Items.AAJHandcuffs";
    let bb = player.GetPlayerStateMachineBlackboard();
    // Recovery can remove cuffs during an owned scene; other actions wait until
    // ordinary player control returns. No queued clicks replay after a scene.
    if action != 5 && (!IsDefined(bb) || bb.GetInt(GetAllBlackboardDefs().PlayerStateMachine.SceneTier) >= 3
      || GameInstance.GetWorkspotSystem(player.GetGame()).IsActorInWorkspot(player)) { return "scene_busy"; }
    if action == 1 || action == 2 {
      if action == 2 { id = t"Items.AAJHandcuffKey"; }
      if !IsDefined(TweakDBInterface.GetItemRecord(id)) { return "record_missing"; }
      let owned = ts.HasItem(player, ItemID.CreateQuery(id));
      if !owned && !ts.GiveItem(player, ItemID.FromTDBID(id), 1) { return "give_failed"; }
      let data = ts.GetItemData(player, ItemID.CreateQuery(id));
      if !IsDefined(data) || data.GetQuantity() < 1 { return "give_failed"; }
      let ui = UIInventoryScriptableSystem.GetInstance(player.GetGame());
      if !IsDefined(ui) || !ui.AAJRefreshCuffItem(player, data) { return "inventory_hidden"; }
      if owned { return "already_owned"; }
      return "received";
    }
    if action == 3 {
      if !ts.HasItem(player, ItemID.CreateQuery(id)) { return "need_cuffs"; }
      if AAJHandcuffEquipment.IsEquipped(player) { return "already_equipped"; }
      let slotState = AAJHandcuffEquipment.SlotState(player);
      if NotEquals(slotState, "ready") { return slotState; }
      this.cuffError = "";
      if IsDefined(this.cuffs) { this.cuffs.Reset(); }
      quests.SetFact(n"aaj_cuff_manual", 1);
      this.Pulse(player, this.combat, this.police, this.radius, true);
      if AAJHandcuffEquipment.IsEquipped(player) { return "equipped"; }
      if IsDefined(this.cuffs) && Equals(this.cuffs.status, "equip_failed") {
        quests.SetFact(n"aaj_cuff_manual", 0);
        this.Reset(player);
        return "equip_failed";
      }
      return "equip_requested";
    }
    if action == 4 && !ts.HasItem(player, ItemID.CreateQuery(t"Items.AAJHandcuffKey")) { return "need_key"; }
    if (action == 4 || action == 6) && !AAJHandcuffEquipment.IsEquipped(player) && !this.ManualRequested(player)
      && !this.handcuffs { return "not_equipped"; }
    if action == 4 && RandF() < 0.5 {
      // Working a key behind the back: half the attempts lose the key, which
      // lands at the player's feet as an ordinary pickup.
      let key = ts.GetItemData(player, ItemID.CreateQuery(t"Items.AAJHandcuffKey"));
      if IsDefined(key) && GameInstance.GetLootManager(player.GetGame()).SpawnItemDropOfManyItems(player,
          [DropInstruction.Create(key.GetID(), 1)], n"playerDropBag", player.GetWorldPosition()) {
        return "key_dropped";
      }
      return "unlock_slipped";
    }
    if action == 6 {
      let fee = AAJPrisonRestrictions.RipperdocFee();
      if ts.GetItemQuantity(player, MarketSystem.Money()) < fee { return "need_money"; }
      if !ts.RemoveItem(player, MarketSystem.Money(), fee) { return "need_money"; }
    }
    // Preserve both items. A key unlock remains effective for this sentence;
    // the next custody pulse must not immediately reapply the same cuffs.
    quests.SetFactStr("aaj_cuff_manual", 0);
    let phase = quests.GetFactStr("arrest_jail_v1_phase");
    if phase == 1 || phase == 2 { quests.SetFact(n"aaj_cuff_unlocked", 1); }
    this.Reset(player);
    this.cuffError = "";
    if quests.GetFactStr("aaj_cuff_manual") != 0 { return "unlock_failed"; }
    if action == 5 { return "emergency_removed"; }
    if action == 6 { return "ripperdoc_removed"; }
    return "unlocked";
  }

  public final func Diagnostic() -> String {
    let player = GetPlayer(GetGameInstance());
    let effects = this.Effects();
    let count = 0;
    let i = 0;
    let owned = false;
    let policeEnabled = false;
    let chasing = false;
    if IsDefined(player) {
      while i < ArraySize(effects) {
        if StatusEffectSystem.ObjectHasStatusEffect(player, effects[i]) { count += 1; }
        i += 1;
      }
      let system = player.GetPreventionSystem();
      owned = IsDefined(system) && system.AAJHasPrisonLock();
      policeEnabled = IsDefined(system) && system.IsSystemEnabled();
      chasing = IsDefined(system) && system.IsChasingPlayer();
    }
    let cuffStatus = "inactive";
    if IsDefined(this.cuffs) { cuffStatus = this.cuffs.status; }
    let view = IsDefined(this.blindfold) ? this.blindfold.viewStatus : n"inactive";
    let lidar = IsDefined(this.blindfold) ? this.blindfold.LidarDiagnostic() : "";
    return s"scope=\(this.InScope()) lastScope=\(this.lastScopeReason) combat=\(this.combat) effectsReady=\(this.ready) effectCount=\(count) police=\(this.police) policeLockOwned=\(owned) policeSystemEnabled=\(policeEnabled) chasing=\(chasing) leaseLive=\(this.Now() <= this.pulseUntil) handcuffs=\(this.handcuffs) manualCuffs=\(this.manualCuffs) cuffVisual=\(cuffStatus) blindfoldSync=\(this.blindfoldStatus) blindfoldView=\(view)\(lidar)" + AAJMaskDiagnostic(player);
  }
}

// Gate the actual equipment and PSM entry points. A status-effect clone alone
// does not cover every wheel, hotkey, queued draw or already-held weapon path.
@wrapMethod(EquipmentSystemPlayerData)
public final func CheckWeaponAgainstGameplayRestrictions(weaponItem: ItemID, opt suppressDriverWarnings: Bool, opt isLeftWeapon: Bool) -> Bool {
  let service = AAJPrisonRestrictions.Get();
  if IsDefined(service) && service.CombatBlocked(this.m_owner) { return false; }
  return wrappedMethod(weaponItem, suppressDriverWarnings, isLeftWeapon);
}

@wrapMethod(EquipmentSystemPlayerData)
public final func OnEquipmentSystemWeaponManipulationRequest(request: ref<EquipmentSystemWeaponManipulationRequest>) {
  let service = AAJPrisonRestrictions.Get();
  if IsDefined(service) && service.CombatBlocked(this.m_owner)
    && !this.IsEquipmentManipulationAnUnequipRequest(request.requestType) { return; }
  wrappedMethod(request);
}

@wrapMethod(EquipmentSystemPlayerData)
private final func DrawItem(itemToDraw: ItemID, drawAnimationType: gameEquipAnimationType) {
  let service = AAJPrisonRestrictions.Get();
  if IsDefined(service) && service.CombatBlocked(this.m_owner) { return; }
  wrappedMethod(itemToDraw, drawAnimationType);
}

@wrapMethod(DefaultTransition)
public const final func IsEmptyHandsForced(const stateContext: ref<StateContext>, const scriptInterface: ref<StateGameScriptInterface>) -> Bool {
  let service = AAJPrisonRestrictions.Get();
  if IsDefined(service) && service.CombatBlocked(scriptInterface.executionOwner) { return true; }
  return wrappedMethod(stateContext, scriptInterface);
}

@wrapMethod(DefaultTransition)
protected const final func IsNoCombatActionsForced(const scriptInterface: ref<StateGameScriptInterface>) -> Bool {
  let service = AAJPrisonRestrictions.Get();
  if IsDefined(service) && service.CombatBlocked(scriptInterface.executionOwner) { return true; }
  return wrappedMethod(scriptInterface);
}

@addMethod(PreventionSystem)
public final func AAJHasPrisonLock() -> Bool {
  return ArrayContains(this.m_systemLockSources, n"AAJ.PrisonCustody");
}

// Reject stale queued requests in either direction when the lease changes.
@wrapMethod(PreventionSystem)
private final func OnTogglePreventionSystem(evt: ref<TogglePreventionSystem>) {
  if Equals(evt.sourceName, n"AAJ.PrisonCustody") {
    let service = AAJPrisonRestrictions.Get();
    let suppress = IsDefined(service) && service.PoliceBlocked();
    if Equals(evt.isActive, suppress) { return; }
  }
  wrappedMethod(evt);
}

// Allow the authorized cell door through AAJ combat restrictions; vanilla scene gates still apply.
@wrapMethod(QuickhackModule)
public final static func IsQuickhackBlockedByScene(player: ref<GameObject>) -> Bool {
  let service = AAJPrisonRestrictions.Get();
  if AAJBlindfold.BlocksScanner(player) { return true; }
  if IsDefined(service) && service.CombatBlocked(player) {
    let hud = GameInstance.GetScriptableSystemsContainer(player.GetGame()).Get(n"HUDManager") as HUDManager;
    let target: ref<Door>;
    if IsDefined(hud) {
      target = GameInstance.FindEntityByID(player.GetGame(), hud.GetCurrentTargetID()) as Door;
    }
    if !IsDefined(hud) || !EntityID.IsDefined(hud.GetCurrentTargetID()) {
      target = GameInstance.GetTargetingSystem(player.GetGame()).GetLookAtObject(player, true, false) as Door;
    }
    if !IsDefined(target) || !GameInstance.GetDynamicEntitySystem().IsTagged(target.GetEntityID(), n"aaj_prison_native_door_v1")
      || !(target.GetDevicePS() as DoorControllerPS).AAJCanBreach() { return true; }
  }
  return wrappedMethod(player);
}

// Prevent outgoing combat damage even if an already active ability or another
// mod bypasses the normal weapon gates. Incoming damage is not made invulnerable.
@wrapMethod(DamageSystem)
private final func ProcessPipeline(hit: ref<gameHitEvent>, cache: ref<CacheData>) {
  let service = AAJPrisonRestrictions.Get();
  if IsDefined(service) && IsDefined(hit) && IsDefined(hit.attackData)
    && hit.target != hit.attackData.GetInstigator()
    && service.CombatBlocked(hit.attackData.GetInstigator()) { return; }
  wrappedMethod(hit, cache);
}

@wrapMethod(PlayerPuppet)
protected cb func OnGameAttached() -> Bool {
  let result = wrappedMethod();
  let service = AAJPrisonRestrictions.Get();
  if IsDefined(service) { service.Reset(this); }
  return result;
}

@wrapMethod(PlayerPuppet)
protected cb func OnDetach() -> Bool {
  let service = AAJPrisonRestrictions.Get();
  if IsDefined(service) { service.Reset(this); }
  return wrappedMethod();
}
