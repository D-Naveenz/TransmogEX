module TransmogEX.Compatibility

import TransmogEX.Wardrobe.WardrobeSystem

/// Reports live outfit-system readiness for existing consumers. Equipment-EX is a build dependency.
public func IsEquipmentExAvailable(game: GameInstance) -> Bool {
  return WardrobeSystem.IsEquipmentOutfitSystemReady(game);
}

