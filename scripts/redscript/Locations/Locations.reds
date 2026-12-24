module TransmogEX.Locations

public enum AnchorSource {
  Unspecified = 0,
  Engine = 1,
  Registry = 2
}

public class LocationAnchor {
  public let source: AnchorSource;
  public let position: Vector4;
  public let orientation: Quaternion;

  public static func Make(source: Int32, position: Vector4, orientation: Quaternion) -> ref<LocationAnchor> {
    let anchor = new LocationAnchor();
    anchor.source = IntEnum<AnchorSource>(source);
    anchor.position = position;
    anchor.orientation = orientation;
    return anchor;
  }
}

public class LocationInfo {
  public let owner: CName;
  public let group: CName;
  public let key: CName;
  public let kind: Int32;
  public let position: Vector4;
  public let orientation: Quaternion;
  public let node: CName;
  public let prompt: ref<LocationAnchor>;
  public let animation: ref<LocationAnchor>;
}

public class LocationSystem extends ScriptableSystem {
  public static func Get(game: GameInstance) -> ref<LocationSystem> =
    GameInstance.GetScriptableSystemsContainer(game).Get(n"TransmogEX.Locations.LocationSystem") as LocationSystem;

  public func GetApiVersion() -> Int32 = 1;

  public func GetApartmentLocation(apartment: CName, key: CName) -> ref<LocationInfo> =
    this.GetLocation(n"TXEX", apartment, key);

  public func GetLocation(owner: CName, group: CName, key: CName) -> ref<LocationInfo> {
    let kind: Int32;
    let position: Vector4;
    let orientation: Quaternion;
    let node: CName;
    let promptSource: Int32;
    let promptPosition: Vector4;
    let promptOrientation: Quaternion;
    let animationSource: Int32;
    let animationPosition: Vector4;
    let animationOrientation: Quaternion;
    if !this.TXEX_ReadLocation(owner, group, key, kind, position, orientation, node,
      promptSource, promptPosition, promptOrientation, animationSource, animationPosition, animationOrientation) {
      return null;
    }
    let location = new LocationInfo();
    location.owner = owner;
    location.group = group;
    location.key = key;
    location.kind = kind;
    location.position = position;
    location.orientation = orientation;
    location.node = node;
    location.prompt = LocationAnchor.Make(promptSource, promptPosition, promptOrientation);
    location.animation = LocationAnchor.Make(animationSource, animationPosition, animationOrientation);
    this.ResolveLiveFixture(location);
    return location;
  }

  public func ResolveLiveFixture(location: ref<LocationInfo>) {
    if !IsNameValid(location.node) {
      return;
    }
    let path = CreateNodeRef(NameToString(location.node));
    let root = Cast<GlobalNodeRef>(GlobalNodeID.GetRoot());
    let id = Cast<EntityID>(ResolveNodeRef(path, root));
    let fixture = GameInstance.FindEntityByID(this.GetGameInstance(), id) as GameObject;
    if !IsDefined(fixture) {
      return;
    }
    location.position = fixture.GetWorldPosition();
    location.orientation = fixture.GetWorldOrientation();
    this.ResolveEngineAnchor(location.prompt, location);
    this.ResolveEngineAnchor(location.animation, location);
  }

  private func ResolveEngineAnchor(anchor: ref<LocationAnchor>, location: ref<LocationInfo>) {
    if Equals(anchor.source, AnchorSource.Engine) {
      anchor.position = location.position;
      anchor.orientation = location.orientation;
    }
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

  public func ApplyBathroomCalibration(apartment: CName, key: CName, hasPrompt: Bool,
      promptPosition: Vector4, promptOrientation: Quaternion, hasAnimation: Bool,
      animationPosition: Vector4, animationOrientation: Quaternion) -> Bool {
    let result = this.TXEX_CalibrateLocation(apartment, key, hasPrompt, promptPosition,
      promptOrientation, hasAnimation, animationPosition, animationOrientation);
    let devices = ApartmentDevices.Get(this.GetGameInstance());
    if IsDefined(devices) {
      devices.InvalidateBathroomFixtures();
    }
    return result;
  }

  public func RegisterLocation(location: ref<LocationInfo>, credential: CName) -> Int32 {
    if !IsDefined(location) {
      return 0;
    }
    let result = this.TXEX_RegisterLocation(location.owner, location.group, location.key, location.kind,
      location.position, location.orientation, location.node, credential);
    if result == 1 {
      let devices = ApartmentDevices.Get(this.GetGameInstance());
      if IsDefined(devices) {
        devices.InvalidateBathroomFixtures();
      }
    }
    return result;
  }
}
