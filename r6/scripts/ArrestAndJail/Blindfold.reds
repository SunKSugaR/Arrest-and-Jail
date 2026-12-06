public class AAJBlindfold extends IScriptable {
  private let wearer: wref<PlayerPuppet>;
  private let window: wref<inkVirtualWindow>;
  private let canvas: ref<inkCanvas>;
  private let label: ref<inkText>;
  private let shade: ref<inkRectangle>;
  private let outlined: array<wref<GameObject>>;
  private let holdDown: Bool;
  private let noticeUntil: Float;
  private let scanning: Bool;


  public static func BlocksScanner(player: ref<GameObject>) -> Bool {
    let wearer = player as PlayerPuppet;
    if !IsDefined(wearer) || !wearer.IsAttached() { return false; }
    let service = AAJPrisonRestrictions.Get();
    return AAJBlindfoldWorn(wearer) || (IsDefined(service) && service.BlindfoldRequired());
  }

  private static func InFocus(player: ref<PlayerPuppet>) -> Bool {
    let board = player.GetPlayerStateMachineBlackboard();
    return IsDefined(board) && board.GetInt(GetAllBlackboardDefs().PlayerStateMachine.Vision) == 1;
  }

  public static func StopTargetScan(player: ref<GameObject>) {
    let vision = GameInstance.GetVisionModeSystem(player.GetGame());
    vision.GetScanningController().EnterMode(player, gameScanningMode.Inactive);
    GameInstance.GetTargetingSystem(player.GetGame()).BreakAimSnap(player);
    let hud = player.GetHudManager();
    if IsDefined(hud) && hud.IsQuickHackPanelOpened() {
      QuickhackModule.RequestCloseQuickhackMenu(player.GetGame(), player.GetEntityID());
    }
  }

  protected cb func OnAction(action: ListenerAction, consumer: ListenerActionConsumer) -> Bool {
    if !IsDefined(this.wearer) { return false; }
    if Equals(ListenerAction.GetName(action), n"VisionHold") {
      if ListenerAction.IsButtonJustReleased(action) {
        this.holdDown = false;
        if this.scanning { this.noticeUntil = 0.0; }
        return false;
      }
      if ListenerAction.IsButtonJustPressed(action)
        || Equals(ListenerAction.GetType(action), gameinputActionType.BUTTON_HOLD_COMPLETE) {
        this.holdDown = true;
      }
    }
    // A quick tap that the game declines still gets readable feedback.
    if ListenerAction.IsButtonJustPressed(action) && !this.scanning {
      this.noticeUntil = EngineTime.ToFloat(GameInstance.GetSimTime(this.wearer.GetGame())) + 1.25;
    }
    // Observe the bound scanner actions. The vision controller receives them normally.
    return false;
  }

  private final func ClearCanvas() {
    if IsDefined(this.window) && IsDefined(this.canvas) { this.window.RemoveChild(this.canvas); }
    this.window = null;
    this.canvas = null;
    this.label = null;
    this.shade = null;
    this.scanning = false;
    this.ClearOutlines();
  }

  public final func Remove() {
    this.ClearCanvas();
    if IsDefined(this.wearer) {
      this.wearer.UnregisterInputListener(this);
      // Removing the garment can happen while the player's focus toggle is still on.
      if this.wearer.IsAttached() && AAJBlindfold.InFocus(this.wearer) && !AAJBlindfold.BlocksScanner(this.wearer) {
        GameInstance.GetVisionModeSystem(this.wearer.GetGame()).GetScanningController().EnterMode(this.wearer, gameScanningMode.Heavy);
      }
    }
    this.wearer = null;
    this.holdDown = false;
    this.noticeUntil = 0.0;
  }

  private final func CreateCanvas(parent: ref<inkVirtualWindow>) {
    this.ClearCanvas();
    this.window = parent;
    this.canvas = new inkCanvas();
    this.canvas.SetName(n"AAJBlindfoldVision");
    this.canvas.SetAnchor(inkEAnchor.Fill);
    this.canvas.SetInteractive(false);
    this.canvas.Reparent(parent, 0);
    this.shade = new inkRectangle();
    this.shade.SetAnchor(inkEAnchor.Fill);
    this.shade.SetTintColor(new HDRColor(0.0, 0.0, 0.0, 1.0));
    this.shade.SetInteractive(false);
    this.shade.Reparent(this.canvas);
    this.label = new inkText();
    this.label.SetAnchor(inkEAnchor.Centered);
    this.label.SetAnchorPoint(0.5, 0.5);
    this.label.SetHorizontalAlignment(textHorizontalAlignment.Center);
    this.label.SetVerticalAlignment(textVerticalAlignment.Center);
    this.label.SetFontFamily("base\\gameplay\\gui\\fonts\\raj\\raj.inkfontfamily");
    this.label.SetFontStyle(n"Medium");
    this.label.SetFontSize(36);
    this.label.SetTintColor(new HDRColor(0.94, 0.30, 0.26, 1.0));
    this.label.BindProperty(n"tintColor", n"MainColors.MildRed");
    this.label.SetFitToContent(true);
    this.label.SetInteractive(false);
    this.label.SetVisible(false);
    this.label.Reparent(this.canvas);
  }

  private final func ClearOutlines() {
    for obj in this.outlined { this.SetOutline(obj, false); }
    ArrayClear(this.outlined);
  }

  private final func SetOutline(obj: wref<GameObject>, enabled: Bool) {
    if !IsDefined(obj) || !IsDefined(this.wearer) { return; }
    let evt = new ForceVisionApperanceEvent();
    evt.apply = enabled;
    evt.forcedHighlight = GameObject.SetFocusForcedHightlightData(EFocusOutlineType.INTERACTION,
      EFocusForcedHighlightType.INVALID, EPriority.High, this.wearer.GetEntityID(), n"AAJBlindfold");
    obj.QueueEvent(evt);
  }

  private final func AddNearby(obj: wref<GameObject>, out found: array<wref<GameObject>>) {
    if IsDefined(obj) && obj != this.wearer && obj.IsAttached() && !ArrayContains(found, obj)
      && Vector4.Distance(this.wearer.GetWorldPosition(), obj.GetWorldPosition()) <= 4.0
      && GameInstance.GetCameraSystem(obj.GetGame()).IsInCameraFrustum(obj, 2.5, 1.6) {
      ArrayPush(found, obj);
    }
  }

  private final func UpdateOutlines() {
    let nextTargets: array<wref<GameObject>>;
    let system = GameInstance.GetDynamicEntitySystem();
    if IsDefined(system) && system.IsReady() {
      let tags = [n"aaj_lab_bed_anchor_v1", n"aaj_prison_native_door_v1"];
      for tag in tags {
        for id in system.GetTaggedIDs(tag) {
          this.AddNearby(system.GetEntity(id) as GameObject, nextTargets);
        }
      }
    }
    let lookedAt = GameInstance.GetTargetingSystem(this.wearer.GetGame()).GetLookAtObject(this.wearer, true, false);
    if IsDefined(lookedAt as Device) || IsDefined(lookedAt as ScriptedPuppet) {
      this.AddNearby(lookedAt, nextTargets);
    }
    for old in this.outlined {
      if !ArrayContains(nextTargets, old) { this.SetOutline(old, false); }
    }
    for obj in nextTargets {
      if !ArrayContains(this.outlined, obj) { this.SetOutline(obj, true); }
    }
    this.outlined = nextTargets;
  }

  public final func Update(player: ref<PlayerPuppet>, show: Bool) -> Bool {
    if this.wearer != player {
      this.Remove();
      this.wearer = player;
      // Also handle equipping or restoring the mask over an already open scanner.
      AAJBlindfold.StopTargetScan(player);
      player.RegisterInputListener(this, n"VisionHold");
      player.RegisterInputListener(this, n"VisionToggle");
      if StatusEffectSystem.ObjectHasStatusEffect(player, t"AAJ.PrisonNoScanning") {
        StatusEffectHelper.RemoveStatusEffect(player, t"AAJ.PrisonNoScanning");
      }
    }
    let boards = GameInstance.GetBlackboardSystem(player.GetGame());
    let defs = GetAllBlackboardDefs();
    if boards.Get(defs.UI_System).GetBool(defs.UI_System.IsInMenu) {
      // A release consumed by the menu must not leave the blackout latched.
      this.holdDown = false;
      this.noticeUntil = 0.0;
      this.ClearCanvas();
      return true;
    }
    let now = EngineTime.ToFloat(GameInstance.GetSimTime(player.GetGame()));
    let scannerBoard = boards.Get(defs.UI_Scanner);
    let active = AAJBlindfold.InFocus(player)
      || (IsDefined(scannerBoard) && scannerBoard.GetBool(defs.UI_Scanner.UIVisible));
    let scan = this.holdDown || active || now < this.noticeUntil;
    let ink = GameInstance.GetInkSystem();
    let parent: ref<inkVirtualWindow>;
    if scan {
      // The scanner can change the HUD visual state or attach widgets after focus opens.
      let notifications = ink.GetLayer(n"inkGameNotificationsLayer");
      if IsDefined(notifications) { parent = notifications.GetVirtualWindow(); }
    }
    if !IsDefined(parent) {
      let hud = ink.GetLayer(n"inkHUDLayer");
      if IsDefined(hud) { parent = hud.GetVirtualWindow(); }
    }
    if !IsDefined(parent) { this.ClearCanvas(); return false; }
    if this.window != parent || !IsDefined(this.canvas) { this.CreateCanvas(parent); }
    if scan {
      let front = parent.GetNumChildren() - 1;
      if front >= 0 && parent.GetWidgetByIndex(front) != this.canvas { parent.ReorderChild(this.canvas, front); }
    } else if this.scanning {
      parent.ReorderChild(this.canvas, 0);
    }
    if NotEquals(scan, this.scanning) {
      this.scanning = scan;
      this.label.SetVisible(scan);
    }
    if scan { this.label.SetText(GetLocalizedTextByKey(active ? n"AAJ-UI-283" : n"AAJ-UI-285")); }
    if show && !scan {
      this.UpdateOutlines();
      // World-space mesh outlines are composited underneath the HUD.
      this.shade.SetOpacity(ArraySize(this.outlined) > 0 ? 0.88 : 1.0);
    } else {
      this.ClearOutlines();
      this.shade.SetOpacity(1.0);
    }
    return true;
  }
}

// Focus owns Tab, zoom and the exit controls. The native scan controller owns
// target acquisition and progress. Vanilla activates both on the same call.
@wrapMethod(PlayerVisionModeController)
private final func ActivateVisionMode() {
  wrappedMethod();
  if AAJBlindfold.BlocksScanner(this.m_owner) { AAJBlindfold.StopTargetScan(this.m_owner); }
}

@wrapMethod(HUDManager)
private final func ForceScannerModule(actor: wref<HUDActor>, shouldForce: Bool) {
  if shouldForce && AAJBlindfold.BlocksScanner(this.GetPlayer()) { return; }
  wrappedMethod(actor, shouldForce);
}

@wrapMethod(HUDManager)
public const final func CanPulse() -> Bool {
  return !AAJBlindfold.BlocksScanner(this.GetPlayer()) && wrappedMethod();
}

@wrapMethod(HUDManager)
protected final func JumpToTarget(inputVector: Vector4, opt dotThreshold: Float) {
  if AAJBlindfold.BlocksScanner(this.GetPlayer()) { return; }
  wrappedMethod(inputVector, dotThreshold);
}

@wrapMethod(FocusModeTaggingSystem)
public const final func CanTag() -> Bool {
  return !AAJBlindfold.BlocksScanner(GetPlayer(this.GetGameInstance())) && wrappedMethod();
}

@wrapMethod(FocusModeTaggingSystem)
protected cb func OnActionWithOwner(action: ListenerAction, consumer: ListenerActionConsumer, owner: wref<GameObject>) -> Bool {
  if Equals(ListenerAction.GetName(action), n"TagButton") && AAJBlindfold.BlocksScanner(owner) { return false; }
  return wrappedMethod(action, consumer, owner);
}

@wrapMethod(QuickhacksListGameController)
protected cb func OnQuickhackStarted(value: ref<RevealInteractionWheel>) -> Bool {
  if value.shouldReveal && AAJBlindfold.BlocksScanner(GetPlayer(this.m_gameInstance)) { return false; }
  return wrappedMethod(value);
}

@wrapMethod(QuickhacksListGameController)
protected cb func OnAction(action: ListenerAction, consumer: ListenerActionConsumer) -> Bool {
  if AAJBlindfold.BlocksScanner(GetPlayer(this.m_gameInstance)) { return false; }
  return wrappedMethod(action, consumer);
}

// Both the list (including shortcut/animation callbacks) and the quick slot
// can dispatch a cached command independently of the scene's menu-open check.
@wrapMethod(QuickhacksListGameController)
private final func ApplyQuickHack(shouldUseUI: Bool) -> Bool {
  if AAJBlindfold.BlocksScanner(GetPlayer(this.m_gameInstance)) { return false; }
  return wrappedMethod(shouldUseUI);
}

@wrapMethod(QuickSlotsManager)
private final func ApplyQuickHack(const command: script_ref<QuickSlotCommand>) {
  if AAJBlindfold.BlocksScanner(this.m_Player) { return; }
  wrappedMethod(command);
}
