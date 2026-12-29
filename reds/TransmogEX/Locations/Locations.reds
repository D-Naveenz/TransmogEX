module TransmogEX.Locations

import TransmogEX.Diagnostics.Info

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

  // A stock device can use a different workspot component and origin from
  // its shower's player anchor. Match the streamed instance by NodeRef.
  public func GetApartmentShowerDevice(apartment: CName) -> EntityID {
    let shower = this.GetApartmentLocation(apartment, n"Shower");
    let node = IsDefined(shower) ? shower.node : n"None";
    if Equals(apartment, n"Glen") {
      node = n"#dlc6_apart_hey_gle_dvc_shower";
    }
    if !IsNameValid(node) { return new EntityID(); }
    return Cast<EntityID>(ResolveNodeRef(CreateNodeRef(NameToString(node)), Cast<GlobalNodeRef>(GlobalNodeID.GetRoot())));
  }

  public func FindApartmentShowerDevice(id: EntityID) -> ref<LocationInfo> {
    if !EntityID.IsDefined(id) {
      return null;
    }
    for apartment in [n"H10", n"Northside", n"Japantown", n"Glen", n"CorpoPlaza"] {
      if this.GetApartmentShowerDevice(apartment) == id {
        return this.GetApartmentLocation(apartment, n"Shower");
      }
    }
    return null;
  }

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

  private let apartmentGeneration: Uint32;

  private let observingApartment: Bool;
  private let reconcilingApartmentRestore: Bool;

  private let hasApartmentSample: Bool;

  private let currentApartment: CName;

  // Returns the current apartment key, or n"" when outside the stock
  // apartments or before the first valid sample. Resolve after Ready.
  public func GetCurrentApartment() -> CName = this.currentApartment;

  public func HasApartmentPresenceSample() -> Bool = this.hasApartmentSample;

  // These are the stock player apartment notifiers. Other providers can keep
  // their existing proximity checks for apartments without coverage.
  public func SupportsApartmentPresence(apartment: CName) -> Bool =
    Equals(apartment, n"H10") || Equals(apartment, n"Northside") || Equals(apartment, n"Japantown")
    || Equals(apartment, n"Glen") || Equals(apartment, n"CorpoPlaza");

  private func ApartmentForDistrict(district: TweakDBID) -> CName {
    switch district {
      case t"Districts.VApartment": return n"H10";
      case t"Districts.NID_apart": return n"Northside";
      case t"Districts.JPN_apart": return n"Japantown";
      case t"Districts.Glen_apart": return n"Glen";
      case t"Districts.Corpo_apart": return n"CorpoPlaza";
    };
    return n"";
  }

  // Work can continue while the first observation is unavailable. The consumer
  // owns finishing or cancelling any interaction already in progress.
  public func AllowsApartmentWork(apartment: CName) -> Bool =
    !this.SupportsApartmentPresence(apartment) || !this.hasApartmentSample || Equals(this.currentApartment, apartment);

  public func BeginApartmentObservation(restored: Bool) {
    if !this.observingApartment {
      this.apartmentGeneration += 1u;
      this.observingApartment = true;
      this.reconcilingApartmentRestore = restored;
      this.SampleApartment(this.apartmentGeneration);
    }
  }

  public func EndApartmentObservation() {
    this.observingApartment = false;
    this.reconcilingApartmentRestore = false;
    this.hasApartmentSample = false;
    this.PublishApartment(GetPlayer(this.GetGameInstance()), n"");
  }

  // Delay callbacks can run on a worker. QueueRequest routes their work
  // through the scriptable system before we read or publish gameplay state.
  private final func OnApartmentPresenceSampleRequest(request: ref<ApartmentPresenceSampleRequest>) {
    this.SampleApartment(request.generation);
  }

  private func SampleApartment(generation: Uint32) {
    if !this.observingApartment || generation != this.apartmentGeneration {
      return;
    }
    let game = this.GetGameInstance();
    let player = GetPlayer(game);
    if IsDefined(player) {
      let apartment: CName;
      let hasDistrict = false;
      let prevention = player.GetPreventionSystem();
      if IsDefined(prevention) {
        let district = prevention.GetCurrentDistrict();
        if IsDefined(district) {
          let record = district.GetDistrictRecord();
          if IsDefined(record) {
            hasDistrict = true;
            apartment = this.ApartmentForDistrict(record.GetID());
          }
        }
      }
      if IsNameValid(apartment) {
        this.reconcilingApartmentRestore = false;
      } else {
        if this.reconcilingApartmentRestore {
          // Loading inside does not replay the stock entry notifier. Keep
          // the footprint result until the player leaves or stock takes over.
          apartment = ApartmentRestoreBounds.Get(player.GetWorldPosition());
          if IsNameValid(apartment) && NotEquals(apartment, this.currentApartment) {
            Info("Locations", s"apartment_restore_footprint apartment=\(apartment)");
          }
          if !IsNameValid(apartment) && this.hasApartmentSample {
            this.reconcilingApartmentRestore = false;
          }
        }
      }
      if hasDistrict || IsNameValid(apartment) {
        this.hasApartmentSample = true;
        this.PublishApartment(player, apartment);
      }
    }
    let callback = new ApartmentPresenceSample();
    callback.locations = this;
    callback.generation = generation;
    GameInstance.GetDelaySystem(game).DelayCallback(callback, 0.25, false);
  }

  private func PublishApartment(player: ref<PlayerPuppet>, apartment: CName) {
    if Equals(this.currentApartment, apartment) {
      return;
    }
    let change = new ApartmentPresenceChanged();
    change.previous = this.currentApartment;
    change.current = apartment;
    this.currentApartment = apartment;
    Info("Locations", s"apartment_presence previous=\(change.previous) current=\(change.current)");
    if IsDefined(player) {
      player.OnTransmogEXApartmentPresenceChanged(change);
    }
  }
}
