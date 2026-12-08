public abstract class AAJOwnedSleep {
  public static func Active(quests: ref<QuestsSystem>) -> Bool {
    return quests.GetFact(n"aaj_lab_sleep_request") == 1 || quests.GetFact(n"aaj_lab_sleep_busy") == 1
      || quests.GetFact(n"aaj_lab_sleep_abort") == 1
      || (quests.GetFact(n"aaj_lab_sleep_done") == 1 && quests.GetFact(n"aaj_lab_sleep_settled") != 1
        && quests.GetFact(n"aaj_lab_sleep_sentenceTarget") > 0);
  }

  public static func Abort(quests: ref<QuestsSystem>) {
    quests.SetFact(n"aaj_lab_sleep_enabled", 0);
    quests.SetFact(n"aaj_lab_sleep_done", 0);
    quests.SetFact(n"aaj_lab_sleep_request", 0);
    quests.SetFact(n"aaj_lab_sleep_abort", 1);
    quests.SetFact(n"aaj_lab_sleep_sentenceTarget", 0);
    quests.SetFact(n"aaj_lab_sleep_settled", 1);
    quests.SetFact(n"aaj_lab_sleep_tier4Seen", 0);
    quests.SetFact(n"aaj_lab_sleep_exitRequested", 0);
    quests.SetFact(n"aaj_lab_sleep_exitDone", 0);
  }
}

// The scene writes request/busy/done. This observer consumes its receipts
// on the attached player's save and keeps only the timeout in memory.
public class AAJSleepMonitor extends IScriptable {
  private let wait: Float;

  public func Update(player: ref<PlayerPuppet>, bridge: ref<AAJNativeDoorProbe>, bed: EntityID,
    allowed: Bool, transferPending: Bool, dt: Float) -> String {
    if !IsDefined(player) || !player.IsAttached() || player != GetPlayer(player.GetGame()) || !IsDefined(bridge) { return ""; }
    let quests = GameInstance.GetQuestsSystem(player.GetGame());
    let tier = bridge.SleepTier(bed);
    let busy = quests.GetFact(n"aaj_lab_sleep_busy") == 1;
    if busy && tier == 4 && quests.GetFact(n"aaj_lab_sleep_tier4Seen") != 1 {
      quests.SetFact(n"aaj_lab_sleep_tier4Seen", 1);
    }
    if !allowed { this.wait = 0.0; return ""; }
    let aborting = quests.GetFact(n"aaj_lab_sleep_abort") == 1;
    if aborting || busy || quests.GetFact(n"aaj_lab_sleep_request") == 1 {
      if tier < 0 || tier >= 3 || aborting { this.wait = 0.0; return ""; }
      this.wait += ClampF(dt, 0.0, 1.0);
      if this.wait >= 45.0 {
        this.wait = 0.0;
        AAJOwnedSleep.Abort(quests);
        return "aborted";
      }
      return "";
    }
    this.wait = 0.0;
    let eligible = !transferPending && quests.GetFact(n"arrest_jail_v1_phase") == 1
      && quests.GetFact(n"arrest_jail_v1_prisonMode") == 1 && player.GetPreventionSystem().GetHeatStageAsInt() == 0u;
    let target = quests.GetFact(n"aaj_lab_sleep_sentenceTarget");
    let releaseTime = quests.GetFact(n"arrest_jail_v1_releaseTime");
    let result = "";
    if target > 0 && quests.GetFact(n"aaj_lab_sleep_done") == 1 && quests.GetFact(n"aaj_lab_sleep_settled") != 1 {
      if !eligible || target != releaseTime {
        quests.SetFact(n"aaj_lab_sleep_done", 0);
        quests.SetFact(n"aaj_lab_sleep_sentenceTarget", 0);
        quests.SetFact(n"aaj_lab_sleep_settled", 1);
      } else {
        if quests.GetFact(n"aaj_lab_sleep_tier4Seen") == 1 && bridge.FinishSleepPose(bed)
          && AAJSentenceClock.ServeRest(quests, GameInstance.GetTimeSystem(player.GetGame()), target) {
          quests.SetFact(n"aaj_lab_sleep_settled", 1);
          result = "settled";
        }
      }
    }
    let enabled = 0;
    if eligible && quests.GetFact(n"arrest_jail_v1_remaining") > 0 && !AAJOwnedSleep.Active(quests) {
      enabled = 1;
      if quests.GetFact(n"aaj_lab_sleep_sentenceTarget") != releaseTime { quests.SetFact(n"aaj_lab_sleep_sentenceTarget", releaseTime); }
      if quests.GetFact(n"aaj_lab_sleep_done") != 0 { quests.SetFact(n"aaj_lab_sleep_done", 0); }
      if quests.GetFact(n"aaj_lab_sleep_retry") != 0 { quests.SetFact(n"aaj_lab_sleep_retry", 0); }
    }
    if quests.GetFact(n"aaj_lab_sleep_enabled") != enabled { quests.SetFact(n"aaj_lab_sleep_enabled", enabled); }
    bridge.RefreshBed(bed);
    return result;
  }
}
