module TransmogEX.Presets

import TransmogEX.Wardrobe.{PresetInfo, PresetPart, PresetResult, WardrobeSystem}

public func GetApiVersion() -> Int32 = 1;

public func RegisterReservedPreset(
  game: GameInstance,
  ownerNamespace: String,
  presetKey: String,
  displayName: String,
  credential: String,
  opt initialParts: array<ref<PresetPart>>
) -> PresetResult {
  let service = WardrobeSystem.Get(game);
  if IsDefined(service) {
    return service
      .Register(ownerNamespace, presetKey, displayName, credential, initialParts);
  }
  return PresetResult.Unavailable;
}

public func GetPresetInfo(game: GameInstance, id: CName) -> ref<PresetInfo> {
  let service = WardrobeSystem.Get(game);
  return IsDefined(service) ? service.GetPresetInfo(id) : null;
}

public func UpdateOwnedPreset(game: GameInstance, id: CName, credential: String, parts: array<ref<PresetPart>>) -> PresetResult {
  let service = WardrobeSystem.Get(game);
  if IsDefined(service) {
    return service.UpdateOwned(id, credential, parts);
  }
  return PresetResult.Unavailable;
}

