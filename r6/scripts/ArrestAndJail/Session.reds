public class AAJSession extends ScriptableService {
  private let ready: Bool;
  private let player: wref<PlayerPuppet>;
  private let generation: Int32;
  private let handlers: array<ref<CallbackSystemHandler>>;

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
    for handler in this.handlers { handler.Unregister(); }
    ArrayClear(this.handlers);
  }

  private cb func OnBoundary(event: ref<GameSessionEvent>) {
    this.ready = false;
    this.player = null;
  }

  private cb func OnReady(event: ref<GameSessionEvent>) {
    this.ready = !event.IsPreGame();
  }

  public final func Detached(player: ref<PlayerPuppet>) {
    if this.player == player { this.player = null; }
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
    let session = this.CurrentSession();
    if session == 0 { return; }
    let game = this.player.GetGame();
    let def = GetAllBlackboardDefs().UI_System;
    let ui = GameInstance.GetBlackboardSystem(game).Get(def);
    if !IsDefined(ui) || ui.GetBool(def.IsInMenu) || ui.GetBool(def.CircularBlurEnabled)
      || GameInstance.GetTimeSystem(game).IsPausedState() { return; }
    if command == 2 {
      this.PayDebt(session, true);
    } else {
      this.OnCommand(command, session);
    }
  }

  public func CheckPaymentContext(context: ref<AAJPaymentContext>, origin: Int32, keyPress: Bool) {}

  public func OnPaymentNotice(key: String, paid: Int32, remaining: Int32) {}

  private final func PaymentNotice(player: ref<PlayerPuppet>, key: CName, opt paid: Int32, opt remaining: Int32) {
    let text = GetLocalizedTextByKey(key);
    if Equals(key, n"AAJ-UI-068") {
      text = StrBeforeFirst(text, "%d") + IntToString(paid) + StrReplace(StrAfterFirst(text, "%d"), "%d", IntToString(remaining));
    }
    let notices = GameInstance.GetScriptableServiceContainer().GetService(n"AAJArrestBridge") as AAJArrestBridge;
    if IsDefined(notices) { notices.ShowNotice(player, text); }
    this.OnPaymentNotice(NameToString(key), paid, remaining);
  }

  private final func PaymentUnavailable(player: ref<PlayerPuppet>) -> CName {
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
    if ui.GetBool(defs.UI_System.IsInMenu) || ui.GetBool(defs.UI_System.CircularBlurEnabled)
      || photo.GetBool(defs.PhotoMode.IsActive) || bd.GetBool(defs.Braindance.IsActive)
      || GameInstance.GetTimeSystem(game).IsTimeDilationActive(n"UI_TutorialPopup") { return n"AAJ-UI-106"; }
    if psm.GetInt(defs.PlayerStateMachine.SceneTier) >= 3 || psm.GetInt(defs.PlayerStateMachine.HighLevel) > 1 { return n"AAJ-UI-107"; }
    if VehicleComponent.IsMountedToVehicle(game, player) { return n"AAJ-UI-109"; }
    if GameInstance.GetQuestsSystem(game).GetFactStr(GameInstance.GetPlayerSystem(game).GetPossessedByJohnnyFactName()) == 1 { return n"AAJ-UI-110"; }
    if StatusEffectSystem.ObjectHasStatusEffectWithTag(player, n"CyberspacePresence") { return n"AAJ-UI-111"; }
    return n"";
  }

  public final func PayDebt(origin: Int32, opt keyPress: Bool) {
    if origin == 0 || this.CurrentSession() != origin { return; }
    let context = new AAJPaymentContext();
    this.CheckPaymentContext(context, origin, keyPress);
    if context.blocked || this.CurrentSession() != origin { return; }
    let player = GetPlayer(GetGameInstance());
    let reason = this.PaymentUnavailable(player);
    if IsNameValid(reason) {
      if !keyPress { this.PaymentNotice(player, reason); }
      return;
    }
    let paid: Int32;
    let remaining: Int32;
    let result = AAJDebtPayment.Settle(player, context, paid, remaining);
    this.PaymentNotice(player, result, paid, remaining);
  }

  // Temporary synchronous handoff to the Lua sentence controller.
  public func OnCommand(command: Int32, session: Int32) {}
}

@wrapMethod(PlayerPuppet)
protected cb func OnDetach() -> Bool {
  let session = GameInstance.GetScriptableServiceContainer().GetService(n"AAJSession") as AAJSession;
  if IsDefined(session) { session.Detached(this); }
  return wrappedMethod();
}
