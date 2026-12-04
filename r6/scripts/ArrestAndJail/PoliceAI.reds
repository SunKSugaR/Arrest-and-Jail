// Short-lived AAJ command ownership. Nothing here is persisted in saves.
public class AAJPoliceLease extends IScriptable {
  public let officer: wref<NPCPuppet>;
  public let command: ref<AIMeleeAttackCommand>;
  public let expires: Float;
  public let retryAt: Float;
}

public class AAJPoliceAI extends ScriptableService {
  private let leases: array<ref<AAJPoliceLease>>;
  private let player: wref<PlayerPuppet>;
  private let pulseUntil: Float;
  private let accepted: Bool;
  private let enabled: Bool;
  private let lastKnockdown: Float;
  private let commandsSent: Int32;
  private let knockdowns: Int32;
  private let acceptedOfficers: array<wref<NPCPuppet>>;
  private let lastHitReason: String;
  private let policeMeleeHits: Int32;

  public static func Get() -> ref<AAJPoliceAI> {
    return GameInstance.GetScriptableServiceContainer().GetService(n"AAJPoliceAI") as AAJPoliceAI;
  }

  private final func Now() -> Float {
    return EngineTime.ToFloat(GameInstance.GetSimTime(GetGameInstance()));
  }

  private final func ValidPlayerKnockdown(id: TweakDBID) -> Bool {
    let record = TweakDBInterface.GetStatusEffectRecord(id);
    return IsDefined(record) && IsDefined(record.PlayerData())
      && IsDefined(record.StatusEffectType()) && (Equals(record.StatusEffectType().Type(), gamedataStatusEffectType.Knockdown)
        || Equals(record.StatusEffectType().Type(), gamedataStatusEffectType.VehicleKnockdown));
  }

  private final func KnockdownEffect() -> TweakDBID {
    let invalid: TweakDBID;
    if this.ValidPlayerKnockdown(t"BaseStatusEffect.Knockdown") { return t"BaseStatusEffect.Knockdown"; }
    // Vanilla's player vehicle-impact effect has a player animation payload.
    // No vehicle collision, damage or synthetic state-machine transition is emitted.
    if this.ValidPlayerKnockdown(t"BaseStatusEffect.VehicleKnockdown") { return t"BaseStatusEffect.VehicleKnockdown"; }
    return invalid;
  }

  public final func KnockdownReady() -> Bool {
    return TDBID.IsValid(this.KnockdownEffect());
  }

  public static func IsLawEnforcement(npc: ref<NPCPuppet>) -> Bool {
    let agent: ref<NPCAgent>;
    if !IsDefined(npc) { return false; }
    let registry = PreventionSystem.GetAgentRegistry(npc.GetGame());
    return npc.IsCharacterPolice() || (IsDefined(registry) && registry.TryGetNPCAgentByID(npc.GetEntityID(), agent));
  }

  public static func Candidates(player: ref<PlayerPuppet>, radius: Float) -> array<ref<NPCPuppet>> {
    let result = player.GetNPCsAroundObject(radius);
    let registry = PreventionSystem.GetAgentRegistry(player.GetGame());
    let npc: ref<NPCPuppet>;
    let i = 0;
    if IsDefined(registry) {
      let agents = registry.GetNPCList();
      while i < ArraySize(agents) {
        npc = agents[i].unit as NPCPuppet;
        if IsDefined(npc) && npc.IsAttached()
          && Vector4.Distance(player.GetWorldPosition(), npc.GetWorldPosition()) <= radius
          && !ArrayContains(result, npc) { ArrayPush(result, npc); }
        i += 1;
      }
    }
    return result;
  }

  public final func IsOfficer(npc: ref<NPCPuppet>) -> Bool {
    return IsDefined(npc) && npc.IsAttached() && !npc.IsQuest()
      && !npc.IsDeadNoStatPool() && !npc.IsIncapacitated() && !ScriptedPuppet.IsPlayerCompanion(npc)
      && (AAJPoliceAI.IsLawEnforcement(npc) || ArrayContains(this.acceptedOfficers, npc));
  }

  private final func TargetsPlayer(npc: ref<NPCPuppet>) -> Bool {
    if !this.IsOfficer(npc) || !IsDefined(npc.GetAIControllerComponent()) { return false; }
    return FromVariant<wref<GameObject>>(npc.GetAIControllerComponent().GetBehaviorArgument(n"CombatTarget")) == this.player;
  }

  private final func Live() -> Bool {
    if !IsDefined(this.player) || !this.player.IsAttached() || this.player.IsDeadNoStatPool()
      || this.Now() > this.pulseUntil { return false; }
    let bb = GameInstance.GetBlackboardSystem(this.player.GetGame()).GetLocalInstanced(this.player.GetEntityID(), GetAllBlackboardDefs().PlayerStateMachine);
    return IsDefined(bb) && bb.GetInt(GetAllBlackboardDefs().PlayerStateMachine.SceneTier) < 3
      && bb.GetInt(GetAllBlackboardDefs().PlayerStateMachine.HighLevel) <= 1
      && !VehicleComponent.IsMountedToVehicle(this.player.GetGame(), this.player);
  }

  private final func Cancel(lease: ref<AAJPoliceLease>) {
    if IsDefined(lease.officer) && IsDefined(lease.command) && IsDefined(lease.officer.GetAIControllerComponent()) {
      // Cancel by object, never cancel another mod's commands by command name.
      lease.officer.GetAIControllerComponent().CancelCommand(lease.command);
    }
    lease.command = null;
  }

  public final func Reset() {
    let i = 0;
    while i < ArraySize(this.leases) { this.Cancel(this.leases[i]); i += 1; }
    ArrayClear(this.leases);
    ArrayClear(this.acceptedOfficers);
    this.enabled = false;
    this.accepted = false;
    this.pulseUntil = -1.0;
    this.player = null;
    this.lastKnockdown = -100.0;
  }

  public final func Tick(player: ref<PlayerPuppet>, enabled: Bool, accepted: Bool, radius: Float, duration: Float, cooldown: Float) {
    let officers: array<ref<NPCPuppet>>;
    let lease: ref<AAJPoliceLease>;
    let names: array<CName>;
    let i: Int32;
    let j: Int32;
    let now = this.Now();
    if this.player != player { this.Reset(); }
    this.player = player;
    if accepted && !this.accepted {
      ArrayClear(this.acceptedOfficers);
      let registry = PreventionSystem.GetAgentRegistry(player.GetGame());
      if IsDefined(registry) {
        let agents = registry.GetNPCList();
        i = 0;
        while i < ArraySize(agents) {
          if IsDefined(agents[i].unit as NPCPuppet) { ArrayPush(this.acceptedOfficers, agents[i].unit as NPCPuppet); }
          i += 1;
        }
      }
    } else if !accepted { ArrayClear(this.acceptedOfficers); }
    this.enabled = enabled && this.KnockdownReady();
    this.accepted = accepted;
    this.pulseUntil = now + 0.75;
    if !this.Live() { this.Reset(); return; }
    if !this.enabled || accepted || player.GetPreventionSystem().GetHeatStageAsInt() == 0u {
      i = 0;
      while i < ArraySize(this.leases) { this.Cancel(this.leases[i]); i += 1; }
      ArrayClear(this.leases);
      return;
    }
    radius = ClampF(radius, 3.0, 15.0);
    duration = ClampF(duration, 1.0, 5.0);
    cooldown = ClampF(cooldown, 2.0, 20.0);
    i = ArraySize(this.leases) - 1;
    while i >= 0 {
      lease = this.leases[i];
      if !this.TargetsPlayer(lease.officer) || now >= lease.expires
        || Vector4.Distance(player.GetWorldPosition(), lease.officer.GetWorldPosition()) > radius {
        this.Cancel(lease);
      }
      if !IsDefined(lease.officer) || now >= lease.retryAt { ArrayErase(this.leases, i); }
      i -= 1;
    }
    // Do not initiate another attack while a real knockdown or its effect is active.
    if AAJArrestBridge.DownOrRecovering(player) {
      i = 0;
      while i < ArraySize(this.leases) { this.Cancel(this.leases[i]); i += 1; }
      return;
    }
    officers = AAJPoliceAI.Candidates(player, radius);
    i = 0;
    while i < ArraySize(officers) {
      if this.TargetsPlayer(officers[i]) && Equals(officers[i].GetNPCType(), gamedataNPCType.Human)
        && !VehicleComponent.IsMountedToVehicle(player.GetGame(), officers[i])
        && GameInstance.GetTargetingSystem(player.GetGame()).IsVisibleTarget(officers[i], player) {
        j = 0;
        while j < ArraySize(this.leases) && this.leases[j].officer != officers[i] { j += 1; }
        if j == ArraySize(this.leases)
          && !IsDefined(officers[i].GetAIControllerComponent().GetEnqueuedOrExecutingCommand(n"AIMeleeAttackCommand", true)) {
          lease = new AAJPoliceLease();
          lease.officer = officers[i];
          lease.expires = now + duration;
          lease.retryAt = now + duration + cooldown;
          lease.command = new AIMeleeAttackCommand();
          lease.command.targetOverridePuppetRef = CreateEntityReference("#player", names);
          lease.command.duration = duration;
          if officers[i].GetAIControllerComponent().SendCommand(lease.command) {
            this.commandsSent += 1;
          } else { lease.command = null; }
          ArrayPush(this.leases, lease);
        }
      }
      i += 1;
    }
  }

  public final func OwnsAttack(npc: ref<NPCPuppet>) -> Bool {
    if !this.enabled || !this.Live() || !this.TargetsPlayer(npc) || this.accepted { return false; }
    let i = 0;
    while i < ArraySize(this.leases) {
      if this.leases[i].officer == npc && IsDefined(this.leases[i].command) && this.Now() < this.leases[i].expires {
        let state = npc.GetAIControllerComponent().GetCommandState(this.leases[i].command);
        // Let the native command arbitrate against ordinary ranged behavior.
        // The short expiry/cooldown prevents a rejected command from disabling guns forever.
        return Equals(state, AICommandState.Executing) || Equals(state, AICommandState.Enqueued);
      }
      i += 1;
    }
    return false;
  }

  // A real police melee hit is evidence of an attack on V even when the vanilla
  // behavior tree never starts our optional command or clears CombatTarget first.
  private final func CanControlMelee(npc: ref<NPCPuppet>) -> Bool {
    return this.enabled && this.Live() && !this.accepted && this.IsOfficer(npc)
      && Equals(npc.GetNPCType(), gamedataNPCType.Human)
      && !VehicleComponent.IsMountedToVehicle(npc.GetGame(), npc)
      && this.player.GetPreventionSystem().GetHeatStageAsInt() > 0u;
  }

  public final func ProtectAccepted(npc: ref<NPCPuppet>, target: ref<GameObject>) -> Bool {
    return this.accepted && this.Live() && target == this.player && this.IsOfficer(npc)
      && GameInstance.GetQuestsSystem(this.player.GetGame()).GetFactStr("arrest_jail_v1_phase") == 3;
  }

  public final func BlockShot(context: ScriptExecutionContext, record: ref<AISubActionShootWithWeapon_Record>) -> Bool {
    let target: wref<GameObject>;
    let point: Vector4;
    let npc = ScriptExecutionContext.GetOwner(context) as NPCPuppet;
    if (!this.accepted && !this.enabled) || !this.Live() || !IsDefined(npc) { return false; }
    AIActionTarget.Get(context, record.Target(), false, target, point);
    return target == this.player && (this.ProtectAccepted(npc, target) || this.OwnsAttack(npc));
  }

  public final func ControlHit(hit: ref<gameHitEvent>) -> Bool {
    if (!this.accepted && !this.enabled) || !this.Live() { return false; }
    if !IsDefined(hit) || !IsDefined(hit.attackData) || !IsDefined(hit.attackComputed) { return false; }
    let npc = hit.attackData.GetInstigator() as NPCPuppet;
    if this.ProtectAccepted(npc, hit.target) {
      hit.attackComputed.SetAttackValue(0.0);
      return false;
    }
    if hit.target != this.player || !AttackData.IsMelee(hit.attackData.GetAttackType()) || !this.IsOfficer(npc) { return false; }
    this.policeMeleeHits += 1;
    if !this.CanControlMelee(npc) { this.lastHitReason = "control_disabled_or_ineligible"; return false; }
    if !this.KnockdownReady() { this.lastHitReason = "no_player_knockdown_record"; return false; }
    if AAJArrestBridge.DownOrRecovering(this.player) {
      hit.attackComputed.SetAttackValue(0.0);
      this.lastHitReason = "already_down_or_recovering";
      return false;
    }
    if hit.attackData.WasBlocked() || hit.attackData.WasDeflectedAny() { this.lastHitReason = "blocked_or_parried"; return false; }
    if hit.attackComputed.GetTotalAttackValue(gamedataStatPoolType.Health) <= 0.0 { this.lastHitReason = "no_damage"; return false; }
    if Vector4.Distance(npc.GetWorldPosition(), this.player.GetWorldPosition()) > 3.0 { this.lastHitReason = "outside_control_reach"; return false; }
    if this.Now() - this.lastKnockdown < 5.0 { this.lastHitReason = "control_cooldown"; return false; }
    // Only this validated control hit is nonlethal. Other damage sources are untouched.
    let health = GameInstance.GetStatPoolsSystem(this.player.GetGame()).GetStatPoolValue(Cast<StatsObjectID>(this.player.GetEntityID()), gamedataStatPoolType.Health, false);
    let damage = hit.attackComputed.GetTotalAttackValue(gamedataStatPoolType.Health);
    if damage > MaxF(0.0, health - 1.0) { hit.attackComputed.MultAttackValue(MaxF(0.0, health - 1.0) / damage); }
    this.lastKnockdown = this.Now();
    this.lastHitReason = "control_hit_confirmed";
    return true;
  }

  public final func ApplyControlHit(hit: ref<gameHitEvent>) {
    if !this.Live() { return; }
    StatusEffectHelper.ApplyStatusEffect(this.player, this.KnockdownEffect(), hit.attackData.GetInstigator().GetEntityID());
    this.knockdowns += 1;
  }

  public final func Diagnostic() -> String {
    let executing = 0;
    let queued = 0;
    let other = 0;
    let i = 0;
    let state: AICommandState;
    while i < ArraySize(this.leases) {
      if IsDefined(this.leases[i].officer) && IsDefined(this.leases[i].command) {
        state = this.leases[i].officer.GetAIControllerComponent().GetCommandState(this.leases[i].command);
        if Equals(state, AICommandState.Executing) { executing += 1; }
        else if Equals(state, AICommandState.Enqueued) { queued += 1; }
        else { other += 1; }
      }
      i += 1;
    }
    return s"enabled=\(this.enabled) live=\(this.Live()) effect=\(this.KnockdownEffect()) commandsSent=\(this.commandsSent) executing=\(executing) queued=\(queued) other=\(other) meleeHits=\(this.policeMeleeHits) lastHit=\(this.lastHitReason) knockdownRequests=\(this.knockdowns)";
  }
}

// Stop the accepted officer's whole damage pipeline, including post-hit status
// effects and reactions. This does not grant invulnerability against other sources.
@wrapMethod(DamageSystem)
private final func ProcessPipeline(hitEvent: ref<gameHitEvent>, cache: ref<CacheData>) {
  let service = AAJPoliceAI.Get();
  if IsDefined(service) && IsDefined(hitEvent) && IsDefined(hitEvent.attackData)
    && service.ProtectAccepted(hitEvent.attackData.GetInstigator() as NPCPuppet, hitEvent.target) { return; }
  wrappedMethod(hitEvent, cache);
}

@wrapMethod(AISubActionShootWithWeapon_Record_Implementation)
public final static func Update(context: ScriptExecutionContext, record: wref<AISubActionShootWithWeapon_Record>, const duration: Float) -> AIbehaviorUpdateOutcome {
  let service = AAJPoliceAI.Get();
  if IsDefined(service) && service.BlockShot(context, record) {
    AISubActionShootWithWeapon_Record_Implementation.Deactivate(context, record, duration, true);
    return AIbehaviorUpdateOutcome.FAILURE;
  }
  return wrappedMethod(context, record, duration);
}

@wrapMethod(DamageSystem)
private final func DealDamages(hitEvent: ref<gameHitEvent>) {
  let service = AAJPoliceAI.Get();
  let control = IsDefined(service) && service.ControlHit(hitEvent);
  wrappedMethod(hitEvent);
  if control { service.ApplyControlHit(hitEvent); }
}
