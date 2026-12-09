// TweakXL applies these records before gameplay. The restriction lease can
// then apply and remove AAJ effects without touching their vanilla sources.
public class AAJRegisterRestrictionRecords extends ScriptableTweak {
  public static func RecordsReady() -> Bool {
    let effects: array<TweakDBID> = [t"AAJ.PrisonNoCombat", t"AAJ.PrisonNoWeapons", t"AAJ.PrisonNoCyberware",
      t"AAJ.PrisonNoGrenadeOrGadget", t"AAJ.PrisonNoScanning"];
    for id in effects {
      let record = TweakDBInterface.GetStatusEffectRecord(id);
      if !IsDefined(record) || record.Savable() { return false; }
      let tags = record.GameplayTags();
      if id != t"AAJ.PrisonNoScanning" && ArrayContains(tags, n"NoQuickHacks") { return false; }
    }
    return true;
  }

  protected func OnApply() -> Void {
    this.Configure(t"AAJ.PrisonNoCombat", t"GameplayRestriction.NoCombat");
    this.Configure(t"AAJ.PrisonNoWeapons", t"GameplayRestriction.NoWeapons");
    this.Configure(t"AAJ.PrisonNoCyberware", t"GameplayRestriction.NoCyberware");
    this.Configure(t"AAJ.PrisonNoGrenadeOrGadget", t"GameplayRestriction.NoGrenadeOrGadget");
    this.Configure(t"AAJ.PrisonNoScanning", t"GameplayRestriction.NoScanning");
  }

  private final func Configure(target: TweakDBID, base: TweakDBID) -> Void {
    let source = TweakDBInterface.GetStatusEffectRecord(base);
    if !IsDefined(source) { return; }
    let batch = TweakDBManager.StartBatch();
    let existing = IsDefined(TweakDBInterface.GetStatusEffectRecord(target));
    if !existing && !batch.CloneRecord(target, base) { return; }
    if target != t"AAJ.PrisonNoScanning" {
      let tags: array<CName>;
      for tag in source.GameplayTags() {
        if NotEquals(tag, n"NoQuickHacks") { ArrayPush(tags, tag); }
      }
      if !batch.SetFlat(target + t".gameplayTags", tags) { return; }
    }
    if !batch.SetFlat(target + t".savable", false) { return; }
    // CloneRecord already queues the new record. UpdateRecord only accepts
    // records that existed before this batch.
    if existing && !batch.UpdateRecord(target) { return; }
    batch.Commit();
  }
}
