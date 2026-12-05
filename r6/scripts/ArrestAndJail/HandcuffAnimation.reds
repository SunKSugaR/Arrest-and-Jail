// Use an offline-built graph so the engine initializes native node IDs and links.
// The original graph remains the base; locomotion, spine and camera stay live.
public class AAJHandcuffAnimation extends ScriptableService {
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

  private cb func OnLoad() {
    GameInstance.GetCallbackSystem().RegisterCallback(n"Entity/Extract", this, n"OnPlayer")
      .AddTarget(EntityTarget.Type(n"PlayerPuppet"));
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

  private final func Ring(hand: CName, offset: Float) -> ref<MeshComponent> {
    let mesh = new MeshComponent();
    let binding = new entHardTransformBinding();
    binding.bindName = n"ItemAttachmentSlots";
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
}
