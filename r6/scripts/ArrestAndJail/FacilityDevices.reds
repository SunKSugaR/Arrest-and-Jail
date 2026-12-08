// Inspect the whole facility before deleting anything. A player standing by
// the old cell must keep both devices until it is safe to change facilities.
public class AAJFacilityScan extends IScriptable {
  public let stale: array<EntityID>;
  public let occupied: Bool;
  public let spawning: Bool;

  public func Match(system: ref<DynamicEntitySystem>, tag: CName, wanted: Bool, point: Vector4,
                    yaw: Float, protectOld: Bool, playerPosition: Vector4) -> EntityID {
    let keep: EntityID;
    for id in system.GetTaggedIDs(tag) {
      let entity = system.GetEntity(id);
      if !IsDefined(entity) && system.IsSpawning(id) {
        this.spawning = true;
      } else {
        let same = false;
        if IsDefined(entity) {
          let position = entity.GetWorldPosition();
          let difference = entity.GetWorldYaw() - yaw;
          difference = difference - 360.0 * Cast<Float>(FloorF((difference + 180.0) / 360.0));
          same = wanted && Vector4.Distance(position, point) < 0.1 && AbsF(difference) < 0.1;
          if protectOld && (!wanted || Vector4.Distance(position, point) > 0.1) && Vector4.Distance(position, playerPosition) < 8.0 {
            this.occupied = true;
          }
        }
        if same && !EntityID.IsDefined(keep) { keep = id; }
        else { ArrayPush(this.stale, id); }
      }
    }
    return keep;
  }
}

public class AAJRetiringDevice extends IScriptable {
  public let id: EntityID;
  public let entity: wref<Entity>;
}

// Save-local system with transient IDs. Dynamic tags identify restored devices.
public class AAJFacilityDevices extends ScriptableSystem {
  public let bodyID: EntityID;
  public let doorID: EntityID;
  public let bedID: EntityID;
  public let doorLogic: Bool;
  public let bedInteraction: Bool;
  private let retiring: array<ref<AAJRetiringDevice>>;

  public func CheckDevices(probe: ref<AAJNativeDoorProbe>) -> String {
    this.doorLogic = IsDefined(probe) && probe.IsReady(this.doorID);
    this.bedInteraction = IsDefined(probe) && probe.IsBedReady(this.bedID);
    if !this.doorLogic || !this.bedInteraction {
      if IsDefined(probe) {
        if !this.doorLogic { probe.RequestInitialization(this.doorID); }
        if !this.bedInteraction { probe.RequestInitialization(this.bedID); }
      }
      return "native_device_not_ready";
    }
    if !probe.IsBedTagResolved(this.bedID) && !probe.RepairBedTag(this.bedID) { return "bed_scene_tag_unresolved"; }
    return "ready";
  }

  private func WaitingForDetach(system: ref<DynamicEntitySystem>) -> Bool {
    for device in this.retiring {
      if system.IsManaged(device.id) || IsDefined(system.GetEntity(device.id))
        || (IsDefined(device.entity) && device.entity.IsAttached()) { return true; }
    }
    ArrayClear(this.retiring);
    return false;
  }

  private func Retire(system: ref<DynamicEntitySystem>, ids: array<EntityID>) {
    for id in ids {
      let device = new AAJRetiringDevice();
      device.id = id;
      device.entity = system.GetEntity(id);
      if system.DeleteEntity(id) { ArrayPush(this.retiring, device); }
    }
  }

  public func RetireLegacyLab() -> Bool {
    let system = GameInstance.GetDynamicEntitySystem();
    if !IsDefined(system) || !system.IsReady() || !system.IsRestored() || this.WaitingForDetach(system) { return false; }
    let doors = system.GetTaggedIDs(n"aaj_native_door_probe_v1");
    let beds = system.GetTaggedIDs(n"aaj_lab_bed_anchor_v1");
    if ArraySize(doors) == 0 && ArraySize(beds) == 0 { return true; }
    this.Retire(system, doors);
    this.Retire(system, beds);
    return false;
  }

  private func Spawn(system: ref<DynamicEntitySystem>, tag: CName, path: ResRef, point: Vector4, yaw: Float) -> EntityID {
    let rotation: EulerAngles;
    rotation.Yaw = yaw;
    let spec = new DynamicEntitySpec();
    spec.templatePath = path;
    spec.position = point;
    spec.orientation = EulerAngles.ToQuat(rotation);
    spec.persistState = false;
    spec.persistSpawn = false;
    spec.alwaysSpawned = true;
    spec.spawnInView = true;
    spec.active = true;
    ArrayPush(spec.tags, tag);
    return system.CreateEntity(spec);
  }

  public func Ensure(playerPosition: Vector4, facility: Int32, fixedWorld: Bool, origin: Vector4, yaw: Float,
                     door: Vector4, doorYaw: Float, bed: Vector4, bedYaw: Float) -> String {
    let system = GameInstance.GetDynamicEntitySystem();
    if !IsDefined(system) || !system.IsReady() || !system.IsRestored() { return "dynamic_system_not_ready"; }
    if this.WaitingForDetach(system) { return "waiting_facility_detach"; }
    let scan = new AAJFacilityScan();
    let ordinary = scan.Match(system, n"arrest_jail_cell_static_v3", !fixedWorld && facility == 1, origin, yaw, fixedWorld || facility != 1, playerPosition);
    let severe = scan.Match(system, n"aaj_prison_severe_static_v1", !fixedWorld && facility == 2, origin, yaw, fixedWorld || facility != 2, playerPosition);
    let doorID = scan.Match(system, n"aaj_prison_native_door_v1", true, door, doorYaw, false, playerPosition);
    let bedID = scan.Match(system, n"aaj_lab_bed_anchor_v1", true, bed, bedYaw, true, playerPosition);
    scan.Match(system, n"arrest_jail_cell_static_v2", false, origin, yaw, false, playerPosition);
    scan.Match(system, n"arrest_jail_cell_door_v2", false, origin, yaw, false, playerPosition);
    scan.Match(system, n"aaj_native_door_probe_v1", false, origin, yaw, false, playerPosition);
    if scan.occupied { return "leave_current_facility_before_switch"; }
    if scan.spawning { return "waiting_facility_spawn"; }
    if ArraySize(scan.stale) > 0 {
      this.Retire(system, scan.stale);
      return "switching_facility";
    }
    this.bodyID = ordinary;
    if facility == 2 { this.bodyID = severe; }
    if !fixedWorld && !EntityID.IsDefined(this.bodyID) {
      if facility == 2 {
        this.bodyID = this.Spawn(system, n"aaj_prison_severe_static_v1", r"arrest_jail\\cell\\severe_static.ent", origin, yaw);
      } else {
        this.bodyID = this.Spawn(system, n"arrest_jail_cell_static_v3", r"arrest_jail\\cell\\cell_static.ent", origin, yaw);
      }
    }
    this.doorID = doorID;
    if !EntityID.IsDefined(doorID) {
      this.doorID = this.Spawn(system, n"aaj_prison_native_door_v1", r"base\\gameplay\\devices\\doors\\single_door\\single_door_1.ent", door, doorYaw);
    }
    this.bedID = bedID;
    if !EntityID.IsDefined(bedID) {
      this.bedID = this.Spawn(system, n"aaj_lab_bed_anchor_v1", r"arrest_jail\\native_lab\\bed.ent", bed, bedYaw);
    }
    if (!fixedWorld && !EntityID.IsDefined(this.bodyID)) || !EntityID.IsDefined(this.doorID) || !EntityID.IsDefined(this.bedID) {
      return "waiting_facility_spawn";
    }
    return "requested";
  }
}
