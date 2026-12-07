// Temporary handoff for the overlay and the Lua controller's unsaved transfer.
public class AAJPaymentContext extends IScriptable {
  public let blocked: Bool;
  public let transferPending: Bool;
  public let releaseAttemptFinished: Bool;
}

public abstract class AAJDebtPayment {
  public static func Settle(player: ref<PlayerPuppet>, context: ref<AAJPaymentContext>, out paid: Int32, out remaining: Int32) -> CName {
    let game = player.GetGame();
    let quests = GameInstance.GetQuestsSystem(game);
    let phase = quests.GetFact(n"arrest_jail_v1_phase");
    if phase == 3 || (phase == 2 && !context.releaseAttemptFinished) || context.transferPending {
      return n"AAJ-UI-066";
    }
    let ts = GameInstance.GetTransactionSystem(game);
    let recorded = quests.GetFact(n"arrest_jail_v1_debt");
    let debt = Max(0, recorded);
    paid = Min(debt, ts.GetItemQuantity(player, MarketSystem.Money()));
    if paid > 0 && !ts.RemoveItem(player, MarketSystem.Money(), paid) { return n"AAJ-UI-067"; }
    remaining = debt - paid;
    if recorded != remaining { quests.SetFact(n"arrest_jail_v1_debt", remaining); }
    return n"AAJ-UI-068";
  }
}
