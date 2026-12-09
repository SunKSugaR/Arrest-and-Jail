// Movement samples belong to the attached player. The escaped room belongs to the save.
public class AAJConfinement extends IScriptable {
  private let previous: Vector4;
  private let sampled: Bool;
  private let heatRetry: Float;
  private let returnOrigin: ref<AAJSavedPosition>;

  public func PauseObservation() {
    this.sampled = false;
  }

  // The doorway is evaluated in the authored cell's local coordinate system.
  public static func CrossedExit(origin: ref<AAJSavedPosition>, before: Vector4, after: Vector4, boundary: Float) -> Bool {
    let angle = Deg2Rad(Cast<Float>(origin.yaw) / 1000.0);
    let c = CosF(angle);
    let s = SinF(angle);
    let x = before.X - Cast<Float>(origin.x) / 1000.0;
    let y = before.Y - Cast<Float>(origin.y) / 1000.0;
    let startY = y * c - x * s;
    let dx = after.X - before.X;
    let dy = after.Y - before.Y;
    let dz = after.Z - before.Z;
    let travelY = dy * c - dx * s;
    if startY <= boundary || startY + travelY > boundary || dx * dx + dy * dy + dz * dz > 16.0 { return false; }
    let t = (boundary - startY) / travelY;
    let crossingX = x * c + y * s + (dx * c + dy * s) * t;
    let crossingZ = before.Z - Cast<Float>(origin.z) / 1000.0 + dz * t;
    return AbsF(crossingX) <= 1.25 && AbsF(crossingZ) < 1.5;
  }

  public func Observe(player: ref<PlayerPuppet>, radius: Float, doorOpen: Bool, boundary: Float) -> Int32 {
    let quests = GameInstance.GetQuestsSystem(player.GetGame());
    if quests.GetFact(n"arrest_jail_v1_phase") != 1 { this.PauseObservation(); return 0; }
    let cell = AAJSavedPosition.Read(quests, "arrest_jail_v1_cell");
    if !AAJSavedPosition.Valid(cell) { this.PauseObservation(); return -1; }
    let position = player.GetWorldPosition();
    let facility = quests.GetFact(n"arrest_jail_v1_facilityId");
    let eligible = (facility == 1 || facility == 2) && quests.GetFact(n"arrest_jail_v1_profileId") == facility
      && quests.GetFact(n"arrest_jail_v1_prisonMode") == 1 && quests.GetFact(n"arrest_jail_v1_blindfolded") != 1
      && quests.GetFact(n"arrest_jail_v1_remaining") > 0;
    if eligible && this.sampled && doorOpen && quests.GetFact(n"arrest_jail_v1_breached") == 1 {
      let origin = AAJSavedPosition.Read(quests, "arrest_jail_v1_roomOrigin");
      if AAJSavedPosition.Valid(origin) && AAJConfinement.CrossedExit(origin, this.previous, position, boundary) {
        if facility == 1 {
          this.returnOrigin = origin;
          AAJSavedPosition.Write(quests, "arrest_jail_v1_escapeRoom", origin);
        }
        if facility == 2 && quests.GetFact(n"aaj_cuff_unlocked") != 1 && AAJHandcuffEquipment.IsEquipped(player) {
          // Carry the worn pair into free roam before ending the sentence lease.
          quests.SetFact(n"aaj_cuff_manual", 1);
        }
        quests.SetFact(n"arrest_jail_v1_escapeCase", facility * 2);
        AAJSentenceSnapshot.Clear(quests);
        this.previous = position;
        return facility;
      }
    }
    this.sampled = eligible;
    this.previous = position;
    let jail = new Vector4(Cast<Float>(cell.x) / 1000.0, Cast<Float>(cell.y) / 1000.0, Cast<Float>(cell.z) / 1000.0, 1.0);
    if Vector4.Distance(position, jail) > radius {
      this.PauseObservation();
      AAJArrestTransfer.TeleportSaved(player, cell);
    }
    return 0;
  }

  public func ReturnedToCell(quests: ref<QuestsSystem>, position: Vector4) -> Bool {
    if !IsDefined(this.returnOrigin) {
      this.returnOrigin = AAJSavedPosition.Read(quests, "arrest_jail_v1_escapeRoom");
      // Older escapes retained the last sentence placement until the next arrest.
      if !IsDefined(this.returnOrigin) && quests.GetFact(n"arrest_jail_v1_facilityId") == 1 {
        this.returnOrigin = AAJSavedPosition.Read(quests, "arrest_jail_v1_roomOrigin");
        AAJSavedPosition.Write(quests, "arrest_jail_v1_escapeRoom", this.returnOrigin);
      }
    }
    // Reverse the segment to test inward travel through the ordinary door itself.
    let crossed = this.sampled && AAJSavedPosition.Valid(this.returnOrigin)
      && AAJConfinement.CrossedExit(this.returnOrigin, position, this.previous, -2.67);
    this.previous = position;
    this.sampled = true;
    return crossed;
  }

  public func Pursue(player: ref<PlayerPuppet>, dt: Float) {
    let quests = GameInstance.GetQuestsSystem(player.GetGame());
    if quests.GetFact(n"arrest_jail_v1_phase") != 0 { return; }
    let escapeCase = quests.GetFact(n"arrest_jail_v1_escapeCase");
    if escapeCase != 2 && escapeCase != 4 { return; }
    let target = escapeCase + 1;
    let prevention = player.GetPreventionSystem();
    if Cast<Int32>(prevention.GetHeatStageAsInt()) >= target {
      quests.SetFact(n"arrest_jail_v1_escapeCase", escapeCase - 1);
      this.heatRetry = 0.0;
      return;
    }
    this.heatRetry = MaxF(0.0, this.heatRetry - dt);
    if this.heatRetry > 0.0 || !prevention.IsSystemEnabled() { return; }
    let request = new PreventionConsoleInstructionRequest();
    request.instruction = EPreventionSystemInstruction.Active;
    request.heatStage = EPreventionHeatStage.Heat_3;
    if target == 5 { request.heatStage = EPreventionHeatStage.Heat_5; }
    prevention.QueueRequest(request);
    this.heatRetry = 2.0;
  }

  // Zero uses the configured heat profile. Negative waits for special admission.
  public static func RecaptureRank(escapeCase: Int32, stars: Int32) -> Int32 {
    if escapeCase >= 3 { return -1; }
    if escapeCase == 0 || stars < 1 || stars > 4 { return 0; }
    return Max(3, stars);
  }

  public static func EmergencyRelease(player: ref<PlayerPuppet>, custody: ref<AAJCustodySystem>) -> Bool {
    let quests = GameInstance.GetQuestsSystem(player.GetGame());
    let escapeCase = quests.GetFact(n"arrest_jail_v1_escapeCase");
    if quests.GetFact(n"arrest_jail_v1_phase") != 0 || escapeCase <= 0 { return false; }
    if escapeCase >= 3 && (!IsDefined(custody) || !custody.StartGearReturn(player)) {
      quests.SetFact(n"arrest_jail_v1_gearRecovery", 1);
    }
    quests.SetFact(n"arrest_jail_v1_escapeCase", 0);
    return true;
  }
}
