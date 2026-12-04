// Native devices spawned by AAJ only; other doors are untouched.
// Uses vanilla device actions; never rotates a mesh or synthesizes an F-key hint.
@addMethod(DoorControllerPS)
public final func AAJProbeSetSentenceLocked(locked: Bool) -> Bool {
  let system = GameInstance.GetDynamicEntitySystem();
  let action: ref<ScriptableDeviceAction>;
  if !IsDefined(system) || !system.IsTagged(this.GetMyEntityID(), n"aaj_prison_native_door_v1") {
    return false;
  }
  if !this.IsLogicReady() { return false; }
  this.m_doorProperties.m_doorType = EDoorType.INTERACTIVE;
  this.m_doorProperties.m_doorTypeSideOne = EDoorType.NONE;
  this.m_doorProperties.m_doorTypeSideTwo = EDoorType.NONE;
  this.m_doorProperties.m_automaticallyClosesItself = false;
  this.m_doorProperties.m_canPlayerToggleLockState = false;
  this.m_doorProperties.m_canPlayerToggleSealState = false;
  this.m_doorProperties.m_canPlayerRemotelyAuthorize = false;
  this.m_doorProperties.m_canPayToUnlock = false;
  if locked {
    action = this.GetQuestActionByName(n"ForceClose") as ScriptableDeviceAction;
    if !IsDefined(action) { return false; }
    this.ExecutePSAction(action, this);
    action = this.GetQuestActionByName(n"ForceLock") as ScriptableDeviceAction;
  } else {
    // Eligibility to open is separate from the player's normal Open interaction.
    action = this.GetQuestActionByName(n"ForceUnlock") as ScriptableDeviceAction;
  }
  if !IsDefined(action) { return false; }
  this.ExecutePSAction(action, this);
  return true; // Request queued. Caller must verify IsLocked/IsOpen afterwards.
}

public class AAJNativeDoorProbe extends ScriptableService {
  private final func ResolveBed(id: EntityID) -> ref<GenericDevice> {
    let system = GameInstance.GetDynamicEntitySystem();
    if !IsDefined(system) || !system.IsTagged(id, n"aaj_lab_bed_anchor_v1") { return null; }
    return system.GetEntity(id) as GenericDevice;
  }

  public final func IsBedReady(id: EntityID) -> Bool {
    let bed = this.ResolveBed(id);
    return IsDefined(bed) && bed.IsAttached() && bed.AAJBedInteractionReady();
  }

  public final func IsBedTagResolved(id: EntityID) -> Bool {
    let bed = this.ResolveBed(id);
    if !IsDefined(bed) { return false; }
    return GameInstance.GetGameTagSystem(bed.GetGame()).GetAnyMatchingEntity(n"aaj_lab_bed_anchor_v1") == bed;
  }

  public final func RepairBedTag(id: EntityID) -> Bool {
    let system = GameInstance.GetDynamicEntitySystem();
    let bed = this.ResolveBed(id);
    if !IsDefined(bed) || !bed.IsAttached() { return false; }
    if this.IsBedTagResolved(id) { return true; }
    // Codeware keeps its own tag index. Re-register only OUR bed so the engine
    // TagSystem can also resolve the scene anchor after dynamic spawning.
    system.UnassignTag(id, n"aaj_lab_bed_anchor_v1");
    system.AssignTag(id, n"aaj_lab_bed_anchor_v1");
    return this.IsBedTagResolved(id);
  }

  public final func RefreshBed(id: EntityID) -> Bool {
    let bed = this.ResolveBed(id);
    if !IsDefined(bed) || !bed.AAJBedInteractionReady() { return false; }
    bed.AAJRefreshSleepChoice();
    return true;
  }

  public final func BedDiagnostic(id: EntityID) -> String {
    let bed = this.ResolveBed(id);
    if !IsDefined(bed) { return "Bed is not a native GenericDevice; recreate lab"; }
    return bed.AAJBedDiagnostic();
  }

  public final func SleepTier(id: EntityID) -> Int32 {
    let bed = this.ResolveBed(id);
    if !IsDefined(bed) || !bed.IsAttached() { return -1; }
    return bed.AAJSleepTier();
  }

  public final func FinishSleepPose(id: EntityID) -> Bool {
    let bed = this.ResolveBed(id);
    if !IsDefined(bed) || !bed.IsAttached() { return false; }
    return bed.AAJFinishSleepPose();
  }

  private final func Resolve(id: EntityID) -> ref<DoorControllerPS> {
    let system = GameInstance.GetDynamicEntitySystem();
    let door: ref<Door>;
    if !IsDefined(system) || !system.IsReady() || !system.IsRestored() { return null; }
    if !system.IsTagged(id, n"aaj_prison_native_door_v1") { return null; }
    door = system.GetEntity(id) as Door;
    if !IsDefined(door) || !door.IsAttached() { return null; }
    return door.GetDevicePS();
  }

  public final func IsReady(id: EntityID) -> Bool {
    let ps = this.Resolve(id);
    return IsDefined(ps) && ps.IsLogicReady();
  }

  public final func SetSentenceLocked(id: EntityID, locked: Bool) -> Bool {
    let ps = this.Resolve(id);
    if !IsDefined(ps) { return false; }
    return ps.AAJProbeSetSentenceLocked(locked);
  }

  public final func IsLocked(id: EntityID) -> Bool {
    let ps = this.Resolve(id);
    // Fail closed if this is not our own live device.
    return !IsDefined(ps) || ps.IsLocked();
  }

  public final func IsOpen(id: EntityID) -> Bool {
    let ps = this.Resolve(id);
    return IsDefined(ps) && ps.IsOpen();
  }
}
