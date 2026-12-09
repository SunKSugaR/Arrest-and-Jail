public class AAJSentenceRuntime extends IScriptable {
  public let player: wref<PlayerPuppet>;
  public let config: ref<AAJGameplaySettings>;
  public let pref: ref<AAJFacilityPreferences>;
  public let facility: ref<AAJFacilityRuntime>;
  private let custody: ref<AAJCustodySystem>;
  private let arrest: ref<AAJArrestBridge>;
  private let police: ref<AAJPoliceAI>;
  private let policeActive: Bool;
  private let sleep: ref<AAJSleepMonitor>;
  private let confinement: ref<AAJConfinement>;
  private let clock: ref<AAJSentenceClock>;
  public let transfer: ref<AAJArrestTransfer>;
  private let arrival: ref<AAJBookingArrival>;
  public let elapsed: Float;
  public let releasing: Bool;
  public let releaseAttempted: Bool;
  private let readyNotified: Bool;
  private let downAccepted: Bool;
  private let bounty: ref<AAJBountyDetection>;
  public let arrestStatus: CName;

  public func Attach(p: ref<PlayerPuppet>, prefs: ref<AAJFacilityPreferences>) {
    this.player = p;
    this.pref = prefs;
    this.facility = new AAJFacilityRuntime();
    this.clock = new AAJSentenceClock();
    this.sleep = new AAJSleepMonitor();
    this.confinement = new AAJConfinement();
    let services = GameInstance.GetScriptableServiceContainer();
    let settings = services.GetService(n"AAJSettingsBridge") as AAJSettingsBridge;
    this.config = settings.ForPlayer(GameInstance.GetQuestsSystem(p.GetGame()), AAJSession.Get().HasCETPanel());
    this.config.itemsReady = AAJHandcuffEquipment.RecordsReady();
    this.config.recordsReady = AAJRegisterRestrictionRecords.RecordsReady();
    this.arrest = services.GetService(n"AAJArrestBridge") as AAJArrestBridge;
    this.police = services.GetService(n"AAJPoliceAI") as AAJPoliceAI;
    this.custody = GameInstance.GetScriptableSystemsContainer(p.GetGame()).Get(n"AAJCustodySystem") as AAJCustodySystem;
  }

  public func Detach() {
    this.ClearBountyDetection();
    AAJPrisonNavigation.Get().Clear();
    if IsDefined(this.police) { this.police.EndEncounter(); }
    AAJPrisonRestrictions.Get().Reset(this.player);
  }

  public func ExportDiagnostics() -> CName {
    let lines: array<String>;
    let q = this.Quests();
    let s = AAJSentenceSnapshot.Read(q);
    let f = this.facility;
    let debt = q.GetFact(n"arrest_jail_v1_debt");
    ArrayPush(lines, s"phase=\(s.phase) facility=\(s.facilityId) selected=\(this.pref.selected) seconds=\(s.remaining) fine=\(s.fine) paid=\(s.paid) debt=\(debt) escape=\(s.escapeCase)");
    ArrayPush(lines, s"cell=\(f.id) reason=\(f.reason) ready=\(f.ready) floor=\(f.floorReady) wallsNPC=\(f.wallNPC) wallsPlayer=\(f.wallPlayer)");
    ArrayPush(lines, s"finePerStar=\(this.config.finePerStar) secondsPerStar=\(this.config.secondsPerStar) custody=\(this.config.custodyEnabled) severe=\(this.config.severeArrestEnabled)");
    let importedFine = TweakDBInterface.GetInt(t"AAJPersonal.finePerStar", -1);
    ArrayPush(lines, s"importedFinePerStar=\(importedFine) policeControlAI=\(this.config.policeControlAI) knockdownArrest=\(this.config.knockdownArrest) surrenderKey=\(this.config.surrenderKey) payKey=\(this.config.payKey) emergencyKey=\(this.config.emergencyKey)");
    if IsDefined(this.police) { ArrayPush(lines, this.police.Diagnostic()); }
    if IsDefined(this.arrest) { ArrayPush(lines, this.arrest.Diagnostic(this.player, this.config.knockdownDistance)); }
    // These pre-annex placements remain available for support. New bookings
    // use the fixed annex and serving saves carry their own coordinates.
    let ids: array<TweakDBID> = [t"AAJPersonal.origin", t"AAJPersonal.severeOrigin", t"AAJPersonal.jail", t"AAJPersonal.release"];
    for id in ids {
      let p = AAJFacilityPreferences.ImportedPoint(id);
      if IsDefined(p) { ArrayPush(lines, s"legacy \(TDBID.ToStringDEBUG(id)) x=\(p.x) y=\(p.y) z=\(p.z) yaw=\(p.yaw)"); }
    }
    if IsDefined(this.custody) {
      ArrayPush(lines, this.custody.Summary());
      for line in this.custody.Audit() { ArrayPush(lines, line); }
    }
    for entry in lines { ModLog(n"ArrestAndJail", entry); }
    return AAJWriteDiagnostics(lines);
  }

  private func Quests() -> ref<QuestsSystem> { return GameInstance.GetQuestsSystem(this.player.GetGame()); }
  private func Time() -> ref<TimeSystem> { return GameInstance.GetTimeSystem(this.player.GetGame()); }
  private func Heat() -> Int32 { return Cast<Int32>(this.player.GetPreventionSystem().GetHeatStageAsInt()); }
  private func Notice(key: CName) { AAJSession.Get().GameplayNotice(key); }
  private func Text(message: String) { AAJSession.Get().GameplayText(message); }

  public func SyncRestrictions() {
    let bridge = AAJPrisonRestrictions.Get();
    if !IsDefined(bridge) { this.Notice(n"AAJ-UI-187"); return; }
    let wardrobe = bridge.WardrobeSync(this.player);
    if NotEquals(wardrobe, "") { this.Text(wardrobe); }
    let result = AAJSentenceRestrictions.Sync(bridge, this.player, this.config.prisonCombatRestriction,
      this.config.prisonPoliceSuppression, this.config.severeHandcuffsEnabled, this.config.cellRadius,
      this.config.recordsReady, this.config.itemsReady);
    if bridge.ConsumeKeyNotice() { this.Notice(n"AAJ-UI-189"); }
    switch result {
      case "records": this.Notice(n"AAJ-UI-190"); break;
      case "item": this.Notice(n"AAJ-UI-191"); break;
      case "radius": this.Notice(n"AAJ-UI-188"); break;
      case "pending": this.Notice(n"AAJ-UI-192"); break;
    }
  }

  private func PoliceUpdate(state: ref<AAJSentenceSnapshot>) {
    let canPursue = this.config.policeControlAI && this.config.knockdownArrest && this.Heat() > 0
      && !IsNameValid(AAJAdmissionPolicy.Resolve(this.config, this.Heat(), state.escapeCase, false, new AAJSentenceSnapshot()));
    let result = AAJPoliceEncounter.Update(this.player, this.police, this.policeActive, canPursue, this.config.policeApproachDistance,
      this.config.policeCommandSeconds, this.config.policeRetrySeconds, this.config.policeWarningSeconds);
    if !this.policeActive {
      if Equals(result, "unsupported") { this.Notice(n"AAJ-UI-160"); }
      if Equals(result, "missing") { this.Notice(n"AAJ-UI-159"); }
    }
    this.policeActive = NotEquals(result, "idle");
  }

  public func Pause() {
    this.ClearBountyDetection();
    this.confinement.PauseObservation();
    if this.policeActive && IsDefined(this.police) { this.police.Reset(); }
    this.policeActive = false;
  }

  private func ClearHeat() {
    this.transfer.RecordClear();
    AAJArrestTransfer.ClearPursuit(this.player);
  }

  private func Accept(reason: CName) -> CName {
    let free = Equals(reason, n"free");
    let automatic = Equals(reason, n"knockdown");
    let returned = Equals(reason, n"return");
    let s = AAJSentenceSnapshot.Read(this.Quests());
    if free && s.escapeCase > 0 { return s.escapeCase >= 3 ? n"AAJ-UI-280" : n"AAJ-UI-278"; }
    if this.facility.visiting { return n"AAJ-UI-028"; }
    if AAJOwnedSleep.Active(this.Quests()) { return n"AAJ-UI-029"; }
    if s.phase != 0 { return free ? n"AAJ-UI-044" : n"AAJ-UI-030"; }
    if s.escapeCase == 0 && IsDefined(this.custody) && this.custody.Pending() { return free ? n"AAJ-UI-045" : n"AAJ-UI-031"; }
    let stars = free ? (this.pref.selected == 2 ? 3 : 1) : this.Heat();
    // An ordinary escape carries at least a three-star sentence after heat decays.
    // Keep the actual heat for escalation checks while selecting a confinement tier.
    let rank = returned ? Max(3, Min(stars, 4)) : stars;
    let problem = AAJAdmissionPolicy.Resolve(this.config, rank, s.escapeCase, free, s);
    if IsNameValid(problem) { return problem; }
    if Equals(reason, n"surrender") && !(IsDefined(this.police) && this.police.WarningActive() && this.arrest.OfficerNearby(this.player, 20.0)) {
      let officer = GameInstance.GetTargetingSystem(this.player.GetGame()).GetLookAtObject(this.player, true, false) as NPCPuppet;
      if !IsDefined(officer) || !officer.IsCharacterPolice() || officer.IsDeadNoStatPool() || officer.IsIncapacitated()
        || Vector4.Distance(this.player.GetWorldPosition(), officer.GetWorldPosition()) > this.config.officerDistance {
        this.Text(StrReplace(GetLocalizedTextByKey(n"AAJ-UI-034"), "%g", FloatToString(this.config.officerDistance)));
        return n"";
      }
    }
    if returned { s.stars = Max(stars, rank); }
    s.origin = AAJCellLayout.Here(this.player);
    AAJCellLayout.Place(s);
    s.phase = 3;
    s.automatic = automatic ? 1 : 0;
    s.testFree = free ? 1 : 0;
    if !AAJAdmissionPolicy.Restorable(s) || !s.Save(this.Quests()) { return n"AAJ-UI-073"; }
    this.confinement.PauseObservation();
    if !this.facility.ready { this.facility.Reset(); }
    this.transfer = new AAJArrestTransfer();
    this.elapsed = 0.0;
    this.downAccepted = automatic;
    this.PoliceUpdate(s);
    if !free || this.Heat() > 0 { this.ClearHeat(); }
    if free {
      this.Text(StrReplace(GetLocalizedTextByKey(n"AAJ-UI-048"), "%d", IntToString(stars)));
      return n"";
    }
    if returned { return n"AAJ-UI-000"; }
    return automatic ? n"AAJ-UI-035" : n"AAJ-UI-036";
  }

  private func PollKnockdown(s: ref<AAJSentenceSnapshot>) {
    if !this.config.knockdownArrest { this.arrestStatus = n"AAJ-UI-037"; return; }
    if !this.arrest.IsKnockedDown(this.player) { this.downAccepted = false; this.arrestStatus = n"AAJ-UI-038"; return; }
    if this.downAccepted || s.phase != 0 { this.arrestStatus = n"AAJ-UI-039"; return; }
    if this.Heat() < 1 { this.arrestStatus = n"AAJ-UI-040"; return; }
    this.arrestStatus = AAJAdmissionPolicy.Resolve(this.config, this.Heat(), s.escapeCase, false, new AAJSentenceSnapshot());
    if IsNameValid(this.arrestStatus) { return; }
    if !this.arrest.OfficerNearby(this.player, this.config.knockdownDistance) { this.arrestStatus = n"AAJ-UI-041"; return; }
    this.arrestStatus = this.Accept(n"knockdown");
    this.Notice(this.arrestStatus);
  }

  private func Cancel(s: ref<AAJSentenceSnapshot>, returnOrigin: Bool) {
    if AAJSavedPosition.Valid(s.origin) && (returnOrigin || (s.transferStaged == 1 && AAJCellLayout.Distance(this.player, s.origin) > 2.0)) {
      AAJArrestTransfer.ReturnToOrigin(this.player);
    }
    if IsDefined(this.custody) {
      if s.escapeCase > 0 { this.custody.EndRecaptureAttempt(); } else { this.custody.BeginReturn(); }
    }
    AAJSentenceSnapshot.Clear(this.Quests());
    this.transfer = null;
    this.arrival = null;
  }

  private static func Number(text: String, value: Int32) -> String {
    return StrBeforeFirst(text, "%d") + IntToString(value) + StrAfterFirst(text, "%d");
  }

  private func Book(s: ref<AAJSentenceSnapshot>) {
    if s.custodyPolicy == 1 {
      if !IsDefined(this.custody) { this.Cancel(s, true); this.Notice(n"AAJ-UI-069"); return; }
      let stored = this.custody.Store(this.player);
      if stored < 0 {
        let error = GetLocalizedTextByKey(n"AAJ-UI-086") + this.custody.Problem()
          + GetLocalizedTextByKey(s.escapeCase > 0 ? n"AAJ-UI-278" : n"AAJ-UI-087");
        AAJSession.Get().OnCustodyAudit("store_failed", true);
        this.Cancel(s, true);
        this.Text(error);
        return;
      }
      if stored != 1 { this.Notice(n"AAJ-UI-088"); return; }
      AAJSession.Get().OnCustodyAudit("store_complete", false);
    }
    let free = s.testFree == 1;
    s.phase = 1;
    s.remaining = s.sentenceSeconds;
    s.releaseTime = GameTime.GetSeconds(this.Time().GetGameTime()) + s.sentenceHours * 3600;
    if free { s.fine = 0; }
    s.transferEntered = 0;
    s.transferStaged = 0;
    let paid = s.Book(this.player, free);
    if paid == -2 { this.transfer = null; return; }
    if paid < 0 { this.Cancel(s, true); this.Notice(n"AAJ-UI-070"); return; }
    this.transfer = null;
    this.arrival = null;
    this.clock = new AAJSentenceClock();
    this.confinement = new AAJConfinement();
    this.readyNotified = false;
    if free { this.Notice(n"AAJ-UI-071"); return; }
    let text = AAJSentenceRuntime.Number(GetLocalizedTextByKey(n"AAJ-UI-072"), s.stars);
    text = AAJSentenceRuntime.Number(text, s.fine);
    text = AAJSentenceRuntime.Number(text, paid);
    text = AAJSentenceRuntime.Number(text, s.fine - paid);
    if s.blindfolded == 1 { text += " " + GetLocalizedTextByKey(n"AAJ-UI-281"); }
    this.Text(text);
  }

  private func Accepted(s: ref<AAJSentenceSnapshot>, dt: Float) {
    if !AAJAdmissionPolicy.Restorable(s) { this.Notice(n"AAJ-UI-073"); return; }
    if !IsDefined(this.transfer) {
      this.transfer = new AAJArrestTransfer();
      this.elapsed = 0.0;
      this.downAccepted = s.automatic == 1;
      if s.transferEntered != 1 { this.ClearHeat(); }
    }
    this.elapsed += dt;
    let cell = s.prisonMode == 1;
    let fixed = cell && AAJCellLayout.Same(s.roomOrigin, AAJCellLayout.Origin(s.facilityId));
    if cell && ((s.transferEntered == 1 && (fixed || s.transferStaged == 1) && AAJCellLayout.Below(this.player, s.jail))
      || (s.transferEntered != 1 && s.transferStaged == 1 && AAJCellLayout.Below(this.player, AAJCellLayout.Approach()))) {
      this.Cancel(s, true); this.Notice(n"AAJ-UI-302"); return;
    }
    let matching = this.facility.id == s.facilityId && AAJCellLayout.Same(this.facility.origin, s.roomOrigin);
    if s.transferEntered == 1 {
      let arrived = false;
      if !cell { arrived = AAJBookingArrival.AtDestination(this.player, AAJCellLayout.Vector(s.jail)); }
      else {
        if matching && this.facility.ready {
          if !IsDefined(this.arrival) { this.arrival = new AAJBookingArrival(); }
          arrived = this.arrival.Observe(this.player, AAJCellLayout.Vector(s.jail), this.facility.probe, this.facility.owner.doorID, s.facilityId, fixed);
        } else { this.arrival = null; }
      }
      let action = this.transfer.Arrival(arrived, dt, this.config.transferTimeout);
      if Equals(action, "book") { this.Book(s); }
      if Equals(action, "rollback") { this.Cancel(s, true); this.Notice(n"AAJ-UI-079"); }
      return;
    }
    let pursuit = this.transfer.Pursuit(this.Heat(), s.stars, s.testFree == 1, dt, this.elapsed, this.config.policeTimeout);
    switch pursuit {
      case "escalation": this.Cancel(s, false); this.Notice(n"AAJ-UI-074"); return;
      case "timeout": this.Cancel(s, false); this.Notice(n"AAJ-UI-078"); return;
      case "clear": this.ClearHeat(); return;
    }
    if NotEquals(pursuit, "ready") || !this.arrest.CanTransfer(this.player) { return; }
    let ready = !cell || (matching && this.facility.EntryReady(this.player, s.jail));
    let canStage = fixed && ((matching && this.facility.devicesReady) || (s.facilityId == 2 && s.escapeCase > 0
      && Equals(this.facility.reason, "leave_current_facility_before_switch")));
    let action = this.transfer.Entry(ready, fixed, s.transferStaged == 1, canStage, dt);
    if Equals(action, "stage") {
      let approach = AAJCellLayout.Approach();
      if !AAJArrestTransfer.Stage(this.player, AAJCellLayout.Vector(approach), Cast<Float>(approach.yaw) / 1000.0) {
        this.Cancel(s, false); this.Notice(n"AAJ-UI-077"); return;
      }
      s.transferStaged = 1;
      this.Notice(n"AAJ-UI-112");
    }
    if Equals(action, "wait") || Equals(action, "stage") {
      this.arrestStatus = s.transferStaged == 1 ? n"AAJ-UI-075" : n"AAJ-UI-076";
      if this.transfer.EntryExpired(s.transferStaged == 1, this.config.transferTimeout) { this.Cancel(s, false); this.Notice(n"AAJ-UI-077"); }
    }
    if Equals(action, "enter") {
      if AAJArrestTransfer.Enter(this.player) { this.elapsed = 0.0; }
      else { this.Cancel(s, false); this.Notice(n"AAJ-UI-079"); }
    }
  }

  private func Property(result: String, reportReturned: Bool) {
    switch result {
      case "returned":
        AAJSession.Get().OnCustodyAudit("return_complete", false);
        if reportReturned {
          let text = GetLocalizedTextByKey(n"AAJ-UI-094");
          if this.custody.WarningCount() > 0 { text = AAJSentenceRuntime.Number(GetLocalizedTextByKey(n"AAJ-UI-095"), this.custody.WarningCount()); }
          if this.custody.HotkeyWarningCount() > 0 { text += AAJSentenceRuntime.Number(GetLocalizedTextByKey(n"AAJ-UI-096"), this.custody.HotkeyWarningCount()); }
          this.Text(text);
        }
        break;
      case "failed":
        AAJSession.Get().OnCustodyAudit("return_failed", true);
        this.Text(GetLocalizedTextByKey(n"AAJ-UI-090") + this.custody.Problem() + GetLocalizedTextByKey(n"AAJ-UI-091")); break;
      case "blocked": this.Notice(n"AAJ-UI-093"); break;
      case "unavailable": this.Notice(n"AAJ-UI-089"); break;
      case "returning": this.Notice(n"AAJ-UI-092"); break;
    }
  }

  private func StartRelease(s: ref<AAJSentenceSnapshot>, emergency: Bool, resume: Bool) {
    if s.phase == 3 {
      if emergency { this.Cancel(s, !this.arrest.IsKnockedDown(this.player)); this.Notice(n"AAJ-UI-051"); }
      else { this.Notice(n"AAJ-UI-050"); }
      return;
    }
    if s.phase == 0 {
      if emergency {
        if s.escapeCase > 0 {
          if !AAJConfinement.EmergencyRelease(this.player, this.custody) { return; }
          this.Notice(n"AAJ-UI-081");
        }
        if IsDefined(this.custody) && this.custody.Pending() { this.Property(AAJSentenceCheckout.RetryProperty(this.Quests(), this.player, this.custody), true); }
        else { if s.escapeCase == 0 { this.facility.ReturnVisit(this.player, this.pref); } }
      }
      return;
    }
    let distance = AAJCellLayout.Distance(this.player, s.gate);
    let gate = this.facility.Open() || (distance >= 0.0 && distance <= this.config.interactionDistance);
    let action = AAJSentenceCheckout.Begin(this.Quests(), emergency, this.facility.ready, gate);
    switch action {
      case "facility": this.Notice(n"AAJ-UI-054"); return;
      case "serving": this.Notice(n"AAJ-UI-055"); return;
      case "gate": this.Notice(n"AAJ-UI-056"); return;
      case "target": this.Notice(n"AAJ-UI-057"); return;
      case "inactive": return;
    }
    if emergency && !resume && IsDefined(this.custody) { this.custody.BeginReturn(); }
    if Equals(action, "walk") {
      if !this.facility.owner.UnlockForCheckout(this.Quests(), this.facility.probe) { return; }
      this.Notice(n"AAJ-UI-058");
    }
    if Equals(action, "teleport") { AAJArrestTransfer.TeleportSaved(this.player, AAJSavedPosition.Read(this.Quests(), "arrest_jail_v1_exit")); }
    this.releasing = true;
    this.releaseAttempted = true;
    this.elapsed = 0.0;
  }

  private func Checkout(s: ref<AAJSentenceSnapshot>, dt: Float) {
    if !this.releasing {
      if !this.releaseAttempted || (s.prisonMode == 1 && s.emergency != 1) { this.StartRelease(s, s.emergency == 1, true); }
      return;
    }
    this.elapsed += dt;
    let door = s.prisonMode != 1 || s.emergency == 1 || this.facility.Open();
    if !AAJSentenceCheckout.ConfirmArrival(this.Quests(), AAJCellLayout.Distance(this.player, s.release), door) {
      if this.elapsed >= this.config.transferTimeout { this.releasing = false; this.Notice(n"AAJ-UI-082"); }
      return;
    }
    this.SyncRestrictions();
    let result = AAJSentenceCheckout.Settle(this.Quests(), this.Time(), this.player, this.custody);
    if Equals(result, "gear") { this.Notice(n"AAJ-UI-284"); return; }
    if Equals(result, "unavailable") { this.Notice(n"AAJ-UI-080"); return; }
    if Equals(result, "complete") || Equals(result, "returned") {
      this.releasing = false;
      this.releaseAttempted = false;
      this.Notice(n"AAJ-UI-081");
    }
    this.Property(result, s.custodyPolicy == 1);
  }

  private func Serving(s: ref<AAJSentenceSnapshot>, dt: Float) {
    if s.prisonMode == 1 && !this.facility.ready { this.confinement.PauseObservation(); return; }
    if !AAJSavedPosition.Valid(s.jail) { this.Notice(n"AAJ-UI-083"); return; }
    let remaining = this.clock.Tick(this.Quests(), this.Time(), dt);
    let escaped = this.confinement.Observe(this.player, this.config.cellRadius, s.breached == 1 && this.facility.Open(), s.facilityId == 2 ? -3.15 : -3.85);
    if escaped > 0 { this.Notice(escaped == 2 ? n"AAJ-UI-282" : n"AAJ-UI-279"); return; }
    if remaining == 0 {
      if s.prisonMode == 1 && !this.readyNotified { this.readyNotified = true; this.Notice(n"AAJ-UI-084"); }
      if s.prisonMode != 1 || this.facility.Open() { this.StartRelease(s, false, false); }
    }
  }

  public func Command(command: String) -> Bool {
    let s = AAJSentenceSnapshot.Read(this.Quests());
    switch command {
      case "surrender": this.Notice(this.Accept(n"surrender")); return true;
      case "admitFree": this.Notice(this.Accept(n"free")); return true;
      case "emergency": this.StartRelease(s, true, false); return true;
      case "legacyRelease": if s.phase != 0 && s.prisonMode != 1 { this.StartRelease(s, false, false); } return true;
      case "property": this.Property(AAJSentenceCheckout.RetryProperty(this.Quests(), this.player, this.custody), true); return true;
      case "visit":
        this.confinement.PauseObservation();
        if s.phase != 0 { this.Notice(n"AAJ-UI-175"); } else { this.Notice(this.facility.Visit(this.player, this.pref)); }
        return true;
      case "ordinary":
      case "severe":
        if s.phase != 0 || this.facility.visiting { this.Notice(n"AAJ-UI-161"); return true; }
        if AAJOwnedSleep.Active(this.Quests()) { this.Notice(n"AAJ-UI-029"); return true; }
        if IsDefined(this.facility.origin) && AAJCellLayout.Distance(this.player, this.facility.origin) < 8.0 { this.Notice(n"AAJ-UI-162"); return true; }
        this.pref.selected = Equals(command, "severe") ? 2 : 1;
        this.pref.activeOrigin = null;
        AAJSession.Get().OnFacilityPreferences(this.pref);
        this.facility.Reset();
        this.Notice(this.pref.selected == 2 ? n"AAJ-UI-163" : n"AAJ-UI-164");
        return true;
    }
    return false;
  }

  private func ClearBountyDetection() {
    if IsDefined(this.bounty) { this.bounty.Clear(this.player); this.bounty = null; }
  }

  private func PollFugitive(s: ref<AAJSentenceSnapshot>, dt: Float) {
    if s.escapeCase == 1 || s.escapeCase == 3 {
      let prevention = this.player.GetPreventionSystem();
      if !prevention.IsSystemEnabled() || prevention.IsSystemLocked() { this.ClearBountyDetection(); return; }
      let evaded = this.Heat() == 0 && !prevention.IsChasingPlayer();
      if !IsDefined(this.bounty) {
        if !evaded { return; }
        this.bounty = new AAJBountyDetection();
      }
      if !this.bounty.Update(this.player, evaded, dt) { return; }
      // Persist the same pending pursuit used at escape, before asking NCPD for heat.
      this.Quests().SetFact(n"arrest_jail_v1_escapeCase", s.escapeCase + 1);
      this.ClearBountyDetection();
      this.Notice(n"AAJ-UI-328");
    }
    this.confinement.Pursue(this.player, dt);
  }

  public func Poll(allowed: Bool, dt: Float) {
    this.SyncRestrictions();
    let quests = this.Quests();
    if !AAJLegacySleep.Cleanup(this.player, quests, allowed) { this.Pause(); return; }
    let s = AAJSentenceSnapshot.Read(quests);
    if this.facility.ready {
      let result = this.sleep.Update(this.player, this.facility.probe, this.facility.owner.bedID, allowed, s.phase == 3 || this.releasing, dt);
      if Equals(result, "settled") { this.Notice(n"AAJ-UI-065"); }
      if Equals(result, "aborted") { this.Notice(n"AAJ-UI-157"); }
    }
    if !allowed || AAJOwnedSleep.Active(quests) {
      this.Pause();
      if AAJOwnedSleep.Active(quests) && !this.facility.ready && s.phase == 1 && s.prisonMode == 1 {
        this.facility.Update(this.player, s, this.pref, false, dt);
      }
      return;
    }
    let action = AAJSentenceCheckout.PrepareRecovery(quests, this.player, this.custody);
    if Equals(action, "legacy") || Equals(action, "legacy_return") { AAJSession.Get().OnCustodyAudit("legacy_return_resumed", false); }
    if Equals(action, "return") || Equals(action, "legacy_return") { this.Property(AAJSentenceCheckout.ReturnProperty(this.player, this.custody), true); }
    let recapture = s.phase == 1 && s.facilityId == 1 && this.config.severeArrestEnabled
      && !IsNameValid(AAJAdmissionPolicy.Resolve(this.config, 3, 1, false, new AAJSentenceSnapshot()));
    this.facility.Update(this.player, s, this.pref, recapture, dt);
    let visiting = this.facility.visiting;
    this.facility.UpdateVisit(this.player, this.pref, s.phase, dt);
    if visiting { this.confinement.PauseObservation(); }
    if s.phase == 0 && (s.escapeCase == 1 || s.escapeCase == 2) && !visiting
      && this.confinement.ReturnedToCell(quests, this.player.GetWorldPosition()) {
      this.Notice(this.Accept(n"return"));
    } else { this.PollKnockdown(s); }
    // Automatic acceptance publishes phase 3 synchronously.
    if s.phase == 0 && quests.GetFact(n"arrest_jail_v1_phase") == 3 { s = AAJSentenceSnapshot.Read(quests); }
    if s.phase != 0 || (s.escapeCase != 1 && s.escapeCase != 3) { this.ClearBountyDetection(); }
    this.PoliceUpdate(s);
    let previousPhase = s.phase;
    switch s.phase {
      case 3: this.Accepted(s, dt); break;
      case 1: this.Serving(s, dt); break;
      case 2: this.Checkout(s, dt); break;
      case 0: if s.escapeCase > 0 { this.PollFugitive(s, dt); } break;
    }
    if quests.GetFact(n"arrest_jail_v1_phase") != previousPhase { this.SyncRestrictions(); }
  }
}

public abstract class AAJLegacySleep {
  public static func Cleanup(player: ref<PlayerPuppet>, q: ref<QuestsSystem>, allowed: Bool) -> Bool {
    if q.GetFact(n"arrest_jail_v1_lab_enabled") != 1 { return true; }
    if q.GetFact(n"aaj_lab_sleep_request") == 1 || q.GetFact(n"aaj_lab_sleep_busy") == 1 || q.GetFact(n"aaj_lab_sleep_abort") == 1 {
      if q.GetFact(n"aaj_lab_sleep_abort") != 1 { AAJOwnedSleep.Abort(q); AAJSession.Get().GameplayNotice(n"AAJ-UI-157"); }
      return false;
    }
    let owner = GameInstance.GetScriptableSystemsContainer(player.GetGame()).Get(n"AAJFacilityDevices") as AAJFacilityDevices;
    if !allowed || !IsDefined(owner) || !owner.RetireLegacyLab() { return false; }
    q.SetFact(n"aaj_lab_sleep_enabled", 0);
    q.SetFact(n"aaj_lab_sleep_done", 0);
    q.SetFact(n"aaj_lab_sleep_phaseAck", 0);
    q.SetFact(n"aaj_lab_sleep_entered", 0);
    q.SetFact(n"aaj_lab_sleep_tier4Seen", 0);
    q.SetFact(n"aaj_lab_sleep_exitRequested", 0);
    q.SetFact(n"aaj_lab_sleep_exitDone", 0);
    q.SetFact(n"aaj_lab_sleep_retry", 0);
    q.SetFact(n"aaj_lab_sleep_sentenceTarget", 0);
    q.SetFact(n"aaj_lab_sleep_settled", 1);
    q.SetFact(n"arrest_jail_v1_lab_enabled", 0);
    AAJSession.Get().GameplayNotice(n"AAJ-UI-158");
    return true;
  }
}
