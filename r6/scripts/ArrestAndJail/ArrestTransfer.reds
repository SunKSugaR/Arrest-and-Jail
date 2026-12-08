// One instance per accepted arrest. Observations and timers restart on load.
public class AAJArrestTransfer extends IScriptable {
  public let facilityWait: Float;
  private let entrySeen: Bool;
  private let arrivalWait: Float;
  public let clearRequests: Int32;
  private let clearRetry: Float;

  public func RecordClear() {
    this.clearRequests += 1;
    this.clearRetry = 0.0;
  }

  public func Pursuit(heat: Int32, acceptedHeat: Int32, free: Bool, dt: Float, elapsed: Float, timeout: Float) -> String {
    if heat > acceptedHeat && !free { return "escalation"; }
    if heat == 0 { return "ready"; }
    if elapsed >= timeout { return "timeout"; }
    this.clearRetry += dt;
    if this.clearRetry >= 1.0 && this.clearRequests < 5 { return "clear"; }
    return "wait";
  }

  public static func ClearPursuit(player: ref<PlayerPuppet>) {
    let quests = GameInstance.GetQuestsSystem(player.GetGame());
    if quests.GetFact(n"arrest_jail_v1_phase") != 3 { return; }
    let request = new PreventionConsoleInstructionRequest();
    request.instruction = EPreventionSystemInstruction.Safe;
    request.heatStage = EPreventionHeatStage.Heat_0;
    player.GetPreventionSystem().QueueRequest(request);
  }

  public func Entry(ready: Bool, fixedWorld: Bool, staged: Bool, canStage: Bool, dt: Float) -> String {
    if !ready {
      this.entrySeen = false;
      if !staged && canStage {
        this.facilityWait = dt;
        return "stage";
      }
      this.facilityWait += dt;
      return "wait";
    }
    if fixedWorld && !this.entrySeen {
      this.entrySeen = true;
      return "observe";
    }
    return "enter";
  }

  public func EntryExpired(staged: Bool, timeout: Float) -> Bool {
    if staged { return this.facilityWait >= MaxF(30.0, timeout); }
    return this.facilityWait >= timeout;
  }

  public func Arrival(arrived: Bool, dt: Float, timeout: Float) -> String {
    this.arrivalWait += dt;
    if arrived { return "book"; }
    if this.arrivalWait >= timeout { return "rollback"; }
    return "wait";
  }

  public static func BelowLanding(dx: Float, dy: Float, dz: Float) -> Bool {
    return dz < -2.0 && dx * dx + dy * dy <= 16.0;
  }

  // Keep each movement request with its durable marker. Re-reading a marker
  // resumes observation without queuing a second teleport.
  public static func Stage(player: ref<PlayerPuppet>, approach: Vector4, yaw: Float) -> Bool {
    let quests = GameInstance.GetQuestsSystem(player.GetGame());
    if quests.GetFact(n"arrest_jail_v1_phase") != 3 || quests.GetFact(n"arrest_jail_v1_transferEntered") != 0 { return false; }
    if quests.GetFact(n"arrest_jail_v1_transferStaged") == 1 { return true; }
    quests.SetFact(n"arrest_jail_v1_transferStaged", 1);
    AAJArrestTransfer.Teleport(player, approach, yaw);
    return true;
  }

  public static func Enter(player: ref<PlayerPuppet>) -> Bool {
    let quests = GameInstance.GetQuestsSystem(player.GetGame());
    if quests.GetFact(n"arrest_jail_v1_phase") != 3 { return false; }
    if quests.GetFact(n"arrest_jail_v1_transferEntered") == 1 { return true; }
    let cell = AAJSavedPosition.Read(quests, "arrest_jail_v1_cell");
    if !IsDefined(cell) { return false; }
    quests.SetFact(n"arrest_jail_v1_transferEntered", 1);
    AAJArrestTransfer.TeleportSaved(player, cell);
    return true;
  }

  public static func ReturnToOrigin(player: ref<PlayerPuppet>) -> Bool {
    let quests = GameInstance.GetQuestsSystem(player.GetGame());
    if quests.GetFact(n"arrest_jail_v1_phase") != 3 { return false; }
    let origin = AAJSavedPosition.Read(quests, "arrest_jail_v1_arrestOrigin");
    if !IsDefined(origin) { return false; }
    AAJArrestTransfer.TeleportSaved(player, origin);
    return true;
  }

  public static func TeleportSaved(player: ref<PlayerPuppet>, saved: ref<AAJSavedPosition>) {
    let point = new Vector4(Cast<Float>(saved.x) / 1000.0, Cast<Float>(saved.y) / 1000.0, Cast<Float>(saved.z) / 1000.0, 1.0);
    AAJArrestTransfer.Teleport(player, point, Cast<Float>(saved.yaw) / 1000.0);
  }

  private static func Teleport(player: ref<PlayerPuppet>, point: Vector4, yaw: Float) {
    let rotation: EulerAngles;
    rotation.Yaw = yaw;
    GameInstance.GetTeleportationFacility(player.GetGame()).Teleport(player, point, rotation);
  }
}

// Lua supplies the configured destination and command timings. Read live heat
// and the saved acceptance marker before dispatching to the existing AI service.
public abstract class AAJPoliceEncounter {
  public static func Update(player: ref<PlayerPuppet>, bridge: ref<AAJPoliceAI>, wasActive: Bool, canPursue: Bool,
                            radius: Float, duration: Float, cooldown: Float, warning: Float) -> String {
    let quests = GameInstance.GetQuestsSystem(player.GetGame());
    let phase = quests.GetFact(n"arrest_jail_v1_phase");
    let heat = player.GetPreventionSystem().GetHeatStageAsInt();
    let accepted = phase == 3;
    let pursuit = phase == 0 && heat > 0u && canPursue;
    if !accepted && !pursuit {
      if IsDefined(bridge) {
        if phase == 0 && heat == 0u { bridge.EndEncounter(); }
        else { if wasActive { bridge.Reset(); } }
      }
      return "idle";
    }
    if !IsDefined(bridge) { return "missing"; }
    let unsupported = pursuit && !bridge.KnockdownReady();
    bridge.Tick(player, pursuit, accepted, radius, duration, cooldown, warning);
    if unsupported { return "unsupported"; }
    return "active";
  }
}
