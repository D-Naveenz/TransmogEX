module TransmogEX.EquipmentExOverrides

import EquipmentEx.{OutfitPart, OutfitSystem}

// Apply a preset's usable parts to an active appearance. The caller owns
// activation and selection. The return value counts saved parts that could
// not be applied, including item IDs whose clothing mod is unavailable.
// This only changes equipped appearance. The saved parts stay available
// if those item records return later.
public func ApplyAvailableOutfitParts(system: ref<OutfitSystem>, parts: array<ref<OutfitPart>>) -> Int32 {
  let slots = system.GetOutfitSlots();
  let skipped = 0;
  for part in parts {
    let item = IsDefined(part) ? part.GetItemID() : ItemID.None();
    let record = ItemID.IsValid(item) ? TweakDBInterface.GetItemRecord(ItemID.GetTDBID(item)) : null;
    let slot = IsDefined(record) && IsDefined(record.ItemCategory()) ? system.GetItemSlot(item) : TDBID.None();
    if TDBID.IsValid(slot) && system.EquipItem(item, slot) {
      ArrayRemove(slots, slot);
    } else {
      skipped += 1;
    }
  }
  for slot in slots {
    system.UnequipSlot(slot);
  }
  return skipped;
}
