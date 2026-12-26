module TransmogEXTests.WardrobeApiConsumer

import TransmogEX.Presets.{RegisterReservedPreset, GetPresetInfo, UpdateOwnedPreset}
import TransmogEX.Interactions.{Begin, End}
import TransmogEX.Wardrobe.{CanMutatePreset, InteractionKind, PresetInfo, PresetPart, PresetResult, WardrobeSystem}

public func RegisterExample(game: GameInstance, credential: String) -> PresetResult {
  return RegisterReservedPreset(game, "TXEXTEST", "Example", "Example preset", credential);
}

public func ReadExample(game: GameInstance) -> ref<PresetInfo> {
  return GetPresetInfo(game, n"TXEXTEST.EXAMPLE");
}

public func RejectUnauthorizedWrites(game: GameInstance) -> Bool {
  let service = WardrobeSystem.Get(game);
  let nude = service.ResolvePresetId(n"TXEX.NUDE");
  let example = service.ResolvePresetId(n"TXEXTEST.EXAMPLE");
  return service.IsReservedPreset(nude) && service.IsReservedPreset(example)
    && !CanMutatePreset(nude, true) && !CanMutatePreset(example, false)
    && !service.RequestPresetEdit(nude);
}

public func UpdateExample(game: GameInstance, credential: String, parts: array<ref<PresetPart>>) -> PresetResult {
  return UpdateOwnedPreset(game, n"TXEXTEST.EXAMPLE", credential, parts);
}

public func ApplyAndRestore(player: ref<PlayerPuppet>) {
  let handle = Begin(player, InteractionKind.Shower, n"TXEXTEST");
  if handle > 0 {
    End(player.GetGame(), handle);
  };
}
