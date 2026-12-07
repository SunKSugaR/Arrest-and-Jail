// Queried synchronously whenever the pause list is built. An unloaded CET
// module has no observer and therefore cannot leave a stale presence flag.
public class AAJPanelAvailability extends IScriptable {
  public let available: Bool;
}

public class AAJSession extends ScriptableService {
  private let ready: Bool;
  private let player: wref<PlayerPuppet>;
  private let generation: Int32;
  private let handlers: array<ref<CallbackSystemHandler>>;
  private let selection: ref<AAJMenuSelection>;

  public static func Get() -> ref<AAJSession> {
    return GameInstance.GetScriptableServiceContainer().GetService(n"AAJSession") as AAJSession;
  }

  public func CheckPanel(panel: ref<AAJPanelAvailability>) {}

  public final func HasCETPanel() -> Bool {
    let panel = new AAJPanelAvailability();
    this.CheckPanel(panel);
    return panel.available;
  }

  private cb func OnLoad() { this.Listen(); }
  private cb func OnReload() { this.Unlisten(); this.Listen(); }
  private cb func OnUninitialize() { this.Unlisten(); }

  private final func Listen() {
    if ArraySize(this.handlers) > 0 { return; }
    let cb = GameInstance.GetCallbackSystem();
    ArrayPush(this.handlers, cb.RegisterCallback(n"Session/BeforeStart", this, n"OnBoundary").SetLifetime(CallbackLifetime.Forever));
    ArrayPush(this.handlers, cb.RegisterCallback(n"Session/BeforeEnd", this, n"OnBoundary").SetLifetime(CallbackLifetime.Forever));
    ArrayPush(this.handlers, cb.RegisterCallback(n"Session/Ready", this, n"OnReady", true).SetLifetime(CallbackLifetime.Forever));
    ArrayPush(this.handlers, cb.RegisterCallback(n"Input/Key", this, n"OnKey").SetLifetime(CallbackLifetime.Forever));
  }

  private final func Unlisten() {
    this.CancelMenuSelection();
    for handler in this.handlers { handler.Unregister(); }
    ArrayClear(this.handlers);
  }

  private cb func OnBoundary(event: ref<GameSessionEvent>) {
    this.CancelMenuSelection();
    this.ready = false;
    this.player = null;
  }

  private cb func OnReady(event: ref<GameSessionEvent>) {
    this.ready = !event.IsPreGame();
  }

  public final func Detached(player: ref<PlayerPuppet>) {
    if this.player == player { this.CancelMenuSelection(); this.player = null; }
  }

  public final func CancelMenuSelection() { this.selection = null; }

  public final func QueueMenuSelection(command: String, origin: Int32) {
    let selection = new AAJMenuSelection();
    selection.origin = origin;
    selection.command = command;
    this.selection = selection;
    GameInstance.GetDelaySystem(GetGameInstance()).DelayCallback(selection, 0.10);
  }

  public final func FinishMenuSelection(selection: ref<AAJMenuSelection>) {
    if this.selection != selection { return; }
    this.CancelMenuSelection();
    this.Execute(selection.command, selection.origin, false);
  }

  // Zero blocks work during loads and before the controlled puppet attaches.
  // The counter survives save switches; it is never serialized in a save.
  public final func CurrentSession() -> Int32 {
    if !this.ready || GameInstance.IsRestoringState(GetGameInstance()) {
      this.player = null;
      return 0;
    }
    let player = GetPlayer(GetGameInstance());
    if !IsDefined(player) || !player.IsAttached() {
      this.player = null;
      return 0;
    }
    if this.player != player {
      this.player = player;
      this.generation += 1;
    }
    return this.generation;
  }

  private cb func OnKey(event: ref<KeyInputEvent>) {
    if NotEquals(event.GetAction(), EInputAction.IACT_Press) { return; }
    let settings = GameInstance.GetScriptableServiceContainer().GetService(n"AAJSettingsBridge") as AAJSettingsBridge;
    if !IsDefined(settings) { return; }
    let command = settings.CommandForKey(event.GetKey());
    if command == 0 { return; }
    let origin = this.CurrentSession();
    switch command {
      case 1: this.Execute("surrender", origin, false, true); break;
      case 2: this.Execute("pay", origin, false, true); break;
      case 3: this.Execute("emergency", origin, false, true); break;
    }
  }

  public func CheckCommand(context: ref<AAJCommandContext>, command: String, origin: Int32, fromOverlay: Bool) {}
  public func OnControllerCommand(command: String, origin: Int32) {}
  public func OnRestraintChange() {}
  public func OnActionNotice(key: String, paid: Int32, remaining: Int32) {}

  private final func Notice(player: ref<PlayerPuppet>, key: CName, opt paid: Int32, opt remaining: Int32) {
    let text = GetLocalizedTextByKey(key);
    if Equals(key, n"AAJ-UI-068") {
      text = StrBeforeFirst(text, "%d") + IntToString(paid) + StrReplace(StrAfterFirst(text, "%d"), "%d", IntToString(remaining));
    }
    let notices = GameInstance.GetScriptableServiceContainer().GetService(n"AAJArrestBridge") as AAJArrestBridge;
    if IsDefined(notices) { notices.ShowNotice(player, text); }
    this.OnActionNotice(NameToString(key), paid, remaining);
  }

  private final func Unavailable(player: ref<PlayerPuppet>, allowSleep: Bool) -> CName {
    if player.IsDeadNoStatPool() { return n"AAJ-UI-103"; }
    if player.IsReplacer() || player.IsJohnnyReplacer() { return n"AAJ-UI-104"; }
    let game = player.GetGame();
    let defs = GetAllBlackboardDefs();
    let boards = GameInstance.GetBlackboardSystem(game);
    let ui = boards.Get(defs.UI_System);
    let photo = boards.Get(defs.PhotoMode);
    let bd = boards.Get(defs.Braindance);
    let psm = boards.GetLocalInstanced(player.GetEntityID(), defs.PlayerStateMachine);
    if !IsDefined(ui) || !IsDefined(photo) || !IsDefined(bd) || !IsDefined(psm) || !IsDefined(boards.Get(defs.UI_ActiveVehicleData)) { return n"AAJ-UI-105"; }
    if GameInstance.GetTimeSystem(game).IsPausedState() || ui.GetBool(defs.UI_System.IsInMenu) || ui.GetBool(defs.UI_System.CircularBlurEnabled)
      || photo.GetBool(defs.PhotoMode.IsActive) || bd.GetBool(defs.Braindance.IsActive)
      || GameInstance.GetTimeSystem(game).IsTimeDilationActive(n"UI_TutorialPopup") { return n"AAJ-UI-106"; }
    if !allowSleep && (psm.GetInt(defs.PlayerStateMachine.SceneTier) >= 3 || psm.GetInt(defs.PlayerStateMachine.HighLevel) > 1) { return n"AAJ-UI-107"; }
    if VehicleComponent.IsMountedToVehicle(game, player) { return n"AAJ-UI-109"; }
    if GameInstance.GetQuestsSystem(game).GetFactStr(GameInstance.GetPlayerSystem(game).GetPossessedByJohnnyFactName()) == 1 { return n"AAJ-UI-110"; }
    if StatusEffectSystem.ObjectHasStatusEffectWithTag(player, n"CyberspacePresence") { return n"AAJ-UI-111"; }
    return n"";
  }

  public final func PayDebt(origin: Int32, opt keyPress: Bool) {
    this.Execute("pay", origin, !keyPress, keyPress);
  }

  public final func Execute(command: String, origin: Int32, fromOverlay: Bool, opt keyPress: Bool) {
    if origin == 0 || this.CurrentSession() != origin { return; }
    let context = new AAJCommandContext();
    this.CheckCommand(context, command, origin, fromOverlay);
    if context.blocked || this.CurrentSession() != origin { return; }
    let player = this.player;
    // The overlay also serves as a recovery console when a gameplay probe fails.
    if fromOverlay && context.controllerReady && (Equals(command, "export") || Equals(command, "reset")) {
      this.OnControllerCommand(command, origin);
      return;
    }
    let sleepRecovery = (Equals(command, "emergency") || Equals(command, "removeCuffs")) && AAJOwnedSleep.Active(GameInstance.GetQuestsSystem(player.GetGame()));
    let reason = this.Unavailable(player, sleepRecovery);
    if IsNameValid(reason) {
      if !keyPress { this.Notice(player, reason); }
      return;
    }
    let result: CName;
    if Equals(command, "pay") {
      let paid: Int32;
      let remaining: Int32;
      result = AAJDebtPayment.Settle(player, context, paid, remaining);
      this.Notice(player, result, paid, remaining);
      return;
    }
    if sleepRecovery && Equals(command, "emergency") {
      AAJOwnedSleep.Abort(GameInstance.GetQuestsSystem(player.GetGame()));
      this.Notice(player, n"AAJ-UI-157");
      return;
    }
    result = AAJRestraintCommands.Apply(player, command, context.itemsUnavailable);
    if IsNameValid(result) {
      this.OnRestraintChange();
      this.Notice(player, result);
      return;
    }
    if context.controllerReady {
      this.OnControllerCommand(command, origin);
    } else {
      this.Notice(player, n"AAJ-UI-297");
    }
  }
}

@wrapMethod(PlayerPuppet)
protected cb func OnDetach() -> Bool {
  let session = GameInstance.GetScriptableServiceContainer().GetService(n"AAJSession") as AAJSession;
  if IsDefined(session) { session.Detached(this); }
  return wrappedMethod();
}
