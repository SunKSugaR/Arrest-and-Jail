// Native GenericDevice actions on AAJ's own bed; no GameObject callbacks or raw choices.
@addMethod(CustomDeviceAction)
public final func AAJSetSleepCaption() -> Void {
  if NotEquals(this.GetActionName(), n"aaj_sleep") { return; }
  this.SetProperties(n"aaj_sleep", n"AAJ-UI-223");
  this.interactionChoice.caption = GetLocalizedTextByKey(n"AAJ-UI-223");
  InteractionChoiceCaption.Clear(this.interactionChoice.captionParts);
  InteractionChoiceCaption.AddTextPart(this.interactionChoice.captionParts, GetLocalizedTextByKey(n"AAJ-UI-223"));
}

@wrapMethod(GenericDeviceControllerPS)
public func GetActions(out actions: array<ref<DeviceAction>>, context: GetActionsContext) -> Bool {
  let result = wrappedMethod(actions, context);
  let i: Int32 = 0;
  let custom: ref<CustomDeviceAction>;
  let system = GameInstance.GetDynamicEntitySystem();
  if !IsDefined(system) || !system.IsTagged(this.GetMyEntityID(), n"aaj_lab_bed_anchor_v1") { return result; }
  while i < ArraySize(actions) {
    custom = actions[i] as CustomDeviceAction;
    if IsDefined(custom) && Equals(custom.GetActionName(), n"aaj_sleep") { custom.AAJSetSleepCaption(); }
    i += 1;
  }
  return result;
}

@wrapMethod(GenericDeviceControllerPS)
public func OnCustomAction(evt: ref<CustomDeviceAction>) -> EntityNotificationType {
  let quests: ref<QuestsSystem>;
  let system = GameInstance.GetDynamicEntitySystem();
  if IsDefined(system) && system.IsTagged(this.GetMyEntityID(), n"aaj_lab_bed_anchor_v1")
    && Equals(evt.GetActionName(), n"aaj_sleep") {
    quests = GameInstance.GetQuestsSystem(this.GetGameInstance());
    if quests.GetFact(n"aaj_lab_sleep_enabled") != 1 || quests.GetFact(n"aaj_lab_sleep_request") == 1
      || quests.GetFact(n"aaj_lab_sleep_busy") == 1 || quests.GetFact(n"arrest_jail_v1_remaining") <= 0 || (quests.GetFact(n"arrest_jail_v1_phase") != 1 || quests.GetFact(n"arrest_jail_v1_prisonMode") != 1) {
      return EntityNotificationType.DoNotNotifyEntity;
    }
  }
  return wrappedMethod(evt);
}

@wrapMethod(GenericDevice)
protected cb func OnCustomAction(evt: ref<CustomDeviceAction>) -> Bool {
  let quests: ref<QuestsSystem>;
  let player: ref<PlayerPuppet>;
  let system = GameInstance.GetDynamicEntitySystem();
  if !IsDefined(system) || !system.IsTagged(this.GetEntityID(), n"aaj_lab_bed_anchor_v1")
    || NotEquals(evt.GetActionName(), n"aaj_sleep") { return wrappedMethod(evt); }
  player = evt.GetExecutor() as PlayerPuppet;
  if !IsDefined(player) || player.IsDeadNoStatPool() { return false; }
  // Reject requests if the animation anchor resolves to a missing/different bed.
  if GameInstance.GetGameTagSystem(this.GetGame()).GetAnyMatchingEntity(n"aaj_lab_bed_anchor_v1") != this { return false; }
  if player.GetPreventionSystem().GetHeatStageAsInt() != 0u { return false; }
  if Vector4.Distance(player.GetWorldPosition(), this.GetWorldPosition()) > 3.00 { return false; }
  quests = GameInstance.GetQuestsSystem(this.GetGame());
  if quests.GetFact(n"aaj_lab_sleep_enabled") != 1 || quests.GetFact(n"aaj_lab_sleep_request") == 1
    || quests.GetFact(n"aaj_lab_sleep_busy") == 1 || quests.GetFact(n"arrest_jail_v1_remaining") <= 0 || (quests.GetFact(n"arrest_jail_v1_phase") != 1 || quests.GetFact(n"arrest_jail_v1_prisonMode") != 1) { return false; }
  quests.SetFact(n"aaj_lab_sleep_enabled", 0);
  quests.SetFact(n"aaj_lab_sleep_done", 0);
  quests.SetFact(n"aaj_lab_sleep_phaseAck", 0);
  quests.SetFact(n"aaj_lab_sleep_entered", 0);
  quests.SetFact(n"aaj_lab_sleep_tier4Seen", 0);
  quests.SetFact(n"aaj_lab_sleep_exitRequested", 0);
  quests.SetFact(n"aaj_lab_sleep_exitDone", 0);
  quests.SetFact(n"aaj_lab_sleep_settled", 0);
  quests.SetFact(n"aaj_lab_sleep_sentenceTarget", quests.GetFact(n"arrest_jail_v1_releaseTime"));
  quests.SetFact(n"aaj_lab_sleep_request", 1);
  // Release arm IK before the bed scene starts. Combat restrictions stay owned.
  let restrictions = AAJPrisonRestrictions.Get();
  if IsDefined(restrictions) { restrictions.SuspendHandcuffs(); }
  this.GetDevicePS().ResetPerformedCustomActionsStorage();
  this.UpdateDeviceState();
}

@addMethod(GenericDevice)
public final func AAJSleepTier() -> Int32 {
  let player = GetPlayer(this.GetGame());
  if !IsDefined(player) { return -1; }
  let bb = GameInstance.GetBlackboardSystem(this.GetGame()).GetLocalInstanced(player.GetEntityID(), GetAllBlackboardDefs().PlayerStateMachine);
  if !IsDefined(bb) { return -1; }
  return bb.GetInt(GetAllBlackboardDefs().PlayerStateMachine.SceneTier);
}

@addMethod(GenericDevice)
public final func AAJFinishSleepPose() -> Bool {
  let system = GameInstance.GetDynamicEntitySystem();
  let player = GetPlayer(this.GetGame());
  let quests = GameInstance.GetQuestsSystem(this.GetGame());
  let tier = this.AAJSleepTier();
  let offset = new Vector4(-1.15, 0.10, 0.00, 1.00);
  let target = WorldPosition.ToVector4(WorldTransform.TransformPoint(this.GetWorldTransform(), offset));
  let rotation = Quaternion.ToEulerAngles(this.GetWorldOrientation());
  if !IsDefined(system) || !system.IsTagged(this.GetEntityID(), n"aaj_lab_bed_anchor_v1") { return false; }
  if !IsDefined(player) || player.IsDeadNoStatPool() || tier < 0 || tier >= 3 { return false; }
  if quests.GetFact(n"aaj_lab_sleep_done") != 1 || quests.GetFact(n"aaj_lab_sleep_tier4Seen") != 1
    || quests.GetFact(n"aaj_lab_sleep_request") != 0 || quests.GetFact(n"aaj_lab_sleep_busy") != 0
    || quests.GetFact(n"aaj_lab_sleep_abort") != 0 || (quests.GetFact(n"arrest_jail_v1_phase") != 1 || quests.GetFact(n"arrest_jail_v1_prisonMode") != 1) { return false; }
  if GameInstance.GetBlackboardSystem(this.GetGame()).Get(GetAllBlackboardDefs().UI_System).GetBool(GetAllBlackboardDefs().UI_System.IsInMenu) { return false; }
  if quests.GetFact(n"aaj_lab_sleep_exitDone") == 1 { return true; }
  // Finishing the native clip can leave the gameplay capsule on the mattress.
  // Align it ONCE to the fixed clear side point after Tier4 has released it.
  // This does not drive animation, freeze input, or advance the world clock.
  if quests.GetFact(n"aaj_lab_sleep_exitRequested") == 0 {
    if Vector4.Distance(player.GetWorldPosition(), this.GetWorldPosition()) > 4.00 { return false; }
    quests.SetFact(n"aaj_lab_sleep_exitRequested", 1);
    rotation.Yaw += -90.00;
    GameInstance.GetTeleportationFacility(this.GetGame()).Teleport(player, target, rotation);
    return false;
  }
  if Vector4.Distance(player.GetWorldPosition(), target) <= 0.20 {
    quests.SetFact(n"aaj_lab_sleep_exitDone", 1);
    return true;
  }
  return false;
}

@addMethod(GenericDevice)
public final func AAJBedInteractionReady() -> Bool {
  let system = GameInstance.GetDynamicEntitySystem();
  if !IsDefined(system) || !system.IsTagged(this.GetEntityID(), n"aaj_lab_bed_anchor_v1") { return false; }
  return this.GetDevicePS().IsLogicReady()
    && IsDefined(this.FindComponentByName(n"interaction") as InteractionComponent)
    && IsDefined(this.FindComponentByName(n"aaj_bed_solid") as ColliderComponent);
}

@addMethod(GenericDevice)
public final func AAJRefreshSleepChoice() -> Void {
  let system = GameInstance.GetDynamicEntitySystem();
  if !IsDefined(system) || !system.IsTagged(this.GetEntityID(), n"aaj_lab_bed_anchor_v1") { return; }
  // Native GenericDevice listens to this fact already. On a changed value, use
  // its normal state/context refresh; never recreate choices every frame.
  if this.GetDevicePS().ResolveFactOnCustomAction(n"aaj_lab_sleep_enabled") {
    this.UpdateDeviceState();
    if this.GetDevicePS().HasActiveContext(gamedeviceRequestType.Direct) {
      this.RefreshInteraction(gamedeviceRequestType.Direct, GetPlayer(this.GetGame()));
    }
  }
}

@addMethod(GenericDevice)
public final func AAJBedDiagnostic() -> String {
  let layers: array<gameinteractionsActiveLayerData>;
  let actions: array<ref<DeviceAction>>;
  let context: GetActionsContext;
  let custom: ref<CustomDeviceAction>;
  let sleepActions: Int32 = 0;
  let i: Int32 = 0;
  let player = GetPlayer(this.GetGame());
  let playerBB = GameInstance.GetBlackboardSystem(this.GetGame()).GetLocalInstanced(player.GetEntityID(), GetAllBlackboardDefs().PlayerStateMachine);
  let scene = GameInstance.GetSceneSystem(this.GetGame()).GetScriptInterface();
  let interaction = this.FindComponentByName(n"interaction") as InteractionComponent;
  if !IsDefined(interaction) { return "No interaction component"; }
  interaction.GetActiveInputLayers(layers);
  context = this.GetDevicePS().GenerateContext(gamedeviceRequestType.Direct, Device.GetInteractionClearance(), GetPlayer(this.GetGame()));
  this.GetDevicePS().GetActions(actions, context);
  while i < ArraySize(actions) {
    custom = actions[i] as CustomDeviceAction;
    if IsDefined(custom) && Equals(custom.GetActionName(), n"aaj_sleep") { sleepActions += 1; }
    i += 1;
  }
  return "Native input layers: " + IntToString(ArraySize(layers)) + " | Sleep actions: " + IntToString(sleepActions)
    + " | Player scene tier: " + IntToString(playerBB.GetInt(GetAllBlackboardDefs().PlayerStateMachine.SceneTier))
    + " | In scene: " + BoolToString(scene.IsEntityInScene(player.GetEntityID()))
    + " | Scene camera: " + BoolToString(scene.GetSceneSystemCameraControlEnabled())
    + " | Exit requested/done: " + IntToString(GameInstance.GetQuestsSystem(this.GetGame()).GetFact(n"aaj_lab_sleep_exitRequested"))
    + "/" + IntToString(GameInstance.GetQuestsSystem(this.GetGame()).GetFact(n"aaj_lab_sleep_exitDone"));
}
