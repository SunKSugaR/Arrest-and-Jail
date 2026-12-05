// Optional Mod Settings integration. No hard dependency when the module is absent.
public class AAJGameplaySettings extends IScriptable {
  @runtimeProperty("ModSettings.mod", "AAJ 逮捕与服刑")
  @runtimeProperty("ModSettings.category", "服刑限制")
  @runtimeProperty("ModSettings.displayName", "服刑期间禁战")
  @runtimeProperty("ModSettings.description", "立即生效。限制武器、拳击、投掷、主动义体和快速破解；保留移动、视角、扫描及床门交互。出狱／紧急释放后解除 AAJ 限制，不拆除义体。")
  public let prisonCombatRestriction: Bool = false;

  @runtimeProperty("ModSettings.mod", "AAJ 逮捕与服刑")
  @runtimeProperty("ModSettings.category", "服刑限制")
  @runtimeProperty("ModSettings.displayName", "服刑期间暂停警方追捕")
  @runtimeProperty("ModSettings.description", "立即生效。仅在当前牢房范围内服刑／等待出门时暂停警方追捕。离开范围、释放或关闭开关即撤销 AAJ 的暂停，不解除剧情或其他模组的限制。")
  public let prisonPoliceSuppression: Bool = false;

  @runtimeProperty("ModSettings.mod", "AAJ 逮捕与服刑")
  @runtimeProperty("ModSettings.category", "按键绑定")
  @runtimeProperty("ModSettings.displayName", "主动投降")
  @runtimeProperty("ModSettings.description", "一至二星时面向附近可见警员投降。默认未绑定；请选用不与原版或其他模组冲突的键。床、睡觉和开门使用原版交互，无需另绑。")
  public let surrenderKey: EInputKey = EInputKey.IK_None;

  @runtimeProperty("ModSettings.mod", "AAJ 逮捕与服刑")
  @runtimeProperty("ModSettings.category", "按键绑定")
  @runtimeProperty("ModSettings.displayName", "补缴罚款")
  @runtimeProperty("ModSettings.description", "使用现有余额补缴本存档欠款。默认未绑定。三个 AAJ 操作请使用不同按键，重复绑定时该键不执行任何操作。")
  public let payKey: EInputKey = EInputKey.IK_None;

  @runtimeProperty("ModSettings.mod", "AAJ 逮捕与服刑")
  @runtimeProperty("ModSettings.category", "按键绑定")
  @runtimeProperty("ModSettings.displayName", "紧急释放 / 中止睡眠")
  @runtimeProperty("ModSettings.description", "睡眠时先中止，恢复控制后再按可紧急释放；参观时返回原位置。默认未绑定，也可使用 CET 维护按钮。菜单内不会执行。")
  public let emergencyKey: EInputKey = EInputKey.IK_None;

  @runtimeProperty("ModSettings.mod", "AAJ 逮捕与服刑")
  @runtimeProperty("ModSettings.category", "玩法")
  @runtimeProperty("ModSettings.displayName", "收监暂存财物")
  @runtimeProperty("ModSettings.description", "对下次收监生效。收存武器、普通物品、手雷及回血药，出狱归还原物并恢复原快捷槽；保护任务物品、义体及已装备非武器。关闭仍归还已有财物。")
  public let custodyEnabled: Bool = false;

  @runtimeProperty("ModSettings.mod", "AAJ 逮捕与服刑")
  @runtimeProperty("ModSettings.category", "玩法")
  @runtimeProperty("ModSettings.displayName", "警方警告与近战控制")
  @runtimeProperty("ModSettings.description", "可收押追捕中，持枪警员先给一次投降窗口，随后尝试近战控制。需开启倒地自动逮捕并配置牢房；默认关闭。")
  public let policeControlAI: Bool = false;

  @runtimeProperty("ModSettings.mod", "AAJ 逮捕与服刑")
  @runtimeProperty("ModSettings.category", "玩法")
  @runtimeProperty("ModSettings.displayName", "倒地自动逮捕")
  @runtimeProperty("ModSettings.description", "有通缉且真实倒地时，5 米内有可见警员则受理逮捕。等待起身后安全转移。")
  public let knockdownArrest: Bool = true;

  @runtimeProperty("ModSettings.mod", "AAJ 逮捕与服刑")
  @runtimeProperty("ModSettings.category", "玩法")
  @runtimeProperty("ModSettings.displayName", "每星罚款")
  @runtimeProperty("ModSettings.description", "罚款和刑期对下一次收监生效；距离设置立即生效。")
  @runtimeProperty("ModSettings.min", "0")
  @runtimeProperty("ModSettings.max", "100000")
  @runtimeProperty("ModSettings.step", "100")
  public let finePerStar: Int32 = 1000;

  @runtimeProperty("ModSettings.mod", "AAJ 逮捕与服刑")
  @runtimeProperty("ModSettings.category", "玩法")
  @runtimeProperty("ModSettings.displayName", "每星服刑秒数")
  @runtimeProperty("ModSettings.description", "罚款和刑期对下一次收监生效；距离设置立即生效。")
  @runtimeProperty("ModSettings.min", "10")
  @runtimeProperty("ModSettings.max", "3600")
  @runtimeProperty("ModSettings.step", "10")
  public let secondsPerStar: Int32 = 60;

  @runtimeProperty("ModSettings.mod", "AAJ 逮捕与服刑")
  @runtimeProperty("ModSettings.category", "玩法")
  @runtimeProperty("ModSettings.displayName", "每星游戏小时数")
  @runtimeProperty("ModSettings.description", "罚款和刑期对下一次收监生效；距离设置立即生效。")
  @runtimeProperty("ModSettings.min", "1")
  @runtimeProperty("ModSettings.max", "168")
  @runtimeProperty("ModSettings.step", "1")
  public let gameHoursPerStar: Int32 = 6;

  @runtimeProperty("ModSettings.mod", "AAJ 逮捕与服刑")
  @runtimeProperty("ModSettings.category", "玩法")
  @runtimeProperty("ModSettings.displayName", "投降警员距离（米）")
  @runtimeProperty("ModSettings.description", "罚款和刑期对下一次收监生效；距离设置立即生效。")
  @runtimeProperty("ModSettings.min", "3.0")
  @runtimeProperty("ModSettings.max", "30.0")
  @runtimeProperty("ModSettings.step", "1.0")
  public let officerDistance: Float = 15.0;


}

@if(ModuleExists("ModSettingsModule"))
public func AAJRegisterSettings(config: ref<AAJGameplaySettings>) -> Bool {
  ModSettings.RegisterListenerToClass(config);
  return true;
}

@if(!ModuleExists("ModSettingsModule"))
public func AAJRegisterSettings(config: ref<AAJGameplaySettings>) -> Bool {
  return false;
}

public class AAJSettingsBridge extends ScriptableService {
  private let config: ref<AAJGameplaySettings>;
  private let available: Bool;
  private let keys: ref<CallbackSystemHandler>;

  private cb func OnLoad() -> Void {
    this.EnsureSettings();
  }

  private func EnsureSettings() -> Void {
    if !IsDefined(this.config) {
      this.config = new AAJGameplaySettings();
      this.available = AAJRegisterSettings(this.config);
    }
    if !IsDefined(this.keys) {
      this.keys = GameInstance.GetCallbackSystem().RegisterCallback(n"Input/Key", this, n"OnKey");
    }
  }

  private cb func OnKey(event: ref<KeyInputEvent>) -> Void {
    // Read the live settings on every press: Apply takes effect without reloading.
    // No raw F/Choice1 listener: native bed and door devices own interaction.
    if !IsDefined(this.config) || NotEquals(event.GetAction(), EInputAction.IACT_Press) { return; }
    let key = event.GetKey();
    if Equals(key, EInputKey.IK_None) { return; }
    let matches = 0;
    let command = 0;
    if Equals(key, this.config.surrenderKey) { matches += 1; command = 1; }
    if Equals(key, this.config.payKey) { matches += 1; command = 2; }
    if Equals(key, this.config.emergencyKey) { matches += 1; command = 3; }
    if matches == 1 { this.OnBinding(command); }
  }

  // CET observes this synchronous notification and applies session/menu gates.
  // Never queue input across a menu close, load, or player attachment.
  public func OnBinding(command: Int32) -> Void {}

  public final func IsAvailable() -> Bool {
    this.EnsureSettings();
    return this.available;
  }

  public final func GetSettings() -> ref<AAJGameplaySettings> {
    this.EnsureSettings();
    return this.config;
  }
}
