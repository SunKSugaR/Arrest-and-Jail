// The engine owns detection progress, its decay and the stealth HUD for each officer.
@addField(NPCPuppet)
public let aajBountyTarget: wref<PlayerPuppet>;

@addField(NPCPuppet)
public let aajBountyIdentified: Bool;

@wrapMethod(SenseComponent)
public final func ShouldStartDetectingPlayer(player: ref<PlayerPuppet>) -> Bool {
  if wrappedMethod(player) { return true; }
  let officer = this.GetOwner() as NPCPuppet;
  return IsDefined(player) && IsDefined(officer) && officer.aajBountyTarget == player;
}

@wrapMethod(NPCPuppet)
protected cb func OnPlayerDetectionChangedEvent(evt: ref<PlayerDetectionChangedEvent>) -> Bool {
  let result = wrappedMethod(evt);
  if IsDefined(this.aajBountyTarget) && evt.newDetectionValue >= 100.0 {
    this.aajBountyIdentified = true;
  }
  return result;
}

public class AAJBountyDetection extends IScriptable {
  private let officers: array<wref<NPCPuppet>>;
  private let scanDelay: Float;

  private func Eligible(officer: ref<NPCPuppet>, player: ref<PlayerPuppet>) -> Bool {
    if !IsDefined(officer) || !officer.IsAttached() || officer.IsDeadNoStatPool() || officer.IsIncapacitated()
      || officer.IsQuest() || ScriptedPuppet.IsPlayerCompanion(officer) || NotEquals(officer.GetNPCType(), gamedataNPCType.Human)
      || Vector4.Distance(player.GetWorldPosition(), officer.GetWorldPosition()) > 15.0
      || VehicleComponent.IsMountedToVehicle(player.GetGame(), officer) { return false; }
    let record = officer.GetRecord();
    if !IsDefined(record) || !IsDefined(officer.GetSenses()) { return false; }
    let affiliation = record.Affiliation();
    return IsDefined(affiliation) && Equals(affiliation.Type(), gamedataAffiliation.NCPD);
  }

  private func Forget(index: Int32, player: ref<PlayerPuppet>) {
    let officer = this.officers[index];
    ArrayErase(this.officers, index);
    if IsDefined(officer) && officer.aajBountyTarget == player {
      officer.aajBountyTarget = null;
      officer.aajBountyIdentified = false;
      if IsDefined(player) && officer.IsAttached() && IsDefined(officer.GetSenses()) {
        officer.GetSenses().ReevaluateDetectionOverwrite(player);
      }
    }
  }

  public func Clear(player: ref<PlayerPuppet>) {
    while ArraySize(this.officers) > 0 { this.Forget(ArraySize(this.officers) - 1, player); }
    this.scanDelay = 0.0;
  }

  public func Update(player: ref<PlayerPuppet>, atLarge: Bool, dt: Float) -> Bool {
    // A native reaction can raise heat on the same frame as full detection.
    let i = ArraySize(this.officers) - 1;
    while i >= 0 {
      let officer = this.officers[i];
      if this.Eligible(officer, player) && officer.aajBountyTarget == player {
        if officer.aajBountyIdentified || (officer.GetSenses().IsAgentVisible(player)
          && officer.GetSenses().GetDetection(player.GetEntityID()) >= 100.0) { return true; }
        if !atLarge { this.Forget(i, player); }
      } else { this.Forget(i, player); }
      i -= 1;
    }
    if !atLarge { return false; }
    this.scanDelay = MaxF(0.0, this.scanDelay - dt);
    if this.scanDelay > 0.0 { return false; }
    this.scanDelay = 1.0;
    for candidate in AAJPoliceAI.Candidates(player, 15.0) {
      if this.Eligible(candidate, player) && !ArrayContains(this.officers, candidate) {
        ArrayPush(this.officers, candidate);
        candidate.aajBountyIdentified = false;
        candidate.aajBountyTarget = player;
        candidate.GetSenses().ReevaluateDetectionOverwrite(player, candidate.GetSenses().IsAgentVisible(player));
      }
    }
    return false;
  }
}
