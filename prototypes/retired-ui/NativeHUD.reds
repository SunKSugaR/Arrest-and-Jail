// AAJ owns only these widgets. No replacement of vanilla HUD controllers.
public class AAJNativeHUD extends ScriptableService {
  private let m_parent: wref<inkVirtualWindow>;
  private let m_root: ref<inkCanvas>;
  private let m_title: ref<inkText>;
  private let m_status: ref<inkText>;
  private let m_hint: ref<inkText>;
  private let m_notice: ref<inkText>;

  private cb func OnUninitialize() { this.Release(); }

  public final func Hide() -> Void {
    if IsDefined(this.m_root) { this.m_root.SetVisible(false); }
  }

  public final func Release() -> Void {
    if IsDefined(this.m_parent) && IsDefined(this.m_root) {
      this.m_parent.RemoveChild(this.m_root);
    }
    this.m_parent = null;
    this.m_root = null;
    this.m_title = null;
    this.m_status = null;
    this.m_hint = null;
    this.m_notice = null;
  }

  private final func Text(name: CName, y: Float, size: Int32, color: HDRColor) -> ref<inkText> {
    let text = new inkText();
    text.SetName(name);
    text.SetFontFamily("base\\gameplay\\gui\\fonts\\raj\\raj.inkfontfamily");
    text.SetFontStyle(n"Regular");
    text.SetFontSize(size);
    text.SetHorizontalAlignment(textHorizontalAlignment.Left);
    text.SetWrappingAtPosition(590.00);
    text.SetFitToContent(true);
    text.SetTranslation(20.00, y);
    text.SetTintColor(color);
    text.SetInteractive(false);
    text.Reparent(this.m_root);
    return text;
  }

  private final func Ensure() -> Bool {
    let layer = GameInstance.GetInkSystem().GetLayer(n"inkHUDLayer");
    let window: wref<inkVirtualWindow>;
    let background: ref<inkRectangle>;
    let accent: ref<inkRectangle>;
    if !IsDefined(layer) { return false; }
    window = layer.GetVirtualWindow();
    if !IsDefined(window) || !window.IsVisible() { return false; }
    if IsDefined(this.m_root) && this.m_parent == window { return true; }
    this.Release();
    this.m_parent = window;
    this.m_root = new inkCanvas();
    this.m_root.SetName(n"AAJStatusHUD");
    this.m_root.SetAnchor(inkEAnchor.Centered);
    this.m_root.SetAnchorPoint(Vector2(0.00, 0.00));
    this.m_root.SetSize(630.00, 260.00);
    this.m_root.SetInteractive(false);
    this.m_root.SetVisible(false);
    this.m_root.Reparent(window);
    background = new inkRectangle();
    background.SetSize(630.00, 260.00);
    background.SetTintColor(new HDRColor(0.02, 0.03, 0.04, 0.88));
    background.SetInteractive(false);
    background.Reparent(this.m_root);
    accent = new inkRectangle();
    accent.SetSize(3.00, 260.00);
    accent.SetTintColor(new HDRColor(0.30, 0.92, 0.90, 1.00));
    accent.SetInteractive(false);
    accent.Reparent(this.m_root);
    this.m_title = this.Text(n"Title", 12.00, 26, new HDRColor(0.30, 0.92, 0.90, 1.00));
    this.m_status = this.Text(n"Status", 51.00, 22, new HDRColor(0.92, 0.95, 0.96, 1.00));
    this.m_hint = this.Text(n"Hint", 90.00, 22, new HDRColor(0.95, 0.80, 0.42, 1.00));
    this.m_notice = this.Text(n"Notice", 163.00, 20, new HDRColor(0.78, 0.82, 0.84, 1.00));
    return true;
  }

  public final func Present(title: String, status: String, hint: String, notice: String) -> Bool {
    let size: Vector2;
    let scale: Float;
    if !this.Ensure() { this.Hide(); return false; }
    size = this.m_parent.GetSize();
    if size.X <= 0.00 || size.Y <= 0.00 { this.Hide(); return false; }
    scale = ClampF(size.Y / 1080.00, 0.50, 3.00);
    this.m_root.SetScale(Vector2(scale, scale));
    // Above the lower-left health HUD; scales with the HUD virtual window.
    this.m_root.SetTranslation(-size.X * 0.50 + 56.00 * scale, size.Y * 0.50 - 410.00 * scale);
    this.m_title.SetText(title);
    this.m_status.SetText(status);
    this.m_hint.SetText(hint);
    this.m_notice.SetText(notice);
    this.m_root.SetVisible(true);
    return true;
  }
}
