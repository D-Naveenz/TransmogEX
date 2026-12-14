module TransmogEX.Features.Underwear

@wrapMethod(EquipmentSystemPlayerData)
private final func UnderwearEquipFailsafe() {
  if !BlockGameplay(this.m_owner, n"UnderwearEquipFailsafe") {
    wrappedMethod();
  };
}

@wrapMethod(EquipmentSystemPlayerData)
private final func UnderwearTopEquipFailsafe() {
  if !BlockGameplay(this.m_owner, n"UnderwearTopEquipFailsafe") {
    wrappedMethod();
  };
}

@wrapMethod(EquipmentSystemPlayerData)
public final func OnUnderwearEquipFailsafe(bottom: Bool) {
  if !BlockGameplay(this.m_owner, n"OnUnderwearEquipFailsafe") {
    wrappedMethod(bottom);
  };
}

@wrapMethod(EquipmentSystemPlayerData)
private final func AddItemToSlot(transactions: ref<TransactionSystem>, slot: TweakDBID,
  item: ItemID, area: gamedataEquipmentArea) -> Bool {
  if (slot == t"AttachmentSlots.UnderwearTop" || slot == t"AttachmentSlots.UnderwearBottom")
    && DefaultSlot(item) == slot && BlockGameplay(this.m_owner, n"EquipmentSystemPlayerData.AddItemToSlot") {
    return false;
  };
  return wrappedMethod(transactions, slot, item, area);
}

@wrapMethod(EquipmentSystemPlayerData)
private final func EquipVisuals(item: ItemID) {
  if !TDBID.IsValid(DefaultSlot(item)) || !BlockGameplay(this.m_owner, n"EquipmentSystemPlayerData.EquipVisuals") {
    wrappedMethod(item);
  };
}

@wrapMethod(EquipmentSystemPlayerData)
public final func OnRestored() {
  wrappedMethod();
  let service = UnderwearService.Get();
  if IsDefined(service) {
    service.ClearDefaultAttachments(this.m_owner, n"EquipmentSystemPlayerData.OnRestored",
      service.GameplayPuppetRole(this.m_owner));
  };
}
