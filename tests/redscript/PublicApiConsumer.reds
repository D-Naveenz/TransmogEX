module TransmogEXTests.PublicApiConsumer

import TransmogEX.Diagnostics.{Info, Trace}
import TransmogEX.Player.{GetPlayerPuppet, NudityPermission, PlayerPuppetRole, ReadNudityPermission}

public func VerifyImports(game: GameInstance) -> wref<gamePuppet> {
  let permission: NudityPermission = ReadNudityPermission(game);
  let puppet: wref<gamePuppet> = GetPlayerPuppet(game, PlayerPuppetRole.Inventory);
  Info("PublicApiConsumer", ToString(permission));
  Trace("PublicApiConsumer", "API import smoke test");
  return puppet;
}
