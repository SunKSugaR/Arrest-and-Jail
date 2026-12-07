public abstract class AAJRestraintCommands {
  public static func Apply(player: ref<PlayerPuppet>, command: String, itemsUnavailable: Bool) -> CName {
    let action: Int32;
    switch command {
      case "giveCuffs": action = 1; break;
      case "giveKey": action = 2; break;
      case "wearCuffs": action = 3; break;
      case "unlock": action = 4; break;
      case "removeCuffs": action = 5; break;
      case "wearMask":
      case "removeMask": break;
      default: return n"";
    }
    let service = AAJPrisonRestrictions.Get();
    if !IsDefined(service) { return n"AAJ-UI-142"; }
    let result: String;
    if action == 0 {
      result = service.SetPanelBlindfold(player, Equals(command, "wearMask"));
    } else {
      if itemsUnavailable && action != 5 { return n"AAJ-UI-271"; }
      result = service.CuffAction(player, action);
    }
    switch result {
      case "player_unavailable": return n"AAJ-UI-115";
      case "invalid_action": return n"AAJ-UI-116";
      case "scene_busy": return n"AAJ-UI-117";
      case "record_missing": return n"AAJ-UI-275";
      case "already_owned": return n"AAJ-UI-119";
      case "received": return n"AAJ-UI-120";
      case "inventory_hidden": return n"AAJ-UI-273";
      case "give_failed": return n"AAJ-UI-274";
      case "need_cuffs": return n"AAJ-UI-123";
      case "already_equipped": return n"AAJ-UI-124";
      case "slot_occupied": return n"AAJ-UI-125";
      case "slot_pending": return n"AAJ-UI-126";
      case "slot_unavailable": return n"AAJ-UI-127";
      case "equip_failed": return n"AAJ-UI-128";
      case "unlock_failed": return n"AAJ-UI-129";
      case "equipped": return n"AAJ-UI-130";
      case "not_equipped": return n"AAJ-UI-131";
      case "equip_requested": return n"AAJ-UI-276";
      case "need_key": return n"AAJ-UI-133";
      case "unlocked": return n"AAJ-UI-134";
      case "key_dropped": return n"AAJ-UI-135";
      case "unlock_slipped": return n"AAJ-UI-136";
      case "ripperdoc_removed": return n"AAJ-UI-137";
      case "need_money": return n"AAJ-UI-138";
      case "emergency_removed": return n"AAJ-UI-139";
      case "mask_equipped": return n"AAJ-UI-290";
      case "mask_removed": return n"AAJ-UI-291";
      case "sentence_blindfold": return n"AAJ-UI-292";
      case "gear_unavailable": return n"AAJ-UI-293";
      case "mask_pending": return n"AAJ-UI-294";
      case "checkout_busy": return n"AAJ-UI-295";
      case "personal_mask": return n"AAJ-UI-296";
    }
    return n"AAJ-UI-116";
  }
}
