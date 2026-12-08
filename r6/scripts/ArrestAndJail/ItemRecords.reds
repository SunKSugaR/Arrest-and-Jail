public class AAJConfigureItemRecords extends ScriptableTweak {
  protected func OnApply() -> Void {
    let batch = TweakDBManager.StartBatch();
    if this.HasOutfitSlot(t"OutfitSlots.WristRight") {
      this.SetPlacement(batch, t"Items.AAJHandcuffs", [t"AttachmentSlots.AAJHandcuffs", t"OutfitSlots.WristRight"]);
    }
    if this.HasOutfitSlot(t"OutfitSlots.Eyes") {
      this.SetPlacement(batch, t"Items.AAJBlindfold", [t"AttachmentSlots.Eyes", t"OutfitSlots.Eyes"]);
    }
    if IsDefined(TweakDBInterface.GetRecord(t"AAJ.HandcuffKeyVendorItem"))
      && IsDefined(TweakDBInterface.GetRecord(t"AAJ.HandcuffVendorItem")) {
      for vendor in TweakDBInterface.GetRecords(n"Vendor_Record") {
        let id = vendor.GetID();
        let kind = TweakDBInterface.GetForeignKeyDefault(id + t".vendorType");
        if kind == t"VendorType.Market" || kind == t"VendorType.Junk" {
          let stock = TweakDBInterface.GetForeignKeyArray(id + t".itemStock");
          let before = ArraySize(stock);
          if !ArrayContains(stock, t"AAJ.HandcuffKeyVendorItem") { ArrayPush(stock, t"AAJ.HandcuffKeyVendorItem"); }
          if !ArrayContains(stock, t"AAJ.HandcuffVendorItem") { ArrayPush(stock, t"AAJ.HandcuffVendorItem"); }
          if before != ArraySize(stock) && batch.SetFlat(id + t".itemStock", stock) { batch.UpdateRecord(id); }
        }
      }
    }
    batch.Commit();
  }

  private final func SetPlacement(batch: ref<TweakDBBatch>, id: TweakDBID, slots: array<TweakDBID>) -> Void {
    if IsDefined(TweakDBInterface.GetItemRecord(id)) && batch.SetFlat(id + t".placementSlots", slots) {
      batch.UpdateRecord(id);
    }
  }

  @if(ModuleExists("EquipmentEx"))
  private final func HasOutfitSlot(id: TweakDBID) -> Bool {
    // Both IDs are declared by EquipmentEx.RegisterOutfitSlots. Link by ID
    // even if its OnApply runs later in the same TweakXL pass.
    return id == t"OutfitSlots.WristRight" || id == t"OutfitSlots.Eyes";
  }

  @if(!ModuleExists("EquipmentEx"))
  private final func HasOutfitSlot(id: TweakDBID) -> Bool {
    return IsDefined(TweakDBInterface.GetAttachmentSlotRecord(id));
  }
}
