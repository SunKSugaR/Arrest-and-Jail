// Optional Mod Settings integration. No hard dependency when the module is absent.
public class AAJGameplaySettings extends IScriptable {
  @runtimeProperty("ModSettings.mod", "AAJ 逮捕与服刑")
  @runtimeProperty("ModSettings.category", "玩法")
  @runtimeProperty("ModSettings.displayName", "收监暂存财物（试验）")
  @runtimeProperty("ModSettings.description", "对下次收监生效。首次用独立存档验证收存、读档与归还；保护任务物品、义体及已装备非武器。关闭仍归还已有财物。")
  public let custodyEnabled: Bool = false;

  @runtimeProperty("ModSettings.mod", "AAJ 逮捕与服刑")
  @runtimeProperty("ModSettings.category", "玩法")
  @runtimeProperty("ModSettings.displayName", "警方警告与近战控制（试验）")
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

  private cb func OnLoad() -> Void {
    this.EnsureSettings();
  }

  private func EnsureSettings() -> Void {
    if !IsDefined(this.config) {
      this.config = new AAJGameplaySettings();
      this.available = AAJRegisterSettings(this.config);
    }
  }

  public final func IsAvailable() -> Bool {
    this.EnsureSettings();
    return this.available;
  }

  public final func GetSettings() -> ref<AAJGameplaySettings> {
    this.EnsureSettings();
    return this.config;
  }
}
