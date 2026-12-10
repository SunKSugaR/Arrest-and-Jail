// Delivered to the player every frame by DelaySystem.TickOnEvent. A chained
// DelayCallbackNextFrame fired only once in game (2026-12-10), so the view
// froze until the next Tab press rebuilt it.
public class AAJBlindfoldTick extends TickableEvent {
  public let blindfold: wref<AAJBlindfold>;
  public let generation: Int32;
}

@addMethod(PlayerPuppet)
protected cb func OnAAJBlindfoldTick(evt: ref<AAJBlindfoldTick>) -> Bool {
  if IsDefined(evt.blindfold) { evt.blindfold.Frame(evt.generation, Equals(evt.GetState(), gameTickableEventState.LastTick)); }
  return false;
}

public class AAJBlindfold extends IScriptable {
  private let wearer: wref<PlayerPuppet>;
  private let window: wref<inkVirtualWindow>;
  private let canvas: ref<inkCanvas>;
  private let label: ref<inkText>;
  private let shade: ref<inkRectangle>;
  // LiDAR memory: world-space hits (W = sim time of the sample), oldest overwritten first.
  private let points: array<Vector4>;
  private let nextPoint: Int32;
  // What each point belongs to, parallel to points: world, person, vehicle or interactable.
  private let kinds: array<Int32>;
  private let field: ref<inkCanvas>;
  private let dots: array<ref<inkRectangle>>;
  private let sensing: Bool;
  private let frameGeneration: Int32;
  private let tick: DelayID;
  private let frames: Int32;
  // Per-dot draw cache: the sample time last drawn and whether the dot is shown.
  private let stamps: array<Float>;
  private let shown: array<Bool>;
  private let viewKnown: Bool;
  private let lastEye: Vector4;
  private let lastForward: Vector4;
  private let lastUp: Vector4;
  private let lastHalf: Float;
  // People are sensed from their skeleton, not their collision capsule.
  private let bodies: array<wref<NPCPuppet>>;
  private let nextBody: Int32;
  public let viewStatus: CName;
  private let settings: ref<AAJGameplaySettings>;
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
    this.field = null;
    ArrayClear(this.dots);
    ArrayClear(this.stamps);
    ArrayClear(this.shown);
    ArrayClear(this.bodies);
    this.viewKnown = false;
    this.scanning = false;
    this.StopSensing();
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
    ArrayClear(this.points);
    ArrayClear(this.kinds);
    this.nextPoint = 0;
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
    this.field = new inkCanvas();
    this.field.SetName(n"AAJBlindfoldPoints");
    this.field.SetAnchor(inkEAnchor.Fill);
    this.field.SetInteractive(false);
    this.field.SetVisible(false);
    this.field.Reparent(this.canvas);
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

  // The LiDAR view: each frame casts a few rays from the camera into the
  // configured range and remembers every hit in world space. Points stay where
  // they were sensed, so walking or turning produces real parallax. Nothing
  // outside the range is refreshed. The buffer is capped and the oldest point
  // is overwritten first, so unvisited places are gradually forgotten.
  public static func Capacity() -> Int32 { return 1200; }

  // Rays cast on each sensing frame, about 8 per frame on average.
  public static func RaysPerFrame() -> Int32 { return 24; }

  // New points are sensed on every third frame. Drawing runs every frame so points stay locked to the world.
  public static func SenseStride() -> Int32 { return 3; }

  public static func SenseFrame(frame: Int32) -> Bool { return frame % AAJBlindfold.SenseStride() == 1; }

  public static func KindWorld() -> Int32 { return 0; }

  public static func KindPerson() -> Int32 { return 1; }

  public static func KindVehicle() -> Int32 { return 2; }

  public static func KindInteractive() -> Int32 { return 3; }

  // Pale blue world, warm red people, amber vehicles and green things V can use.
  public static func KindColor(kind: Int32) -> HDRColor {
    if kind == AAJBlindfold.KindPerson() { return new HDRColor(1.0, 0.42, 0.32, 1.0); }
    if kind == AAJBlindfold.KindVehicle() { return new HDRColor(1.0, 0.78, 0.25, 1.0); }
    if kind == AAJBlindfold.KindInteractive() { return new HDRColor(0.40, 1.0, 0.55, 1.0); }
    return new HDRColor(0.70, 0.86, 1.0, 1.0);
  }

  public static func HitKind(entity: ref<Entity>) -> Int32 {
    if !IsDefined(entity) { return AAJBlindfold.KindWorld(); }
    if IsDefined(entity as ScriptedPuppet) { return AAJBlindfold.KindPerson(); }
    if IsDefined(entity as VehicleObject) { return AAJBlindfold.KindVehicle(); }
    if IsDefined(entity as Device) || IsDefined(entity as gameLootContainerBase)
      || IsDefined(entity as gameLootObject) || IsDefined(entity as ItemObject) {
      return AAJBlindfold.KindInteractive();
    }
    return AAJBlindfold.KindWorld();
  }

  // Nearby people are re-listed every this many frames and this many are sampled per frame.
  public static func BodyRefreshFrames() -> Int32 { return 15; }

  public static func BodiesPerFrame() -> Int32 { return 2; }

  public static func SamplesPerBody() -> Int32 { return 6; }

  // Dots whose camera and sample are unchanged refresh fade and size in this many staggered groups.
  public static func DrawPhases() -> Int32 { return 4; }

  // True when the camera has not moved or turned enough to shift any dot on screen.
  public static func SameView(eye: Vector4, lastEye: Vector4, forward: Vector4, lastForward: Vector4,
                              up: Vector4, lastUp: Vector4) -> Bool {
    let dx = eye.X - lastEye.X;
    let dy = eye.Y - lastEye.Y;
    let dz = eye.Z - lastEye.Z;
    if dx * dx + dy * dy + dz * dz > 0.000001 { return false; }
    let f = forward.X * lastForward.X + forward.Y * lastForward.Y + forward.Z * lastForward.Z;
    let u = up.X * lastUp.X + up.Y * lastUp.Y + up.Z * lastUp.Z;
    return f > 0.9999995 && u > 0.9999995;
  }

  // A skeleton sample counts only when the world ray reaches it, so walls still hide people.
  public static func BodyVisible(blocked: Bool, hitDistance: Float, sampleDistance: Float) -> Bool {
    return !blocked || hitDistance > sampleDistance - 0.2;
  }

  // Push a surface offset onto the side of the limb that faces the camera.
  public static func FacingOffset(offset: Vector4, toSample: Vector4) -> Vector4 {
    if offset.X * toSample.X + offset.Y * toSample.Y + offset.Z * toSample.Z > 0.0 {
      return new Vector4(-offset.X, -offset.Y, -offset.Z, 0.0);
    }
    return offset;
  }

  // Camera-relative offset to normalized view coordinates. X and Y are in
  // [-1, 1] across the screen, Z is the depth along the view and W is 1 only
  // in front of the camera. tanHalf is the tangent of half the vertical FOV.
  public static func ProjectPoint(offset: Vector4, forward: Vector4, right: Vector4, up: Vector4, tanHalf: Float, aspect: Float) -> Vector4 {
    let depth = offset.X * forward.X + offset.Y * forward.Y + offset.Z * forward.Z;
    if depth < 0.05 { return new Vector4(0.0, 0.0, depth, 0.0); }
    let x = (offset.X * right.X + offset.Y * right.Y + offset.Z * right.Z) / (depth * tanHalf * aspect);
    let y = (offset.X * up.X + offset.Y * up.Y + offset.Z * up.Z) / (depth * tanHalf);
    return new Vector4(x, y, depth, 1.0);
  }

  // Recently sensed points are full strength, then fade toward a dim floor.
  public static func PointOpacity(age: Float, distance: Float, range: Float) -> Float {
    let memory = age < 4.0 ? 1.0 : MaxF(0.2, 1.0 - (age - 4.0) / 26.0);
    let near = ClampF(1.0 - distance / MaxF(range, 0.5) * 0.65, 0.3, 1.0);
    return memory * near;
  }

  public static func PointSize(distance: Float) -> Float {
    return ClampF(16.0 / MaxF(distance, 0.1), 2.0, 9.0);
  }

  // Frames grows steadily while the view is live; points shows the memory filling up.
  public final func LidarDiagnostic() -> String {
    return s" lidarFrames=\(this.frames) lidarPoints=\(ArraySize(this.points))";
  }

  private final func Remember(point: Vector4, kind: Int32) {
    if ArraySize(this.points) < AAJBlindfold.Capacity() {
      ArrayPush(this.points, point);
      ArrayPush(this.kinds, kind);
      return;
    }
    this.points[this.nextPoint] = point;
    this.kinds[this.nextPoint] = kind;
    this.nextPoint = (this.nextPoint + 1) % AAJBlindfold.Capacity();
  }

  private final func StartSensing() {
    if this.sensing { return; }
    this.sensing = true;
    this.frameGeneration += 1;
    this.viewKnown = false;
    if IsDefined(this.field) { this.field.SetVisible(true); }
    this.ScheduleFrame();
  }

  private final func StopSensing() {
    if this.sensing {
      this.frameGeneration += 1;
      if IsDefined(this.wearer) { GameInstance.GetDelaySystem(this.wearer.GetGame()).CancelTick(this.tick); }
    }
    this.sensing = false;
    if IsDefined(this.field) { this.field.SetVisible(false); }
  }

  // One tick event per frame for up to ten minutes, re-armed on its last tick.
  private final func ScheduleFrame() {
    let evt = new AAJBlindfoldTick();
    evt.blindfold = this;
    evt.generation = this.frameGeneration;
    this.tick = GameInstance.GetDelaySystem(this.wearer.GetGame()).TickOnEvent(this.wearer, evt, 600.0);
  }

  public final func Frame(generation: Int32, last: Bool) {
    // A tick from a stopped or replaced loop is ignored; it ends on its own.
    if !this.sensing || generation != this.frameGeneration { return; }
    if !IsDefined(this.field) || !IsDefined(this.wearer) || !this.wearer.IsAttached() { return; }
    this.frames += 1;
    let game = this.wearer.GetGame();
    let cameras = GameInstance.GetCameraSystem(game);
    let eye: Transform;
    if cameras.GetActiveCameraWorldTransform(eye) {
      let forward = Quaternion.GetForward(eye.orientation);
      let right = Quaternion.GetRight(eye.orientation);
      let up = Quaternion.GetUp(eye.orientation);
      let fov = cameras.GetActiveCameraFOV();
      if fov < 1.0 { fov = 68.0; }
      let tanHalf = TanF(Deg2Rad(fov) * 0.5);
      let aspect = cameras.GetAspectRatio();
      if aspect < 0.1 { aspect = 16.0 / 9.0; }
      let now = EngineTime.ToFloat(GameInstance.GetSimTime(game));
      if AAJBlindfold.SenseFrame(this.frames) {
        this.Sample(game, eye.position, forward, right, up, tanHalf, aspect, now);
      }
      this.Draw(eye.position, forward, right, up, tanHalf, aspect, now);
    }
    if last { this.ScheduleFrame(); }
  }

  private final func Sample(game: GameInstance, origin: Vector4, forward: Vector4, right: Vector4, up: Vector4,
                            tanHalf: Float, aspect: Float, now: Float) {
    let range = this.settings.blindfoldRange;
    let filter: QueryFilter;
    // Visible world geometry only. PlayerBlocker and other invisible volumes are left out.
    QueryFilter.AddGroup(filter, n"Static");
    QueryFilter.AddGroup(filter, n"Dynamic");
    QueryFilter.AddGroup(filter, n"Terrain");
    QueryFilter.AddGroup(filter, n"Destructible");
    QueryFilter.AddGroup(filter, n"Collider");
    QueryFilter.AddGroup(filter, n"Vehicle");
    // The AI group is left out: its capsules turned people (and crowd cars) into balls.
    let queries = GameInstance.GetSpatialQueriesSystem(game);
    let ray = 0;
    while ray < AAJBlindfold.RaysPerFrame() {
      // Slightly wider than the view, so a turn reveals points sensed just off screen.
      let sx = RandRangeF(-1.15, 1.15);
      let sy = RandRangeF(-1.15, 1.15);
      let direction = Vector4.Normalize(forward + right * (sx * tanHalf * aspect) + up * (sy * tanHalf));
      let hit: TraceResult;
      if queries.SyncRaycastByQueryFilter(origin, origin + direction * range, filter, hit) && TraceResult.IsValid(hit) {
        let point = Vector4.Vector3To4(hit.position);
        point.W = now;
        this.Remember(point, AAJBlindfold.HitKind(TraceResult.GetHitEntity(hit)));
      }
      ray += 1;
    }
    this.SampleBodies(origin, forward, right, up, tanHalf, aspect, now, range, filter);
  }

  private final func SampleBodies(origin: Vector4, forward: Vector4, right: Vector4, up: Vector4,
                                  tanHalf: Float, aspect: Float, now: Float, range: Float, filter: QueryFilter) {
    if this.frames % AAJBlindfold.BodyRefreshFrames() == 1 {
      ArrayClear(this.bodies);
      let found = this.wearer.GetNPCsAroundObject(range + 1.0);
      for npc in found { ArrayPush(this.bodies, npc); }
    }
    let count = ArraySize(this.bodies);
    let budget = count < AAJBlindfold.BodiesPerFrame() ? count : AAJBlindfold.BodiesPerFrame();
    let n = 0;
    while n < budget {
      this.nextBody = (this.nextBody + 1) % ArraySize(this.bodies);
      let npc = this.bodies[this.nextBody];
      if IsDefined(npc) && npc.IsAttached() {
        this.SampleBody(npc, origin, forward, right, up, tanHalf, aspect, now, range, filter);
      }
      n += 1;
    }
  }

  private final func Joint(slots: ref<SlotComponent>, name: CName, out position: Vector4) -> Bool {
    let t: WorldTransform;
    if !slots.GetSlotTransform(name, t) { return false; }
    position = WorldPosition.ToVector4(WorldTransform.GetWorldPosition(t));
    return true;
  }

  // Pick a limb segment with probability proportional to its surface, from cumulative weights.
  public static func PickSegment(weights: array<Float>, roll: Float) -> Int32 {
    let i = 0;
    while i < ArraySize(weights) - 1 && roll >= weights[i] { i += 1; }
    return i;
  }

  private final func AddLimb(starts: script_ref<array<Vector4>>, ends: script_ref<array<Vector4>>,
                             widths: script_ref<array<Float>>, depths: script_ref<array<Float>>,
                             weights: script_ref<array<Float>>, a: Vector4, b: Vector4, width: Float, depth: Float) {
    let size = ArraySize(Deref(weights));
    let total = size > 0 ? Deref(weights)[size - 1] : 0.0;
    let length = MaxF(Vector4.Distance(a, b), width);
    ArrayPush(Deref(starts), a);
    ArrayPush(Deref(ends), b);
    ArrayPush(Deref(widths), width);
    ArrayPush(Deref(depths), depth);
    ArrayPush(Deref(weights), total + length * (width + depth));
  }

  private final func SampleBody(npc: ref<NPCPuppet>, origin: Vector4, forward: Vector4, right: Vector4, up: Vector4,
                                tanHalf: Float, aspect: Float, now: Float, range: Float, filter: QueryFilter) {
    let slots = npc.GetSlotComponent();
    if !IsDefined(slots) { return; }
    let head: Vector4;
    let chest: Vector4;
    let hips: Vector4;
    let joint: Vector4;
    if !this.Joint(slots, n"Chest", chest) || !this.Joint(slots, n"Hips", hips) { return; }
    let feet = npc.GetWorldPosition();
    let ground = feet.Z + 0.04;
    let side = npc.GetWorldRight();
    let front = npc.GetWorldForward();
    let lift = new Vector4(0.0, 0.0, 0.12, 0.0);
    // Limbs are elliptic tubes (width along the body's right, depth along its forward).
    // Depth 0 marks a sphere. A slot this rig lacks is skipped.
    let starts: array<Vector4>;
    let ends: array<Vector4>;
    let widths: array<Float>;
    let depths: array<Float>;
    let weights: array<Float>;
    this.AddLimb(starts, ends, widths, depths, weights, chest + lift, hips, 0.16, 0.10);
    if this.Joint(slots, n"Head", head) {
      this.AddLimb(starts, ends, widths, depths, weights, head, head, 0.10, 0.0);
      this.AddLimb(starts, ends, widths, depths, weights, head, chest + lift, 0.05, 0.05);
    }
    let shoulderRight = chest + lift + side * 0.18;
    let shoulderLeft = chest + lift - side * 0.18;
    let handRight: Vector4;
    let hasRight = this.Joint(slots, n"RightHand", handRight);
    if hasRight { this.AddLimb(starts, ends, widths, depths, weights, shoulderRight, handRight, 0.05, 0.05); }
    if this.Joint(slots, n"LeftHand", joint) {
      this.AddLimb(starts, ends, widths, depths, weights, shoulderLeft, joint, 0.05, 0.05);
    } else if hasRight {
      // Mirror the right arm when the rig has no left-hand slot.
      let reach = handRight - chest;
      let across = reach.X * side.X + reach.Y * side.Y + reach.Z * side.Z;
      this.AddLimb(starts, ends, widths, depths, weights, shoulderLeft, handRight - side * (2.0 * across), 0.05, 0.05);
    }
    let legs: array<CName>;
    ArrayPush(legs, n"LegLeft");
    ArrayPush(legs, n"LegRight");
    for leg in legs {
      if this.Joint(slots, leg, joint) {
        let out = joint - hips;
        let hip = hips + side * ((out.X * side.X + out.Y * side.Y >= 0.0) ? 0.09 : -0.09);
        this.AddLimb(starts, ends, widths, depths, weights, hip, joint, 0.075, 0.075);
        this.AddLimb(starts, ends, widths, depths, weights, joint, new Vector4(joint.X, joint.Y, ground, 0.0), 0.06, 0.06);
      }
    }
    let total = weights[ArraySize(weights) - 1];
    let queries = GameInstance.GetSpatialQueriesSystem(this.wearer.GetGame());
    let k = 0;
    while k < AAJBlindfold.SamplesPerBody() {
      let s = AAJBlindfold.PickSegment(weights, RandRangeF(0.0, total));
      let a = starts[s];
      let along = ends[s] - a;
      let core = a + along * RandRangeF(0.0, 1.0);
      let toSample = new Vector4(core.X - origin.X, core.Y - origin.Y, core.Z - origin.Z, 0.0);
      let shell: Vector4;
      if depths[s] <= 0.0 {
        shell = Vector4.Normalize(new Vector4(RandRangeF(-1.0, 1.0), RandRangeF(-1.0, 1.0), RandRangeF(-1.0, 1.0), 0.0)) * widths[s];
      } else {
        let angle = RandRangeF(0.0, 6.2831853);
        shell = side * (CosF(angle) * widths[s]) + front * (SinF(angle) * depths[s]);
      }
      let surface = core + AAJBlindfold.FacingOffset(shell, toSample);
      let offset = new Vector4(surface.X - origin.X, surface.Y - origin.Y, surface.Z - origin.Z, 0.0);
      let distance = Vector4.Length(offset);
      let view = AAJBlindfold.ProjectPoint(offset, forward, right, up, tanHalf, aspect);
      if distance <= range && view.W > 0.5 && AbsF(view.X) < 1.15 && AbsF(view.Y) < 1.15 {
        let hit: TraceResult;
        let blocked = queries.SyncRaycastByQueryFilter(origin, surface, filter, hit) && TraceResult.IsValid(hit);
        let hitDistance = blocked ? Vector4.Length(Vector4.Vector3To4(hit.position) - origin) : 0.0;
        if AAJBlindfold.BodyVisible(blocked, hitDistance, distance) {
          surface.W = now;
          this.Remember(surface, AAJBlindfold.KindPerson());
        }
      }
      k += 1;
    }
  }

  private final func Draw(origin: Vector4, forward: Vector4, right: Vector4, up: Vector4,
                          tanHalf: Float, aspect: Float, now: Float) {
    let area = this.window.GetSize();
    let half = area.Y > 1.0 ? area.Y * 0.5 : 1080.0;
    while ArraySize(this.dots) < ArraySize(this.points) {
      let dot = new inkRectangle();
      dot.SetAnchor(inkEAnchor.Centered);
      dot.SetAnchorPoint(0.5, 0.5);
      dot.SetInteractive(false);
      dot.SetVisible(false);
      dot.Reparent(this.field);
      ArrayPush(this.dots, dot);
    }
    while ArraySize(this.stamps) < ArraySize(this.dots) {
      ArrayPush(this.stamps, -1.0);
      ArrayPush(this.shown, false);
    }
    // Standing still, only new samples and one staggered group per frame touch ink.
    let moved = !this.viewKnown || AbsF(half - this.lastHalf) > 0.5
      || !AAJBlindfold.SameView(origin, this.lastEye, forward, this.lastForward, up, this.lastUp);
    this.viewKnown = true;
    this.lastEye = origin;
    this.lastForward = forward;
    this.lastUp = up;
    this.lastHalf = half;
    let range = this.settings.blindfoldRange;
    let phase = this.frames % AAJBlindfold.DrawPhases();
    let i = 0;
    while i < ArraySize(this.points) {
      let point = this.points[i];
      let fresh = point.W != this.stamps[i];
      let refresh = i % AAJBlindfold.DrawPhases() == phase;
      if moved || fresh || refresh {
        this.stamps[i] = point.W;
        let offset = new Vector4(point.X - origin.X, point.Y - origin.Y, point.Z - origin.Z, 0.0);
        let view = AAJBlindfold.ProjectPoint(offset, forward, right, up, tanHalf, aspect);
        let dot = this.dots[i];
        if view.W < 0.5 || AbsF(view.X) > 1.05 || AbsF(view.Y) > 1.05 {
          if this.shown[i] { dot.SetVisible(false); this.shown[i] = false; }
        } else {
          let appear = !this.shown[i];
          if moved || fresh || appear { dot.SetTranslation(view.X * half * aspect, -view.Y * half); }
          if fresh { dot.SetTintColor(AAJBlindfold.KindColor(this.kinds[i])); }
          if fresh || appear || refresh {
            let distance = Vector4.Length(offset);
            let size = AAJBlindfold.PointSize(distance);
            dot.SetSize(size, size);
            dot.SetOpacity(AAJBlindfold.PointOpacity(now - point.W, distance, range));
          }
          if appear { dot.SetVisible(true); this.shown[i] = true; }
        }
      }
      i += 1;
    }
  }

  public final func Update(player: ref<PlayerPuppet>, show: Bool) -> Bool {
    if this.wearer != player {
      this.Remove();
      this.wearer = player;
      let bridge = GameInstance.GetScriptableServiceContainer().GetService(n"AAJSettingsBridge") as AAJSettingsBridge;
      this.settings = bridge.GetSettings();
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
      this.viewStatus = n"menu";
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
    if !IsDefined(parent) { this.ClearCanvas(); this.viewStatus = n"waiting_for_hud"; return false; }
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
    if show && !scan && !IsDefined(GetMountedVehicle(player)) && !player.GetTakeOverControlSystem().IsDeviceControlled() {
      this.shade.SetOpacity(1.0);
      if this.settings.blindfoldRange > 0.0 {
        this.StartSensing();
        this.viewStatus = n"lidar_view";
      } else {
        this.StopSensing();
        this.viewStatus = n"blackout";
      }
    } else {
      this.StopSensing();
      this.shade.SetOpacity(1.0);
      this.viewStatus = n"blackout";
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
