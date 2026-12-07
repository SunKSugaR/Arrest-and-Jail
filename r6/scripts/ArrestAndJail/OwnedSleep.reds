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
