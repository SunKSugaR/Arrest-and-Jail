@if(ModuleExists("RedHttpClient") && ModuleExists("RedData.Json"))
import RedHttpClient.*
@if(ModuleExists("RedHttpClient") && ModuleExists("RedData.Json"))
import RedData.Json.*

public class AAJUpdateChanged extends Event {}

public class AAJUpdateRequest extends DelayCallback {
  public let owner: wref<AAJUpdateCheck>;

  public func Call() {
    if IsDefined(this.owner) { this.owner.Finish(this, "", "timeout"); }
  }

  @if(ModuleExists("RedHttpClient") && ModuleExists("RedData.Json"))
  public func Send() {
    AsyncHttpClient.Get(HttpCallback.Create(this, n"OnResponse"), "https://api.nexusmods.com/v3/mods/14315126038278");
  }

  @if(ModuleExists("RedHttpClient") && ModuleExists("RedData.Json"))
  // RedHttpClient passes only the response when HttpCallback.Create has no data.
  private cb func OnResponse(response: ref<HttpResponse>) {
    let version: String;
    if !IsDefined(this.owner) { return; }
    if !IsDefined(response) { this.owner.Finish(this, "", "network"); return; }
    let code = response.GetStatusCode();
    if code == 200 {
      let root = response.GetJson() as JsonObject;
      if IsDefined(root) {
        let mod = root.GetKey("data") as JsonObject;
        if IsDefined(mod) {
          let value = mod.GetKey("version");
          if IsDefined(value) && value.IsString() { version = value.GetString(); }
        }
      }
    }
    this.owner.Finish(this, version, "HTTP " + IntToString(code));
  }

  @if(!ModuleExists("RedHttpClient") || !ModuleExists("RedData.Json"))
  public func Send() {}
}

public class AAJUpdateCheck extends ScriptableService {
  public let menu: wref<PauseMenuGameController>;
  private let pending: ref<AAJUpdateRequest>;
  private let status: CName;
  private let latest: String;
  private let attempted: Bool;

  public static func Get() -> ref<AAJUpdateCheck> {
    return GameInstance.GetScriptableServiceContainer().GetService(n"AAJUpdateCheck") as AAJUpdateCheck;
  }

  public static func InstalledVersion() -> String { return "1.0.0"; }

  @if(ModuleExists("RedHttpClient") && ModuleExists("RedData.Json"))
  public func Available() -> Bool { return true; }
  @if(!ModuleExists("RedHttpClient") || !ModuleExists("RedData.Json"))
  public func Available() -> Bool { return false; }

  public func Enabled() -> Bool {
    return GameInstance.GetQuestsSystem(GetGameInstance()).GetFact(n"aaj_auto_update_check") == 1;
  }

  public func Toggle() {
    if !this.Available() { return; }
    let on = !this.Enabled();
    GameInstance.GetQuestsSystem(GetGameInstance()).SetFact(n"aaj_auto_update_check", on ? 1 : 0);
    if on { this.Check(); } else { this.Reset(); }
  }

  public func Reset() {
    this.attempted = false;
    this.pending = null;
    this.status = n"";
    this.latest = "";
    this.menu = null;
  }

  public func OnAttach() {
    if !this.Enabled() { this.Reset(); }
    else { if !this.attempted && this.Available() { this.Check(); } }
  }

  public func Check() {
    if !this.Available() || IsDefined(this.pending) { return; }
    this.attempted = true;
    this.latest = "";
    this.status = n"AAJ-UI-320";
    this.pending = new AAJUpdateRequest();
    this.pending.owner = this;
    GameInstance.GetDelaySystem(GetGameInstance()).DelayCallback(this.pending, 20.0, false);
    this.pending.Send();
  }

  // The public main file uses MAJOR.MINOR.PATCH or MAJOR.MINOR.PATCH-preview.N.
  // Validate canonical integers before displaying any server-provided text.
  public static func Components(version: String) -> array<Int32> {
    let parts = StrSplit(version, ".");
    let numbers: array<Int32>;
    let preview = ArraySize(parts) == 4;
    if preview { parts[2] = StrBeforeFirst(parts[2], "-preview"); }
    if ArraySize(parts) != 3 && !preview { return numbers; }
    let canonical = "";
    let i = 0;
    while i < ArraySize(parts) {
      let number = StringToInt(parts[i], -1);
      if number < 0 { ArrayClear(numbers); return numbers; }
      if i > 0 { canonical += i == 3 ? "-preview." : "."; }
      canonical += IntToString(number);
      ArrayPush(numbers, number);
      i += 1;
    }
    if NotEquals(version, canonical) { ArrayClear(numbers); }
    return numbers;
  }

  public static func Compare(remote: String, installed: String) -> CName {
    let next = AAJUpdateCheck.Components(remote);
    let current = AAJUpdateCheck.Components(installed);
    if ArraySize(next) == 0 || ArraySize(current) == 0 { return n"AAJ-UI-323"; }
    if ArraySize(next) == 4 { return n"AAJ-UI-325"; }
    let i = 0;
    while i < 3 {
      if next[i] > current[i] { return n"AAJ-UI-321"; }
      if next[i] < current[i] { return n"AAJ-UI-322"; }
      i += 1;
    }
    return ArraySize(current) == 4 ? n"AAJ-UI-321" : n"AAJ-UI-322";
  }

  public func Finish(request: ref<AAJUpdateRequest>, version: String, opt source: String) {
    if this.pending != request { return; }
    this.pending = null;
    this.status = AAJUpdateCheck.Compare(version, AAJUpdateCheck.InstalledVersion());
    if Equals(this.status, n"AAJ-UI-323") {
      ModLog(n"ArrestAndJail", "Update check failed: " + source);
    }
    if Equals(this.status, n"AAJ-UI-321") { this.latest = version; }
    if IsDefined(this.menu) { this.menu.QueueEvent(new AAJUpdateChanged()); }
  }

  public func StatusText() -> String {
    if !this.Available() { return GetLocalizedTextByKey(n"AAJ-UI-324"); }
    if !IsNameValid(this.status) { return ""; }
    let text = GetLocalizedTextByKey(this.status);
    return Equals(this.latest, "") ? text : text + " " + this.latest;
  }
}
