module EquipmentEx

// Equipment-EX 1.3.3 keeps the original ItemIDs and resolved slots in its
// logical outfit state. Its preview items are separate instances. Read the
// stock fields through typed redscript access and clone parts before saving.
public func TXEX_ReadAppearance(game: GameInstance, system: ref<OutfitSystem>) -> array<ref<OutfitPart>> {
  let parts: array<ref<OutfitPart>>;
  if !IsDefined(system) {
    return parts;
  }
  if system.IsActive() {
    let active = system.m_state.GetParts();
    for part in active {
      if IsDefined(part) {
        ArrayPush(parts, OutfitPart.Clone(part));
      }
    }
    return parts;
  }
  let player = GetPlayer(game);
  if !IsDefined(player) {
    return parts;
  }
  let equipment = EquipmentSystem.GetData(player);
  if IsDefined(equipment) {
    for baseSlot in OutfitConfig.BaseSlots() {
      let item = equipment.GetActiveItem(baseSlot.equipmentArea);
      if ItemID.IsValid(item) && !equipment.IsVisualTagActive(equipment.GetVisualTagByAreaType(baseSlot.equipmentArea)) {
        ArrayPush(parts, OutfitPart.Create(item, baseSlot.slotID));
      }
    }
  }
  return parts;
}

// Count the logical parts on the same state that supplies the item IDs.
// Keep the returned array in a local before using redscript array intrinsics.
public func TXEX_ActivePartCount(system: ref<OutfitSystem>) -> Int32 {
  if !IsDefined(system) || !IsDefined(system.m_state) {
    return -1;
  }
  let active = system.m_state.GetParts();
  return ArraySize(active);
}

public func TXEX_ReadOutfitTimestamp(system: ref<OutfitSystem>, id: CName) -> Float {
  if !IsDefined(system) {
    return 0.0;
  }
  let outfit = system.m_state.GetOutfit(id);
  return IsDefined(outfit) ? outfit.m_timestamp : 0.0;
}
