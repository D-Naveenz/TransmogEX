module TransmogEX.Player

public enum NudityPermission {
  Unavailable = 0,
  Disallowed = 1,
  Allowed = 2
}

public enum PlayerPuppetRole {
  Controllable = 0,
  Inventory = 1,
  PhotoMode = 2,
  Customization = 3
}

public func ReadNudityPermission(game: GameInstance) -> NudityPermission {
  let customization = GameInstance.GetCharacterCustomizationSystem(game);
  if !IsDefined(customization) {
    return NudityPermission.Unavailable;
  };
  if customization.IsNudityAllowed() {
    return NudityPermission.Allowed;
  };
  return NudityPermission.Disallowed;
}

public func GetPlayerPuppet(game: GameInstance, role: PlayerPuppetRole) -> wref<gamePuppet> {
  let players = GameInstance.GetPlayerSystem(game);
  if !IsDefined(players) {
    return null;
  };
  switch role {
    case PlayerPuppetRole.Controllable:
      return players.GetPlayer();
    case PlayerPuppetRole.Inventory:
      return players.GetInventoryPuppet();
    case PlayerPuppetRole.PhotoMode:
      return players.GetPhotoPuppet();
    case PlayerPuppetRole.Customization:
      return players.GetCustomizationPuppet();
  };
  return null;
}
