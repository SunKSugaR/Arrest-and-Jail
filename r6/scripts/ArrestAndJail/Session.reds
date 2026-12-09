// Queried synchronously whenever the pause list is built. An unloaded CET
// module has no observer and therefore cannot leave a stale presence flag.
public class AAJPanelAvailability extends IScriptable {
  public let available: Bool;
}

public class AAJGameplayPoll extends DelayCallback {
  public let session: wref<AAJSession>;
  public func Call() {
    if IsDefined(this.session) { this.session.Poll(this); }
  }
}

public class AAJSession extends ScriptableService {
  private let ready: Bool;
  private let player: wref<PlayerPuppet>;
  private let updates: ref<AAJUpdateCheck>;
  private let generation: Int32;
  private let handlers: array<ref<CallbackSystemHandler>>;
  private let selection: ref<AAJMenuSelection>;
  public let runtime: ref<AAJSentenceRuntime>;
  private let preferences: ref<AAJFacilityPreferences>;
  private let callback: ref<AAJGameplayPoll>;
  private let delay: DelayID;
  private let lastTick: Float;
  private let lastNotice: String;
  private let bindingSlot: Int32;
  private let menuBoard: ref<IBlackboard>;
  private let menuListener: ref<CallbackHandle>;

  public final func Preferences() -> ref<AAJFacilityPreferences> {
    if !IsDefined(this.preferences) { this.preferences = new AAJFacilityPreferences(); }
    return this.preferences;
  }

  public func OnFacilityPreferences(pref: ref<AAJFacilityPreferences>) {
    if IsDefined(this.player) { pref.Save(GameInstance.GetQuestsSystem(this.player.GetGame())); }
  }
  public func OnGameplayText(message: String) {}
  public func OnCustodyAudit(reason: String, isError: Bool) {}

  public final func GameplayText(message: String) {
    if Equals(message, "") || Equals(message, this.lastNotice) { return; }
    this.lastNotice = message;
    let bridge = GameInstance.GetScriptableServiceContainer().GetService(n"AAJArrestBridge") as AAJArrestBridge;
    if IsDefined(bridge) { bridge.ShowNotice(this.player, message); }
    this.OnGameplayText(message);
  }

  public final func GameplayNotice(key: CName) {
    if IsNameValid(key) { this.GameplayText(GetLocalizedTextByKey(key)); }
  }

  private final func DropPlayer() {
    if IsDefined(this.updates) { this.updates.Reset(); }
    this.updates = null;
    this.bindingSlot = 0;
    if IsDefined(this.menuBoard) && IsDefined(this.menuListener) {
      this.menuBoard.UnregisterListenerBool(GetAllBlackboardDefs().UI_System.IsInMenu, this.menuListener);
    }
    this.menuBoard = null;
    this.menuListener = null;
    if IsDefined(this.runtime) { this.runtime.Detach(); }
    this.runtime = null;
    this.player = null;
    this.lastNotice = "";
  }

  private cb func OnMenuChanged(inMenu: Bool) {
    if inMenu { this.bindingSlot = 0; }
    this.lastTick = EngineTime.ToFloat(GameInstance.GetEngineTime(GetGameInstance()));
    if inMenu && IsDefined(this.runtime) { this.runtime.Pause(); }
  }

  private final func Schedule() {
    if !this.ready || IsDefined(this.callback) { return; }
    let poll = new AAJGameplayPoll();
    poll.session = this;
    this.callback = poll;
    let interval = IsDefined(this.runtime) ? MaxF(0.01, this.runtime.config.pollInterval) : 0.25;
    this.delay = GameInstance.GetDelaySystem(GetGameInstance()).DelayCallback(poll, interval, false);
  }

  public final func Poll(poll: ref<AAJGameplayPoll>) {
    if this.callback != poll { return; }
    this.callback = null;
    if this.CurrentSession() != 0 {
      let now = EngineTime.ToFloat(GameInstance.GetEngineTime(GetGameInstance()));
      let dt = MaxF(0.0, now - this.lastTick);
      this.lastTick = now;
      let playable = !IsNameValid(this.Unavailable(this.player, false));
      if playable { this.updates.DeliverPhoneNotice(this.player); }
      this.runtime.Poll(playable, dt);
    }
    this.Schedule();
  }

  private final func Stop() {
    this.ready = false;
    if IsDefined(this.callback) {
      GameInstance.GetDelaySystem(GetGameInstance()).CancelCallback(this.delay);
      this.callback = null;
    }
    this.DropPlayer();
    this.CancelMenuSelection();
  }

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
    ArrayPush(this.handlers, cb.RegisterCallback(n"Session/Pause", this, n"OnPaused").SetLifetime(CallbackLifetime.Forever));
    ArrayPush(this.handlers, cb.RegisterCallback(n"Session/Resume", this, n"OnResumed").SetLifetime(CallbackLifetime.Forever));
    ArrayPush(this.handlers, cb.RegisterCallback(n"Input/Key", this, n"OnKey").SetLifetime(CallbackLifetime.Forever));
  }

  private final func Unlisten() {
    this.Stop();
    for handler in this.handlers { handler.Unregister(); }
    ArrayClear(this.handlers);
  }

  private cb func OnBoundary(event: ref<GameSessionEvent>) {
    this.Stop();
  }

  private cb func OnReady(event: ref<GameSessionEvent>) {
    this.ready = !event.IsPreGame();
    this.Schedule();
  }

  private cb func OnPaused(event: ref<GameSessionEvent>) { this.OnMenuChanged(true); }
  private cb func OnResumed(event: ref<GameSessionEvent>) { this.OnMenuChanged(false); }

  public final func Detached(player: ref<PlayerPuppet>) {
    if this.player != player { return; }
    this.CancelMenuSelection();
    if IsDefined(this.callback) {
      GameInstance.GetDelaySystem(GetGameInstance()).CancelCallback(this.delay);
      this.callback = null;
    }
    this.DropPlayer();
    this.Schedule();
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
      if IsDefined(this.runtime) { this.DropPlayer(); }
      return 0;
    }
    let player = GetPlayer(GetGameInstance());
    if !IsDefined(player) || !player.IsAttached() {
      if IsDefined(this.runtime) { this.DropPlayer(); }
      return 0;
    }
    if this.player != player {
      if IsDefined(this.runtime) { this.DropPlayer(); }
      this.player = player;
      this.generation += 1;
      this.runtime = new AAJSentenceRuntime();
      if !this.HasCETPanel() { this.Preferences().Restore(GameInstance.GetQuestsSystem(player.GetGame())); }
      this.runtime.Attach(player, this.Preferences());
      this.updates = AAJUpdateCheck.Get();
      this.updates.OnAttach();
      this.lastTick = EngineTime.ToFloat(GameInstance.GetEngineTime(GetGameInstance()));
      this.menuBoard = GameInstance.GetBlackboardSystem(player.GetGame()).Get(GetAllBlackboardDefs().UI_System);
      if IsDefined(this.menuBoard) {
        this.menuListener = this.menuBoard.RegisterListenerBool(GetAllBlackboardDefs().UI_System.IsInMenu, this, n"OnMenuChanged");
      }
    }
    return this.generation;
  }

  private cb func OnKey(event: ref<KeyInputEvent>) {
    if NotEquals(event.GetAction(), EInputAction.IACT_Press) { return; }
    let origin = this.CurrentSession();
    if origin == 0 { return; }
    let settings = GameInstance.GetScriptableServiceContainer().GetService(n"AAJSettingsBridge") as AAJSettingsBridge;
    if !IsDefined(settings) { return; }
    if this.bindingSlot != 0 {
      let slot = this.bindingSlot;
      this.bindingSlot = 0;
      let key = event.GetKey();
      if Equals(key, EInputKey.IK_Escape) || IsNameValid(this.Unavailable(this.player, false)) { return; }
      if Equals(key, EInputKey.IK_Backspace) { key = EInputKey.IK_None; }
      let saved = settings.BindKey(GameInstance.GetQuestsSystem(this.player.GetGame()), slot, key);
      this.Notice(this.player, saved ? n"AAJ-UI-314" : n"AAJ-UI-315");
      return;
    }
    let command = settings.CommandForKey(event.GetKey());
    if command == 0 { return; }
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
    this.lastNotice = text;
    this.OnActionNotice(NameToString(key), paid, remaining);
  }

  public final func Unavailable(player: ref<PlayerPuppet>, allowSleep: Bool) -> CName {
    if !IsDefined(player) || !player.IsAttached() { return n"AAJ-UI-102"; }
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
    context.transferPending = IsDefined(this.runtime.transfer) || this.runtime.releasing;
    context.releaseAttemptFinished = this.runtime.releaseAttempted && !this.runtime.releasing;
    // The overlay also serves as a recovery console when a gameplay probe fails.
    if context.controllerReady && Equals(command, "export") && fromOverlay {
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
    this.lastNotice = "";
    if Equals(command, "bindSurrender") || Equals(command, "bindPay") || Equals(command, "bindEmergency") {
      this.bindingSlot = Equals(command, "bindSurrender") ? 1 : (Equals(command, "bindPay") ? 2 : 3);
      this.Notice(player, n"AAJ-UI-311");
      return;
    }
    if Equals(command, "togglePoliceControl") {
      let enabled = !this.runtime.config.policeControlAI;
      this.runtime.config.policeControlAI = enabled;
      GameInstance.GetQuestsSystem(player.GetGame()).SetFact(n"arrest_jail_v1_prefPoliceControl", enabled ? 2 : 1);
      this.GameplayText(GetLocalizedTextByKey(n"AAJ-UI-208") + " · " + GetLocalizedTextByKey(enabled ? n"AAJ-UI-316" : n"AAJ-UI-317"));
      return;
    }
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
    result = AAJRestraintCommands.Apply(player, command, !this.runtime.config.itemsReady);
    if IsNameValid(result) {
      this.runtime.SyncRestrictions();
      this.OnRestraintChange();
      this.Notice(player, result);
      return;
    }
    if this.runtime.Command(command) { return; }
    if Equals(command, "reset") {
      if AAJOwnedSleep.Active(GameInstance.GetQuestsSystem(player.GetGame())) { this.Notice(player, n"AAJ-UI-027"); return; }
      this.DropPlayer();
      this.CurrentSession();
      if context.controllerReady { this.OnControllerCommand(command, this.generation); }
      return;
    }
    if Equals(command, "export") {
      if context.controllerReady { this.OnControllerCommand(command, origin); }
      else {
        this.Notice(player, this.runtime.ExportDiagnostics());
      }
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
