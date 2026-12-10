// Optional Mod Settings integration. No hard dependency when the module is absent.
public class AAJGameplaySettings extends IScriptable {
  public let recordsReady: Bool = true;
  public let itemsReady: Bool = true;
  public let profiles: array<ref<AAJOffenderProfile>>;
  public let customProfiles: Bool;
  public let knockdownDistance: Float = 5.0;
  public let policeApproachDistance: Float = 20.0;
  public let policeWarningSeconds: Float = 8.0;
  public let policeCommandSeconds: Float = 4.0;
  public let policeRetrySeconds: Float = 6.0;
  public let cellRadius: Float = 8.0;
  public let transferTimeout: Float = 12.0;
  public let policeTimeout: Float = 12.0;
  public let pollInterval: Float = 0.25;
  public let interactionDistance: Float = 1.25;
  @runtimeProperty("ModSettings.mod", "AAJ-UI-253")
  @runtimeProperty("ModSettings.category", "AAJ-UI-254")
  @runtimeProperty("ModSettings.displayName", "AAJ-UI-331")
  @runtimeProperty("ModSettings.description", "AAJ-UI-332")
  @runtimeProperty("ModSettings.min", "0.0")
  @runtimeProperty("ModSettings.max", "10.0")
  @runtimeProperty("ModSettings.step", "0.5")
  public let blindfoldRange: Float = 4.0;

  @runtimeProperty("ModSettings.mod", "AAJ-UI-253")
  @runtimeProperty("ModSettings.category", "AAJ-UI-254")
  @runtimeProperty("ModSettings.displayName", "AAJ-UI-193")
  @runtimeProperty("ModSettings.description", "AAJ-UI-194")
  public let severeHandcuffsEnabled: Bool = true;

  @runtimeProperty("ModSettings.mod", "AAJ-UI-253")
  @runtimeProperty("ModSettings.category", "AAJ-UI-255")
  @runtimeProperty("ModSettings.displayName", "AAJ-UI-195")
  @runtimeProperty("ModSettings.description", "AAJ-UI-196")
  public let severeArrestEnabled: Bool = false;

  @runtimeProperty("ModSettings.mod", "AAJ-UI-253")
  @runtimeProperty("ModSettings.category", "AAJ-UI-254")
  @runtimeProperty("ModSettings.displayName", "AAJ-UI-197")
  @runtimeProperty("ModSettings.description", "AAJ-UI-198")
  public let prisonCombatRestriction: Bool = false;

  @runtimeProperty("ModSettings.mod", "AAJ-UI-253")
  @runtimeProperty("ModSettings.category", "AAJ-UI-254")
  @runtimeProperty("ModSettings.displayName", "AAJ-UI-199")
  @runtimeProperty("ModSettings.description", "AAJ-UI-200")
  public let prisonPoliceSuppression: Bool = false;

  @runtimeProperty("ModSettings.mod", "AAJ-UI-253")
  @runtimeProperty("ModSettings.category", "AAJ-UI-256")
  @runtimeProperty("ModSettings.displayName", "AAJ-UI-023")
  @runtimeProperty("ModSettings.description", "AAJ-UI-257")
  public let surrenderKey: EInputKey = EInputKey.IK_None;

  @runtimeProperty("ModSettings.mod", "AAJ-UI-253")
  @runtimeProperty("ModSettings.category", "AAJ-UI-256")
  @runtimeProperty("ModSettings.displayName", "AAJ-UI-022")
  @runtimeProperty("ModSettings.description", "AAJ-UI-258")
  public let payKey: EInputKey = EInputKey.IK_None;

  @runtimeProperty("ModSettings.mod", "AAJ-UI-253")
  @runtimeProperty("ModSettings.category", "AAJ-UI-256")
  @runtimeProperty("ModSettings.displayName", "AAJ-UI-259")
  @runtimeProperty("ModSettings.description", "AAJ-UI-260")
  public let emergencyKey: EInputKey = EInputKey.IK_None;

  @runtimeProperty("ModSettings.mod", "AAJ-UI-253")
  @runtimeProperty("ModSettings.category", "AAJ-UI-261")
  @runtimeProperty("ModSettings.displayName", "AAJ-UI-201")
  @runtimeProperty("ModSettings.description", "AAJ-UI-202")
  public let custodyEnabled: Bool = false;

  @runtimeProperty("ModSettings.mod", "AAJ-UI-253")
  @runtimeProperty("ModSettings.category", "AAJ-UI-261")
  @runtimeProperty("ModSettings.displayName", "AAJ-UI-208")
  @runtimeProperty("ModSettings.description", "AAJ-UI-262")
  public let policeControlAI: Bool = false;

  @runtimeProperty("ModSettings.mod", "AAJ-UI-253")
  @runtimeProperty("ModSettings.category", "AAJ-UI-261")
  @runtimeProperty("ModSettings.displayName", "AAJ-UI-203")
  @runtimeProperty("ModSettings.description", "AAJ-UI-263")
  public let knockdownArrest: Bool = true;

  @runtimeProperty("ModSettings.mod", "AAJ-UI-253")
  @runtimeProperty("ModSettings.category", "AAJ-UI-261")
  @runtimeProperty("ModSettings.displayName", "AAJ-UI-204")
  @runtimeProperty("ModSettings.description", "AAJ-UI-264")
  @runtimeProperty("ModSettings.min", "0")
  @runtimeProperty("ModSettings.max", "100000")
  @runtimeProperty("ModSettings.step", "100")
  public let finePerStar: Int32 = 1000;

  @runtimeProperty("ModSettings.mod", "AAJ-UI-253")
  @runtimeProperty("ModSettings.category", "AAJ-UI-261")
  @runtimeProperty("ModSettings.displayName", "AAJ-UI-205")
  @runtimeProperty("ModSettings.description", "AAJ-UI-264")
  @runtimeProperty("ModSettings.min", "10")
  @runtimeProperty("ModSettings.max", "3600")
  @runtimeProperty("ModSettings.step", "10")
  public let secondsPerStar: Int32 = 60;

  @runtimeProperty("ModSettings.mod", "AAJ-UI-253")
  @runtimeProperty("ModSettings.category", "AAJ-UI-261")
  @runtimeProperty("ModSettings.displayName", "AAJ-UI-206")
  @runtimeProperty("ModSettings.description", "AAJ-UI-264")
  @runtimeProperty("ModSettings.min", "1")
  @runtimeProperty("ModSettings.max", "168")
  @runtimeProperty("ModSettings.step", "1")
  public let gameHoursPerStar: Int32 = 6;

  @runtimeProperty("ModSettings.mod", "AAJ-UI-253")
  @runtimeProperty("ModSettings.category", "AAJ-UI-261")
  @runtimeProperty("ModSettings.displayName", "AAJ-UI-207")
  @runtimeProperty("ModSettings.description", "AAJ-UI-264")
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

  private func EnsureSettings() -> Void {
    if !IsDefined(this.config) {
      this.config = new AAJGameplaySettings();
      this.available = AAJRegisterSettings(this.config);
    }
  }

  // Input callbacks may initialize the bridge before TweakXL imports flats.
  // Apply personal data at puppet attachment, when the gameplay DB is live.
  public final func ForPlayer(q: ref<QuestsSystem>, panel: Bool) -> ref<AAJGameplaySettings> {
    this.EnsureSettings();
    if this.available || panel { return this.config; }
    let c = this.config;
    c.severeHandcuffsEnabled = TweakDBInterface.GetBool(t"AAJPersonal.severeHandcuffsEnabled", c.severeHandcuffsEnabled);
    c.severeArrestEnabled = TweakDBInterface.GetBool(t"AAJPersonal.severeArrestEnabled", c.severeArrestEnabled);
    c.prisonCombatRestriction = TweakDBInterface.GetBool(t"AAJPersonal.prisonCombatRestriction", c.prisonCombatRestriction);
    c.prisonPoliceSuppression = TweakDBInterface.GetBool(t"AAJPersonal.prisonPoliceSuppression", c.prisonPoliceSuppression);
    c.custodyEnabled = TweakDBInterface.GetBool(t"AAJPersonal.custodyEnabled", c.custodyEnabled);
    c.knockdownArrest = TweakDBInterface.GetBool(t"AAJPersonal.knockdownArrest", c.knockdownArrest);
    c.policeControlAI = TweakDBInterface.GetBool(t"AAJPersonal.policeControlAI", false);
    c.finePerStar = TweakDBInterface.GetInt(t"AAJPersonal.finePerStar", c.finePerStar);
    c.secondsPerStar = TweakDBInterface.GetInt(t"AAJPersonal.secondsPerStar", c.secondsPerStar);
    c.gameHoursPerStar = TweakDBInterface.GetInt(t"AAJPersonal.gameHoursPerStar", c.gameHoursPerStar);
    c.blindfoldRange = TweakDBInterface.GetFloat(t"AAJPersonal.blindfoldRange", c.blindfoldRange);
    c.officerDistance = TweakDBInterface.GetFloat(t"AAJPersonal.officerDistance", c.officerDistance);
    let policeOverride = q.GetFact(n"arrest_jail_v1_prefPoliceControl");
    if policeOverride > 0 { c.policeControlAI = policeOverride == 2; }
    c.surrenderKey = this.ReadKey(q, n"arrest_jail_v1_keySurrender", EInputKey.IK_NumStar);
    c.payKey = this.ReadKey(q, n"arrest_jail_v1_keyPay", EInputKey.IK_None);
    c.emergencyKey = this.ReadKey(q, n"arrest_jail_v1_keyEmergency", EInputKey.IK_None);
    return c;
  }

  private final func ReadKey(q: ref<QuestsSystem>, fact: CName, fallback: EInputKey) -> EInputKey {
    let value = q.GetFact(fact);
    return value > 0 ? IntEnum<EInputKey>(value - 1) : fallback;
  }

  public final func BindKey(q: ref<QuestsSystem>, slot: Int32, key: EInputKey) -> Bool {
    if this.available || slot < 1 || slot > 3 { return false; }
    let c = this.config;
    if NotEquals(key, EInputKey.IK_None) && ((slot != 1 && Equals(c.surrenderKey, key))
      || (slot != 2 && Equals(c.payKey, key)) || (slot != 3 && Equals(c.emergencyKey, key))) { return false; }
    let fact: CName;
    switch slot {
      case 1: c.surrenderKey = key; fact = n"arrest_jail_v1_keySurrender"; break;
      case 2: c.payKey = key; fact = n"arrest_jail_v1_keyPay"; break;
      case 3: c.emergencyKey = key; fact = n"arrest_jail_v1_keyEmergency"; break;
    }
    q.SetFact(fact, EnumInt(key) + 1);
    return true;
  }

  public static func KeyLabel(key: EInputKey) -> String {
    if Equals(key, EInputKey.IK_None) { return GetLocalizedTextByKey(n"AAJ-UI-312"); }
    if Equals(key, EInputKey.IK_NumStar) { return GetLocalizedTextByKey(n"AAJ-UI-313"); }
    return StrReplace(NameToString(EnumValueToName(n"EInputKey", Cast<Int64>(EnumInt(key)))), "IK_", "");
  }

  public final func CommandForKey(key: EInputKey) -> Int32 {
    // Read the live settings on every press: Apply takes effect without reloading.
    // No raw F/Choice1 listener: native bed and door devices own interaction.
    this.EnsureSettings();
    if Equals(key, EInputKey.IK_None) { return 0; }
    let matches = 0;
    let command = 0;
    if Equals(key, this.config.surrenderKey) { matches += 1; command = 1; }
    if Equals(key, this.config.payKey) { matches += 1; command = 2; }
    if Equals(key, this.config.emergencyKey) { matches += 1; command = 3; }
    return matches == 1 ? command : 0;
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
