module TransmogEXTests.PublicApiConsumer

import TransmogEX.Compatibility.IsEquipmentExAvailable
import TransmogEX.Diagnostics.{Info, Trace}
import TransmogEX.Locations.{LocationInfo, LocationSystem}
import TransmogEX.Player.{GetPlayerPuppet, NudityPermission, PlayerPuppetRole, ReadNudityPermission}

public func VerifyImports(game: GameInstance) -> wref<gamePuppet> {
  let permission: NudityPermission = ReadNudityPermission(game);
  let puppet: wref<gamePuppet> = GetPlayerPuppet(game, PlayerPuppetRole.Inventory);
  Info("PublicApiConsumer", ToString(permission));
  Info("PublicApiConsumer", ToString(IsEquipmentExAvailable(game)));
  Trace("PublicApiConsumer", "API import smoke test");
  return puppet;
}

public func ReadApartmentWardrobe(game: GameInstance) -> ref<LocationInfo> {
  let registry = LocationSystem.Get(game);
  return IsDefined(registry) ? registry.GetApartmentLocation(n"Glen", n"Wardrobe") : null;
}
