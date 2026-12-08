// Temporary handoff for the overlay and the Lua controller's unsaved transfer.
public class AAJCommandContext extends IScriptable {
  public let controllerReady: Bool;
  public let itemsUnavailable: Bool;
  public let blocked: Bool;
  public let transferPending: Bool;
  public let releaseAttemptFinished: Bool;
}

public abstract class AAJDebtPayment {
  // The controller has staged the nonfinancial sentence fields and verified
  // custody, arrival and the door lock. Publish phase 1 only after settlement.
  // A second invocation sees the committed phase before touching the wallet.
  public static func CommitBooking(player: ref<PlayerPuppet>, free: Bool) -> Int32 {
    let game = player.GetGame();
    let quests = GameInstance.GetQuestsSystem(game);
    if quests.GetFact(n"arrest_jail_v1_phase") != 3 { return -2; }
    let fine = quests.GetFact(n"arrest_jail_v1_fine");
    if fine < 0 || (free && fine != 0) { return -1; }
    let paid = 0;
    if !free {
      let ts = GameInstance.GetTransactionSystem(game);
      let recorded = quests.GetFact(n"arrest_jail_v1_debt");
      let debt = Max(0, recorded);
      if fine > 0 { paid = Min(fine, Max(0, ts.GetItemQuantity(player, MarketSystem.Money()))); }
      let unpaid = fine - paid;
      if debt > 2147483647 - unpaid { return -1; }
      if paid > 0 && !ts.RemoveItem(player, MarketSystem.Money(), paid) { return -1; }
      if recorded != debt + unpaid { quests.SetFact(n"arrest_jail_v1_debt", debt + unpaid); }
    }
    quests.SetFact(n"arrest_jail_v1_paid", paid);
    quests.SetFact(n"arrest_jail_v1_escapeCase", 0);
    quests.SetFact(n"arrest_jail_v1_phase", 1);
    return paid;
  }

  public static func Settle(player: ref<PlayerPuppet>, context: ref<AAJCommandContext>, out paid: Int32, out remaining: Int32) -> CName {
    let game = player.GetGame();
    let quests = GameInstance.GetQuestsSystem(game);
    let phase = quests.GetFact(n"arrest_jail_v1_phase");
    if phase == 3 || (phase == 2 && !context.releaseAttemptFinished) || context.transferPending {
      return n"AAJ-UI-066";
    }
    let ts = GameInstance.GetTransactionSystem(game);
    let recorded = quests.GetFact(n"arrest_jail_v1_debt");
    let debt = Max(0, recorded);
    paid = Min(debt, Max(0, ts.GetItemQuantity(player, MarketSystem.Money())));
    if paid > 0 && !ts.RemoveItem(player, MarketSystem.Money(), paid) { return n"AAJ-UI-067"; }
    remaining = debt - paid;
    if recorded != remaining { quests.SetFact(n"arrest_jail_v1_debt", remaining); }
    return n"AAJ-UI-068";
  }
}
