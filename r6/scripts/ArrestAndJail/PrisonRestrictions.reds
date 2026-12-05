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
  private let lastScopeReason: String;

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

  public final func CombatBlocked(target: ref<GameObject>) -> Bool {
    return target == this.player && this.combat && this.ready && this.Now() <= this.pulseUntil && this.InScope();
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
    this.combat = false;
    this.police = false;
    this.ready = false;
    this.pulseUntil = -1.0;
    this.generation += 1;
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

  private final func Reconcile() -> Bool {
    let effects = this.Effects();
    let i = 0;
    let valid = true;
    if !this.combat {
      this.RemoveEffects(this.player);
      this.ready = false;
    } else {
      while i < ArraySize(effects) {
        if !IsDefined(TweakDBInterface.GetStatusEffectRecord(effects[i])) { valid = false; }
        i += 1;
      }
      if valid {
        i = 0;
        while i < ArraySize(effects) {
          if !StatusEffectSystem.ObjectHasStatusEffect(this.player, effects[i]) {
            StatusEffectHelper.ApplyStatusEffect(this.player, effects[i]);
          }
          if !StatusEffectSystem.ObjectHasStatusEffect(this.player, effects[i]) { valid = false; }
          i += 1;
        }
      }
      this.ready = valid;
      if !valid { this.RemoveEffects(this.player); }
    }
    this.SetPolice(this.player, this.police);
    return valid;
  }

  private final func Schedule() {
    if this.pending { return; }
    let callback = new AAJRestrictionWatchdog();
    callback.service = this;
    callback.generation = this.generation;
    this.delay = GameInstance.GetDelaySystem(this.player.GetGame()).DelayCallback(callback, 0.5, false);
    this.pending = true;
  }

  public final func Pulse(player: ref<PlayerPuppet>, combat: Bool, police: Bool, radius: Float) -> Bool {
    if this.player != player { this.Reset(player); }
    this.player = player;
    this.radius = radius;
    this.lastScopeReason = this.ScopeReason();
    if !combat && !police { this.lastScopeReason = "disabled"; }
    if NotEquals(this.lastScopeReason, "eligible") { this.Reset(player); return true; }
    this.combat = combat;
    this.police = police;
    this.pulseUntil = this.Now() + 1.5;
    let valid = this.Reconcile();
    this.Schedule();
    return valid;
  }

  public final func Watchdog(generation: Int32) {
    if generation != this.generation { return; }
    this.pending = false;
    this.lastScopeReason = this.ScopeReason();
    if this.Now() > this.pulseUntil { this.lastScopeReason = "lease_expired"; }
    if NotEquals(this.lastScopeReason, "eligible") { this.Reset(this.player); return; }
    this.Reconcile();
    this.Schedule();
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
    return s"scope=\(this.InScope()) lastScope=\(this.lastScopeReason) combat=\(this.combat) effectsReady=\(this.ready) effectCount=\(count) police=\(this.police) policeLockOwned=\(owned) policeSystemEnabled=\(policeEnabled) chasing=\(chasing) leaseLive=\(this.Now() <= this.pulseUntil)";
  }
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

// Keep ordinary scanning available. No global NoScanning or safe-area override.
// Future door hacking also needs a NoCombat clone without its NoQuickHacks tag.
@wrapMethod(QuickhackModule)
public final static func IsQuickhackBlockedByScene(player: ref<GameObject>) -> Bool {
  let service = AAJPrisonRestrictions.Get();
  if IsDefined(service) && service.CombatBlocked(player) { return true; }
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
