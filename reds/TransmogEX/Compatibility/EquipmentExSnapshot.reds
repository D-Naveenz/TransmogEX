module EquipmentEx

import TransmogEX.Utilities.ReadScriptableField

// Stock 1.3.3 exposes outfit names and parts publicly. The appearance state
// and original timestamps require read-only access to its script fields.
public func TXEX_ReadAppearance(game: GameInstance, system: ref<OutfitSystem>) -> array<ref<OutfitPart>> {
  let parts: array<ref<OutfitPart>>;
  if !IsDefined(system) {
    return parts;
  }
  if system.IsActive() {
    let state = FromVariant<ref<OutfitState>>(ReadScriptableField(system, n"m_state"));
    if IsDefined(state) {
      for part in state.GetParts() {
        if IsDefined(part) {
          ArrayPush(parts, OutfitPart.Clone(part));
        }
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
  let state = FromVariant<ref<OutfitState>>(ReadScriptableField(system, n"m_state"));
  if IsDefined(state) {
    let outfit = state.GetOutfit(id);
    if IsDefined(outfit) {
      return FromVariant<Float>(ReadScriptableField(outfit, n"m_timestamp"));
    }
  }
  return 0.0;
}
