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
    for part in system.m_state.GetParts() {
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

public func TXEX_ReadOutfitTimestamp(system: ref<OutfitSystem>, id: CName) -> Float {
  if !IsDefined(system) {
    return 0.0;
  }
  let outfit = system.m_state.GetOutfit(id);
  return IsDefined(outfit) ? outfit.m_timestamp : 0.0;
}
