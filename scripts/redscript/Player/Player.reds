module TransmogEX.Player

/// Effective permission from the game, with a separate state for an unavailable customization system.
public enum NudityPermission {
  Unavailable = 0,
  Disallowed = 1,
  Allowed = 2
}

/// The controlled player or a preview tracked by Codeware. Each preview has its own lifecycle.
public enum PlayerPuppetRole {
  Controllable = 0,
  Inventory = 1,
  PhotoMode = 2,
  Customization = 3
}

/// Read the game's effective setting after the customization system initializes.
/// Returns Unavailable while the system is missing. Leaves caching and the decision to act to the caller.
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

/// Borrow the requested puppet after player attachment or preview initialization.
/// Returns an empty weak reference when the player system or puppet is unavailable. Resolve again after a preview changes.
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
