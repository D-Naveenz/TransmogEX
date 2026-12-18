module TransmogEX.Locations

public class LocationInfo {
  public let owner: CName;
  public let group: CName;
  public let key: CName;
  public let kind: Int32;
  public let position: Vector4;
  public let orientation: Quaternion;
  public let node: CName;
}

public class LocationSystem extends ScriptableSystem {
  public static func Get(game: GameInstance) -> ref<LocationSystem> =
    GameInstance.GetScriptableSystemsContainer(game).Get(n"TransmogEX.Locations.LocationSystem") as LocationSystem;

  public func GetApiVersion() -> Int32 = 1;

  public func GetApartmentLocation(apartment: CName, key: CName) -> ref<LocationInfo> =
    this.GetLocation(n"TXEX", apartment, key);

  public func GetLocation(owner: CName, group: CName, key: CName) -> ref<LocationInfo> {
    let kind = this.TXEX_LocationKind(owner, group, key);
    if kind == 0 {
      return null;
    }
    let location = new LocationInfo();
    location.owner = owner;
    location.group = group;
    location.key = key;
    location.kind = kind;
    location.position = this.TXEX_LocationPosition(owner, group, key);
    location.orientation = this.TXEX_LocationOrientation(owner, group, key);
    location.node = this.TXEX_LocationNode(owner, group, key);
    return location;
  }

  public func ListLocations(owner: CName, group: CName) -> array<ref<LocationInfo>> {
    let result: array<ref<LocationInfo>>;
    for key in this.TXEX_LocationKeys(owner, group) {
      let location = this.GetLocation(owner, group, key);
      if IsDefined(location) {
        ArrayPush(result, location);
      }
    }
    return result;
  }

  public func RegisterLocation(location: ref<LocationInfo>, credential: CName) -> Int32 {
    if !IsDefined(location) {
      return 0;
    }
    return this.TXEX_RegisterLocation(location.owner, location.group, location.key, location.kind,
      location.position, location.orientation, location.node, credential);
  }
}
