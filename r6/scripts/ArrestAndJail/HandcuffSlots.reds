// Register before the player inventory is built. Never initialize a partial
// slot list on a live player: the native call replaces all existing slots.
public class AAJRegisterHandcuffSlot extends ScriptableTweak {
  protected func OnApply() -> Void {
    let batch = TweakDBManager.StartBatch();
    if !IsDefined(TweakDBInterface.GetAttachmentSlotRecord(t"AttachmentSlots.AAJHandcuffs")) {
      batch.CreateRecord(t"AttachmentSlots.AAJHandcuffs", n"AttachmentSlot_Record");
    }
    batch.SetFlat(t"AttachmentSlots.AAJHandcuffs.entitySlotName", "aaj_handcuffs");
    batch.UpdateRecord(t"AttachmentSlots.AAJHandcuffs");
    let templates = [
      r"base\\characters\\entities\\player\\player_wa_fpp.ent",
      r"base\\characters\\entities\\player\\player_wa_tpp.ent",
      r"base\\characters\\entities\\player\\player_wa_tpp_cutscene.ent",
      r"base\\characters\\entities\\player\\player_wa_tpp_cutscene_no_impostor.ent",
      r"base\\characters\\entities\\player\\player_wa_tpp_reflexion.ent",
      r"base\\characters\\entities\\player\\player_ma_fpp.ent",
      r"base\\characters\\entities\\player\\player_ma_tpp.ent",
      r"base\\characters\\entities\\player\\player_ma_tpp_cutscene.ent",
      r"base\\characters\\entities\\player\\player_ma_tpp_cutscene_no_impostor.ent",
      r"base\\characters\\entities\\player\\player_ma_tpp_reflexion.ent"
    ];
    for record in TweakDBInterface.GetRecords(n"Character_Record") {
      let character = record as Character_Record;
      if character.GetID() == t"Character.Player_Puppet_Base"
        || ArrayContains(templates, character.EntityTemplatePath()) {
        let slots = TweakDBInterface.GetForeignKeyArray(character.GetID() + t".attachmentSlots");
        if !ArrayContains(slots, t"AttachmentSlots.AAJHandcuffs") {
          ArrayPush(slots, t"AttachmentSlots.AAJHandcuffs");
          batch.SetFlat(character.GetID() + t".attachmentSlots", slots);
          batch.UpdateRecord(character.GetID());
        }
      }
    }
    batch.Commit();
  }
}
