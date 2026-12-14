module TransmogEX.Compatibility

private native func HasEquipmentExOutfitSystemType() -> Bool

/// Queries the supplied game's live Equipment-EX outfit service. Call at Session/Ready or later.
/// Returns false if the type or live system is unavailable. Each call rechecks readiness and retains no references.
public func IsEquipmentExAvailable(game: GameInstance) -> Bool {
  if !HasEquipmentExOutfitSystemType() {
    return false;
  };
  let systems = GameInstance.GetScriptableSystemsContainer(game);
  return IsDefined(systems) && IsDefined(systems.Get(n"EquipmentEx.OutfitSystem"));
}
