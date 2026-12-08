// World-streamed building anchors are never owned/deleted by DynamicEntitySystem.
public class AAJPrisonWorld extends ScriptableService {
  // A registered world node is not necessarily an entity in FindEntityByID.
  // Read its authored transform even when the local physics region is unloaded.
  public final func Frame(facilityId: Int32, out frame: Transform) -> Bool {
    let node: GlobalNodeRef;
    if facilityId == 2 { node.hash = 5810502820999060616ul; }
    else { node.hash = 16103400703163909935ul; }
    return GameInstance.GetNodeTransform(GetGameInstance(), node, frame);
  }

  public final func Registered(facilityId: Int32) -> Bool {
    let frame: Transform;
    return this.Frame(facilityId, frame);
  }

  // Both authored cell floors top out at local Z=0. A street or a lower
  // storey below the annex cannot authorize a teleport into the cell.
  public final func SupportsLanding(point: Vector4) -> Bool {
    let start = point;
    let end = point;
    start.Z += 0.40;
    end.Z -= 0.45;
    let hit: TraceResult;
    if !GameInstance.GetSpatialQueriesSystem(GetGameInstance()).SyncRaycastByCollisionGroup(start, end, n"PlayerBlocker", hit, true, false) {
      return false;
    }
    let surface = Cast<Vector4>(hit.position);
    return AbsF(surface.Z - (point.Z - 0.04)) <= 0.10 && hit.normal.Z >= 0.8;
  }

  public final func StandingAtLanding(player: ref<PlayerPuppet>, point: Vector4) -> Bool {
    let feet = player.GetWorldPosition();
    let velocity = player.GetVelocity();
    return AbsF(feet.Z - point.Z) <= 0.30 && AbsF(velocity.Z) < 0.5;
  }

  public final func CanEnter(player: ref<PlayerPuppet>, facilityId: Int32, point: Vector4) -> Bool {
    if !IsDefined(player) { return false; }
    let velocity = player.GetVelocity();
    return Vector4.Distance(player.GetWorldPosition(), point) <= 32.0
      && AbsF(velocity.Z) < 0.5 && this.SupportsLanding(point)
      && this.WallHits(facilityId, n"PlayerBlocker") == 5 && this.WallHits(facilityId, n"NPCBlocker") == 5;
  }

  // Read-only status for the fallback UI, including when the Lua facility
  // controller is absent. It describes the streamed geometry only.
  public final func CollisionStatus(facilityId: Int32) -> CName {
    let frame: Transform;
    if !this.Frame(facilityId, frame) { return n"AAJ-UI-173"; }
    let point = Transform.TransformPoint(frame, new Vector4(0.0, 0.0, 0.04, 1.0));
    if !this.SupportsLanding(point) { return n"AAJ-UI-299"; }
    if this.WallHits(facilityId, n"PlayerBlocker") != 5 || this.WallHits(facilityId, n"NPCBlocker") != 5 {
      return n"AAJ-UI-300";
    }
    return n"AAJ-UI-301";
  }

  private final func WallHit(frame: Transform, x: Float, y: Float, dx: Float, dy: Float, group: CName) -> Bool {
    let center = Transform.TransformPoint(frame, new Vector4(x, y, 1.4, 1.0));
    let start = Transform.TransformPoint(frame, new Vector4(x-dx*0.6, y-dy*0.6, 1.4, 1.0));
    let end = Transform.TransformPoint(frame, new Vector4(x+dx*0.6, y+dy*0.6, 1.4, 1.0));
    let hit: TraceResult;
    if !GameInstance.GetSpatialQueriesSystem(GetGameInstance()).SyncRaycastByCollisionGroup(start, end, group, hit, true, false) {
      return false;
    }
    return Vector4.Distance(center, Cast<Vector4>(hit.position)) < 0.24;
  }

  // Physical queries, independent of AddObstacle handles. Never report ready
  // from an attached visual anchor alone; require all five wall segments.
  public final func WallHits(facilityId: Int32, group: CName) -> Int32 {
    let frame: Transform;
    if !this.Frame(facilityId, frame) { return 0; }
    let halfX = 3.14;
    let halfY = 2.64;
    let frontX = 1.875;
    let count = 0;
    if facilityId == 2 { halfX = 2.14; halfY = 1.94; frontX = 1.375; }
    if this.WallHit(frame, -halfX, 0.0, 1.0, 0.0, group) { count += 1; }
    if this.WallHit(frame, halfX, 0.0, 1.0, 0.0, group) { count += 1; }
    if this.WallHit(frame, 0.0, halfY, 0.0, 1.0, group) { count += 1; }
    if this.WallHit(frame, -frontX, -halfY, 0.0, 1.0, group) { count += 1; }
    if this.WallHit(frame, frontX, -halfY, 0.0, 1.0, group) { count += 1; }
    return count;
  }
}

// One observation sequence per accepted transfer. Restoring an arrest starts a new sequence.
public class AAJBookingArrival extends IScriptable {
  private let landed: Bool;
  private let lastDoor: EntityID;

  public static func AtDestination(player: ref<PlayerPuppet>, point: Vector4) -> Bool {
    return IsDefined(player) && Vector4.Distance(player.GetWorldPosition(), point) <= 2.0;
  }

  public final func Observe(player: ref<PlayerPuppet>, point: Vector4, door: ref<AAJNativeDoorProbe>,
    id: EntityID, facilityId: Int32, fixedWorld: Bool) -> Bool {
    let arrived = AAJBookingArrival.AtDestination(player, point) && IsDefined(door) && door.LockConfirmed(id, true);
    if !fixedWorld { return arrived; }
    let world = GameInstance.GetScriptableServiceContainer().GetService(n"AAJPrisonWorld") as AAJPrisonWorld;
    let landed = arrived && IsDefined(world) && world.StandingAtLanding(player, point) && world.CanEnter(player, facilityId, point);
    let confirmed = landed && this.landed && this.lastDoor == id;
    this.landed = landed;
    this.lastDoor = id;
    return confirmed;
  }
}
