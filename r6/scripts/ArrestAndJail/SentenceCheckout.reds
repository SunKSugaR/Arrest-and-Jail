public abstract class AAJSentenceCheckout {
  public static func Begin(quests: ref<QuestsSystem>, emergency: Bool, ready: Bool, gateAccessible: Bool) -> String {
    let phase = quests.GetFact(n"arrest_jail_v1_phase");
    if phase != 1 && phase != 2 { return "inactive"; }
    let prison = quests.GetFact(n"arrest_jail_v1_prisonMode") == 1;
    let arrived = quests.GetFact(n"arrest_jail_v1_releaseArrived") == 1;
    let wasEmergency = quests.GetFact(n"arrest_jail_v1_emergency") == 1;
    let walk = prison && !emergency && !wasEmergency;
    if walk && !arrived {
      if !ready { return "facility"; }
      if quests.GetFact(n"arrest_jail_v1_remaining") > 0 { return "serving"; }
      if phase != 2 && !gateAccessible { return "gate"; }
    }
    if !arrived {
      let target = AAJSavedPosition.Read(quests, "arrest_jail_v1_exit");
      if prison && emergency && !wasEmergency {
        let origin = AAJSavedPosition.Read(quests, "arrest_jail_v1_returnPoint");
        if AAJSavedPosition.Valid(origin) {
          target = origin;
          AAJSavedPosition.Write(quests, "arrest_jail_v1_exit", origin);
        }
      }
      if !AAJSavedPosition.Valid(target) { return "target"; }
    }
    if emergency && !wasEmergency { quests.SetFact(n"arrest_jail_v1_emergency", 1); }
    if phase == 1 { quests.SetFact(n"arrest_jail_v1_phase", 2); }
    if arrived { return "arrived"; }
    if walk { return "walk"; }
    return "teleport";
  }

  public static func ConfirmArrival(quests: ref<QuestsSystem>, distance: Float, doorOpen: Bool) -> Bool {
    if quests.GetFact(n"arrest_jail_v1_phase") != 2 { return false; }
    if quests.GetFact(n"arrest_jail_v1_releaseArrived") == 1 { return true; }
    let walk = quests.GetFact(n"arrest_jail_v1_prisonMode") == 1 && quests.GetFact(n"arrest_jail_v1_emergency") != 1;
    if distance < 0.0 || distance > 2.0 || (walk && (!doorOpen || distance > 0.9)) { return false; }
    quests.SetFact(n"arrest_jail_v1_releaseArrived", 1);
    return true;
  }

  public static func ReturnProperty(player: ref<PlayerPuppet>, custody: ref<AAJCustodySystem>) -> String {
    if !IsDefined(custody) { return "unavailable"; }
    if custody.Pending() && custody.Phase() != 3 { custody.BeginReturn(); }
    let result = custody.Return(player);
    if result < 0 { return "failed"; }
    if result != 1 { return "returning"; }
    return "returned";
  }

  // Preserve the legacy audit before the caller advances the same ledger.
  public static func PrepareRecovery(quests: ref<QuestsSystem>, player: ref<PlayerPuppet>, custody: ref<AAJCustodySystem>) -> String {
    if !IsDefined(custody) || quests.GetFact(n"arrest_jail_v1_escapeCase") > 0 { return "idle"; }
    let phase = quests.GetFact(n"arrest_jail_v1_phase");
    if quests.GetFact(n"arrest_jail_v1_gearRecovery") == 1 && (phase != 0 || custody.StartGearReturn(player)) {
      quests.SetFact(n"arrest_jail_v1_gearRecovery", 0);
    }
    if phase == 0 && custody.GearPending() { custody.RetryGearReturn(player); }
    if !custody.Pending() { return "idle"; }
    let resumed = custody.Phase() == 3 && custody.RecoverLegacyReturn();
    if phase == 0 || (phase != 2 && quests.GetFact(n"arrest_jail_v1_custodyPolicy") == 0) {
      if resumed { return "legacy_return"; }
      return "return";
    }
    if resumed { return "legacy"; }
    return "idle";
  }

  public static func RetryProperty(quests: ref<QuestsSystem>, player: ref<PlayerPuppet>, custody: ref<AAJCustodySystem>) -> String {
    let phase = quests.GetFact(n"arrest_jail_v1_phase");
    if quests.GetFact(n"arrest_jail_v1_escapeCase") > 0
      || (phase != 0 && (phase != 2 || quests.GetFact(n"arrest_jail_v1_releaseArrived") != 1)) { return "blocked"; }
    if !IsDefined(custody) { return "unavailable"; }
    custody.BeginReturn();
    if phase == 2 { return "returning"; }
    return AAJSentenceCheckout.ReturnProperty(player, custody);
  }

  // Called after the restriction controller has observed the persisted arrival.
  // One native inventory burst per poll. Each retry uses the current save's ledger.
  public static func Settle(quests: ref<QuestsSystem>, time: ref<TimeSystem>, player: ref<PlayerPuppet>,
                            custody: ref<AAJCustodySystem>) -> String {
    if quests.GetFact(n"arrest_jail_v1_phase") != 2 || quests.GetFact(n"arrest_jail_v1_releaseArrived") != 1 {
      return "inactive";
    }
    if !IsDefined(custody) { return "unavailable"; }
    if quests.GetFact(n"arrest_jail_v1_gearCollected") != 1 {
      if custody.StartGearReturn(player) { quests.SetFact(n"arrest_jail_v1_gearCollected", 1); }
    } else {
      if custody.GearPending() { custody.RetryGearReturn(player); }
    }
    if !AAJSentenceClock.SettleCheckout(quests, time) { return "inactive"; }
    let property = quests.GetFact(n"arrest_jail_v1_custodyPolicy") == 1 || custody.Pending();
    if property {
      let result = AAJSentenceCheckout.ReturnProperty(player, custody);
      if NotEquals(result, "returned") { return result; }
    }
    if quests.GetFact(n"arrest_jail_v1_gearCollected") != 1 { return "gear"; }
    if quests.GetFact(n"arrest_jail_v1_facilityId") == 2 && quests.GetFact(n"arrest_jail_v1_prisonMode") == 1
      && quests.GetFact(n"arrest_jail_v1_emergency") != 1 {
      quests.SetFact(n"arrest_jail_v1_confinementCompleted", 1);
    }
    // A legacy checkout may have collected gear before returning the original cuff item.
    if AAJCustodySystem.PersonalCuffPolicy(quests) && !custody.UncuffPersonalGear(player) { return "gear"; }
    AAJSentenceSnapshot.Clear(quests);
    if property { return "returned"; }
    return "complete";
  }
}
