// Read-only state probe: never force a player locomotion state.
public class AAJArrestBridge extends ScriptableService {
  private let clearReceived: Int32;
  private let clearBefore: Int32;
  private let clearAfter: Int32;
  private let clearLocked: Bool;
  private let clearChasing: Bool;
  private let noticeText: String;

  public final func RecordClear(system: ref<PreventionSystem>, before: Bool) {
    if before {
      this.clearReceived += 1;
      this.clearBefore = Cast<Int32>(system.GetHeatStageAsInt());
      this.clearLocked = system.IsSystemLocked();
      this.clearChasing = system.IsChasingPlayer();
    } else { this.clearAfter = Cast<Int32>(system.GetHeatStageAsInt()); }
  }

  public final func ClearDiagnostic() -> String {
    return s"received=\(this.clearReceived) before=\(this.clearBefore) after=\(this.clearAfter) locked=\(this.clearLocked) chasing=\(this.clearChasing)";
  }
  public final func ShowNotice(player: ref<PlayerPuppet>, message: String) {
    this.ShowNoticeFor(player, message, 5.0);
  }
  public final func ShowNoticeFor(player: ref<PlayerPuppet>, message: String, duration: Float) {
    if IsDefined(player) && player.IsAttached() {
      this.noticeText = message;
      PreventionSystem.ShowMessage(player.GetGame(), message, duration);
    }
  }
  public final func OwnsNotice(message: String) -> Bool {
    return NotEquals(message, "") && Equals(message, this.noticeText);
  }
  // CET cannot reliably select VehicleComponent's GameInstance overload.
  // Resolve it here with compile-time types; Lua passes just the player.
  public final func IsPlayerMounted(player: ref<PlayerPuppet>) -> Bool {
    if !IsDefined(player) { return true; }
    return VehicleComponent.IsMountedToVehicle(player.GetGame(), player);
  }

  public static func DownOrRecovering(player: ref<PlayerPuppet>) -> Bool {
    if !IsDefined(player) { return false; }
    return player.aajKnockdownActive
      || StatusEffectSystem.ObjectHasStatusEffectOfType(player, gamedataStatusEffectType.Knockdown)
      || StatusEffectSystem.ObjectHasStatusEffectOfType(player, gamedataStatusEffectType.VehicleKnockdown);
  }

  public final func IsKnockedDown(player: ref<PlayerPuppet>) -> Bool {
    if !IsDefined(player) || !player.IsAttached() || player.IsDeadNoStatPool() { return false; }
    let bb = GameInstance.GetBlackboardSystem(player.GetGame()).GetLocalInstanced(player.GetEntityID(), GetAllBlackboardDefs().PlayerStateMachine);
    return player.aajKnockdownActive || (IsDefined(bb) && bb.GetInt(GetAllBlackboardDefs().PlayerStateMachine.LocomotionDetailed) == EnumInt(gamePSMDetailedLocomotionStates.Knockdown));
  }

  public final func CanTransfer(player: ref<PlayerPuppet>) -> Bool {
    return !this.IsKnockedDown(player) && !AAJArrestBridge.DownOrRecovering(player);
  }

  public final func Diagnostic(player: ref<PlayerPuppet>, radius: Float) -> String {
    if !IsDefined(player) || !player.IsAttached() { return "player_unavailable"; }
    let bb = GameInstance.GetBlackboardSystem(player.GetGame()).GetLocalInstanced(player.GetEntityID(), GetAllBlackboardDefs().PlayerStateMachine);
    if !IsDefined(bb) { return "player_state_machine_unavailable"; }
    return s"down=\(this.IsKnockedDown(player)) event=\(player.aajKnockdownActive) entries=\(player.aajKnockdownEntries) locomotion=\(bb.GetInt(GetAllBlackboardDefs().PlayerStateMachine.LocomotionDetailed)) scene=\(bb.GetInt(GetAllBlackboardDefs().PlayerStateMachine.SceneTier)) high=\(bb.GetInt(GetAllBlackboardDefs().PlayerStateMachine.HighLevel)) recovering=\(AAJArrestBridge.DownOrRecovering(player)) officer=\(this.OfficerCheck(player, radius))";
  }

  public final func OfficerNearby(player: ref<PlayerPuppet>, radius: Float) -> Bool {
    return Equals(this.OfficerCheck(player, radius), "eligible");
  }

  public final func OfficerCheck(player: ref<PlayerPuppet>, radius: Float) -> String {
    let reason = "no_eligible_police_in_radius";
    if !IsDefined(player) || radius <= 0.0 || radius > 30.0 { return "invalid_query"; }
    let officers = AAJPoliceAI.Candidates(player, radius);
    let i = 0;
    while i < ArraySize(officers) {
      // Human arrest authority only until nonhuman prevention records are audited.
      if AAJPoliceAI.IsLawEnforcement(officers[i]) && !officers[i].IsQuest()
        && !ScriptedPuppet.IsPlayerCompanion(officers[i]) && Equals(officers[i].GetNPCType(), gamedataNPCType.Human)
        && !officers[i].IsDeadNoStatPool() && !officers[i].IsIncapacitated()
        && Vector4.Distance(player.GetWorldPosition(), officers[i].GetWorldPosition()) <= radius {
        if VehicleComponent.IsMountedToVehicle(player.GetGame(), officers[i]) {
          reason = "police_still_in_vehicle";
        } else if AAJPoliceAI.CanSeePlayer(officers[i], player) {
          return "eligible";
        } else { reason = "police_visibility_failed"; }
      }
      i += 1;
    }
    return reason;
  }
}

// Observe the existing public queued request. Do not bypass quest locks or
// replace the game's heat logic; other mods keep their wrapped handlers.
@wrapMethod(PreventionSystem)
protected final func OnPreventionConsoleInstructionRequest(request: ref<PreventionConsoleInstructionRequest>) {
  let bridge = GameInstance.GetScriptableServiceContainer().GetService(n"AAJArrestBridge") as AAJArrestBridge;
  let observe = IsDefined(bridge) && Equals(request.instruction, EPreventionSystemInstruction.Safe)
    && GameInstance.GetQuestsSystem(this.GetGame()).GetFactStr("arrest_jail_v1_phase") == 3;
  if observe { bridge.RecordClear(this, true); }
  wrappedMethod(request);
  if observe { bridge.RecordClear(this, false); }
}

@addField(PlayerPuppet)
public let aajKnockdownActive: Bool;
@addField(PlayerPuppet)
public let aajKnockdownEntries: Int32;

@wrapMethod(KnockdownEvents)
public func OnEnter(stateContext: ref<StateContext>, scriptInterface: ref<StateGameScriptInterface>) {
  wrappedMethod(stateContext, scriptInterface);
  let player = scriptInterface.executionOwner as PlayerPuppet;
  if IsDefined(player) { player.aajKnockdownActive = true; player.aajKnockdownEntries += 1; }
}

@wrapMethod(KnockdownEvents)
protected func CommonOnExit(stateContext: ref<StateContext>, scriptInterface: ref<StateGameScriptInterface>) {
  let player = scriptInterface.executionOwner as PlayerPuppet;
  if IsDefined(player) { player.aajKnockdownActive = false; }
  wrappedMethod(stateContext, scriptInterface);
}
