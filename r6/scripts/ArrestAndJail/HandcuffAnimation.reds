// Use an offline-built graph so the engine initializes native node IDs and links.
// The original graph remains the base; locomotion, spine and camera stay live.
public class AAJHandcuffAnimation extends ScriptableService {
  // Read by the entity builder, which may run off the main thread: keep it a
  // plain cached field, refreshed from the main thread on every sync.
  private let previewCuffed: Bool;
  private let previewIDs: array<EntityID>;
  private let previewTrace: String;
  private let previewGraph: ref<ResourceToken>;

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
          + ",aaj=" + ToString(ResourceRef.GetPath(animated.graph) == r"aaj\\restraints\\back_cuffs.animgraph")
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

  private final func Ring(hand: CName, offset: Float, opt slots: CName) -> ref<MeshComponent> {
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
    mesh.SetLocalOrientation(new Quaternion(-0.5, 0.5, -0.5, 0.5));
    mesh.meshAppearance = n"default";
    mesh.visualScale = new Vector3(1.0, 1.0, 1.0);
    mesh.chunkMask = 18446744073709551615ul;
    mesh.LODMode = entMeshComponentLODMode.AlwaysVisible;
    mesh.renderingPlane = ERenderingPlane.RPl_Scene;
    mesh.isEnabled = false;
    return mesh;
  }

  private final func Hinge() -> ref<entSkinnedMeshComponent> {
    let mesh = new entSkinnedMeshComponent();
    let skin = new entSkinningBinding();
    let parent = new entHardTransformBinding();
    parent.bindName = n"root";
    parent.enabled = true;
    skin.bindName = n"root";
    skin.enabled = true;
    mesh.parentTransform = parent;
    mesh.skinning = skin;
    mesh.name = n"aaj_cuff_hinge";
    mesh.mesh *= r"aaj\\restraints\\cuff_hinge.mesh";
    mesh.meshAppearance = n"default";
    mesh.chunkMask = 18446744073709551615ul;
    mesh.LODMode = entMeshComponentLODMode.AlwaysVisible;
    mesh.boundingBoxLocalBoundsOverride = 2.0;
    mesh.isEnabled = false;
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
        animated.graph *= r"aaj\\restraints\\back_cuffs.animgraph";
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
    if !hasHinge { template.AddComponent(this.Hinge()); }
    if !hasLeft { template.AddComponent(this.Ring(n"LeftHand", 0.008)); }
    if !hasRight { template.AddComponent(this.Ring(n"RightHand", -0.008)); }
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
    let left = this.Ring(n"LeftHand", 0.008, n"Item_Attachment_Slot");
    let right = this.Ring(n"RightHand", -0.008, n"Item_Attachment_Slot");
    let hinge = this.Hinge();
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

// Mirrors the player's cuffs on menu preview puppets (inventory, wardrobe).
public abstract class AAJPreviewCuffs {
  public static func Show(puppet: ref<Entity>, cuffed: Bool) -> Bool {
    if !IsDefined(puppet) { return false; }
    let left = puppet.FindComponentByName(n"aaj_cuff_left") as MeshComponent;
    let right = puppet.FindComponentByName(n"aaj_cuff_right") as MeshComponent;
    let hinge = puppet.FindComponentByName(n"aaj_cuff_hinge") as entSkinnedMeshComponent;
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
