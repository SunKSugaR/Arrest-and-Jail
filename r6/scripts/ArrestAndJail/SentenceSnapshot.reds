// Exact signed thousandths at the CET boundary avoid an intermediate 32-bit float.
public class AAJSavedPosition extends IScriptable {
  public let x: Int32;
  public let y: Int32;
  public let z: Int32;
  public let yaw: Int32;

  // Same world-coordinate and yaw limits as Core.validPosition, in thousandths.
  private static func InBounds(value: Int32) -> Bool {
    return value >= -1000000000 && value <= 1000000000;
  }

  public static func Valid(point: ref<AAJSavedPosition>) -> Bool {
    return IsDefined(point) && AAJSavedPosition.InBounds(point.x) && AAJSavedPosition.InBounds(point.y)
      && AAJSavedPosition.InBounds(point.z) && AAJSavedPosition.InBounds(point.yaw);
  }

  public static func Read(quests: ref<QuestsSystem>, prefix: String) -> ref<AAJSavedPosition> {
    if quests.GetFactStr(prefix + "_valid") != 1 { return null; }
    let point = new AAJSavedPosition();
    point.x = quests.GetFactStr(prefix + "_x");
    point.y = quests.GetFactStr(prefix + "_y");
    point.z = quests.GetFactStr(prefix + "_z");
    point.yaw = quests.GetFactStr(prefix + "_yaw");
    return point;
  }

  public static func Write(quests: ref<QuestsSystem>, prefix: String, point: ref<AAJSavedPosition>) {
    if !IsDefined(point) { return; }
    quests.SetFactStr(prefix + "_valid", 0);
    quests.SetFactStr(prefix + "_x", point.x);
    quests.SetFactStr(prefix + "_y", point.y);
    quests.SetFactStr(prefix + "_z", point.z);
    quests.SetFactStr(prefix + "_yaw", point.yaw);
    quests.SetFactStr(prefix + "_valid", 1);
  }
}

public class AAJSentenceSnapshot extends IScriptable {
  public let phase: Int32;
  public let escapeCase: Int32;
  public let hasEscapeCase: Bool;
  public let gearRecovery: Int32;
  public let remaining: Int32;
  public let releaseTime: Int32;
  public let stars: Int32;
  public let fine: Int32;
  public let paid: Int32;
  public let emergency: Int32;
  public let prisonMode: Int32;
  public let schema: Int32;
  public let profileId: Int32;
  public let facilityId: Int32;
  public let custodyPolicy: Int32;
  public let restraintPolicy: Int32;
  public let sentenceSeconds: Int32;
  public let sentenceHours: Int32;
  public let automatic: Int32;
  public let testFree: Int32;
  public let releaseArrived: Int32;
  public let transferStaged: Int32;
  public let transferEntered: Int32;
  public let breached: Int32;
  public let blindfolded: Int32;
  public let gearCollected: Int32;
  public let jail: ref<AAJSavedPosition>;
  public let release: ref<AAJSavedPosition>;
  public let origin: ref<AAJSavedPosition>;
  public let roomOrigin: ref<AAJSavedPosition>;
  public let bed: ref<AAJSavedPosition>;
  public let gate: ref<AAJSavedPosition>;
  public let returnPoint: ref<AAJSavedPosition>;

  public static func Read(quests: ref<QuestsSystem>) -> ref<AAJSentenceSnapshot> {
    let state = new AAJSentenceSnapshot();
    state.phase = quests.GetFact(n"arrest_jail_v1_phase");
    state.escapeCase = quests.GetFact(n"arrest_jail_v1_escapeCase");
    state.hasEscapeCase = true;
    state.gearRecovery = quests.GetFact(n"arrest_jail_v1_gearRecovery");
    if state.phase == 0 { return state; }
    state.remaining = quests.GetFact(n"arrest_jail_v1_remaining");
    state.releaseTime = quests.GetFact(n"arrest_jail_v1_releaseTime");
    state.stars = quests.GetFact(n"arrest_jail_v1_stars");
    state.fine = quests.GetFact(n"arrest_jail_v1_fine");
    state.paid = quests.GetFact(n"arrest_jail_v1_paid");
    state.emergency = quests.GetFact(n"arrest_jail_v1_emergency");
    state.prisonMode = quests.GetFact(n"arrest_jail_v1_prisonMode");
    state.schema = quests.GetFact(n"arrest_jail_v1_schema");
    state.profileId = quests.GetFact(n"arrest_jail_v1_profileId");
    state.facilityId = quests.GetFact(n"arrest_jail_v1_facilityId");
    state.custodyPolicy = quests.GetFact(n"arrest_jail_v1_custodyPolicy");
    state.restraintPolicy = quests.GetFact(n"arrest_jail_v1_restraintPolicy");
    state.sentenceSeconds = quests.GetFact(n"arrest_jail_v1_sentenceSeconds");
    state.sentenceHours = quests.GetFact(n"arrest_jail_v1_sentenceHours");
    state.automatic = quests.GetFact(n"arrest_jail_v1_automatic");
    state.testFree = quests.GetFact(n"arrest_jail_v1_testFree");
    state.releaseArrived = quests.GetFact(n"arrest_jail_v1_releaseArrived");
    state.transferStaged = quests.GetFact(n"arrest_jail_v1_transferStaged");
    state.transferEntered = quests.GetFact(n"arrest_jail_v1_transferEntered");
    state.breached = quests.GetFact(n"arrest_jail_v1_breached");
    state.blindfolded = quests.GetFact(n"arrest_jail_v1_blindfolded");
    state.gearCollected = quests.GetFact(n"arrest_jail_v1_gearCollected");
    state.jail = AAJSavedPosition.Read(quests, "arrest_jail_v1_cell");
    state.release = AAJSavedPosition.Read(quests, "arrest_jail_v1_exit");
    if state.phase == 3 {
      state.origin = AAJSavedPosition.Read(quests, "arrest_jail_v1_arrestOrigin");
    }
    if state.prisonMode == 1 {
      state.roomOrigin = AAJSavedPosition.Read(quests, "arrest_jail_v1_roomOrigin");
      state.bed = AAJSavedPosition.Read(quests, "arrest_jail_v1_bed");
      state.gate = AAJSavedPosition.Read(quests, "arrest_jail_v1_gate");
      state.returnPoint = AAJSavedPosition.Read(quests, "arrest_jail_v1_returnPoint");
    }
    return state;
  }

  private func Stage(quests: ref<QuestsSystem>) {
    if this.hasEscapeCase {
      quests.SetFact(n"arrest_jail_v1_escapeCase", this.escapeCase);
    }
    if this.phase == 0 || this.phase == 3 {
      quests.SetFact(n"aaj_cuff_unlocked", 0);
    }
    quests.SetFact(n"arrest_jail_v1_remaining", this.remaining);
    quests.SetFact(n"arrest_jail_v1_releaseTime", this.releaseTime);
    quests.SetFact(n"arrest_jail_v1_stars", this.stars);
    quests.SetFact(n"arrest_jail_v1_fine", this.fine);
    quests.SetFact(n"arrest_jail_v1_paid", this.paid);
    quests.SetFact(n"arrest_jail_v1_emergency", this.emergency);
    quests.SetFact(n"arrest_jail_v1_prisonMode", this.prisonMode);
    quests.SetFact(n"arrest_jail_v1_schema", this.schema);
    quests.SetFact(n"arrest_jail_v1_profileId", this.profileId);
    quests.SetFact(n"arrest_jail_v1_facilityId", this.facilityId);
    quests.SetFact(n"arrest_jail_v1_custodyPolicy", this.custodyPolicy);
    quests.SetFact(n"arrest_jail_v1_restraintPolicy", this.restraintPolicy);
    quests.SetFact(n"arrest_jail_v1_sentenceSeconds", this.sentenceSeconds);
    quests.SetFact(n"arrest_jail_v1_sentenceHours", this.sentenceHours);
    quests.SetFact(n"arrest_jail_v1_automatic", this.automatic);
    quests.SetFact(n"arrest_jail_v1_testFree", this.testFree);
    quests.SetFact(n"arrest_jail_v1_releaseArrived", this.releaseArrived);
    quests.SetFact(n"arrest_jail_v1_transferStaged", this.transferStaged);
    quests.SetFact(n"arrest_jail_v1_transferEntered", this.transferEntered);
    quests.SetFact(n"arrest_jail_v1_breached", this.breached);
    quests.SetFact(n"arrest_jail_v1_blindfolded", this.blindfolded);
    quests.SetFact(n"arrest_jail_v1_gearCollected", this.gearCollected);
    AAJSavedPosition.Write(quests, "arrest_jail_v1_cell", this.jail);
    AAJSavedPosition.Write(quests, "arrest_jail_v1_exit", this.release);
    AAJSavedPosition.Write(quests, "arrest_jail_v1_arrestOrigin", this.origin);
    if this.prisonMode == 1 {
      AAJSavedPosition.Write(quests, "arrest_jail_v1_roomOrigin", this.roomOrigin);
      AAJSavedPosition.Write(quests, "arrest_jail_v1_bed", this.bed);
      AAJSavedPosition.Write(quests, "arrest_jail_v1_gate", this.gate);
      AAJSavedPosition.Write(quests, "arrest_jail_v1_returnPoint", this.returnPoint);
    }
  }

  public func Save(quests: ref<QuestsSystem>) -> Bool {
    if !IsDefined(this.release) { return false; }
    this.Stage(quests);
    quests.SetFact(n"arrest_jail_v1_phase", this.phase);
    return true;
  }

  public func Book(player: ref<PlayerPuppet>, free: Bool) -> Int32 {
    let quests = GameInstance.GetQuestsSystem(player.GetGame());
    if quests.GetFact(n"arrest_jail_v1_phase") != 3 { return -2; }
    if this.phase != 1 || !IsDefined(this.release) { return -1; }
    // Keep the fugitive case until the wallet and admission commit together.
    this.hasEscapeCase = false;
    let escapeCase = quests.GetFact(n"arrest_jail_v1_escapeCase");
    this.blindfolded = 0;
    if (escapeCase == 1 || escapeCase == 2) && this.facilityId == 2 { this.blindfolded = 1; }
    this.Stage(quests);
    return AAJDebtPayment.CommitBooking(player, free);
  }

  public static func SetRemaining(quests: ref<QuestsSystem>, remaining: Int32) {
    quests.SetFact(n"arrest_jail_v1_remaining", remaining);
  }

  public static func Clear(quests: ref<QuestsSystem>) {
    quests.SetFact(n"arrest_jail_v1_phase", 0);
  }
}
