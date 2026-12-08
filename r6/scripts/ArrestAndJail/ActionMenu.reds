// Use the pause list's own mouse, keyboard and gamepad navigation.
public class AAJMenuItem extends PauseMenuListItemData {
  public let command: String;
}

@addField(PauseMenuGameController)
private let aajClosing: Bool;

@addField(PauseMenuGameController)
private let aajOrigin: Int32;

@addMethod(PauseMenuGameController)
private final func AAJAdd(command: String, label: CName, opt suffix: String) {
  let item = new AAJMenuItem();
  item.command = command;
  item.label = GetLocalizedTextByKey(label) + suffix;
  this.m_menuListController.PushData(item);
}

@wrapMethod(PauseMenuGameController)
private func PopulateMenuItemList() {
  wrappedMethod();
  AAJUpdateCheck.Get().menu = null;
  let session = AAJSession.Get();
  this.aajOrigin = session.CurrentSession();
  this.aajClosing = false;
  session.CancelMenuSelection();
  if this.aajOrigin > 0 && !session.HasCETPanel() { this.AAJAdd("main", n"AAJ-UI-253"); }
}

@addMethod(PauseMenuGameController)
private final func AAJPage(page: String) {
  let updates = AAJUpdateCheck.Get();
  updates.menu = null;
  this.Clear();
  // Put Back first so opening a page cannot immediately select a paid action.
  let back = new AAJMenuItem();
  back.command = Equals(page, "main") ? "pause" : "main";
  back.label = GetLocalizedText("UI-UserActions-NavigateBack");
  this.m_menuListController.PushData(back);
  switch page {
    case "main":
      this.AAJAdd("status", n"AAJ-UI-298");
      let cfg = AAJSession.Get().runtime.config;
      this.AAJAdd("surrender", n"AAJ-UI-023", " · " + AAJSettingsBridge.KeyLabel(cfg.surrenderKey));
      let debt = GameInstance.GetQuestsSystem(GetGameInstance()).GetFact(n"arrest_jail_v1_debt");
      this.AAJAdd("pay", n"AAJ-UI-022", s" (\(Max(0, debt)))");
      this.AAJAdd("emergency", n"AAJ-UI-003");
      this.AAJAdd("restraints", n"AAJ-UI-005");
      this.AAJAdd("facilities", n"AAJ-UI-006");
      this.AAJAdd("recovery", n"AAJ-UI-268");
      let settings = GameInstance.GetScriptableServiceContainer().GetService(n"AAJSettingsBridge") as AAJSettingsBridge;
      if !settings.IsAvailable() { this.AAJAdd("options", n"AAJ-UI-214"); }
      break;
    case "options":
      let config = AAJSession.Get().runtime.config;
      this.AAJAdd("bindSurrender", n"AAJ-UI-023", " · " + AAJSettingsBridge.KeyLabel(config.surrenderKey));
      this.AAJAdd("bindPay", n"AAJ-UI-022", " · " + AAJSettingsBridge.KeyLabel(config.payKey));
      this.AAJAdd("bindEmergency", n"AAJ-UI-259", " · " + AAJSettingsBridge.KeyLabel(config.emergencyKey));
      this.AAJAdd("togglePoliceControl", n"AAJ-UI-208", " · " + GetLocalizedTextByKey(config.policeControlAI ? n"AAJ-UI-316" : n"AAJ-UI-317"));
      break;
    case "status":
      let world = GameInstance.GetScriptableServiceContainer().GetService(n"AAJPrisonWorld") as AAJPrisonWorld;
      this.AAJAdd("info", n"AAJ-UI-017", " · " + GetLocalizedTextByKey(world.CollisionStatus(1)));
      this.AAJAdd("info", n"AAJ-UI-016", " · " + GetLocalizedTextByKey(world.CollisionStatus(2)));
      break;
    case "restraints":
      this.AAJAdd("giveCuffs", n"AAJ-UI-151");
      this.AAJAdd("giveKey", n"AAJ-UI-152");
      this.AAJAdd("wearCuffs", n"AAJ-UI-153");
      this.AAJAdd("unlock", n"AAJ-UI-154");
      this.AAJAdd("removeCuffs", n"AAJ-UI-272");
      this.AAJAdd("wearMask", n"AAJ-UI-286");
      this.AAJAdd("removeMask", n"AAJ-UI-287");
      break;
    case "facilities":
      this.AAJAdd("ordinary", n"AAJ-UI-018");
      this.AAJAdd("severe", n"AAJ-UI-019");
      this.AAJAdd("visit", n"AAJ-UI-020");
      this.AAJAdd("admitFree", n"AAJ-UI-267");
      break;
    case "recovery":
      this.AAJAdd("property", n"AAJ-UI-012");
      let q = GameInstance.GetQuestsSystem(GetGameInstance());
      if q.GetFact(n"arrest_jail_v1_phase") != 0 && q.GetFact(n"arrest_jail_v1_prisonMode") != 1 {
        this.AAJAdd("legacyRelease", n"AAJ-UI-024");
      }
      this.AAJAdd("export", n"AAJ-UI-269");
      this.AAJAdd("reset", n"AAJ-UI-026");
      updates.menu = this;
      if updates.Available() {
        this.AAJAdd("checkUpdates", n"AAJ-UI-318");
        this.AAJAdd("autoUpdates", n"AAJ-UI-319", " · " + GetLocalizedTextByKey(updates.Enabled() ? n"AAJ-UI-316" : n"AAJ-UI-317"));
      }
      if NotEquals(updates.StatusText(), "") {
        let status = new AAJMenuItem();
        status.command = "info";
        status.label = updates.StatusText();
        this.m_menuListController.PushData(status);
      }
      break;
  }
  this.m_menuListController.Refresh();
  this.m_menuListController.SetSelectedIndex(0);
}

@wrapMethod(PauseMenuGameController)
protected cb func OnMenuItemActivated(index: Int32, target: ref<ListItemController>) -> Bool {
  let item = target.GetData() as AAJMenuItem;
  if !IsDefined(item) { return wrappedMethod(index, target); }
  let session = AAJSession.Get();
  if this.aajClosing || this.aajOrigin == 0 || this.aajOrigin != session.CurrentSession() { return true; }
  switch item.command {
    case "pause":
      AAJUpdateCheck.Get().menu = null;
      this.ShowActionsList();
      break;
    case "main":
    case "status":
    case "restraints":
    case "facilities":
    case "recovery":
    case "options":
      this.AAJPage(item.command);
      break;
    case "info": break;
    case "checkUpdates":
      AAJUpdateCheck.Get().Check();
      this.AAJPage("recovery");
      break;
    case "autoUpdates":
      AAJUpdateCheck.Get().Toggle();
      this.AAJPage("recovery");
      break;
    default:
      AAJUpdateCheck.Get().menu = null;
      this.aajClosing = true;
      session.QueueMenuSelection(item.command, this.aajOrigin);
      this.m_menuEventDispatcher.SpawnEvent(n"OnClosePauseMenu");
  }
  return true;
}

@addMethod(PauseMenuGameController)
protected cb func OnAAJUpdateChanged(event: ref<AAJUpdateChanged>) -> Bool {
  if AAJUpdateCheck.Get().menu == this && !this.aajClosing && this.aajOrigin == AAJSession.Get().CurrentSession() {
    let selected = this.m_menuListController.GetSelectedIndex();
    this.AAJPage("recovery");
    this.m_menuListController.SetSelectedIndex(selected);
  }
}

// A deliberate menu selection gets one attempt after resume. Key presses never
// enter this path. A load, detached player or another menu discards the selection.
public class AAJMenuSelection extends DelayCallback {
  public let origin: Int32;
  public let command: String;

  public func Call() {
    AAJSession.Get().FinishMenuSelection(this);
  }
}
