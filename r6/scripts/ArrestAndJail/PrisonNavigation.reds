// Physical boxes do not update the city's baked human navigation mesh.
// Own only our wall obstacles; leave the doorway to the native door device.
public class AAJNavigationWatchdog extends DelayCallback {
  public let service: wref<AAJPrisonNavigation>;
  public let generation: Int32;

  public func Call() {
    if IsDefined(this.service) { this.service.Check(this.generation); }
  }
}

public class AAJPrisonNavigation extends ScriptableService {
  private let owner: wref<Entity>;
  private let navigation: ref<NavigationSystem>;
  private let obstacles: array<ref<NavigationObstacle>>;
  private let delay: DelayID;
  private let pending: Bool;
  private let generation: Int32;
  private let origin: Vector4;
  private let yaw: Float;
  private let facilityId: Int32;
  private let fixedWorld: Bool;
  private let frame: WorldTransform;

  public static func Get() -> ref<AAJPrisonNavigation> {
    return GameInstance.GetScriptableServiceContainer().GetService(n"AAJPrisonNavigation") as AAJPrisonNavigation;
  }

  public final func Clear() {
    let i = 0;
    this.generation += 1;
    if this.pending {
      GameInstance.GetDelaySystem(GetGameInstance()).CancelCallback(this.delay);
      this.pending = false;
    }
    if IsDefined(this.navigation) {
      while i < ArraySize(this.obstacles) {
        this.navigation.RemoveObstacle(this.obstacles[i]);
        i += 1;
      }
    }
    ArrayClear(this.obstacles);
    this.owner = null;
    this.navigation = null;
  }

  public final func Count() -> Int32 { return ArraySize(this.obstacles); }

  private final func AddWall(x: Float, y: Float, dx: Float, dy: Float, length: Float, height: Float) -> Bool {
    // Overlapping cylinders cover the .28 m wall thickness without sealing
    // the 1.5 m opening. Positions are bottom centres, in the entity's frame.
    let radius = 0.20;
    let steps = CeilF((length - 2.0 * radius) / 0.25);
    let i = 0;
    let offset: Float;
    let local: Vector4;
    let world: Vector4;
    let obstacle: ref<NavigationObstacle>;
    while i <= steps {
      offset = -length / 2.0 + radius + (length - 2.0 * radius) * Cast<Float>(i) / Cast<Float>(steps);
      local = new Vector4(x + dx * offset, y + dy * offset, 0.0, 1.0);
      world = WorldPosition.ToVector4(WorldTransform.TransformPoint(this.frame, local));
      obstacle = this.navigation.AddObstacle(world, radius, height, NavGenAgentSize.Human);
      if !IsDefined(obstacle) { return false; }
      ArrayPush(this.obstacles, obstacle);
      i += 1;
    }
    return true;
  }

  private final func Schedule() {
    let callback = new AAJNavigationWatchdog();
    callback.service = this;
    callback.generation = this.generation;
    this.delay = GameInstance.GetDelaySystem(GetGameInstance()).DelayCallback(callback, 1.0, false);
    this.pending = true;
  }

  public final func Ensure(owner: ref<Entity>, opt facilityId: Int32, opt fixedWorld: Bool) -> Bool {
    if !IsDefined(owner) || !owner.IsAttached() { this.Clear(); return false; }
    let frame = owner.GetWorldTransform();
    if fixedWorld {
      let world = GameInstance.GetScriptableServiceContainer().GetService(n"AAJPrisonWorld") as AAJPrisonWorld;
      let nodeFrame: Transform;
      if !IsDefined(world) || !world.Frame(facilityId, nodeFrame) { this.Clear(); return false; }
      WorldTransform.SetPosition(frame, Transform.GetPosition(nodeFrame));
      WorldTransform.SetOrientation(frame, Transform.GetOrientation(nodeFrame));
    }
    let origin = WorldPosition.ToVector4(WorldTransform.GetWorldPosition(frame));
    let angles = Quaternion.ToEulerAngles(WorldTransform.GetOrientation(frame));
    let yaw = angles.Yaw;
    if this.owner == owner && this.facilityId == facilityId && Equals(this.fixedWorld, fixedWorld) && ArraySize(this.obstacles) > 0
      && Vector4.Distance(this.origin, origin) < 0.01
      && AbsF(this.yaw - yaw) < 0.01 { return true; }
    this.Clear();
    this.owner = owner;
    this.facilityId = facilityId;
    this.origin = origin;
    this.yaw = yaw;
    this.frame = frame;
    this.fixedWorld = fixedWorld;
    this.navigation = GameInstance.GetNavigationSystem(GetGameInstance());
    if !IsDefined(this.navigation) { this.Clear(); return false; }
    // Kept in sync with the five full-height COL_Wall_* boxes by validation.
    if facilityId == 2 {
      if !this.SevereWalls() { this.Clear(); return false; }
    } else {
    if !this.AddWall(-3.14, 0.0, 0.0, 1.0, 5.56, 3.1)
      || !this.AddWall(3.14, 0.0, 0.0, 1.0, 5.56, 3.1)
      || !this.AddWall(0.0, 2.64, 1.0, 0.0, 6.0, 3.1)
      || !this.AddWall(-1.875, -2.64, 1.0, 0.0, 2.25, 3.1)
      || !this.AddWall(1.875, -2.64, 1.0, 0.0, 2.25, 3.1) {
      this.Clear();
      return false;
    }
    }
    this.Schedule();
    return true;
  }

  public final func Check(generation: Int32) {
    if generation != this.generation { return; }
    this.pending = false;
    let player = GetPlayer(GetGameInstance());
    if !IsDefined(player) || !player.IsAttached() || !IsDefined(this.owner) || !this.owner.IsAttached() {
      this.Clear();
      return;
    }
    // Also follows a transform change when CET is paused during a scene.
    if !this.fixedWorld && (Vector4.Distance(this.origin, this.owner.GetWorldPosition()) >= 0.01
      || AbsF(this.yaw - this.owner.GetWorldYaw()) >= 0.01) {
      this.Ensure(this.owner, this.facilityId);
      return;
    }
    this.Schedule();
  }

  private final func SevereWalls() -> Bool {
    return this.AddWall(-2.14, 0.0, 0.0, 1.0, 4.16, 3.1)
      && this.AddWall(2.14, 0.0, 0.0, 1.0, 4.16, 3.1)
      && this.AddWall(0.0, 1.94, 1.0, 0.0, 4.0, 3.1)
      && this.AddWall(-1.375, -1.94, 1.0, 0.0, 1.25, 3.1)
      && this.AddWall(1.375, -1.94, 1.0, 0.0, 1.25, 3.1);
  }
}

@wrapMethod(PlayerPuppet)
protected cb func OnDetach() -> Bool {
  let service = AAJPrisonNavigation.Get();
  if IsDefined(service) { service.Clear(); }
  return wrappedMethod();
}
