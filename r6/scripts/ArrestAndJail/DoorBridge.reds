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
  let offerHack = locked
    && GameInstance.GetQuestsSystem(this.GetGameInstance()).GetFactStr("arrest_jail_v1_escapeHack") == 1;
  if NotEquals(this.ExposeQuickHakcsIfNotConnnectedToAP(), offerHack)
    || NotEquals(this.HasPlaystyle(EPlaystyle.NETRUNNER), offerHack)
    || (offerHack && !this.IsQuickHacksExposed()) {
    this.m_doorProperties.m_exposeQuickHacksIfNotConnectedToAP = offerHack;
    this.ExposeQuickHacks(offerHack);
    // The dynamic door finished its initial playstyle evaluation before booking.
    // Rebuild its targeting mask and invalidate cached quickhack vulnerabilities.
    this.DetermineInitialPlaystyle();
    let door = system.GetEntity(this.GetMyEntityID()) as Door;
    if IsDefined(door) { door.AAJRefreshEscapeScanner(); }
  }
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

@addMethod(Door)
public final func AAJRefreshEscapeScanner() {
  this.SetScannerDirty(true);
  this.RequestHUDRefresh();
  QuickhackModule.RequestRefreshQuickhackMenu(this.GetGame(), this.GetEntityID());
}

// Keep the native event class and deck action record so the scanner still
// matches the equipped OS. Only quotes created for the serving cell carry a PS.
@addField(QuickHackToggleOpen)
public let aajPaidDoor: wref<DoorControllerPS>;

@addField(QuickHackToggleOpen)
public let aajPaid: Bool;

@addMethod(DoorControllerPS)
public final func AAJCanBreach() -> Bool {
  let q = GameInstance.GetQuestsSystem(this.GetGameInstance());
  let facility = q.GetFactStr("arrest_jail_v1_facilityId");
  return !AAJBlindfold.BlocksScanner(GetPlayer(this.GetGameInstance())) && this.ExposeQuickHakcsIfNotConnnectedToAP() && this.IsLocked()
    && q.GetFactStr("arrest_jail_v1_phase") == 1 && q.GetFactStr("arrest_jail_v1_remaining") > 0
    && q.GetFactStr("arrest_jail_v1_escapeHack") == 1 && q.GetFactStr("arrest_jail_v1_blindfolded") == 0
    && q.GetFactStr("arrest_jail_v1_breached") == 0 && q.GetFactStr("arrest_jail_v1_profileId") == facility
    && (facility == 2 || (facility == 1 && q.GetFactStr("arrest_jail_v1_confinementCompleted") == 1));
}

@wrapMethod(DoorControllerPS)
protected func ActionQuickHackToggleOpen() -> ref<QuickHackToggleOpen> {
  let action = wrappedMethod();
  if GameInstance.GetDynamicEntitySystem().IsTagged(this.GetMyEntityID(), n"aaj_prison_native_door_v1")
    && GameInstance.GetQuestsSystem(this.GetGameInstance()).GetFactStr("arrest_jail_v1_facilityId") == 2 {
    action.aajPaidDoor = this;
  }
  return action;
}

@wrapMethod(ScriptableDeviceAction)
public func GetCost() -> Int32 {
  let hack = this as QuickHackToggleOpen;
  if IsDefined(hack) && IsDefined(hack.aajPaidDoor) { return 6; }
  return wrappedMethod();
}

@wrapMethod(BaseScriptableAction)
public final func CanSkipPayCost(isJustConsulting: Bool) -> Bool {
  let hack = this as QuickHackToggleOpen;
  if IsDefined(hack) && IsDefined(hack.aajPaidDoor) { return false; }
  return wrappedMethod(isJustConsulting);
}

@wrapMethod(BaseScriptableAction)
public final func CanPayCost(opt user: ref<GameObject>, opt checkForOverclockedState: Bool) -> Bool {
  let hack = this as QuickHackToggleOpen;
  if IsDefined(hack) && IsDefined(hack.aajPaidDoor) {
    let player: ref<PlayerPuppet> = this.GetExecutor() as PlayerPuppet;
    if IsDefined(user) { player = user as PlayerPuppet; }
    return IsDefined(player) && EquipmentSystem.IsCyberdeckEquipped(player) && hack.aajPaidDoor.AAJCanBreach()
      && GameInstance.GetStatPoolsSystem(player.GetGame()).GetStatPoolValue(
        Cast<StatsObjectID>(player.GetEntityID()), gamedataStatPoolType.Memory, false) >= 6.0;
  }
  return wrappedMethod(user, checkForOverclockedState);
}

@wrapMethod(BaseScriptableAction)
public func PayCost(opt checkForOverclockedState: Bool) -> Bool {
  let hack = this as QuickHackToggleOpen;
  if IsDefined(hack) && IsDefined(hack.aajPaidDoor) {
    if hack.aajPaid { return true; } // The queue may have paid before the upload starts.
    if !this.CanPayCost() { return false; }
    let player = this.GetExecutor();
    let pools = GameInstance.GetStatPoolsSystem(player.GetGame());
    let id = Cast<StatsObjectID>(player.GetEntityID());
    let ram = pools.GetStatPoolValue(id, gamedataStatPoolType.Memory, false);
    pools.RequestSettingStatPoolValue(id, gamedataStatPoolType.Memory, ram - 6.0, player, false);
    this.paymentQuantity = 6;
    hack.aajPaid = true;
    GameObject.PlaySoundEvent(player, n"ui_focus_mode_quickhack");
    return true;
  }
  return wrappedMethod(checkForOverclockedState);
}

@wrapMethod(DoorControllerPS)
public final func OnQuickHackToggleOpen(evt: ref<QuickHackToggleOpen>) -> EntityNotificationType {
  let system = GameInstance.GetDynamicEntitySystem();
  if IsDefined(system) && system.IsTagged(this.GetMyEntityID(), n"aaj_prison_native_door_v1") {
    let quests = GameInstance.GetQuestsSystem(this.GetGameInstance());
    if !this.AAJCanBreach() || !IsDefined(evt.GetExecutor()) || !evt.GetExecutor().IsPlayer()
      || (quests.GetFactStr("arrest_jail_v1_facilityId") == 2 && (!evt.aajPaid || evt.aajPaidDoor != this)) {
      return EntityNotificationType.DoNotNotifyEntity;
    }
    quests.SetFactStr("arrest_jail_v1_breached", 1);
  }
  return wrappedMethod(evt);
}

// Vanilla devices may wait for their first visibility event before resolving
// gameplay state. A remote prison must be ready BEFORE booking/visit teleports.
@addField(Device)
private let aajInitializationRequests: Int32;

@addField(Device)
private let aajInitializationLastRequest: Float;

@addMethod(Device)
public final func AAJRequestInitialization() -> Bool {
  let system = GameInstance.GetDynamicEntitySystem();
  if !IsDefined(system) || !this.IsAttached() { return false; }
  if !system.IsTagged(this.GetEntityID(), n"aaj_prison_native_door_v1")
    && !system.IsTagged(this.GetEntityID(), n"aaj_lab_bed_anchor_v1") { return false; }
  let ps = this.GetDevicePS();
  if !IsDefined(ps) || ps.IsLogicReady() { return false; }
  let now = EngineTime.ToFloat(GameInstance.GetSimTime(this.GetGame()));
  if this.aajInitializationRequests >= 3
    || (this.aajInitializationRequests > 0 && now - this.aajInitializationLastRequest < 5.0) { return false; }
  this.aajInitializationRequests += 1;
  this.aajInitializationLastRequest = now;
  // Use the same PostPhysics task as vanilla visibility/attach. Never set the
  // ready flag directly: restore interactions, scanning and operations first.
  this.ResolveGameplayStateByTask();
  return true;
}

@addMethod(Device)
public final func AAJReadinessDiagnostic() -> String {
  let ps = this.GetDevicePS();
  return s"attached=\(this.IsAttached()) visible=\(this.IsVisible()) wasVisible=\(this.WasVisible()) ps=\(IsDefined(ps)) logic=\(IsDefined(ps) && ps.IsLogicReady()) initRequests=\(this.aajInitializationRequests)";
}

@wrapMethod(Device)
protected cb func OnDetach() -> Bool {
  this.aajInitializationRequests = 0;
  this.aajInitializationLastRequest = 0.0;
  return wrappedMethod();
}

public class AAJNativeDoorProbe extends ScriptableService {
  public final func EscapeDiagnostic(id: EntityID) -> String {
    let ps = this.Resolve(id);
    let player = GetPlayer(GetGameInstance());
    if !IsDefined(ps) || !ps.IsLogicReady() || !IsDefined(player) { return "door_or_player_unavailable"; }
    return s"offline=\(ps.ExposeQuickHakcsIfNotConnnectedToAP()) exposed=\(ps.IsQuickHacksExposed()) netrunner=\(ps.HasPlaystyle(EPlaystyle.NETRUNNER)) deck=\(EquipmentSystem.IsCyberdeckEquipped(player)) blocked=\(QuickhackModule.IsQuickhackBlockedByScene(player)) powered=\(ps.IsPowered()) sealed=\(ps.IsSealed())";
  }

  public final func RequestInitialization(id: EntityID) -> Bool {
    let system = GameInstance.GetDynamicEntitySystem();
    if !IsDefined(system) || !system.IsReady() || !system.IsRestored() { return false; }
    let device = system.GetEntity(id) as Device;
    return IsDefined(device) && device.AAJRequestInitialization();
  }

  public final func DeviceDiagnostic(id: EntityID) -> String {
    let system = GameInstance.GetDynamicEntitySystem();
    if !IsDefined(system) { return "dynamic_system_missing"; }
    let device = system.GetEntity(id) as Device;
    if !IsDefined(device) { return "native_device_missing"; }
    return s"doorTag=\(system.IsTagged(id, n"aaj_prison_native_door_v1")) bedTag=\(system.IsTagged(id, n"aaj_lab_bed_anchor_v1")) \(device.AAJReadinessDiagnostic())";
  }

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

  public final func LockConfirmed(id: EntityID, locked: Bool) -> Bool {
    let ps = this.Resolve(id);
    return IsDefined(ps) && ps.IsLogicReady() && Equals(ps.IsLocked(), locked)
      && (!locked || !ps.IsOpen());
  }

  public final func CanWalkOut(id: EntityID) -> Bool {
    let ps = this.Resolve(id);
    return IsDefined(ps) && ps.IsLogicReady() && !ps.IsLocked() && ps.IsOpen();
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
