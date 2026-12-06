// Save-local recapture restraint. Ink and highlights belong to this instance.
public class AAJBlindfold extends IScriptable {
  private let wearer: wref<PlayerPuppet>;
  private let window: wref<inkVirtualWindow>;
  private let shade: ref<inkRectangle>;
  private let outlined: wref<GameObject>;
  private let highlight: ref<FocusForcedHighlightData>;

  private final func Outline(target: ref<GameObject>) {
    if target == this.outlined { return; }
    if IsDefined(this.outlined) {
      let clear = new ForceVisionApperanceEvent();
      clear.apply = false;
      clear.forcedHighlight = this.highlight;
      this.outlined.QueueEvent(clear);
    }
    this.outlined = target;
    if IsDefined(target) {
      this.highlight = GameObject.SetFocusForcedHightlightData(EFocusOutlineType.INTERACTION,
        EFocusForcedHighlightType.INVALID, EPriority.Low, this.wearer.GetEntityID(), n"AAJBlindfold");
      this.highlight.isRevealed = false;
      GameObject.ForceVisionAppearance(target, this.highlight);
    }
  }

  private final func ClearShade() {
    if IsDefined(this.window) && IsDefined(this.shade) { this.window.RemoveChild(this.shade); }
    this.window = null;
    this.shade = null;
  }

  public final func Remove() {
    this.Outline(null);
    this.ClearShade();
    if IsDefined(this.wearer) && StatusEffectSystem.ObjectHasStatusEffect(this.wearer, t"AAJ.PrisonNoScanning") {
      StatusEffectHelper.RemoveStatusEffect(this.wearer, t"AAJ.PrisonNoScanning");
    }
    this.wearer = null;
  }

  public final func Update(player: ref<PlayerPuppet>, show: Bool) -> Bool {
    this.wearer = player;
    if !StatusEffectSystem.ObjectHasStatusEffect(player, t"AAJ.PrisonNoScanning") {
      StatusEffectHelper.ApplyStatusEffect(player, t"AAJ.PrisonNoScanning");
    }
    let layer = GameInstance.GetInkSystem().GetLayer(n"inkHUDLayer");
    let parent: ref<inkVirtualWindow>;
    if IsDefined(layer) { parent = layer.GetVirtualWindow(); }
    if !show || !IsDefined(parent) || !parent.IsVisible() {
      this.ClearShade();
      this.Outline(null);
    } else {
      if this.window != parent || !IsDefined(this.shade) {
        this.ClearShade();
        this.window = parent;
        this.shade = new inkRectangle();
        this.shade.SetName(n"AAJBlindfoldShade");
        this.shade.SetAnchor(inkEAnchor.Fill);
        this.shade.SetInteractive(false);
        this.shade.SetTintColor(new HDRColor(0.01, 0.01, 0.02, 1.0));
        this.shade.SetOpacity(0.78);
        this.shade.Reparent(parent, 0);
      }
      let target = GameInstance.GetTargetingSystem(player.GetGame()).GetLookAtObject(player, true, false);
      let system = GameInstance.GetDynamicEntitySystem();
      if IsDefined(target) && Vector4.Distance(player.GetWorldPosition(), target.GetWorldPosition()) <= 3.0
        && (system.IsTagged(target.GetEntityID(), n"aaj_lab_bed_anchor_v1")
          || system.IsTagged(target.GetEntityID(), n"aaj_prison_native_door_v1")) {
        this.Outline(target);
      } else {
        this.Outline(null);
      }
    }
    return StatusEffectSystem.ObjectHasStatusEffect(player, t"AAJ.PrisonNoScanning");
  }
}
