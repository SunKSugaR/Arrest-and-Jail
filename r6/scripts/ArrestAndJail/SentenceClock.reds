// Only whole seconds are durable. Each attachment and new booking starts
// with a fresh fractional accumulator, as in the original controller.
public class AAJSentenceClock extends IScriptable {
  private let fraction: Float;

  private static func AdvanceTo(time: ref<TimeSystem>, target: Int32) {
    if target > GameTime.GetSeconds(time.GetGameTime()) {
      time.SetGameTimeBySeconds(target);
    }
  }

  public func Tick(quests: ref<QuestsSystem>, time: ref<TimeSystem>, dt: Float) -> Int32 {
    if quests.GetFact(n"arrest_jail_v1_phase") != 1 { return -1; }
    let remaining = quests.GetFact(n"arrest_jail_v1_remaining");
    if AAJOwnedSleep.Active(quests) { return remaining; }
    if remaining > 0 {
      this.fraction += MaxF(0.0, dt);
      let elapsed = FloorF(this.fraction);
      if elapsed > 0 {
        remaining = Max(0, remaining - elapsed);
        AAJSentenceSnapshot.SetRemaining(quests, remaining);
        this.fraction -= Cast<Float>(elapsed);
      }
    }
    if remaining <= 0 && quests.GetFact(n"arrest_jail_v1_prisonMode") == 1 {
      AAJSentenceClock.AdvanceTo(time, quests.GetFact(n"arrest_jail_v1_releaseTime"));
    }
    return Max(0, remaining);
  }

  public static func ServeRest(quests: ref<QuestsSystem>, time: ref<TimeSystem>, target: Int32) -> Bool {
    if quests.GetFact(n"arrest_jail_v1_phase") != 1 || quests.GetFact(n"arrest_jail_v1_prisonMode") != 1
      || quests.GetFact(n"arrest_jail_v1_releaseTime") != target { return false; }
    AAJSentenceClock.AdvanceTo(time, target);
    AAJSentenceSnapshot.SetRemaining(quests, 0);
    return true;
  }

  public static func SettleCheckout(quests: ref<QuestsSystem>, time: ref<TimeSystem>) -> Bool {
    if quests.GetFact(n"arrest_jail_v1_phase") != 2 || quests.GetFact(n"arrest_jail_v1_releaseArrived") != 1 { return false; }
    if quests.GetFact(n"arrest_jail_v1_emergency") != 1 {
      AAJSentenceClock.AdvanceTo(time, quests.GetFact(n"arrest_jail_v1_releaseTime"));
    }
    return true;
  }
}
