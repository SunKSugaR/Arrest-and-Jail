public class AAJOffenderProfile extends IScriptable {
  public let id: Int32;
  public let stars: array<Int32>;
  public let facility: Int32;
  public let enabled: Bool;
  public let fineScale: Float = 1.0;
  public let sentenceScale: Float = 1.0;
  public let custody: Int32;
  public let restraint: Int32;
}

public abstract class AAJAdmissionPolicy {
  private static func Default(rank: Int32) -> ref<AAJOffenderProfile> {
    if rank < 1 || rank > 5 { return null; }
    let p = new AAJOffenderProfile();
    p.id = rank <= 2 ? 1 : (rank <= 4 ? 2 : 3);
    p.facility = p.id;
    p.enabled = p.id != 3;
    p.custody = p.id == 1 ? 0 : 1;
    p.restraint = p.id - 1;
    return p;
  }

  public static func Resolve(config: ref<AAJGameplaySettings>, heat: Int32, escapeCase: Int32, free: Bool,
                             state: ref<AAJSentenceSnapshot>) -> CName {
    let rank = AAJConfinement.RecaptureRank(escapeCase, heat);
    if rank < 0 { return n"AAJ-UI-280"; }
    let recapture = rank > 0;
    if !recapture { rank = heat; }
    let profile: ref<AAJOffenderProfile>;
    if config.customProfiles {
      let ids: array<Int32>;
      let ranks: array<Int32>;
      for candidate in config.profiles {
        if candidate.id < 1 || ArrayContains(ids, candidate.id) { return n"AAJ-UI-180"; }
        ArrayPush(ids, candidate.id);
        for star in candidate.stars {
          if star < 1 || star > 5 || ArrayContains(ranks, star) { return n"AAJ-UI-181"; }
          ArrayPush(ranks, star);
          if star == rank { profile = candidate; }
        }
      }
    } else { profile = AAJAdmissionPolicy.Default(rank); }
    if !IsDefined(profile) { return n"AAJ-UI-182"; }
    if !profile.enabled { return n"AAJ-UI-183"; }
    if profile.facility == 2 && !config.severeArrestEnabled && !free && !recapture { return n"AAJ-UI-184"; }
    if profile.facility < 1 || profile.facility > 2 || profile.custody < 0 || profile.custody > 1
      || profile.restraint < 0 || profile.restraint > 1 { return n"AAJ-UI-185"; }
    if !(profile.fineScale >= 0.0 && profile.fineScale <= 100.0 && profile.sentenceScale > 0.0 && profile.sentenceScale <= 100.0) { return n"AAJ-UI-186"; }
    state.schema = 2;
    state.profileId = profile.id;
    state.facilityId = profile.facility;
    state.custodyPolicy = config.custodyEnabled ? 1 : profile.custody;
    state.restraintPolicy = profile.restraint;
    if recapture && (profile.id != 2 || profile.facility != 2 || state.custodyPolicy != 1) { return n"AAJ-UI-185"; }
    state.stars = heat;
    state.fine = FloorF(Cast<Float>(rank * config.finePerStar) * profile.fineScale);
    state.sentenceSeconds = FloorF(Cast<Float>(rank * config.secondsPerStar) * profile.sentenceScale);
    state.sentenceHours = FloorF(Cast<Float>(rank * config.gameHoursPerStar) * profile.sentenceScale);
    return n"";
  }

  public static func Restorable(s: ref<AAJSentenceSnapshot>) -> Bool {
    return s.schema == 2 && s.profileId >= 1 && s.facilityId >= 1 && s.facilityId <= 2
      && s.custodyPolicy >= 0 && s.custodyPolicy <= 1 && s.restraintPolicy >= 0 && s.restraintPolicy <= 1
      && s.stars >= 1 && s.stars <= 5 && s.fine >= 0 && s.sentenceSeconds > 0 && s.sentenceHours >= 0
      && AAJSavedPosition.Valid(s.jail) && AAJSavedPosition.Valid(s.release) && AAJSavedPosition.Valid(s.origin)
      && (s.prisonMode == 1 ? AAJSavedPosition.Valid(s.roomOrigin) && AAJSavedPosition.Valid(s.bed) && AAJSavedPosition.Valid(s.gate) : s.facilityId == 1);
  }
}
