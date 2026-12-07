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
    this.OnCommand(command, session);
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
