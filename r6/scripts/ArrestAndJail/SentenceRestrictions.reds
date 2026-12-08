public abstract class AAJSentenceRestrictions {
  public static func Sync(bridge: ref<AAJPrisonRestrictions>, player: ref<PlayerPuppet>, combatEnabled: Bool,
                          policeEnabled: Bool, cuffsEnabled: Bool, radius: Float, recordsReady: Bool,
                          itemReady: Bool) -> String {
    let quests = GameInstance.GetQuestsSystem(player.GetGame());
    let phase = quests.GetFact(n"arrest_jail_v1_phase");
    let serving = (phase == 1 || phase == 2) && quests.GetFact(n"arrest_jail_v1_emergency") != 1
      && quests.GetFact(n"arrest_jail_v1_releaseArrived") != 1;
    // CustodyUnlocked also clears an expired sentence override.
    let unlocked = bridge.CustodyUnlocked(player);
    let manual = bridge.ManualRequested(player);
    let cuffs = serving && !unlocked && cuffsEnabled && quests.GetFact(n"arrest_jail_v1_schema") == 2
      && quests.GetFact(n"arrest_jail_v1_restraintPolicy") == 1;
    let combat = serving && (combatEnabled || cuffs);
    let police = serving && policeEnabled;
    let blindfold = (serving && quests.GetFact(n"arrest_jail_v1_facilityId") == 2
      && quests.GetFact(n"arrest_jail_v1_blindfolded") == 1) || bridge.WearingBlindfold(player);
    if !combat && !police && !manual && !blindfold { bridge.Reset(player); return "idle"; }
    if !(radius >= 1.0 && radius <= 100.0) { bridge.Reset(player); return "radius"; }
    let ready = bridge.Pulse(player, combat, police, radius + 2.0, cuffs && itemReady);
    if (combat || manual || blindfold) && !recordsReady { return "records"; }
    if (cuffs || manual) && !itemReady { return "item"; }
    if !ready { return "pending"; }
    return "ready";
  }
}
