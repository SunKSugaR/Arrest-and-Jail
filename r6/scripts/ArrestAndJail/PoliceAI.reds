// Short-lived AAJ command ownership. Nothing here is persisted in saves.
public class AAJPoliceLease extends IScriptable {
  public let officer: wref<NPCPuppet>;
  public let command: ref<AICommand>;
  public let hold: ref<AIHoldPositionCommand>;
  public let warning: Bool;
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
  private let ticks: Int32;
  private let tickReason: String;
  private let candidateCount: Int32;
  private let eligibleCount: Int32;
  private let candidateReason: String;
  private let commandsRejected: Int32;
  private let shotsBlocked: Int32;
  private let pipelineHits: Int32;
  private let damageHits: Int32;
  private let lastAttacker: String;
  private let warningUsed: Bool;
  private let warningUntil: Float;
  private let warningReason: String;
  private let warningOrigin: Vector4;
  private let warningBlocks: Int32;
  private let aimCommands: Int32;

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
    let target = FromVariant<wref<GameObject>>(npc.GetAIControllerComponent().GetBehaviorArgument(n"CombatTarget"));
    return target == this.player || (!IsDefined(target) && npc.IsPrevention());
  }

  // TargetingSystem is player-oriented; NPC senses provide the NPC->player query.
  public static func CanSeePlayer(npc: ref<NPCPuppet>, player: ref<PlayerPuppet>) -> Bool {
    if !IsDefined(npc) || !IsDefined(player) { return false; }
    let senses = npc.GetSenses();
    return (IsDefined(senses) && senses.IsAgentVisible(player))
      || GameInstance.GetTargetingSystem(player.GetGame()).IsVisibleTarget(player, npc);
  }

  public final func WarningActive() -> Bool {
    return this.enabled && !this.accepted && this.Live() && this.Now() < this.warningUntil
      && Vector4.Distance(this.warningOrigin, this.player.GetWorldPosition()) <= 6.0;
  }

  public final func EndEncounter() {
    this.Reset();
    this.warningUsed = false;
    this.warningReason = "new_encounter";
  }

  private final func EndWarning(reason: String) {
    this.warningUntil = -1.0;
    this.warningReason = reason;
    if IsDefined(this.player) { this.player.UnregisterInputListener(this); }
    let i = 0;
    while i < ArraySize(this.leases) {
      if this.leases[i].warning { this.Cancel(this.leases[i]); this.leases[i].retryAt = 0.0; }
      i += 1;
    }
  }

  protected cb func OnAction(action: ListenerAction, consumer: ListenerActionConsumer) -> Bool {
    let name = ListenerAction.GetName(action);
    if this.WarningActive() && ListenerAction.IsButtonJustPressed(action)
      && (Equals(name, n"RangedAttack") || Equals(name, n"MeleeAttack")
        || Equals(name, n"MeleeLightAttack") || Equals(name, n"MeleeStrongAttack")
        || Equals(name, n"QuickMelee") || Equals(name, n"UseCombatGadget")) {
      this.EndWarning("player_attack_input");
    }
    return false; // Observe input; never consume or disable the player's controls.
  }

  public final func ProtectWarning(npc: ref<NPCPuppet>, target: ref<GameObject>) -> Bool {
    if target == this.player && this.WarningActive() && this.IsOfficer(npc)
      && Equals(npc.GetNPCType(), gamedataNPCType.Human)
      && !VehicleComponent.IsMountedToVehicle(npc.GetGame(), npc)
      && Vector4.Distance(npc.GetWorldPosition(), this.player.GetWorldPosition()) <= 20.0 {
      this.warningBlocks += 1;
      return true;
    }
    return false;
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
    if IsDefined(lease.officer) && IsDefined(lease.officer.GetAIControllerComponent()) {
      // Cancel by object, never cancel another mod's commands by command name.
      if IsDefined(lease.command) { lease.officer.GetAIControllerComponent().CancelCommand(lease.command); }
      if IsDefined(lease.hold) { lease.officer.GetAIControllerComponent().CancelCommand(lease.hold); }
    }
    lease.command = null;
    lease.hold = null;
  }

  public final func Reset() {
    if IsDefined(this.player) { this.player.UnregisterInputListener(this); }
    this.warningUntil = -1.0;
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

  public final func Tick(player: ref<PlayerPuppet>, enabled: Bool, accepted: Bool, radius: Float, duration: Float, cooldown: Float, warningSeconds: Float) {
    let officers: array<ref<NPCPuppet>>;
    let lease: ref<AAJPoliceLease>;
    let names: array<CName>;
    let i: Int32;
    let j: Int32;
    let now = this.Now();
    this.ticks += 1;
    this.tickReason = "entered";
    this.candidateCount = 0;
    this.eligibleCount = 0;
    this.candidateReason = "not_scanned";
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
    if !this.Live() { this.tickReason = "player_not_live"; this.Reset(); return; }
    if !this.enabled || accepted || player.GetPreventionSystem().GetHeatStageAsInt() == 0u {
      if accepted && this.warningUntil > 0.0 { this.EndWarning("arrest_accepted"); }
      this.tickReason = "disabled_accepted_or_no_heat";
      i = 0;
      while i < ArraySize(this.leases) { this.Cancel(this.leases[i]); i += 1; }
      ArrayClear(this.leases);
      return;
    }
    radius = ClampF(radius, 3.0, 20.0);
    duration = ClampF(duration, 1.0, 5.0);
    cooldown = ClampF(cooldown, 2.0, 20.0);
    if this.warningUsed && this.warningUntil > 0.0 && !this.WarningActive() {
      this.EndWarning("expired_or_moved_away");
    }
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
      this.tickReason = "player_down_or_recovering";
      i = 0;
      while i < ArraySize(this.leases) { this.Cancel(this.leases[i]); i += 1; }
      return;
    }
    officers = AAJPoliceAI.Candidates(player, radius);
    // One warning window per pursuit, triggered by a visible armed officer.
    // Do not renew it by opening menus, toggling settings, or moving in/out of range.
    if !this.warningUsed && warningSeconds > 0.0 {
      i = 0;
      while i < ArraySize(officers) {
        if this.TargetsPlayer(officers[i]) && Equals(officers[i].GetNPCType(), gamedataNPCType.Human)
          && !VehicleComponent.IsMountedToVehicle(player.GetGame(), officers[i])
          && AAJPoliceAI.CanSeePlayer(officers[i], player) {
          let weapon = GameObject.GetActiveWeapon(officers[i]);
          if IsDefined(weapon) && weapon.IsRanged() {
            this.warningUsed = true;
            this.warningUntil = now + ClampF(warningSeconds, 2.0, 15.0);
            this.warningOrigin = player.GetWorldPosition();
            this.warningReason = "offered";
            player.RegisterInputListener(this);
            j = 0;
            while j < ArraySize(this.leases) { this.Cancel(this.leases[j]); j += 1; }
            ArrayClear(this.leases);
            let noticeBridge = GameInstance.GetScriptableServiceContainer().GetService(n"AAJArrestBridge") as AAJArrestBridge;
            if IsDefined(noticeBridge) {
              noticeBridge.ShowNoticeFor(player, GetLocalizedTextByKey(n"AAJ-UI-242"), ClampF(warningSeconds, 2.0, 15.0));
            }
            break;
          }
        }
        i += 1;
      }
    }
    this.tickReason = "scan_complete";
    this.candidateCount = ArraySize(officers);
    this.candidateReason = "no_candidates";
    i = 0;
    while i < ArraySize(officers) {
      if !this.IsOfficer(officers[i]) { this.candidateReason = "not_eligible_officer"; }
      else if !this.TargetsPlayer(officers[i]) { this.candidateReason = "combat_target_not_player"; }
      else if NotEquals(officers[i].GetNPCType(), gamedataNPCType.Human) { this.candidateReason = "nonhuman"; }
      else if VehicleComponent.IsMountedToVehicle(player.GetGame(), officers[i]) { this.candidateReason = "mounted"; }
      else if !AAJPoliceAI.CanSeePlayer(officers[i], player) { this.candidateReason = "not_visible"; }
      else {
        this.eligibleCount += 1;
        this.candidateReason = "eligible_existing_command_or_cooldown";
        j = 0;
        while j < ArraySize(this.leases) && this.leases[j].officer != officers[i] { j += 1; }
        if j == ArraySize(this.leases) && (this.WarningActive()
          || (Vector4.Distance(player.GetWorldPosition(), officers[i].GetWorldPosition()) <= 12.0
            && !IsDefined(officers[i].GetAIControllerComponent().GetEnqueuedOrExecutingCommand(n"AIMeleeAttackCommand", true)))) {
          lease = new AAJPoliceLease();
          lease.officer = officers[i];
          lease.expires = now + duration;
          lease.retryAt = now + duration + cooldown;
          if this.WarningActive() {
            lease.warning = true;
            lease.expires = this.warningUntil;
            lease.retryAt = this.warningUntil;
            lease.hold = new AIHoldPositionCommand();
            lease.hold.duration = this.warningUntil - now;
            let currentWeapon = GameObject.GetActiveWeapon(officers[i]);
            if IsDefined(currentWeapon) && currentWeapon.IsRanged() {
              officers[i].GetAIControllerComponent().SendCommand(lease.hold);
              let aim = new AIAimAtTargetCommand();
              aim.targetOverridePuppetRef = CreateEntityReference("#player", names);
              aim.duration = this.warningUntil - now;
              aim.immediately = true;
              lease.command = aim;
            } else {
              lease.command = lease.hold;
              lease.hold = null;
            }
          } else {
            let melee = new AIMeleeAttackCommand();
            melee.targetOverridePuppetRef = CreateEntityReference("#player", names);
            melee.duration = duration;
            melee.immediately = true;
            lease.command = melee;
          }
          if officers[i].GetAIControllerComponent().SendCommand(lease.command) {
            this.commandsSent += 1;
            if IsDefined(lease.command as AIAimAtTargetCommand) { this.aimCommands += 1; }
            this.candidateReason = "command_sent";
          } else {
            this.commandsRejected += 1;
            this.candidateReason = "command_rejected";
            lease.command = null;
          }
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
    if target == this.player && (this.ProtectAccepted(npc, target) || this.ProtectWarning(npc, target) || this.OwnsAttack(npc)) {
      this.shotsBlocked += 1;
      return true;
    }
    return false;
  }

  // Observe wrapper entry even if CET never calls Tick or the service has expired.
  // These counters do not change damage or confer police authority.
  public final func ObserveHit(hit: ref<gameHitEvent>, pipeline: Bool) {
    if IsDefined(hit) && IsDefined(hit.attackData) && hit.attackData.GetInstigator() == this.player
      && hit.target != this.player && this.WarningActive() { this.EndWarning("player_attack_hit"); }
    if !IsDefined(hit) || !IsDefined(hit.target as PlayerPuppet) { return; }
    if pipeline { this.pipelineHits += 1; } else { this.damageHits += 1; }
    if !IsDefined(hit.attackData) { this.lastAttacker = "missing_attack_data"; return; }
    let npc = hit.attackData.GetInstigator() as NPCPuppet;
    if !IsDefined(npc) { this.lastAttacker = s"non_npc type=\(hit.attackData.GetAttackType())"; return; }
    this.lastAttacker = s"record=\(npc.GetRecordID()) type=\(hit.attackData.GetAttackType()) police=\(AAJPoliceAI.IsLawEnforcement(npc)) quest=\(npc.IsQuest()) npcType=\(npc.GetNPCType()) mounted=\(VehicleComponent.IsMountedToVehicle(npc.GetGame(), npc))";
  }

  public final func ControlHit(hit: ref<gameHitEvent>) -> Bool {
    if !IsDefined(hit) || !IsDefined(hit.target as PlayerPuppet) { return false; }
    if !this.accepted && !this.enabled { this.lastHitReason = "service_disabled"; return false; }
    if !this.Live() { this.lastHitReason = "service_not_live"; return false; }
    if !IsDefined(hit.attackData) || !IsDefined(hit.attackComputed) { this.lastHitReason = "missing_attack_data"; return false; }
    let npc = hit.attackData.GetInstigator() as NPCPuppet;
    if this.ProtectAccepted(npc, hit.target) || this.ProtectWarning(npc, hit.target) {
      hit.attackComputed.SetAttackValue(0.0);
      this.lastHitReason = "accepted_or_warning_protection";
      return false;
    }
    if hit.target != this.player { this.lastHitReason = "different_player"; return false; }
    if !this.IsOfficer(npc) { this.lastHitReason = "not_eligible_officer"; return false; }
    if !AttackData.IsMelee(hit.attackData.GetAttackType()) { this.lastHitReason = "not_melee"; return false; }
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
    return s"build=0.8.1 enabled=\(this.enabled) live=\(this.Live()) effect=\(this.KnockdownEffect()) ticks=\(this.ticks) tickReason=\(this.tickReason) candidates=\(this.candidateCount) eligible=\(this.eligibleCount) lastCandidate=\(this.candidateReason) commandsSent=\(this.commandsSent) commandsRejected=\(this.commandsRejected) executing=\(executing) queued=\(queued) other=\(other) shotsBlocked=\(this.shotsBlocked) pipelineHits=\(this.pipelineHits) damageHits=\(this.damageHits) attacker=[\(this.lastAttacker)] meleeHits=\(this.policeMeleeHits) lastHit=\(this.lastHitReason) knockdownRequests=\(this.knockdowns) warning=\(this.WarningActive()) warningReason=\(this.warningReason) aimCommands=\(this.aimCommands) warningBlocks=\(this.warningBlocks)";
  }
}

// Stop the accepted officer's whole damage pipeline, including post-hit status
// effects and reactions. This does not grant invulnerability against other sources.
@wrapMethod(DamageSystem)
private final func ProcessPipeline(hitEvent: ref<gameHitEvent>, cache: ref<CacheData>) {
  let service = AAJPoliceAI.Get();
  if IsDefined(service) { service.ObserveHit(hitEvent, true); }
  if IsDefined(service) && IsDefined(hitEvent) && IsDefined(hitEvent.attackData)
    && (service.ProtectAccepted(hitEvent.attackData.GetInstigator() as NPCPuppet, hitEvent.target)
      || service.ProtectWarning(hitEvent.attackData.GetInstigator() as NPCPuppet, hitEvent.target)) { return; }
  wrappedMethod(hitEvent, cache);
}

// Activate queues the first shot before Update. Intercept both entry points.
@addField(NPCPuppet)
public let aajPausedShots: array<TweakDBID>;

@wrapMethod(AISubActionShootWithWeapon_Record_Implementation)
public final static func Activate(context: ScriptExecutionContext, record: wref<AISubActionShootWithWeapon_Record>) {
  let service = AAJPoliceAI.Get();
  let npc = ScriptExecutionContext.GetOwner(context) as NPCPuppet;
  if IsDefined(npc) && IsDefined(service) && service.BlockShot(context, record) {
    if !ArrayContains(npc.aajPausedShots, record.GetID()) { ArrayPush(npc.aajPausedShots, record.GetID()); }
    return;
  }
  if IsDefined(npc) { ArrayRemove(npc.aajPausedShots, record.GetID()); }
  wrappedMethod(context, record);
}

@wrapMethod(AISubActionShootWithWeapon_Record_Implementation)
public final static func Update(context: ScriptExecutionContext, record: wref<AISubActionShootWithWeapon_Record>, const duration: Float) -> AIbehaviorUpdateOutcome {
  let service = AAJPoliceAI.Get();
  let npc = ScriptExecutionContext.GetOwner(context) as NPCPuppet;
  if IsDefined(npc) && IsDefined(service) && service.BlockShot(context, record) {
    if !ArrayContains(npc.aajPausedShots, record.GetID()) {
      // Stop an already active burst once, never on every animation update.
      AISubActionShootWithWeapon_Record_Implementation.Deactivate(context, record, duration, true);
      ArrayPush(npc.aajPausedShots, record.GetID());
    }
    return AIbehaviorUpdateOutcome.IN_PROGRESS;
  }
  if IsDefined(npc) && ArrayContains(npc.aajPausedShots, record.GetID()) {
    ArrayRemove(npc.aajPausedShots, record.GetID());
    // Activate may have been suppressed; initialize weapon state before resuming.
    AISubActionShootWithWeapon_Record_Implementation.Activate(context, record);
  }
  return wrappedMethod(context, record, duration);
}

@wrapMethod(AISubActionShootWithWeapon_Record_Implementation)
public final static func Deactivate(context: ScriptExecutionContext, record: wref<AISubActionShootWithWeapon_Record>, const duration: Float, interrupted: Bool) {
  let npc = ScriptExecutionContext.GetOwner(context) as NPCPuppet;
  if IsDefined(npc) { ArrayRemove(npc.aajPausedShots, record.GetID()); }
  wrappedMethod(context, record, duration, interrupted);
}

@wrapMethod(DamageSystem)
private final func DealDamages(hitEvent: ref<gameHitEvent>) {
  let service = AAJPoliceAI.Get();
  if IsDefined(service) { service.ObserveHit(hitEvent, false); }
  let control = IsDefined(service) && service.ControlHit(hitEvent);
  wrappedMethod(hitEvent);
  if control { service.ApplyControlHit(hitEvent); }
}
