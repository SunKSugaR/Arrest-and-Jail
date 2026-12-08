public abstract class AAJCellLayout {
  public static func Point(x: Float, y: Float, z: Float, yaw: Float) -> ref<AAJSavedPosition> {
    let p = new AAJSavedPosition();
    p.x = RoundF(x * 1000.0);
    p.y = RoundF(y * 1000.0);
    p.z = RoundF(z * 1000.0);
    p.yaw = RoundF(yaw * 1000.0);
    return p;
  }

  public static func Vector(p: ref<AAJSavedPosition>) -> Vector4 {
    return new Vector4(Cast<Float>(p.x) / 1000.0, Cast<Float>(p.y) / 1000.0, Cast<Float>(p.z) / 1000.0, 1.0);
  }

  public static func Here(player: ref<PlayerPuppet>) -> ref<AAJSavedPosition> {
    let pos = player.GetWorldPosition();
    return AAJCellLayout.Point(pos.X, pos.Y, pos.Z, player.GetWorldYaw());
  }

  public static func Origin(id: Int32) -> ref<AAJSavedPosition> {
    if id == 2 { return AAJCellLayout.Point(-562.71, -651.72, 7.6, 54.0); }
    return AAJCellLayout.Point(-568.0, -659.0, 7.6, 54.0);
  }

  public static func Approach() -> ref<AAJSavedPosition> { return AAJCellLayout.Point(-555.0, -675.0, 9.0, 54.0); }

  public static func Same(a: ref<AAJSavedPosition>, b: ref<AAJSavedPosition>) -> Bool {
    if !IsDefined(a) || !IsDefined(b) { return false; }
    let yaw = Cast<Float>(a.yaw - b.yaw) / 1000.0;
    yaw -= 360.0 * Cast<Float>(FloorF((yaw + 180.0) / 360.0));
    return Vector4.Distance(AAJCellLayout.Vector(a), AAJCellLayout.Vector(b)) < 0.01 && AbsF(yaw) < 0.01;
  }

  public static func Offset(origin: ref<AAJSavedPosition>, x: Float, y: Float, yaw: Float) -> ref<AAJSavedPosition> {
    let degrees = Cast<Float>(origin.yaw) / 1000.0;
    let angle = Deg2Rad(degrees);
    let p = AAJCellLayout.Vector(origin);
    return AAJCellLayout.Point(p.X + x * CosF(angle) - y * SinF(angle), p.Y + x * SinF(angle) + y * CosF(angle), p.Z + 0.04, degrees + yaw);
  }

  public static func Jail(origin: ref<AAJSavedPosition>, severe: Bool) -> ref<AAJSavedPosition> {
    return AAJCellLayout.Offset(origin, severe ? 0.7 : 0.0, severe ? -0.25 : 0.10, 0.0);
  }

  public static func Place(s: ref<AAJSentenceSnapshot>) {
    let severe = s.facilityId == 2;
    s.prisonMode = 1;
    s.roomOrigin = AAJCellLayout.Origin(s.facilityId);
    s.jail = AAJCellLayout.Jail(s.roomOrigin, severe);
    s.bed = AAJCellLayout.Offset(s.roomOrigin, severe ? 0.15 : -1.30, severe ? 0.35 : 0.88, -90.0);
    s.gate = AAJCellLayout.Offset(s.roomOrigin, 0.0, severe ? -1.02 : -1.72, 180.0);
    s.release = AAJCellLayout.Offset(s.roomOrigin, 0.0, severe ? -3.15 : -3.85, 180.0);
    s.returnPoint = s.origin;
  }

  public static func Distance(player: ref<PlayerPuppet>, point: ref<AAJSavedPosition>) -> Float {
    if !AAJSavedPosition.Valid(point) { return -1.0; }
    return Vector4.Distance(player.GetWorldPosition(), AAJCellLayout.Vector(point));
  }

  public static func Below(player: ref<PlayerPuppet>, point: ref<AAJSavedPosition>) -> Bool {
    let diff = player.GetWorldPosition() - AAJCellLayout.Vector(point);
    return AAJArrestTransfer.BelowLanding(diff.X, diff.Y, diff.Z);
  }
}

// Preferences may be imported/exported by the optional CET file adapter.
public class AAJFacilityPreferences extends IScriptable {
  public let selected: Int32 = 1;
  public let activeOrigin: ref<AAJSavedPosition>;
  public let previewReturn: ref<AAJSavedPosition>;

  public static func ImportedPoint(id: TweakDBID) -> ref<AAJSavedPosition> {
    if !TweakDBInterface.GetBool(id + t"_valid", false) { return null; }
    let p = new AAJSavedPosition();
    p.x = TweakDBInterface.GetInt(id + t"_x", 0);
    p.y = TweakDBInterface.GetInt(id + t"_y", 0);
    p.z = TweakDBInterface.GetInt(id + t"_z", 0);
    p.yaw = TweakDBInterface.GetInt(id + t"_yaw", 0);
    return AAJSavedPosition.Valid(p) ? p : null;
  }

  public func Restore(q: ref<QuestsSystem>) {
    this.selected = q.GetFact(n"arrest_jail_v1_prefSelected");
    if this.selected == 1 || this.selected == 2 {
      this.activeOrigin = AAJSavedPosition.Read(q, "arrest_jail_v1_prefActive");
      this.previewReturn = AAJSavedPosition.Read(q, "arrest_jail_v1_prefReturn");
    } else {
      this.selected = TweakDBInterface.GetInt(t"AAJPersonal.selected", 1) == 2 ? 2 : 1;
      this.activeOrigin = AAJFacilityPreferences.ImportedPoint(t"AAJPersonal.activeOrigin");
      this.previewReturn = AAJFacilityPreferences.ImportedPoint(t"AAJPersonal.previewReturn");
    }
  }

  public func Save(q: ref<QuestsSystem>) {
    q.SetFact(n"arrest_jail_v1_prefActive_valid", 0);
    q.SetFact(n"arrest_jail_v1_prefReturn_valid", 0);
    AAJSavedPosition.Write(q, "arrest_jail_v1_prefActive", this.activeOrigin);
    AAJSavedPosition.Write(q, "arrest_jail_v1_prefReturn", this.previewReturn);
    q.SetFact(n"arrest_jail_v1_prefSelected", this.selected);
  }
}

public class AAJFacilityRuntime extends IScriptable {
  public let id: Int32;
  public let origin: ref<AAJSavedPosition>;
  public let fixed: Bool;
  public let ready: Bool;
  public let devicesReady: Bool;
  public let floorReady: Bool;
  public let bodyAttached: Bool;
  public let doorAttached: Bool;
  public let bedAttached: Bool;
  public let wallNPC: Int32;
  public let wallPlayer: Int32;
  public let reason: String;
  public let owner: ref<AAJFacilityDevices>;
  public let probe: ref<AAJNativeDoorProbe>;
  public let world: ref<AAJPrisonWorld>;
  public let visiting: Bool;
  private let visitElapsed: Float;
  private let requested: Bool;
  private let wallTimer: Float;
  private let age: Float;
  private let unready: Float;
  private let retries: Int32;
  private let failed: Bool;
  private let retryWait: Float;

  public func Reset() {
    this.ready = false;
    this.devicesReady = false;
    this.requested = false;
    this.failed = false;
    this.unready = 0.0;
    this.age = 0.0;
    this.retryWait = 0.0;
    this.retries = 0;
    this.wallTimer = 2.0;
    this.id = 0;
    this.origin = null;
    AAJPrisonNavigation.Get().Clear();
  }

  public func Update(player: ref<PlayerPuppet>, state: ref<AAJSentenceSnapshot>, pref: ref<AAJFacilityPreferences>, recapture: Bool, dt: Float) {
    let saved = state.phase != 0 && state.prisonMode == 1;
    let id = saved ? (state.facilityId == 2 ? 2 : 1) : pref.selected;
    let fixedOrigin = AAJCellLayout.Origin(id);
    let origin = saved ? state.roomOrigin : pref.activeOrigin;
    if !saved && (!AAJSavedPosition.Valid(origin) || (!AAJCellLayout.Same(origin, fixedOrigin) && AAJCellLayout.Distance(player, origin) >= 8.0)) {
      if IsDefined(pref.activeOrigin) { pref.activeOrigin = null; AAJSession.Get().OnFacilityPreferences(pref); }
      origin = fixedOrigin;
    }
    this.ready = false;
    this.devicesReady = false;
    if !AAJSavedPosition.Valid(origin) { this.reason = "not_configured"; return; }
    if this.id != id && IsDefined(this.origin) && AAJCellLayout.Distance(player, this.origin) < 8.0 {
      this.reason = "leave_current_facility_before_switch";
      return;
    }
    if this.id != id || !AAJCellLayout.Same(this.origin, origin) {
      this.Reset();
      this.id = id;
      this.origin = origin;
      this.fixed = AAJCellLayout.Same(origin, fixedOrigin);
    }
    if this.failed {
      this.retryWait += dt;
      if this.retryWait < 2.0 { return; }
      dt = this.retryWait;
      this.retryWait = 0.0;
    }
    let system = GameInstance.GetDynamicEntitySystem();
    if !IsDefined(system) || !system.IsReady() || !system.IsRestored() { this.reason = "dynamic_system_not_ready"; return; }
    this.owner = GameInstance.GetScriptableSystemsContainer(player.GetGame()).Get(n"AAJFacilityDevices") as AAJFacilityDevices;
    if !IsDefined(this.owner) { this.reason = "facility_system_unavailable"; return; }
    if !this.requested {
      let door = AAJCellLayout.Offset(origin, 0.75, id == 2 ? -1.97 : -2.67, 0.0);
      let bed = AAJCellLayout.Offset(origin, id == 2 ? -1.0 : -2.15, id == 2 ? 0.45 : 1.0, 180.0);
      this.reason = this.owner.Ensure(player.GetWorldPosition(), id, this.fixed, AAJCellLayout.Vector(origin), Cast<Float>(origin.yaw) / 1000.0,
        AAJCellLayout.Vector(door), Cast<Float>(door.yaw) / 1000.0, AAJCellLayout.Vector(bed), Cast<Float>(bed.yaw) / 1000.0);
      this.requested = Equals(this.reason, "requested");
      if !this.requested { return; }
    }
    if saved && (pref.selected != id || !AAJCellLayout.Same(pref.activeOrigin, origin)) {
      pref.selected = id;
      pref.activeOrigin = origin;
      AAJSession.Get().OnFacilityPreferences(pref);
    }
    let services = GameInstance.GetScriptableServiceContainer();
    this.probe = services.GetService(n"AAJNativeDoorProbe") as AAJNativeDoorProbe;
    this.world = services.GetService(n"AAJPrisonWorld") as AAJPrisonWorld;
    let body: ref<Entity>;
    if !this.fixed { body = system.GetEntity(this.owner.bodyID); }
    let door = system.GetEntity(this.owner.doorID);
    let bed = system.GetEntity(this.owner.bedID);
    this.bodyAttached = this.fixed ? IsDefined(this.world) && this.world.Registered(id) : IsDefined(body) && body.IsAttached() && system.IsSpawned(this.owner.bodyID);
    this.doorAttached = IsDefined(door) && door.IsAttached() && system.IsSpawned(this.owner.doorID);
    this.bedAttached = IsDefined(bed) && bed.IsAttached() && system.IsSpawned(this.owner.bedID);
    this.age += dt;
    this.reason = this.fixed && !this.bodyAttached ? "world_node_not_registered" : "entities_not_attached_or_spawned";
    if this.age >= 1.0 && this.bodyAttached && this.doorAttached && this.bedAttached {
      this.reason = this.owner.CheckDevices(this.probe);
      this.devicesReady = Equals(this.reason, "ready");
    }
    this.ready = this.devicesReady;
    if this.fixed && this.devicesReady {
      this.wallTimer += dt;
      if this.wallTimer >= 2.0 {
        this.wallTimer = 0.0;
        this.wallNPC = this.world.WallHits(id, n"NPCBlocker");
        this.wallPlayer = this.world.WallHits(id, n"PlayerBlocker");
      }
      let jail = saved ? state.jail : AAJCellLayout.Jail(origin, id == 2);
      this.floorReady = AAJSavedPosition.Valid(jail) && this.world.SupportsLanding(AAJCellLayout.Vector(jail));
      this.ready = this.floorReady && this.wallNPC == 5 && this.wallPlayer == 5;
      if !this.ready { this.reason = "world_collision_not_ready"; }
    }
    let nav = AAJPrisonNavigation.Get();
    if this.ready {
      nav.Ensure(this.fixed ? door : body, id, this.fixed);
      this.unready = 0.0;
      this.failed = false;
      this.ready = this.owner.UpdateDoor(GameInstance.GetQuestsSystem(player.GetGame()), this.probe, this.world, recapture, dt);
      if !this.ready { this.reason = "door_request_rejected"; }
    } else {
      nav.Clear();
      this.unready += dt;
      if this.unready >= 15.0 && !this.failed && NotEquals(this.reason, "world_collision_not_ready") {
        this.failed = true;
        AAJSession.Get().GameplayNotice(n"AAJ-UI-165");
      }
      if this.unready >= 25.0 && this.retries < 3 && (state.phase == 0 || state.phase == 3)
        && ((!this.fixed && !IsDefined(body)) || !IsDefined(door) || !IsDefined(bed)) && !AAJOwnedSleep.Active(GameInstance.GetQuestsSystem(player.GetGame())) {
        this.requested = false;
        this.unready = 0.0;
        this.age = 0.0;
        this.retries += 1;
      }
    }
  }

  public func EntryReady(player: ref<PlayerPuppet>, jail: ref<AAJSavedPosition>) -> Bool {
    return this.ready && (!this.fixed || this.world.CanEnter(player, this.id, AAJCellLayout.Vector(jail)));
  }

  public func Open() -> Bool { return this.ready && this.probe.CanWalkOut(this.owner.doorID); }

  public func Status() -> CName {
    if this.visiting { return n"AAJ-UI-171"; }
    if this.ready { return n"AAJ-UI-170"; }
    if this.devicesReady && this.fixed { return this.floorReady ? n"AAJ-UI-172" : n"AAJ-UI-299"; }
    if Equals(this.reason, "world_node_not_registered") { return n"AAJ-UI-173"; }
    return n"AAJ-UI-174";
  }

  public func Visit(player: ref<PlayerPuppet>, pref: ref<AAJFacilityPreferences>) -> CName {
    if this.visiting { return n"AAJ-UI-176"; }
    if !this.ready && !(this.fixed && this.devicesReady) { return this.Status(); }
    pref.previewReturn = AAJCellLayout.Here(player);
    AAJSession.Get().OnFacilityPreferences(pref);
    let jail = AAJCellLayout.Jail(this.origin, this.id == 2);
    if this.EntryReady(player, jail) { AAJArrestTransfer.TeleportSaved(player, jail); return n""; }
    this.visiting = true;
    this.visitElapsed = 0.0;
    AAJArrestTransfer.TeleportSaved(player, AAJCellLayout.Approach());
    return n"AAJ-UI-177";
  }

  public func UpdateVisit(player: ref<PlayerPuppet>, pref: ref<AAJFacilityPreferences>, phase: Int32, dt: Float) {
    if !this.visiting { return; }
    this.visitElapsed += dt;
    if phase != 0 || AAJCellLayout.Below(player, AAJCellLayout.Approach()) {
      this.ReturnVisit(player, pref);
      return;
    }
    let jail = AAJCellLayout.Jail(this.origin, this.id == 2);
    if this.EntryReady(player, jail) {
      this.visiting = false;
      AAJArrestTransfer.TeleportSaved(player, jail);
      AAJSession.Get().GameplayNotice(n"AAJ-UI-178");
    } else {
      if this.visitElapsed >= 30.0 { this.ReturnVisit(player, pref); AAJSession.Get().GameplayNotice(n"AAJ-UI-179"); }
    }
  }

  public func ReturnVisit(player: ref<PlayerPuppet>, pref: ref<AAJFacilityPreferences>) {
    this.visiting = false;
    if AAJSavedPosition.Valid(pref.previewReturn) { AAJArrestTransfer.TeleportSaved(player, pref.previewReturn); }
  }
}
