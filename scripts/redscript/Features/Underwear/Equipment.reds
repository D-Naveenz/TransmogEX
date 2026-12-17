module TransmogEX.Features.Underwear

// Vanilla gives each missing default item before queuing a delayed equip event. Block that pair at the source.
@wrapMethod(EquipmentSystemPlayerData)
private final func UnderwearEquipFailsafe() {
  if !BlockGameplay(this.m_owner, n"UnderwearEquipFailsafe") {
    wrappedMethod();
  }
}

@wrapMethod(EquipmentSystemPlayerData)
private final func UnderwearTopEquipFailsafe() {
  if !BlockGameplay(this.m_owner, n"UnderwearTopEquipFailsafe") {
    wrappedMethod();
  }
}

// Catch a queued event that reaches the final EquipItem call independently of the failsafe entry points.
@wrapMethod(EquipmentSystemPlayerData)
public final func OnUnderwearEquipFailsafe(bottom: Bool) {
  if !BlockGameplay(this.m_owner, n"OnUnderwearEquipFailsafe") {
    wrappedMethod(bottom);
  }
}

// Restore and equipment requests share this attachment path. Match both the default record and its slot
// so a custom garment placed in a reserved slot still goes through the normal equipment code.
@wrapMethod(EquipmentSystemPlayerData)
private final func AddItemToSlot(
  transactions: ref<TransactionSystem>,
  slot: TweakDBID,
  item: ItemID,
  area: gamedataEquipmentArea
) -> Bool {
  if (slot
    == t"AttachmentSlots.UnderwearTop"
    || slot == t"AttachmentSlots.UnderwearBottom")
    && DefaultSlot(item) == slot
    && BlockGameplay(this.m_owner, n"EquipmentSystemPlayerData.AddItemToSlot") {
    return false;
  }
  return wrappedMethod(transactions, slot, item, area);
}

// EquipVisuals projects an item appearance independently of the original equipment entry.
@wrapMethod(EquipmentSystemPlayerData)
private final func EquipVisuals(item: ItemID) {
  if !TDBID.IsValid(DefaultSlot(item))
    || !BlockGameplay(this.m_owner, n"EquipmentSystemPlayerData.EquipVisuals") {
    wrappedMethod(item);
  }
}

// An existing save can restore an attachment directly. Let restore finish before clearing matching visuals.
@wrapMethod(EquipmentSystemPlayerData)
public final func OnRestored() {
  wrappedMethod();
  let service = UnderwearService.Get();
  if IsDefined(service) {
    service
      .ClearDefaultAttachments(
        this.m_owner,
        n"EquipmentSystemPlayerData.OnRestored",
        service.GameplayPuppetRole(this.m_owner)
      );
  }
}

