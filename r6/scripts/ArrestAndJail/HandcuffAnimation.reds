// Keep the live player's graph path available to other first-person animation mods.
public class AAJHandcuffAnimation extends ScriptableService {
  // Read by the entity builder, which may run off the main thread: keep it a
  // plain cached field, refreshed from the main thread on every sync.
  private let previewCuffed: Bool;
  private let previewIDs: array<EntityID>;
  private let previewTrace: String;
  private let previewGraph: ref<ResourceToken>;
  private let poseSource: ref<ResourceToken>;
  private let poseTarget: ref<animAnimGraph>;

  public static func LivePoseSupported() -> Bool {
    let service = AAJHandcuffAnimation.Get();
    return IsDefined(service) && IsDefined(service.poseTarget);
  }

  public static func Get() -> ref<AAJHandcuffAnimation> {
    return GameInstance.GetScriptableServiceContainer().GetService(n"AAJHandcuffAnimation") as AAJHandcuffAnimation;
  }

  public final func Trace(message: String) {
    if StrLen(this.previewTrace) < 2000 { this.previewTrace += message + "; "; }
  }

  public final func ConsumeTrace() -> String {
    let trace = this.previewTrace;
    this.previewTrace = "";
    return trace;
  }

  // Preview puppets live while their menu is open; refresh them on each sync
  // so unlocking with the menu open shows at once.
  public final func RefreshPreviews(player: ref<PlayerPuppet>) {
    this.previewCuffed = AAJHandcuffEquipment.IsEquipped(player);
    // A script hot reload keeps the service without running OnLoad again.
    if !IsDefined(this.previewGraph) {
      this.previewGraph = GameInstance.GetResourceDepot().LoadResource(r"aaj\\restraints\\back_cuffs_paperdoll.animgraph");
    }
    for id in this.previewIDs {
      AAJPreviewCuffs.Show(GameInstance.FindEntityByID(player.GetGame(), id), this.previewCuffed);
    }
  }

  public static func Diagnostic(player: ref<PlayerPuppet>) -> String {
    let result = "";
    let animated: ref<AnimatedComponent>;
    let mesh: ref<MeshComponent>;
    if !IsDefined(player) { return "player_unavailable"; }
    for component in player.GetComponents() {
      animated = component as AnimatedComponent;
      if IsDefined(animated) {
        result += " " + NameToString(component.name) + ":graph=" + ToString(ResourceRef.GetHash(animated.graph))
          + ",loaded=" + ToString(ResourceRef.IsLoaded(animated.graph))
          + ",sets=" + ToString(ArraySize(animated.animations.gameplay));
      }
      if Equals(component.name, n"aaj_cuff_left") || Equals(component.name, n"aaj_cuff_right") {
        mesh = component as MeshComponent;
        if IsDefined(mesh) {
          result += " " + NameToString(mesh.name) + ":mesh=" + ToString(IsDefined(mesh.meshResource)) + ",enabled=" + ToString(mesh.isEnabled);
        }
      }
    }
    result += " equipped=" + ToString(AAJHandcuffEquipment.IsEquipped(player));
    return result;
  }

  private final func PreviewGraphState() -> String {
    if !IsDefined(this.previewGraph) { return "none"; }
    if this.previewGraph.IsFailed() { return "failed"; }
    return this.previewGraph.IsLoaded() ? "loaded" : "pending";
  }

  private cb func OnLoad() {
    this.poseSource = GameInstance.GetResourceDepot().LoadResource(r"aaj\\restraints\\back_cuffs.animgraph");
    GameInstance.GetCallbackSystem().RegisterCallback(n"Resource/Load", this, n"OnPlayerGraph")
      .AddTarget(ResourceTarget.Path(r"base\\gameplay\\anim_graphs\\player_base.animgraph"));
    // Kept resident for the menu preview puppets, which spawn at save load.
    this.previewGraph = GameInstance.GetResourceDepot().LoadResource(r"aaj\\restraints\\back_cuffs_paperdoll.animgraph");
    GameInstance.GetCallbackSystem().RegisterCallback(n"Entity/Extract", this, n"OnPlayer")
      .AddTarget(EntityTarget.Type(n"PlayerPuppet"));
    GameInstance.GetCallbackSystem().RegisterCallback(n"Entity/Extract", this, n"OnPreview")
      .AddTarget(EntityTarget.Template(r"base\\characters\\entities\\player\\player_wa_tpp.ent"))
      .AddTarget(EntityTarget.Template(r"base\\characters\\entities\\player\\player_ma_tpp.ent"))
      .AddTarget(EntityTarget.Type(n"gamePuppet"))
      .AddTarget(EntityTarget.Type(n"NPCPuppet"));
  }

  private cb func OnPlayerGraph(event: ref<ResourceEvent>) {
    if !IsDefined(this.poseSource) || this.poseSource.IsFailed() { return; }
    if this.poseSource.IsLoaded() {
      this.AttachPose(event.GetResource());
      return;
    }
    // Complete the dependency in the resource's load group, before graph finalization.
    let group = event.GetJobGroup();
    if !JobGroup.IsValid(group) { return; }
    let job = new AAJAttachPoseJob();
    job.service = this;
    job.target = event.GetResource();
    let queue = JobQueue.Create(group);
    queue.DispatchWait(this.poseSource.GetJobHandle());
    if queue.DispatchJob(job) { queue.Finalize(); }
  }

  private static func Output(graph: ref<animAnimGraph>) -> ref<animAnimNode_Output> {
    if !IsDefined(graph) || !IsDefined(graph.rootNode) { return null; }
    let output = graph.rootNode.outputNode.node as animAnimNode_Output;
    if IsDefined(output) { return output; }
    for node in graph.rootNode.nodes {
      let candidate = node as animAnimNode_Output;
      if IsDefined(candidate) {
        if IsDefined(output) { return null; }
        output = candidate;
      }
    }
    return output;
  }

  public final func AttachPose(resource: ref<CResource>) {
    if IsDefined(this.poseTarget) || !this.poseSource.IsLoaded() { return; }
    let target = resource as animAnimGraph;
    let source = this.poseSource.GetResource() as animAnimGraph;
    let output = AAJHandcuffAnimation.Output(target);
    let sourceOutput = AAJHandcuffAnimation.Output(source);
    if !IsDefined(output) || !IsDefined(sourceOutput) || !IsDefined(output.node.node)
      || !IsDefined(target.variables) || !IsDefined(source.variables) { return; }

    // All four nodes and the shoulder mask come from the engine-loaded CR2W resource.
    let blend = sourceOutput.node.node as animAnimNode_BlendOverride;
    if !IsDefined(blend) || !IsDefined(blend.blendMethod) { return; }
    let clip = blend.overrideInputNode.node as animAnimNode_SkAnim;
    let damp = blend.weightNode.node as animAnimNode_DampFloat;
    if !IsDefined(clip) || NotEquals(clip.animation, n"aaj_stand_cuffed_back") || !IsDefined(damp) { return; }
    let control = damp.inputNode.node as animAnimNode_FloatVariable;
    if !IsDefined(control) || NotEquals(control.variableName, n"aaj_back_cuffs") { return; }

    let floats = target.variables.floatVariables;
    for existing in floats {
      if Equals(existing.name, control.variableName) { return; }
    }
    let weight: ref<animAnimVariableFloat>;
    for variable in source.variables.floatVariables {
      if Equals(variable.name, control.variableName) { weight = variable; }
    }
    if !IsDefined(weight) { return; }

    let init = target.nodesToInit;
    ArrayPush(init, clip);
    ArrayPush(init, control);
    ArrayPush(init, damp);
    ArrayPush(init, blend);
    ArrayPush(floats, weight);
    blend.inputNode = output.node;
    target.nodesToInit = init;
    target.variables.floatVariables = floats;
    output.node = sourceOutput.node;
    this.poseTarget = target;
  }

  private final func AddEquipmentSlot(slots: ref<SlotComponent>) {
    let slot: entSlot;
    for existing in slots.slots {
      if Equals(existing.slotName, n"aaj_handcuffs") { return; }
    }
    slot.slotName = n"aaj_handcuffs";
    slot.boneName = n"Root";
    slot.relativeRotation = new Quaternion(0.0, 0.0, 0.0, 1.0);
    ArrayPush(slots.slots, slot);
  }

  private final func Ring(hand: CName, offset: Float, female: Bool, opt slots: CName) -> ref<MeshComponent> {
    let mesh = new MeshComponent();
    let binding = new entHardTransformBinding();
    binding.bindName = n"ItemAttachmentSlots";
    if NotEquals(slots, n"") { binding.bindName = slots; }
    binding.slotName = hand;
    binding.enabled = true;
    mesh.parentTransform = binding;
    mesh.name = n"aaj_cuff_right";
    mesh.mesh *= r"aaj\\restraints\\cuff_right.mesh";
    if Equals(hand, n"LeftHand") {
      mesh.name = n"aaj_cuff_left";
      mesh.mesh *= r"aaj\\restraints\\cuff_left.mesh";
    }
    mesh.SetLocalPosition(new Vector4(offset, 0.0, 0.0, 1.0));
    mesh.SetLocalOrientation(this.RingMount(hand, female));
    mesh.meshAppearance = n"default";
    mesh.visualScale = new Vector3(1.0, 1.0, 1.0);
    mesh.chunkMask = 18446744073709551615ul;
    mesh.LODMode = entMeshComponentLODMode.AlwaysVisible;
    mesh.renderingPlane = ERenderingPlane.RPl_Scene;
    mesh.isEnabled = false;
    return mesh;
  }

  private final func RingMount(hand: CName, female: Bool) -> Quaternion {
    if Equals(hand, n"LeftHand") {
      if female { return new Quaternion(-0.30629746, 0.63732399, -0.30629746, 0.63732399); }
      return new Quaternion(-0.43737106, 0.55561367, -0.43737106, 0.55561367);
    }
    if female { return new Quaternion(0.66088180, -0.25146620, -0.66088180, 0.25146620); }
    return new Quaternion(0.57582922, -0.41039092, -0.57582922, 0.41039092);
  }

  private final func Hinge(female: Bool, opt slots: CName) -> ref<MeshComponent> {
    let mesh = this.Ring(n"LeftHand", 0.008, female, slots);
    mesh.name = n"aaj_cuff_hinge";
    mesh.mesh *= r"aaj\\restraints\\cuff_hinge.mesh";
    return mesh;
  }

  private cb func OnPlayer(event: ref<EntityBuilderEvent>) {
    let builder = event.GetEntityBuilder();
    let template: ref<EntityBuilderTemplateWrapper>;
    let animated: ref<AnimatedComponent>;
    let setup: animAnimSetup;
    let entry: animAnimSetupEntry;
    let slots: ref<SlotComponent>;
    let hasLeft: Bool;
    let hasRight: Bool;
    let hasHinge: Bool;
    let hasAnimation: Bool;
    let female: Bool;
    if !IsDefined(builder) || !builder.HasEntity() { return; }
    template = builder.GetTemplate();
    if !IsDefined(template) { return; }
    for component in template.GetComponents() {
      slots = component as SlotComponent;
      if IsDefined(slots) && Equals(component.name, n"ItemAttachmentSlots") {
        this.AddEquipmentSlot(slots);
      }
      if Equals(component.name, n"aaj_cuff_left") { hasLeft = true; }
      if Equals(component.name, n"aaj_cuff_right") { hasRight = true; }
      if Equals(component.name, n"aaj_cuff_hinge") { hasHinge = true; }
      animated = component as AnimatedComponent;
      if IsDefined(animated) && ResourceRef.GetPath(animated.graph) == r"base\\gameplay\\anim_graphs\\player_base.animgraph" {
        female = ResourceRef.GetPath(animated.rig) == r"base\\characters\\entities\\player\\player_woman_skeleton.rig";
        setup = animated.animations;
        hasAnimation = false;
        for existing in setup.gameplay {
          if existing.animSet == r"aaj\\restraints\\back_cuffs_female.anims" || existing.animSet == r"aaj\\restraints\\back_cuffs_male.anims" { hasAnimation = true; }
        }
        if !hasAnimation {
          entry.animSet *= r"aaj\\restraints\\back_cuffs_male.anims";
          if female { entry.animSet *= r"aaj\\restraints\\back_cuffs_female.anims"; }
          entry.priority = Cast<Uint8>(200u);
          ArrayPush(setup.gameplay, entry);
          animated.animations = setup;
        }
      }
    }
    if !hasHinge { template.AddComponent(this.Hinge(female)); }
    if !hasLeft { template.AddComponent(this.Ring(n"LeftHand", 0.008, female)); }
    if !hasRight { template.AddComponent(this.Ring(n"RightHand", -0.008, female)); }
  }

  // Inventory and wardrobe preview puppet: the player TPP template running the
  // paperdoll graph. It gets the same rings and hinge, and a paperdoll graph
  // with the cuffed arm overlay retargeted to its base rig. Preview puppets
  // are spawned once at load and reused by every menu, so everything starts
  // off and AAJPreviewCuffs switches it whenever a preview opens.
  // Template targets alone may miss; the graph path is the real check.
  private cb func OnPreview(event: ref<EntityBuilderEvent>) {
    let builder = event.GetEntityBuilder();
    let template: ref<EntityBuilderTemplateWrapper>;
    let animated: ref<AnimatedComponent>;
    let setup: animAnimSetup;
    let entry: animAnimSetupEntry;
    let preview = false;
    let hasLeft: Bool;
    let hasRight: Bool;
    let hasHinge: Bool;
    let female: Bool;
    let graphReady = false;
    if !IsDefined(builder) || !builder.HasEntity() { return; }
    template = builder.GetTemplate();
    if !IsDefined(template) { return; }
    for component in template.GetComponents() {
      if Equals(component.name, n"aaj_cuff_left") { hasLeft = true; }
      if Equals(component.name, n"aaj_cuff_right") { hasRight = true; }
      if Equals(component.name, n"aaj_cuff_hinge") { hasHinge = true; }
      animated = component as AnimatedComponent;
      if IsDefined(animated) && ResourceRef.GetPath(animated.graph) == r"base\\gameplay\\anim_graphs\\player_paperdoll.animgraph" {
        preview = true;
        // With the vanilla graph the clip loads fine; with the swapped graph
        // the whole puppet stayed in its bind pose. Preview puppets do not
        // wait for a graph they did not list, so swap only once it is resident.
        graphReady = IsDefined(this.previewGraph) && this.previewGraph.IsLoaded();
        if graphReady { animated.graph *= r"aaj\\restraints\\back_cuffs_paperdoll.animgraph"; }
        female = ResourceRef.GetPath(animated.rig) == r"base\\characters\\base_entities\\woman_base\\woman_base.rig";
        setup = animated.animations;
        entry.animSet *= r"aaj\\restraints\\back_cuffs_paperdoll_male.anims";
        if female { entry.animSet *= r"aaj\\restraints\\back_cuffs_paperdoll_female.anims"; }
        entry.priority = Cast<Uint8>(200u);
        ArrayPush(setup.gameplay, entry);
        animated.animations = setup;
      }
    }
    if !preview { return; }
    let left = this.Ring(n"LeftHand", 0.008, female, n"Item_Attachment_Slot");
    let right = this.Ring(n"RightHand", -0.008, female, n"Item_Attachment_Slot");
    let hinge = this.Hinge(female, n"Item_Attachment_Slot");
    left.isEnabled = this.previewCuffed;
    right.isEnabled = this.previewCuffed;
    hinge.isEnabled = this.previewCuffed;
    if !hasHinge { template.AddComponent(hinge); }
    if !hasLeft { template.AddComponent(left); }
    if !hasRight { template.AddComponent(right); }
    if ArraySize(this.previewIDs) >= 4 { ArrayErase(this.previewIDs, 0); }
    ArrayPush(this.previewIDs, builder.GetEntityID());
    this.Trace(s"extract type=\(NameToString(builder.GetEntityType())) cuffed=\(this.previewCuffed) graph=\(graphReady) token=\(this.PreviewGraphState())");
  }
}

public class AAJAttachPoseJob {
  public let service: wref<AAJHandcuffAnimation>;
  public let target: ref<CResource>;

  public func Handle() {
    if IsDefined(this.service) { this.service.AttachPose(this.target); }
  }
}

// Mirrors the player's cuffs on menu preview puppets (inventory, wardrobe).
public abstract class AAJPreviewCuffs {
  public static func Show(puppet: ref<Entity>, cuffed: Bool) -> Bool {
    if !IsDefined(puppet) { return false; }
    let left = puppet.FindComponentByName(n"aaj_cuff_left") as MeshComponent;
    let right = puppet.FindComponentByName(n"aaj_cuff_right") as MeshComponent;
    let hinge = puppet.FindComponentByName(n"aaj_cuff_hinge") as MeshComponent;
    if !IsDefined(left) || !IsDefined(right) { return false; }
    if NotEquals(left.isEnabled, cuffed) { left.Toggle(cuffed); }
    if NotEquals(right.isEnabled, cuffed) { right.Toggle(cuffed); }
    if IsDefined(hinge) && NotEquals(hinge.isEnabled, cuffed) { hinge.Toggle(cuffed); }
    let object = puppet as GameObject;
    if IsDefined(object) { AnimationControllerComponent.SetInputFloat(object, n"aaj_back_cuffs", cuffed ? 1.0 : 0.0); }
    // Cuffed hands cannot hold the weapon the preview puts in them.
    if cuffed && IsDefined(object) {
      let ts = GameInstance.GetTransactionSystem(object.GetGame());
      if IsDefined(ts.GetItemInSlot(object, t"AttachmentSlots.WeaponRight")) { ts.RemoveItemFromSlot(object, t"AttachmentSlots.WeaponRight"); }
      if IsDefined(ts.GetItemInSlot(object, t"AttachmentSlots.WeaponLeft")) { ts.RemoveItemFromSlot(object, t"AttachmentSlots.WeaponLeft"); }
    }
    return true;
  }
}

@wrapMethod(inkPuppetPreviewGameController)
protected cb func OnPreviewInitialized() -> Bool {
  let result = wrappedMethod();
  let service = AAJHandcuffAnimation.Get();
  let puppet = this.GetGamePuppet();
  if IsDefined(service) && IsDefined(puppet) {
    let player = GameInstance.GetPlayerSystem(puppet.GetGame()).GetLocalPlayerMainGameObject();
    let cuffed = AAJHandcuffEquipment.IsEquipped(player);
    let found = AAJPreviewCuffs.Show(puppet, cuffed);
    let animated = puppet.FindComponentByName(n"root") as AnimatedComponent;
    let graph = IsDefined(animated) && ResourceRef.GetPath(animated.graph) == r"aaj\\restraints\\back_cuffs_paperdoll.animgraph";
    let loaded = IsDefined(animated) && ResourceRef.IsLoaded(animated.graph);
    let sets = 0;
    let ours = false;
    if IsDefined(animated) {
      sets = ArraySize(animated.animations.gameplay);
      for entry in animated.animations.gameplay {
        if entry.animSet == r"aaj\\restraints\\back_cuffs_paperdoll_female.anims" || entry.animSet == r"aaj\\restraints\\back_cuffs_paperdoll_male.anims" { ours = true; }
      }
    }
    service.Trace(s"graph=\(graph) loaded=\(loaded) sets=\(sets) ours=\(ours)");
    service.Trace(s"init class=\(NameToString(puppet.GetClassName())) rings=\(found) cuffed=\(cuffed)");
  }
  return result;
}
