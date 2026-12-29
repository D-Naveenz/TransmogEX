module TransmogEX.Locations

import TransmogEX.Diagnostics.Info
import TransmogEX.Wardrobe.WardrobeSystem

public class TXEX_ApartmentAction extends ActionBool {
  public let kind: Int32;
  public let preset: CName;
  public let page: Int32;

  public func SetupChoice(kind: Int32, label: String, preset: CName, page: Int32) {
    this.kind = kind;
    this.preset = preset;
    this.page = page;
    this.actionName = StringToName("TXEX_Apartment_" + ToString(kind) + "_" + NameToString(preset) + "_" + ToString(page));
    let text = StringToName(label);
    this.prop = DeviceActionPropertyFunctions.SetUpProperty_Bool(this.actionName, true, text, text);
    this.CreateInteraction();
    this.interactionChoice.caption = label;
    InteractionChoiceCaption.Clear(this.interactionChoice.captionParts);
    InteractionChoiceCaption.AddTextPart(this.interactionChoice.captionParts, label);
    let icon = TweakDBInterface.GetChoiceCaptionIconPartRecord(kind == 4 ? ApartmentDevices.PresetIcon() : ApartmentDevices.OutfitIcon());
    if IsDefined(icon) {
      InteractionChoiceCaption.AddPartFromRecord(this.interactionChoice.captionParts, icon);
    }
  }
}

private class ApartmentDeviceTracker extends ScriptableService {
  private cb func OnLoad() {
    let callbacks = GameInstance.GetCallbackSystem();
    callbacks.RegisterCallback(n"Entity/AfterAttach", this, n"OnToiletAttached")
      .AddTarget(EntityTarget.Type(n"Toilet"));
  }

  private cb func OnToiletAttached(event: ref<EntityLifecycleEvent>) {
    let toilet = event.GetEntity() as Toilet;
    if IsDefined(toilet) {
      let devices = ApartmentDevices.Get(toilet.GetGame());
      if IsDefined(devices) {
        devices.TrackToilet(toilet);
      }
    }
  }
}

private class ApartmentFlushTarget {
  public let toilet: wref<Toilet>;
  public let apartment: CName;
  public let interaction: wref<InteractionComponent>;
  public let suspended: Bool;
  public let used: Bool;
}

private class ApartmentUseMarker {
  public let fixture: ref<LocationInfo>;
  public let position: Vector4;
  public let debug: Bool;
  public let id: NewMappinID;
}

private class ApartmentUseMarkerData extends MappinScriptData {
  public let icon: TweakDBID;
  public let debug: Bool;
}

@wrapMethod(WorldMappinsContainerController)
public func CreateMappinUIProfile(mappin: wref<IMappin>, mappinVariant: gamedataMappinVariant,
    customData: ref<MappinControllerCustomData>) -> MappinUIProfile {
  if IsDefined(mappin) {
    let data = mappin.GetScriptData() as ApartmentUseMarkerData;
    if IsDefined(data) {
      let spawn = data.debug ? t"MappinUISpawnProfile.MediumRange" : t"MappinUISpawnProfile.TransmogEXDevice";
      return MappinUIProfile.Create(r"base\\gameplay\\gui\\widgets\\mappins\\quest\\default_mappin.inkwidget",
        spawn, t"WorldMappinUIProfile.TransmogEX");
    }
  }
  return wrappedMethod(mappin, mappinVariant, customData);
}

@wrapMethod(QuestMappinController)
protected func UpdateIcon() -> Void {
  wrappedMethod();
  let mappin = this.GetMappin();
  if IsDefined(mappin) {
    let data = mappin.GetScriptData() as ApartmentUseMarkerData;
    if !IsDefined(data) {
      return;
    }
    let icon = TweakDBInterface.GetUIIconRecord(data.icon);
    if IsDefined(icon) {
      inkImageRef.SetAtlasResource(this.iconWidget, icon.AtlasResourcePath());
      inkImageRef.SetTexturePart(this.iconWidget, icon.AtlasPartName());
    }
    let widget = inkWidgetRef.Get(this.iconWidget);
    if IsDefined(widget) {
      widget.BindProperty(n"tintColor", n"MainColors.Blue");
    }
  }
}

public class ApartmentDevices extends ScriptableSystem {
  private let seatedPlayer: wref<PlayerPuppet>;
  private let sitConfirmed: Bool;
  private let exitRequested: Bool;
  private let toiletsEnabled: Bool;
  private let reportedMissingSeatAssets: Bool;
  private let fixtures: array<ref<LocationInfo>>;
  private let handles: array<EntityID>;
  private let useMarkers: array<ref<ApartmentUseMarker>>;
  private let activatedDevice: wref<LocationInfo>;
  private let activatedDeviceUntil: Float;
  private let refreshFixtures: Bool;
  private let focused: ref<LocationInfo>;
  private let redressAvailable: Bool;
  private let redressRequested: Bool;
  private let promptDefinitions: array<ref<PromptDefinition>>;
  private let configuredRows: array<ref<PromptDefinition>>;
  private let hub: ListChoiceHubData;
  private let cursor: Int32;
  private let promptPlayer: wref<PlayerPuppet>;
  private let seatStarted: Bool;
  private let seatGroup: CName;
  private let seatReturnPosition: Vector4;
  private let seatReturnRotation: EulerAngles;
  private let seatFloor: Float;
  private let seatTraceNext: Float;
  private let seatTraceSamples: Int32;
  private let seatApproach: Vector4;
  private let seatFacing: Quaternion;
  private let seatDepartureTarget: Vector4;
  private let seatDepartureUntil: Float;
  private let seatDepartureIssued: Bool;
  private let seatExitSent: Bool;
  private let seatExitPlaced: Bool;
  private let seatExitClothingReady: Bool;
  private let seatCoverStarted: Bool;
  private let seatClothingReady: Bool;
  private let seatUsesNorthsideApproach: Bool;
  private let bathroomFade: ref<BathroomFade>;
  private let seatAlignmentReady: Bool;
  private let seatApproachIssued: Bool;
  private let seatTurnIssued: Bool;
  private let seatAlignmentUntil: Float;
  private let seatCompleted: Bool;
  private let seatRequestedAt: Float;
  private let seatPhaseAt: Float;
  private let seatStableAt: Float;
  private let seatEntryStopping: Bool;
  private let seatOwnedWorkspot: Bool;
  private let bathroomShot: ref<BathroomShot>;
  private let shotPlayer: wref<PlayerPuppet>;
  private let shotForToilet: Bool;
  private let seatRoot: Vector4;
  private let nativePromptVisible: Bool;
  private let promptRendered: Bool;
  private let washroomPresenceReady: Bool;
  private let washroomApartment: CName;
  private let hasExternalFixtures: Bool;
  private let flushTargets: array<ref<ApartmentFlushTarget>>;

  public static func OutfitIcon() -> TweakDBID {
    let clothing = t"ChoiceCaptionParts.ClothesIcon";
    return IsDefined(TweakDBInterface.GetChoiceCaptionIconPartRecord(clothing))
      ? clothing : t"ChoiceCaptionParts.UseIcon";
  }

  public static func PresetIcon() -> TweakDBID {
    let icon = TweakDBInterface.GetUIIconRecord(t"TransmogEX.UIIcon.Preset");
    return IsDefined(icon) && GameInstance.GetResourceDepot().ResourceExists(icon.AtlasResourcePath())
      && IsDefined(TweakDBInterface.GetChoiceCaptionIconPartRecord(t"TransmogEX.ChoiceCaption.Preset"))
      ? t"TransmogEX.ChoiceCaption.Preset" : ApartmentDevices.OutfitIcon();
  }

  public static func ToiletIcon() -> TweakDBID {
    let toilet = t"ChoiceCaptionParts.ToiletIcon";
    return IsDefined(TweakDBInterface.GetChoiceCaptionIconPartRecord(toilet))
      ? toilet : t"ChoiceCaptionParts.UseIcon";
  }

  public static func Get(game: GameInstance) -> ref<ApartmentDevices> =
    GameInstance.GetScriptableSystemsContainer(game).Get(n"TransmogEX.Locations.ApartmentDevices") as ApartmentDevices;

  public func InvalidateBathroomFixtures() {
    this.refreshFixtures = true;
  }

  // Keep the device entry point for existing prompt consumers.
  public func QuickPresets() -> array<CName> {
    let names: array<CName>;
    let wardrobe = WardrobeSystem.Get(this.GetGameInstance());
    return IsDefined(wardrobe) ? wardrobe.ListApartmentPresets() : names;
  }

  private static func SeatMarker() -> ResRef =
    r"transmogex\\bathroom\\seat.ent";

  // Forward displacement of both authored standing endpoints.
  private static func SeatStandDistance() -> Float = 0.60;

  private static func SeatTag(apartment: CName) -> CName =
    StringToName("TXEX_Bench_" + NameToString(apartment));

  public func EnsureNearby(player: ref<PlayerPuppet>, opt debugPrompts: Bool) {
    let game = this.GetGameInstance();
    let entities = GameInstance.GetDynamicEntitySystem();
    let locations = LocationSystem.Get(game);
    if !IsDefined(locations) || !IsDefined(entities) || !entities.IsReady() || !IsDefined(player) {
      return;
    }
    let sampled = locations.HasApartmentPresenceSample();
    let apartment = locations.GetCurrentApartment();
    if sampled && (!this.washroomPresenceReady || NotEquals(apartment, this.washroomApartment)) {
      Info("Locations", IsNameValid(apartment) ? s"washroom active apartment=\(apartment)" : "washroom standby");
    }
    this.washroomPresenceReady = sampled;
    this.washroomApartment = apartment;
    if !this.toiletsEnabled && this.HasActiveApartmentWork() {
      this.toiletsEnabled = this.CheckSeatAssets();
    }
    if this.refreshFixtures && !this.HasPendingSeat() {
      this.ClearMarkers();
      this.ClearUseMarkers();
      ArrayClear(this.fixtures);
      this.hasExternalFixtures = false;
      this.refreshFixtures = false;
    }
    if ArraySize(this.fixtures) == 0 {
      let apartments = [n"H10", n"Northside", n"Japantown", n"Glen", n"CorpoPlaza"];
      for apartment in apartments {
        for fixture in locations.ListLocations(n"TXEX", apartment) {
          ArrayPush(this.fixtures, fixture);
        }
      }
      this.promptDefinitions = PromptDefinition.Load();
      for definition in this.promptDefinitions {
        if !Equals(definition.owner, n"TXEX") && !this.HasConfiguredFixture(definition) {
          let fixture = definition.ResolveLocation(locations);
          if IsDefined(fixture) {
            ArrayPush(this.fixtures, fixture);
            this.hasExternalFixtures = true;
          }
        }
      }
    }
    let presets = this.QuickPresets();
    let choices = ApartmentWardrobeChoices.Get();
    if IsDefined(choices) {
      choices.Refresh(game, presets);
    }
    if !IsDefined(this.promptPlayer) {
      this.promptPlayer = player;
      player.RegisterInputListener(this, n"ChoiceApply");
      player.RegisterInputListener(this, n"ChoiceScrollDown");
      player.RegisterInputListener(this, n"ChoiceScrollUp");
      player.RegisterInputListener(this, n"back");
    }
    let position = player.GetWorldPosition();
    if this.toiletsEnabled {
      for fixture in this.fixtures {
        if Equals(fixture.owner, n"TXEX") && this.AllowsFixtureWork(fixture)
          && fixture.kind == 3 && Vector4.Distance(position, fixture.position) < 15.0 {
          this.EnsureSeatMarker(entities, fixture);
        }
      }
    }
    this.TryStartSeat();
    if this.toiletsEnabled {
      this.SuspendNativeFlushPrompts();
    } else {
      this.RestoreNativeFlushPrompts();
    }
    this.UpdatePrompt(player);
    this.UpdateUseMarkers(position, !player.IsDead() && !player.IsInCombat(), debugPrompts);
    let nativeVisible = this.NativePromptActive();
    if NotEquals(nativeVisible, this.nativePromptVisible) {
      this.nativePromptVisible = nativeVisible;
      this.RefreshPrompt();
    }
    this.RecoverPromptFocus();
  }

  private func CheckSeatAssets() -> Bool {
    let depot = GameInstance.GetResourceDepot();
    for path in [ApartmentDevices.SeatMarker(), r"transmogex\\bathroom\\seat.workspot",
      r"base\\animations\\quest\\main_quests\\part1\\q103\\q103_03_rogue\\body\\q103_03_rogue__player_male.anims"] {
      if !depot.ResourceExists(path) {
        if !this.reportedMissingSeatAssets {
          Info("Toilet", s"missing bathroom asset \(path)");
          this.reportedMissingSeatAssets = true;
        }
        return false;
      }
    }
    return true;
  }

  private func HasConfiguredFixture(definition: ref<PromptDefinition>) -> Bool {
    for fixture in this.fixtures {
      if definition.Matches(fixture) {
        return true;
      }
    }
    return false;
  }

  private func HasConfiguredRows(fixture: ref<LocationInfo>) -> Bool {
    for row in this.promptDefinitions {
      if row.Matches(fixture) {
        return true;
      }
    }
    return false;
  }

  private func UpdateUseMarkers(position: Vector4, enabled: Bool, debugPrompts: Bool) {
    let mappins = GameInstance.GetMappinSystem(this.GetGameInstance());
    let i = ArraySize(this.useMarkers) - 1;
    while i >= 0 {
      let marker = this.useMarkers[i];
      let outOfRange = Vector4.Distance(position, marker.position) > (marker.debug ? 6.0 : 12.5);
      if !enabled || outOfRange || !this.AllowsFixtureWork(marker.fixture)
        || (marker.debug ? !debugPrompts : !this.ShowDeviceMarker(marker.fixture, position)) {
        mappins.UnregisterMappin(marker.id);
        ArrayErase(this.useMarkers, i);
      }
      i -= 1;
    }
    if !enabled || !this.HasActiveApartmentWork() && !this.hasExternalFixtures {
      return;
    }
    for fixture in this.fixtures {
      let awake = this.AllowsFixtureWork(fixture);
      let builtIn = Equals(fixture.owner, n"TXEX");
      let device = awake && builtIn && (fixture.kind == 4 || fixture.kind == 3 && this.toiletsEnabled);
      if device {
        let anchor = fixture.position;
        if fixture.kind == 3 {
          anchor += Quaternion.GetForward(fixture.orientation) * 0.60;
          anchor.Z = fixture.position.Z + 0.68;
          anchor.W = 1.0;
        }
        if Vector4.Distance(position, anchor) < 11.0 && this.ShowDeviceMarker(fixture, position) {
          let icon = fixture.kind == 3 ? t"TransmogEX.UIIcon.Toilet" : t"TransmogEX.UIIcon.TowelRack";
          this.EnsureUseMarker(mappins, fixture, anchor, icon, false);
        }
      }
      if debugPrompts && awake && (device || this.HasConfiguredRows(fixture))
        && Vector4.Distance(position, fixture.prompt.position) < 5.5 {
        this.EnsureUseMarker(mappins, fixture, fixture.prompt.position, t"ChoiceIcons.UseIcon", true);
      }
    }
  }

  // An already-started seat sequence keeps its own apartment active until
  // clothing, workspot and camera cleanup finish, even after a teleport.
  private func HasActiveApartmentWork() -> Bool =
    !this.washroomPresenceReady || IsNameValid(this.washroomApartment) || this.HasPendingSeat();

  private func AllowsWashroomWork(apartment: CName) -> Bool =
    !this.washroomPresenceReady || Equals(apartment, this.washroomApartment) || Equals(apartment, this.seatGroup);

  private func AllowsFixtureWork(fixture: ref<LocationInfo>) -> Bool =
    !Equals(fixture.owner, n"TXEX") || this.AllowsWashroomWork(fixture.group);

  private func ShowDeviceMarker(fixture: ref<LocationInfo>, position: Vector4) -> Bool {
    if fixture.kind == 4 && !this.redressAvailable {
      return false;
    }
    if this.activatedDevice == fixture && this.SeatTime() < this.activatedDeviceUntil {
      return false;
    }
    if fixture.kind == 3 {
      if Equals(this.seatGroup, fixture.group) {
        return false;
      }
      let target = this.FindFlushTarget(fixture.group);
      if IsDefined(target) {
        let state = target.toilet.GetDevicePS();
        if IsDefined(state) && state.TXEX_IsFlushing() {
          return false;
        }
      }
    }
    // Limit through-wall pins to the nearby apartment footprint and floor.
    let minX = fixture.position.X;
    let maxX = minX;
    let minY = fixture.position.Y;
    let maxY = minY;
    let floor = fixture.position.Z;
    for other in this.fixtures {
      if Equals(other.owner, n"TXEX") && Equals(other.group, fixture.group) {
        minX = MinF(minX, other.position.X);
        maxX = MaxF(maxX, other.position.X);
        minY = MinF(minY, other.position.Y);
        maxY = MaxF(maxY, other.position.Y);
        if other.kind == 3 {
          floor = other.position.Z;
        }
      }
    }
    let margin = 2.0;
    return position.X >= minX - margin && position.X <= maxX + margin
      && position.Y >= minY - margin && position.Y <= maxY + margin
      && position.Z >= floor - 0.8 && position.Z <= floor + 2.0;
  }

  private func MarkDeviceAction(fixture: ref<LocationInfo>) {
    // Cover instant actions and the gap before a queued flush starts.
    this.activatedDevice = fixture;
    this.activatedDeviceUntil = this.SeatTime() + 0.35;
  }

  private func EnsureUseMarker(mappins: ref<MappinSystem>, fixture: ref<LocationInfo>, position: Vector4, icon: TweakDBID, debug: Bool) {
    for marker in this.useMarkers {
      if marker.fixture == fixture && Equals(marker.debug, debug) {
        return;
      }
    }
    let record = TweakDBInterface.GetUIIconRecord(icon);
    if !IsDefined(record) || !GameInstance.GetResourceDepot().ResourceExists(record.AtlasResourcePath()) {
      return;
    }
    let pin: MappinData;
    pin.mappinType = t"Mappins.DefaultStaticMappin";
    pin.variant = gamedataMappinVariant.UseVariant;
    pin.active = true;
    pin.visibleThroughWalls = !debug;
    let data = new ApartmentUseMarkerData();
    data.icon = icon;
    data.debug = debug;
    pin.scriptData = data;
    let marker = new ApartmentUseMarker();
    marker.fixture = fixture;
    marker.position = position;
    marker.debug = debug;
    marker.id = mappins.RegisterMappin(pin, position);
    ArrayPush(this.useMarkers, marker);
  }

  private func ClearUseMarkers() {
    let mappins = GameInstance.GetMappinSystem(this.GetGameInstance());
    for marker in this.useMarkers {
      mappins.UnregisterMappin(marker.id);
    }
    ArrayClear(this.useMarkers);
  }

  private func EnsureSeatMarker(entities: ref<DynamicEntitySystem>, fixture: ref<LocationInfo>) {
    let tag = ApartmentDevices.SeatTag(fixture.group);
    if entities.IsPopulated(tag) {
      return;
    }
    let spec = new DynamicEntitySpec();
    spec.templatePath = ApartmentDevices.SeatMarker();
    let floor: Vector4;
    let facing = this.SeatFacingForFixture(fixture);
    let approach = this.SeatStandingPoint(fixture, facing);
    if !this.FindStandingFloor(approach, 0.55, floor) || AbsF(floor.Z - fixture.animation.position.Z) > 0.22 {
      return;
    }
    spec.position = this.SeatRootForFixture(fixture);
    spec.orientation = facing;
    spec.tags = [tag];
    spec.alwaysSpawned = true;
    spec.active = true;
    let id = entities.CreateEntity(spec);
    if EntityID.IsDefined(id) {
      ArrayPush(this.handles, id);
    }
  }

  // The three uncalibrated roots at fixture origin inherit an animation
  // rotation opposite the prompt-side floor. Use the fixture's outward
  // rotation for those roots. H10 and Glen have separately authored roots.
  private func SeatFacingForFixture(fixture: ref<LocationInfo>) -> Quaternion {
    let facing = fixture.animation.orientation;
    let group = fixture.group;
    if (Equals(group, n"Northside") || Equals(group, n"Japantown") || Equals(group, n"CorpoPlaza"))
      && Vector4.Distance(fixture.animation.position, fixture.position) < 0.001
      && Vector4.Dot(Quaternion.GetForward(facing), Quaternion.GetForward(fixture.orientation)) < -0.999 {
      return fixture.orientation;
    }
    return facing;
  }

  // The Northside stock bowl has an upright seat. Its shared 0.60 m
  // endpoint fails the floor test. Use a standing point observed in the
  // December 28 trace for the stock root. Calibrated roots retain their offset.
  private func SeatStandingPoint(fixture: ref<LocationInfo>, facing: Quaternion) -> Vector4 {
    if this.UsesNorthsideApproach(fixture) {
      return ApartmentDevices.NorthsideStandingPoint();
    }
    let approach = fixture.animation.position + Quaternion.GetForward(facing) * ApartmentDevices.SeatStandDistance();
    approach.W = 1.0;
    return approach;
  }

  private func UsesNorthsideApproach(fixture: ref<LocationInfo>) -> Bool =
    Equals(fixture.group, n"Northside")
    && Vector4.Distance(fixture.animation.position, fixture.position) < 0.001
    && Vector4.Dot(Quaternion.GetForward(fixture.animation.orientation), Quaternion.GetForward(fixture.orientation)) < -0.999;

  private func SeatRootForFixture(fixture: ref<LocationInfo>) -> Vector4 {
    let root = fixture.animation.position;
    if this.UsesNorthsideApproach(fixture) {
      // The stock mesh origin is behind the upright seat. The bowl rim
      // spans 0.29–0.79 m along fixture forward. Center the held pose over
      // that interval and retain the workspot's floor-level vertical origin.
      // Explicitly calibrated poses already supply a complete root.
      root += Quaternion.GetForward(fixture.orientation) * 0.54;
    }
    return root;
  }

  private static func NorthsideStandingPoint() -> Vector4 =
    new Vector4(-1506.4128, 2226.7417, 22.2000, 1.0);

  public func FindStandingFloor(position: Vector4, distance: Float, out floor: Vector4) -> Bool {
    let spatial = GameInstance.GetSpatialQueriesSystem(this.GetGameInstance());
    let trace: TraceResult;
    let start = position + new Vector4(0.0, 0.0, 0.18, 0.0);
    let end = position - new Vector4(0.0, 0.0, distance, 0.0);
    if !spatial.SyncRaycastByCollisionGroup(start, end, n"Static", trace, true, false)
      && !spatial.SyncRaycastByCollisionGroup(start, end, n"Terrain", trace, true, false) {
      return false;
    }
    if trace.normal.Z < 0.70 {
      return false;
    }
    floor = Vector4.Vector3To4(trace.position);
    floor.W = 1.0;
    return true;
  }

  private func ClearMarkers() {
    let entities = GameInstance.GetDynamicEntitySystem();
    if IsDefined(entities) {
      for id in this.handles {
        entities.DeleteEntity(id);
      }
    }
    ArrayClear(this.handles);
  }

  public func TrackToilet(toilet: ref<Toilet>) {
    let component = toilet.FindComponentByName(n"interaction") as InteractionComponent;
    let locations = LocationSystem.Get(this.GetGameInstance());
    if !IsDefined(component) || !IsDefined(locations) {
      return;
    }
    for recorded in this.flushTargets {
      if recorded.toilet == toilet {
        return;
      }
    }
    for apartment in [n"H10", n"Japantown"] {
      let fixture = locations.GetApartmentLocation(apartment, n"Toilet");
      if IsDefined(fixture) && Vector4.Distance(toilet.GetWorldPosition(), fixture.position) < 0.75 {
        let target = new ApartmentFlushTarget();
        target.apartment = apartment;
        target.toilet = toilet;
        target.interaction = component;
        ArrayPush(this.flushTargets, target);
        return;
      }
    }
  }

  private func FindFlushTarget(apartment: CName) -> ref<ApartmentFlushTarget> {
    for target in this.flushTargets {
      if Equals(target.apartment, apartment) && IsDefined(target.toilet) && target.suspended {
        return target;
      }
    }
    return null;
  }

  public func OwnsFlushPrompt(toilet: ref<Toilet>) -> Bool {
    if !this.toiletsEnabled {
      return false;
    }
    for target in this.flushTargets {
      if target.toilet == toilet {
        return target.suspended;
      }
    }
    return false;
  }

  private func SuspendNativeFlushPrompts() {
    for target in this.flushTargets {
      let shouldSuspend = this.AllowsWashroomWork(target.apartment);
      if IsDefined(target.interaction) && NotEquals(shouldSuspend, target.suspended) {
        target.interaction.Toggle(!shouldSuspend);
        target.suspended = shouldSuspend;
        Info("Toilet", NameToString(target.apartment) + (shouldSuspend ? " stock prompt suspended" : " stock prompt restored"));
      }
    }
  }

  private func RestoreNativeFlushPrompts() {
    for target in this.flushTargets {
      if IsDefined(target.interaction) && target.suspended {
        target.interaction.Toggle(true);
      }
      target.suspended = false;
    }
  }

  private func ShowStandChoice() -> Bool = this.sitConfirmed && !this.exitRequested && IsDefined(this.seatedPlayer);

  private func ShowShowerExit() -> Bool {
    let shower = StandaloneShower.Get();
    return IsDefined(shower) && shower.CanLeave();
  }

  public func GetStandaloneShower() -> ref<StandaloneShower> = StandaloneShower.Get();

  private func ShowerActive() -> Bool {
    let shower = StandaloneShower.Get();
    return IsDefined(shower) && shower.Active();
  }

  private func OwnsExitChoice() -> Bool = this.ShowStandChoice() || this.ShowShowerExit();

  public func RefreshShowerPrompt() {
    // Retain the normal TransmogEX hub routing and leave row input selection.
    this.hub.id = -72031;
    this.cursor = 0;
    this.RefreshPrompt();
  }

  public func RenderPrompt(data: DialogChoiceHubs) -> DialogChoiceHubs {
    let standing = this.OwnsExitChoice();
    if this.HasPendingSeat() || this.ShowerActive() {
      ArrayClear(data.choiceHubs);
    }
    this.promptRendered = standing || ArraySize(data.choiceHubs) == 0 && !this.NativePromptActive()
      && !this.ShowerActive() && IsDefined(this.focused) && ArraySize(this.hub.choices) > 0;
    if this.promptRendered {
      let hub = this.hub;
      if standing {
        let stand: ListChoiceData;
        let showerExit = this.ShowShowerExit();
        stand.localizedName = showerExit ? "Leave Shower" : "Get up";
        ChoiceTypeWrapper.SetType(stand.type, gameinteractionsChoiceType.QuestImportant);
        let icon = TweakDBInterface.GetChoiceCaptionIconPartRecord(showerExit ? t"ChoiceCaptionParts.ShowerIcon" : ApartmentDevices.ToiletIcon());
        if IsDefined(icon) {
          InteractionChoiceCaption.AddPartFromRecord(stand.captionParts, icon);
        }
        hub.title = showerExit ? "Shower" : "Toilet";
        hub.activityState = EVisualizerActivityState.Active;
        hub.choices = [stand];
      }
      let i = 0;
      while i < ArraySize(hub.choices) {
        let choice = hub.choices[i];
        choice.inputActionName = i == this.cursor ? n"ChoiceApply" : n"None";
        hub.choices[i] = choice;
        i += 1;
      }
      ArrayPush(data.choiceHubs, hub);
    }
    return data;
  }

  public func SyncPromptSelection(data: DialogChoiceHubs) {
    let board = this.Board();
    if !IsDefined(board) {
      return;
    }
    let defs = GetAllBlackboardDefs().UIInteractions;
    let key = defs.ActiveChoiceHubID;
    let ownsHub = ArraySize(data.choiceHubs) == 1 && data.choiceHubs[0].id == this.hub.id
      && (IsDefined(this.focused) || this.OwnsExitChoice());
    let active = board.GetInt(key);
    if ownsHub {
      if active != this.hub.id {
        board.SetInt(key, this.hub.id, true);
      }
      board.SetInt(defs.SelectedIndex, this.cursor, true);
    } else {
      if !ownsHub && this.hub.id != 0 && active == this.hub.id {
        board.SetInt(key, ArraySize(data.choiceHubs) > 0 ? data.choiceHubs[0].id : -1, true);
      }
    }
  }

  private func Board() -> ref<IBlackboard> =
    GameInstance.GetBlackboardSystem(this.GetGameInstance()).Get(GetAllBlackboardDefs().UIInteractions);

  private func NativePromptActive() -> Bool {
    let board = this.Board();
    let nativeHub: InteractionChoiceHubData;
    if IsDefined(board) {
      let defs = GetAllBlackboardDefs().UIInteractions;
      nativeHub = FromVariant<InteractionChoiceHubData>(board.GetVariant(defs.InteractionChoiceHub));
      let loot = FromVariant<LootData>(board.GetVariant(defs.LootData));
      return nativeHub.active || loot.isActive;
    }
    return false;
  }

  private func RefreshPrompt() {
    let board = this.Board();
    let key = GetAllBlackboardDefs().UIInteractions.DialogChoiceHubs;
    if IsDefined(board) {
      board.SetVariant(key, board.GetVariant(key), true);
    }
  }

  private func RecoverPromptFocus() {
    let standing = this.OwnsExitChoice();
    if !standing && (!IsDefined(this.focused) || ArraySize(this.hub.choices) == 0 || this.NativePromptActive()) {
      return;
    }
    let board = this.Board();
    if !IsDefined(board) {
      return;
    }
    let defs = GetAllBlackboardDefs().UIInteractions;
    let raw = FromVariant<DialogChoiceHubs>(board.GetVariant(defs.DialogChoiceHubs));
    if (standing || ArraySize(raw.choiceHubs) == 0)
      && (board.GetInt(defs.ActiveChoiceHubID) != this.hub.id || board.GetInt(defs.SelectedIndex) != this.cursor) {
      this.RefreshPrompt();
    }
  }

  public func OwnsPromptSelection() -> Bool {
    if !this.promptRendered {
      return false;
    }
    let board = this.Board();
    if !IsDefined(board) {
      return false;
    }
    let defs = GetAllBlackboardDefs().UIInteractions;
    if this.OwnsExitChoice() {
      return board.GetInt(defs.ActiveChoiceHubID) == this.hub.id;
    }
    if !IsDefined(this.focused) || this.NativePromptActive() {
      return false;
    }
    let raw = FromVariant<DialogChoiceHubs>(board.GetVariant(defs.DialogChoiceHubs));
    return ArraySize(raw.choiceHubs) == 0;
  }

  public func SelectedPromptIndex() -> Int32 = this.cursor;
  public func FocusedPromptID() -> Int32 = this.hub.id;

  public func SetRedressAvailable(available: Bool) {
    this.redressAvailable = available;
  }

  public func TakeRedressRequest() -> Bool {
    let requested = this.redressRequested;
    this.redressRequested = false;
    return requested;
  }

  private func FindPrompt(player: ref<PlayerPuppet>) -> ref<LocationInfo> {
    let shower = StandaloneShower.Get();
    if !this.HasActiveApartmentWork() && !this.hasExternalFixtures
      || player.IsDead() || player.IsInCombat() || this.HasPendingSeat() || IsDefined(shower) && shower.Active()
      || GameInstance.GetWorkspotSystem(this.GetGameInstance()).IsActorInWorkspot(player) {
      return null;
    }
    let game = this.GetGameInstance();
    let ui = GetAllBlackboardDefs().UI_System;
    let state = GameInstance.GetBlackboardSystem(game).Get(ui);
    if IsDefined(state) && state.GetBool(ui.IsInMenu) {
      return null;
    }
    let camera = GameInstance.GetCameraSystem(game);
    let view: Transform;
    if !camera.GetActiveCameraWorldTransform(view) {
      return null;
    }
    let origin = Transform.GetPosition(view);
    let forward = camera.GetActiveCameraForward();
    let feet = player.GetWorldPosition();
    let best: ref<LocationInfo>;
    let bestDot = 0.68;
    for fixture in this.fixtures {
      let builtIn = Equals(fixture.owner, n"TXEX");
      if this.AllowsFixtureWork(fixture) && (builtIn && (fixture.kind == 4 && this.redressAvailable
        || fixture.kind == 3 && this.CanOfferSeat()) || this.HasConfiguredRows(fixture)) {
        let delta = fixture.prompt.position - origin;
        delta.W = 0.0;
        let dot = Vector4.Dot(Vector4.Normalize(delta), forward);
        let held = fixture == this.focused;
        let minDot = held ? 0.68 : 0.78;
        let reach = held ? 2.20 : 2.0;
        if Vector4.Distance(feet, fixture.prompt.position) < reach && dot > minDot && dot > bestDot {
          best = fixture;
          bestDot = dot;
        }
      }
    }
    return best;
  }

  private func UpdatePrompt(player: ref<PlayerPuppet>) {
    let next = this.FindPrompt(player);
    if next != this.focused {
      this.focused = next;
      this.cursor = 0;
      this.BuildPrompt();
    } else {
      if IsDefined(next) {
        this.BuildPrompt();
      }
    }
  }

  private func BuildPrompt() {
    let last = this.hub.choices;
    ArrayClear(this.hub.choices);
    ArrayClear(this.configuredRows);
    if IsDefined(this.focused) {
      this.hub.id = -72031;
      this.hub.activityState = EVisualizerActivityState.Active;
      this.hub.title = NameToString(this.focused.key);
      if Equals(this.focused.owner, n"TXEX") && this.focused.kind == 3 && this.CanOfferSeat() {
        this.hub.title = "Toilet";
        this.AddPromptRow("Use toilet", ApartmentDevices.ToiletIcon());
        let target = this.FindFlushTarget(this.focused.group);
        if IsDefined(target) {
          this.AddPromptRow("Flush", t"ChoiceCaptionParts.UseIcon", target.used);
        }
      } else if Equals(this.focused.owner, n"TXEX") && this.focused.kind == 4 {
        this.hub.title = "Towel Rack";
        if this.redressAvailable {
          this.AddPromptRow("Wear clothes", ApartmentDevices.OutfitIcon());
        }
      }
      for row in this.promptDefinitions {
        if row.Matches(this.focused) {
          this.AddPromptRow(row.label, row.icon, row.used, row.important);
          ArrayPush(this.configuredRows, row);
        }
      }
    }
    let changed = ArraySize(last) != ArraySize(this.hub.choices);
    let i = 0;
    while !changed && i < ArraySize(last) {
      changed = !Equals(last[i].localizedName, this.hub.choices[i].localizedName);
      i += 1;
    }
    if changed {
      this.cursor = 0;
      this.RefreshPrompt();
    }
  }

  private func AddPromptRow(label: String, icon: TweakDBID, opt used: Bool, opt important: Bool) {
    let choice: ListChoiceData;
    choice.localizedName = label;
    choice.inputActionName = n"None";
    let record = TweakDBInterface.GetChoiceCaptionIconPartRecord(icon);
    if IsDefined(record) {
      InteractionChoiceCaption.AddPartFromRecord(choice.captionParts, record);
    }
    ChoiceTypeWrapper.SetType(choice.type, important
      ? gameinteractionsChoiceType.QuestImportant : gameinteractionsChoiceType.Blueline);
    if used {
      ChoiceTypeWrapper.SetType(choice.type, gameinteractionsChoiceType.AlreadyRead);
    }
    ArrayPush(this.hub.choices, choice);
  }

  public func IsApartmentWardrobe(id: EntityID) -> Bool {
    let game = this.GetGameInstance();
    let locations = LocationSystem.Get(game);
    let entity = GameInstance.FindEntityByID(game, id) as GameObject;
    if !IsDefined(locations) || !IsDefined(entity) {
      return false;
    }
    // WardrobeControllerPS can ask for its actions before the Washroom tick
    // has populated the bathroom fixture cache, including after a restore.
    let position = entity.GetWorldPosition();
    for apartment in [n"H10", n"Northside", n"Japantown", n"Glen", n"CorpoPlaza"] {
      let fixture = locations.GetApartmentLocation(apartment, n"Wardrobe");
      if IsDefined(fixture) && Vector4.Distance(position, fixture.position) < 0.75 {
        return true;
      }
    }
    return false;
  }

  public func EquipQuickPreset(id: CName) -> Bool {
    let wardrobe = WardrobeSystem.Get(this.GetGameInstance());
    let equipped = IsDefined(wardrobe) && wardrobe.EquipApartmentPreset(id);
    Info("Wardrobe", s"apartment_preset_selection id=\(id) applied=\(equipped)");
    return equipped;
  }

  public func CanOfferSeat() -> Bool = this.toiletsEnabled && !this.HasPendingSeat();

  public func StartToilet(player: ref<PlayerPuppet>, apartment: CName) {
    let game = this.GetGameInstance();
    let spots = GameInstance.GetWorkspotSystem(game);
    let fixture = LocationSystem.Get(game).GetApartmentLocation(apartment, n"Toilet");
    if !IsDefined(player) || !IsDefined(fixture) || !this.CanOfferSeat() || spots.IsActorInWorkspot(player)
      || player.IsDead() || player.IsInCombat() || Vector4.Distance(player.GetWorldPosition(), fixture.prompt.position) > 2.25 {
      Info("Toilet", NameToString(apartment) + " seat selection declined because V is unavailable or out of range");
      return;
    }
    let standing = player.GetWorldPosition();
    let floor: Vector4;
    if !this.FindStandingFloor(standing, 0.40, floor) {
      Info("Toilet", NameToString(apartment) + " seat selection declined because V has no floor beneath them");
      return;
    }
    this.seatGroup = apartment;
    this.seatedPlayer = player;
    this.seatReturnPosition = standing;
    this.seatReturnPosition.Z = floor.Z + 0.08;
    this.seatReturnRotation = Quaternion.ToEulerAngles(player.GetWorldOrientation());
    this.seatAlignmentReady = false;
    this.seatApproachIssued = false;
    this.seatTurnIssued = false;
    this.seatAlignmentUntil = 0.0;
    this.seatCompleted = false;
    this.seatRequestedAt = this.SeatTime();
    this.seatPhaseAt = this.seatRequestedAt;
    this.seatStableAt = 0.0;
    this.seatEntryStopping = false;
    this.seatOwnedWorkspot = false;
    this.seatDepartureUntil = 0.0;
    this.seatDepartureIssued = false;
    this.seatExitSent = false;
    this.seatExitPlaced = false;
    this.seatExitClothingReady = false;
    this.seatCoverStarted = false;
    this.seatClothingReady = false;
    this.seatUsesNorthsideApproach = this.UsesNorthsideApproach(fixture);
    this.seatRoot = this.SeatRootForFixture(fixture);
    this.seatApproach = standing;
    this.sitConfirmed = false;
    this.exitRequested = false;
    this.focused = null;
    this.hub.id = -72031;
    this.cursor = 0;
    this.BuildPrompt();
    player.RegisterInputListener(this, n"TXEX_LeaveToilet");
    let fixturePosition = fixture.position;
    let prompt = fixture.prompt.position;
    this.TraceSeat(s"requested; fixture (\(fixturePosition.X), \(fixturePosition.Y), \(fixturePosition.Z)), prompt (\(prompt.X), \(prompt.Y), \(prompt.Z))");
  }

  private func TryStartSeat() {
    if !IsDefined(this.seatedPlayer) || this.seatStarted || this.exitRequested || !this.toiletsEnabled {
      return;
    }
    let game = this.GetGameInstance();
    let spots = GameInstance.GetWorkspotSystem(game);
    if spots.IsActorInWorkspot(this.seatedPlayer) {
      return;
    }
    let entities = GameInstance.GetDynamicEntitySystem();
    let id = entities.GetTaggedID(ApartmentDevices.SeatTag(this.seatGroup));
    let device = entities.GetEntity(id) as GameObject;
    if !IsDefined(device) || !IsDefined(device.FindComponentByName(n"TXEX_Seat")) {
      return;
    }
    let root = device.GetWorldPosition();
    if AbsF(root.Z - this.seatReturnPosition.Z) > 0.55 || Vector4.Distance(root, this.seatReturnPosition) > 3.0 {
      Info("Toilet", NameToString(this.seatGroup) + " seat root is outside the standing floor");
      this.ClearSeat();
      return;
    }
    if !this.seatAlignmentReady && !this.PrepareSeatApproach(device) {
      this.ClearSeat();
      return;
    }
    let ready = !this.SeatAlignmentMoving() && this.IsAtSeatApproach(this.seatedPlayer.GetWorldPosition());
    if !ready {
      return;
    }
    if !this.seatCoverStarted {
      this.seatCoverStarted = true;
      this.CoverBathroom();
    }
    if !this.SeatNeedsClothing() || !this.seatClothingReady || this.SeatHeading(this.seatedPlayer) < 0.96 {
      return;
    }
    this.seatRoot = root;
    this.seatFloor = this.seatApproach.Z;
    this.SetBathroomShot(this.seatedPlayer, true);
    this.TickBathroomShot();
    if !this.BathroomViewReady() {
      return;
    }
    this.PlaySeat(device);
  }

  private func SeatTime() -> Float = EngineTime.ToFloat(GameInstance.GetSimTime(this.GetGameInstance()));

  private func TraceSeat(step: String) {
    let position = this.seatedPlayer.GetWorldPosition();
    let facing = Quaternion.GetForward(this.seatedPlayer.GetWorldOrientation());
    let elapsed = this.SeatTime() - this.seatRequestedAt;
    let root = this.seatRoot;
    let approach = this.seatApproach;
    let trace = NameToString(this.seatGroup)
      + s" +\(elapsed)s \(step); V (\(position.X), \(position.Y), \(position.Z)), heading (\(facing.X), \(facing.Y)), approach (\(approach.X), \(approach.Y), \(approach.Z)), root (\(root.X), \(root.Y), \(root.Z))";
    this.TXEX_LogToiletTrace(trace);
    Info("Toilet", trace);
  }

  private func PlaySeat(device: ref<GameObject>) {
    this.seatStarted = true;
    this.seatOwnedWorkspot = false;
    this.seatPhaseAt = this.SeatTime();
    this.seatStableAt = 0.0;
    this.seatTraceNext = this.seatPhaseAt;
    this.seatTraceSamples = 5;
    this.TraceSeat("binding held toilet pose after camera setup");
    GameInstance.GetWorkspotSystem(this.GetGameInstance()).PlayInDeviceSimple(
      device, this.seatedPlayer, true, n"TXEX_Seat", n"TXEX_Seat", n"", 0.0, WorkspotSlidingBehaviour.PlayAtResourcePosition);
  }

  private func PrepareSeatApproach(device: ref<GameObject>) -> Bool {
    let facing = device.GetWorldOrientation();
    let approach = this.seatUsesNorthsideApproach ? ApartmentDevices.NorthsideStandingPoint()
      : device.GetWorldPosition() + Quaternion.GetForward(facing) * ApartmentDevices.SeatStandDistance();
    approach.W = 1.0;
    let floor: Vector4;
    if !this.FindStandingFloor(approach, 0.55, floor) || AbsF(floor.Z - (this.seatReturnPosition.Z - 0.08)) > 0.16 {
      this.TraceSeat(s"approach has no matching floor at (\(approach.X), \(approach.Y), \(approach.Z))");
      return false;
    }
    if !this.SeatPathClear(this.seatReturnPosition, floor, Quaternion.GetRight(facing)) {
      this.TraceSeat(s"approach path blocked at (\(floor.X), \(floor.Y), \(floor.Z))");
      return false;
    }
    this.seatApproach = floor;
    this.seatFacing = facing;
    this.seatAlignmentReady = true;
    return true;
  }

  private func SeatPathClear(start: Vector4, end: Vector4, right: Vector4) -> Bool {
    if Vector4.Distance(start, end) <= 0.20 {
      return true;
    }
    let spatial = GameInstance.GetSpatialQueriesSystem(this.GetGameInstance());
    let trace: TraceResult;
    let up = new Vector4(0.0, 0.0, 0.50, 0.0);
    for side in [-0.18, 0.0, 0.18] {
      let offset = up + right * side;
      if spatial.SyncRaycastByCollisionGroup(start + offset, end + offset, n"Static", trace, true, false) {
        return false;
      }
    }
    return true;
  }

  private func SeatAlignmentMoving() -> Bool =
    EngineTime.ToFloat(GameInstance.GetSimTime(this.GetGameInstance())) < this.seatAlignmentUntil;

  private func IsAtSeatApproach(position: Vector4) -> Bool {
    let offset = position - this.seatApproach;
    // Capsule collision can stop V short of the exact point. Check the floor and approach separately.
    return offset.X * offset.X + offset.Y * offset.Y <= 0.28 * 0.28 && AbsF(offset.Z) <= 0.23;
  }

  private func SeatHeading(player: ref<GameObject>) -> Float {
    let forward = Quaternion.GetForward(player.GetWorldOrientation());
    let facing = Quaternion.GetForward(this.seatFacing);
    return forward.X * facing.X + forward.Y * facing.Y;
  }

  public func ApplySeatAlignment(player: ref<GameObject>, context: ref<StateContext>) {
    if !this.seatAlignmentReady || !IsDefined(this.seatedPlayer)
      || player != this.seatedPlayer || this.SeatAlignmentMoving()
      || IsDefined(context.GetTemporaryScriptableParameter(n"adjustTransform")) {
      return;
    }
    if this.seatDepartureUntil > 0.0 && !this.seatDepartureIssued {
      let departure = new AdjustTransformWithDurations();
      departure.SetPosition(this.seatDepartureTarget);
      departure.SetRotation(this.seatFacing);
      departure.SetSlideDuration(Vector4.Distance(player.GetWorldPosition(), this.seatDepartureTarget) / 1.15);
      departure.SetRotationDuration(0.15);
      this.seatDepartureIssued = true;
      context.SetTemporaryScriptableParameter(n"adjustTransform", departure, true);
      return;
    }
    if this.seatStarted || this.exitRequested {
      return;
    }
    let position = player.GetWorldPosition();
    let now = EngineTime.ToFloat(GameInstance.GetSimTime(this.GetGameInstance()));
    let request = new AdjustTransformWithDurations();
    if !this.IsAtSeatApproach(position) {
      if this.seatApproachIssued {
        return;
      }
      let direction = this.seatApproach - position;
      direction.Z = 0.0;
      direction.W = 0.0;
      let duration = MaxF(Vector4.Length(direction) / 1.15, 0.25);
      request.SetPosition(this.seatApproach);
      request.SetSlideDuration(duration);
      let heading = Vector4.Length(direction) > 0.05
        ? Quaternion.BuildFromDirectionVector(Vector4.Normalize(direction), Vector4.UP())
        : player.GetWorldOrientation();
      request.SetRotation(heading);
      request.SetRotationDuration(0.25);
      this.seatApproachIssued = true;
      this.seatAlignmentUntil = now + duration;
      this.TraceSeat("approaching standing point");
    } else {
      if this.seatTurnIssued || !this.seatCoverStarted || !this.BathroomCovered() {
        return;
      }
      request.SetPosition(new Vector4(0.0, 0.0, 0.0, 0.0));
      request.SetSlideDuration(-1.0);
      request.SetRotation(this.seatFacing);
      request.SetRotationDuration(0.60);
      this.seatTurnIssued = true;
      this.seatAlignmentUntil = now + 0.60;
      this.TraceSeat("turning to face away from the bowl");
    }
    context.SetTemporaryScriptableParameter(n"adjustTransform", request, true);
  }

  public func HasPendingSeat() -> Bool = IsNameValid(this.seatGroup);

  public func CoverBathroom() {
    if !IsDefined(this.bathroomFade) {
      this.bathroomFade = new BathroomFade();
    }
    this.bathroomFade.Cover(this.SeatTime());
  }

  public func RevealBathroom() {
    if IsDefined(this.bathroomFade) {
      this.bathroomFade.Reveal(this.SeatTime());
    }
  }

  public func RevealBathroomAfterCut() {
    if IsDefined(this.bathroomFade) {
      this.bathroomFade.Reveal(this.SeatTime(), true);
    }
  }

  /// CET reports a real outfit change while the scene is still covered.
  /// Getting ready takes longer than putting the previous outfit back on.
  public func HoldBathroomForClothing(redressing: Bool) {
    if IsDefined(this.bathroomFade) {
      this.bathroomFade.Hold(this.SeatTime(), redressing ? 0.55 : 1.00);
    }
  }

  public func BathroomCovered() -> Bool = !IsDefined(this.bathroomFade) || this.bathroomFade.Covered();

  public func BathroomViewReady() -> Bool = IsDefined(this.bathroomShot) && this.bathroomShot.Ready();

  public func BathroomViewFailed() -> Bool = IsDefined(this.bathroomShot) && this.bathroomShot.Failed();

  public func TickBathroomFade() {
    if IsDefined(this.bathroomFade) {
      this.bathroomFade.Tick(this.SeatTime());
    }
  }

  public func SeatNeedsClothing() -> Bool =
    this.HasPendingSeat() && this.seatCoverStarted && !this.seatStarted && !this.exitRequested && this.BathroomCovered();

  public func ConfirmSeatClothing() {
    this.seatClothingReady = true;
  }

  public func SeatNeedsExitClothing() -> Bool =
    this.HasPendingSeat() && this.seatCompleted && !this.seatExitClothingReady;

  public func ConfirmSeatExitClothing() {
    this.seatExitClothingReady = true;
  }

  public func SetBathroomShot(player: ref<PlayerPuppet>, toilet: Bool) {
    this.shotPlayer = player;
    this.shotForToilet = toilet;
  }

  public func TickBathroomShot(opt immediate: Bool) -> Bool {
    let player = this.shotPlayer;
    if !IsDefined(player) || this.shotForToilet && (!this.HasPendingSeat() || this.seatExitSent) {
      if IsDefined(this.bathroomShot) {
        if immediate {
          this.bathroomShot.Close(true);
          this.bathroomShot = null;
          return false;
        }
        this.bathroomShot.Update(null, false, false);
        return this.bathroomShot.HasEntity();
      }
      return false;
    }
    if !IsDefined(this.bathroomShot) {
      this.bathroomShot = new BathroomShot();
    }
    if this.shotForToilet {
      this.bathroomShot.Update(player, true, true, this.seatRoot, this.seatFacing, this.seatStarted, this.sitConfirmed);
    } else {
      let shower = StandaloneShower.Get();
      this.bathroomShot.Update(player, true, false, shower.CameraRoot(), shower.CameraFacing(),
        shower.PoseRequested(), shower.CanLeave());
    }
    this.bathroomShot.TickInput(this);
    return true;
  }

  public func CurrentSeatApartment() -> CName = this.seatGroup;

  public func OnSeatWorkspotStarted(player: ref<PlayerPuppet>, event: ref<WorkspotStartedEvent>) {
    if !ArrayContains(event.tags, n"TXEX_BathroomSeat") {
      return;
    }
    if this.seatStarted && player == this.seatedPlayer {
      this.seatOwnedWorkspot = true;
      this.TraceSeat("workspot start acknowledged");
    } else {
      GameInstance.GetWorkspotSystem(this.GetGameInstance()).StopInDevice(player);
    }
  }

  public func ConfirmSeat() -> Bool {
    if !IsDefined(this.seatedPlayer) || !this.seatOwnedWorkspot || this.exitRequested {
      return false;
    }
    if this.sitConfirmed {
      return true;
    }
    let spots = GameInstance.GetWorkspotSystem(this.GetGameInstance());
    if !spots.IsActorInWorkspot(this.seatedPlayer) {
      this.seatStableAt = 0.0;
      return false;
    }
    let info = spots.GetExtendedInfo(this.seatedPlayer);
    let delta = this.seatedPlayer.GetWorldPosition() - this.seatRoot;
    if this.SeatTime() - this.seatPhaseAt < 0.35
      || !IsDefined(info) || !info.isActive || info.entering || info.exiting || info.inMotion
      || delta.X * delta.X + delta.Y * delta.Y > 0.30 * 0.30 || AbsF(delta.Z) > 0.30
      || this.SeatHeading(this.seatedPlayer) < 0.85 {
      this.seatStableAt = 0.0;
      return false;
    }
    let now = this.SeatTime();
    if this.seatStableAt == 0.0 {
      this.seatStableAt = now;
      return false;
    }
    if now - this.seatStableAt < 0.20 {
      return false;
    }
    this.sitConfirmed = true;
    if IsDefined(this.bathroomShot) {
      this.bathroomShot.RefreshBody(true);
    }
    this.TraceSeat("seated and stable");
    this.RefreshPrompt();
    return true;
  }

  public func CheckSeatPosition() {
    if !IsDefined(this.seatedPlayer) {
      return;
    }
    if this.seatedPlayer.IsDead() || this.seatedPlayer.IsInCombat() {
      this.ClearSeat(true);
      return;
    }
    let now = this.SeatTime();
    if this.shotForToilet && !this.seatExitSent {
      this.TickBathroomShot();
    }
    let age = now - this.seatPhaseAt;
    if !this.seatStarted {
      if age >= 5.0 {
        this.TraceSeat("standing approach or outward turn did not complete");
        this.ClearSeat();
      }
      return;
    }
    let game = this.GetGameInstance();
    let spots = GameInstance.GetWorkspotSystem(game);
    let active = spots.IsActorInWorkspot(this.seatedPlayer);
    let position = this.seatedPlayer.GetWorldPosition();
    if !(position.Z >= this.seatFloor - 0.30 && Vector4.Distance(position, this.seatReturnPosition) <= 4.0) {
      this.TraceSeat("actor left bathroom bounds");
      this.ClearSeat();
      return;
    }
    let view: Transform;
    let camera = GameInstance.GetCameraSystem(game);
    let hasView = IsDefined(camera) && camera.GetActiveCameraWorldTransform(view);
    let cameraPosition = Transform.GetPosition(view);
    if this.seatOwnedWorkspot && hasView && IsDefined(this.bathroomShot) && this.bathroomShot.Failed()
      && Vector4.Distance(position, cameraPosition) > 10.0 {
      this.TraceSeat("ending the workspot because its gameplay view is outside the bathroom");
      this.ClearSeat(true);
      return;
    }
    if this.seatTraceSamples > 0 && now >= this.seatTraceNext {
      this.seatTraceSamples -= 1;
      this.seatTraceNext = now + 0.30;
      this.TraceSeat(s"workspot active \(active); camera present \(hasView) (\(cameraPosition.X), \(cameraPosition.Y), \(cameraPosition.Z))");
    }
    if this.exitRequested || this.sitConfirmed {
      if this.exitRequested && !this.seatExitSent && this.BathroomCovered() {
        this.seatExitSent = true;
        spots.StopInDevice(this.seatedPlayer);
      }
      if !active || (this.exitRequested && age >= 2.0) {
        let ended = this.sitConfirmed && this.seatExitSent && !active;
        this.seatCompleted = ended;
        if ended {
          if !this.seatExitClothingReady {
            return;
          }
          if !this.seatExitPlaced {
            this.seatExitPlaced = true;
            GameInstance.GetTeleportationFacility(game).Teleport(this.seatedPlayer, this.seatApproach,
              Quaternion.ToEulerAngles(this.seatFacing));
            this.SetBathroomShot(null, false);
            this.TickBathroomShot(true);
            if this.DepartSeat(this.seatApproach, now) {
              return;
            }
          } else {
            if this.seatDepartureIssued {
              this.RevealBathroomAfterCut();
            }
            if this.DepartSeat(position, now) {
              return;
            }
          }
        }
        this.TraceSeat(this.seatCompleted ? "stand-up ended" : "seated workspot interrupted");
        this.ClearSeat();
      }
      return;
    }
    let timeout = this.seatOwnedWorkspot ? 3.20 : 1.20;
    if age < timeout {
      return;
    }
    this.TraceSeat("seat could not be confirmed");
    this.ClearSeat();
  }

  private func DepartSeat(position: Vector4, now: Float) -> Bool {
    if this.seatDepartureUntil > 0.0 {
      return now < this.seatDepartureUntil && Vector4.Distance(position, this.seatDepartureTarget) > 0.12;
    }
    if !this.IsAtSeatApproach(position) || this.SeatHeading(this.seatedPlayer) < 0.90 {
      this.TraceSeat("stand-up ended away from the authored standing endpoint");
      return false;
    }
    let forward = Quaternion.GetForward(this.seatFacing);
    for distance in [0.90, 0.45] {
      let goal = this.seatApproach + forward * distance;
      goal.W = 1.0;
      let floor: Vector4;
      if this.FindStandingFloor(goal, 0.40, floor) && AbsF(floor.Z - this.seatFloor) <= 0.13
        && this.SeatPathClear(position, floor, Quaternion.GetRight(this.seatFacing)) {
        this.seatDepartureTarget = floor;
        this.seatDepartureUntil = now + Vector4.Distance(position, floor) / 1.15 + 0.20;
        this.TraceSeat("leaving the toilet on foot");
        return true;
      }
    }
    return false;
  }

  private func ReturnToSeatStandingPoint() {
    if !this.seatCompleted {
      GameInstance.GetTeleportationFacility(this.GetGameInstance()).Teleport(this.seatedPlayer, this.seatReturnPosition, this.seatReturnRotation);
    }
  }

  public func CompletedSeat() -> Bool = this.seatCompleted;

  private func RequestStand() {
    if this.exitRequested {
      return;
    }
    if !this.sitConfirmed {
      this.TraceSeat("entry cancelled");
      this.ClearSeat();
      return;
    }
    this.exitRequested = true;
    this.seatEntryStopping = false;
    this.seatPhaseAt = this.SeatTime();
    this.RefreshPrompt();
    this.TraceSeat("stand-up requested");
    this.CoverBathroom();
  }

  protected cb func OnAction(action: ListenerAction, consumer: ListenerActionConsumer) -> Bool {
    let name = ListenerAction.GetName(action);
    let type = ListenerAction.GetType(action);
    let shower = StandaloneShower.Get();
    if IsDefined(shower) && shower.Active() {
      if Equals(name, n"back") && Equals(type, gameinputActionType.BUTTON_RELEASED) {
        shower.Stop(this.GetGameInstance(), false, true);
        ListenerActionConsumer.Consume(consumer);
        return true;
      }
      if shower.CanLeave() && this.OwnsPromptSelection() && Equals(name, n"ChoiceApply")
        && Equals(type, gameinputActionType.BUTTON_PRESSED) {
        shower.RequestLeave(this.GetGameInstance());
        ListenerActionConsumer.Consume(consumer);
        return true;
      }
      return false;
    }
    if IsDefined(this.seatedPlayer) && (Equals(name, n"TXEX_LeaveToilet") || Equals(name, n"back"))
      && Equals(type, gameinputActionType.BUTTON_RELEASED) {
      this.RequestStand();
      ListenerActionConsumer.Consume(consumer);
      return true;
    }
    if this.ShowStandChoice() && this.OwnsPromptSelection() && Equals(name, n"ChoiceApply")
      && Equals(type, gameinputActionType.BUTTON_PRESSED) {
      this.RequestStand();
      ListenerActionConsumer.Consume(consumer);
      return true;
    }
    if !IsDefined(this.focused) || !IsDefined(this.promptPlayer) || this.NativePromptActive() {
      return false;
    }
    let defs = GetAllBlackboardDefs().UIInteractions;
    let board = this.Board();
    if !IsDefined(board) {
      return false;
    }
    let raw = FromVariant<DialogChoiceHubs>(board.GetVariant(defs.DialogChoiceHubs));
    if ArraySize(raw.choiceHubs) > 0 || board.GetInt(defs.ActiveChoiceHubID) != this.hub.id {
      return false;
    }
    if Equals(type, gameinputActionType.BUTTON_PRESSED) && (Equals(name, n"ChoiceScrollDown") || Equals(name, n"ChoiceScrollUp")) {
      let count = ArraySize(this.hub.choices);
      if count > 1 {
        this.cursor = Clamp(this.cursor + (Equals(name, n"ChoiceScrollDown") ? 1 : -1), 0, count - 1);
        this.RefreshPrompt();
        ListenerActionConsumer.Consume(consumer);
        return true;
      }
    }
    if NotEquals(name, n"ChoiceApply") || NotEquals(type, gameinputActionType.BUTTON_PRESSED)
      || this.FindPrompt(this.promptPlayer) != this.focused {
      return false;
    }
    let configuredIndex = this.cursor - (ArraySize(this.hub.choices) - ArraySize(this.configuredRows));
    if configuredIndex >= 0 && configuredIndex < ArraySize(this.configuredRows) {
      this.configuredRows[configuredIndex].Select(this.promptPlayer, this.focused);
      this.MarkDeviceAction(this.focused);
      this.BuildPrompt();
      this.RefreshPrompt();
    } else if this.focused.kind == 3 {
      let target = this.FindFlushTarget(this.focused.group);
      if IsDefined(target) && this.cursor == 1 {
        let state = target.toilet.GetDevicePS();
        if IsDefined(state) && state.TXEX_QueueFlush(this.promptPlayer) {
          this.MarkDeviceAction(this.focused);
          target.used = true;
          this.BuildPrompt();
          this.RefreshPrompt();
        }
      } else {
        this.StartToilet(this.promptPlayer, this.focused.group);
      }
    } else {
      this.redressRequested = this.redressAvailable;
      if this.redressRequested {
        this.MarkDeviceAction(this.focused);
      }
    }
    ListenerActionConsumer.Consume(consumer);
    return true;
  }

  public func ClearSeat(opt leavePlayerInPlace: Bool) {
    if this.shotForToilet {
      this.SetBathroomShot(null, false);
      this.TickBathroomShot(true);
    }
    if this.seatCompleted {
      this.RevealBathroomAfterCut();
    } else {
      this.RevealBathroom();
    }
    if IsDefined(this.seatedPlayer) {
      let game = this.GetGameInstance();
      let spots = GameInstance.GetWorkspotSystem(game);
      if this.seatOwnedWorkspot && spots.IsActorInWorkspot(this.seatedPlayer) {
        spots.SendFastExitSignal(this.seatedPlayer);
      }
      if !leavePlayerInPlace && this.seatAlignmentReady && !this.seatedPlayer.IsDead()
        && (!spots.IsActorInWorkspot(this.seatedPlayer) || this.seatOwnedWorkspot) {
        this.ReturnToSeatStandingPoint();
      }
      this.seatedPlayer.UnregisterInputListener(this);
      if this.seatedPlayer == this.promptPlayer {
        this.promptPlayer.RegisterInputListener(this, n"ChoiceApply");
        this.promptPlayer.RegisterInputListener(this, n"ChoiceScrollDown");
        this.promptPlayer.RegisterInputListener(this, n"ChoiceScrollUp");
        this.promptPlayer.RegisterInputListener(this, n"back");
      }
    }
    this.seatStarted = false;
    this.seatOwnedWorkspot = false;
    this.seatAlignmentReady = false;
    this.seatGroup = n"";
    this.seatedPlayer = null;
    this.sitConfirmed = false;
    this.exitRequested = false;
    this.RefreshPrompt();
  }

  public func Reset() {
    this.washroomPresenceReady = false;
    this.washroomApartment = n"";
    this.hasExternalFixtures = false;
    if IsDefined(this.bathroomShot) {
      this.bathroomShot.Close(true);
      this.bathroomShot = null;
    }
    this.shotPlayer = null;
    this.ClearSeat(true);
    if IsDefined(this.bathroomFade) {
      this.bathroomFade.Close();
    }
    if IsDefined(this.promptPlayer) {
      this.promptPlayer.UnregisterInputListener(this);
    }
    this.promptPlayer = null;
    this.focused = null;
    this.BuildPrompt();
    this.redressAvailable = false;
    this.redressRequested = false;
    this.activatedDevice = null;
    this.activatedDeviceUntil = 0.0;
    this.ClearMarkers();
    this.ClearUseMarkers();
    this.RestoreNativeFlushPrompts();
    this.nativePromptVisible = false;
    this.promptRendered = false;
    ArrayClear(this.fixtures);
    ArrayClear(this.promptDefinitions);
    this.toiletsEnabled = false;
    let choices = ApartmentWardrobeChoices.Get();
    if IsDefined(choices) {
      choices.Clear(this.GetGameInstance());
    }
  }
}

@wrapMethod(PlayerPuppet)
protected cb func OnWorkspotStartedEvent(event: ref<WorkspotStartedEvent>) -> Bool {
  let result = wrappedMethod(event);
  let devices = ApartmentDevices.Get(this.GetGame());
  if IsDefined(devices) {
    devices.OnSeatWorkspotStarted(this, event);
  }
  let shower = StandaloneShower.Get();
  if IsDefined(shower) {
    shower.AcknowledgePose(this, event);
  }
  return result;
}

@wrapMethod(StandEvents)
protected final func OnTick(timeDelta: Float, stateContext: ref<StateContext>, scriptInterface: ref<StateGameScriptInterface>) -> Void {
  wrappedMethod(timeDelta, stateContext, scriptInterface);
  let devices = ApartmentDevices.Get(scriptInterface.GetGame());
  if IsDefined(devices) {
    devices.ApplySeatAlignment(scriptInterface.executionOwner, stateContext);
  }
}

@wrapMethod(dialogWidgetGameController)
protected cb func OnDialogsSelectIndex(index: Int32) -> Bool {
  let devices = ApartmentDevices.Get(GetGameInstance());
  return wrappedMethod(IsDefined(devices) && devices.OwnsPromptSelection() ? devices.SelectedPromptIndex() : index);
}

@wrapMethod(dialogWidgetGameController)
protected cb func OnDialogsActivateHub(id: Int32) -> Bool {
  let devices = ApartmentDevices.Get(GetGameInstance());
  return wrappedMethod(IsDefined(devices) && devices.OwnsPromptSelection() ? devices.FocusedPromptID() : id);
}

@wrapMethod(ToiletControllerPS)
public func GetActions(out actions: array<ref<DeviceAction>>, context: GetActionsContext) -> Bool {
  let result = wrappedMethod(actions, context);
  let game = this.GetGameInstance();
  let toilet = GameInstance.FindEntityByID(game, PersistentID.ExtractEntityID(this.GetID())) as Toilet;
  let devices = ApartmentDevices.Get(game);
  if IsDefined(toilet) && IsDefined(devices) {
    devices.TrackToilet(toilet);
    if devices.OwnsFlushPrompt(toilet) {
      let i = ArraySize(actions) - 1;
      while i >= 0 {
        if IsDefined(actions[i] as Flush) {
          ArrayErase(actions, i);
        }
        i -= 1;
      }
    }
  }
  return result;
}

@addMethod(ToiletControllerPS)
public func TXEX_IsFlushing() -> Bool = this.m_isFlushing;

@addMethod(ToiletControllerPS)
public func TXEX_QueueFlush(player: ref<PlayerPuppet>) -> Bool {
  if this.m_isFlushing || !IsDefined(player) {
    return false;
  }
  let action = this.ActionFlush();
  action.SetExecutor(player);
  GameInstance.GetPersistencySystem(this.GetGameInstance()).QueuePSEvent(this.GetID(), this.GetClassName(), action);
  Info("Toilet", "vanilla flush action queued");
  return true;
}

@addField(WardrobeControllerPS)
private let txexQuickPage: Int32;

@addMethod(WardrobeControllerPS)
private func TXEX_AppendChoice(out actions: array<ref<DeviceAction>>, player: ref<PlayerPuppet>,
    kind: Int32, label: String, id: CName, page: Int32) {
  let action = new TXEX_ApartmentAction();
  action.clearanceLevel = 2;
  action.SetUp(this);
  action.SetExecutor(player);
  action.SetupChoice(kind, label, id, page);
  ArrayPush(actions, action);
}

@wrapMethod(WardrobeControllerPS)
public func GetActions(out actions: array<ref<DeviceAction>>, context: GetActionsContext) -> Bool {
  let id = PersistentID.ExtractEntityID(this.GetID());
  let baseResult = wrappedMethod(actions, context);
  let game = this.GetGameInstance();
  let player = GetPlayer(game);
  let devices = ApartmentDevices.Get(game);
  if !IsDefined(player) || !IsDefined(devices) || context.processInitiatorObject != player
    || NotEquals(context.requestType, gamedeviceRequestType.Direct) || player.IsDead() || player.IsInCombat() {
    return baseResult;
  }
  let nativeWardrobe = false;
  for action in actions {
    if IsDefined(action as OpenWardrobeUI) {
      nativeWardrobe = true;
    }
  }
  if !nativeWardrobe || !devices.IsApartmentWardrobe(id) {
    return baseResult;
  }
  let wardrobe = WardrobeSystem.Get(game);
  let names = devices.QuickPresets();
  if !IsDefined(wardrobe) || ArraySize(names) == 0 {
    return baseResult;
  }
  let nude = wardrobe.ResolvePresetId(n"TXEX.NUDE");
  if ArrayRemove(names, nude) {
    this.TXEX_AppendChoice(actions, player, 4, wardrobe.GetPhysicalWardrobeTitle(nude), nude, 0);
  }
  if this.txexQuickPage * 6 >= ArraySize(names) {
    this.txexQuickPage = 0;
  }
  let index = this.txexQuickPage * 6;
  let stop = index + 6;
  while index < stop && index < ArraySize(names) {
    let preset = names[index];
    this.TXEX_AppendChoice(actions, player, 4, wardrobe.GetPhysicalWardrobeTitle(preset), preset, 0);
    index += 1;
  }
  if this.txexQuickPage > 0 {
    this.TXEX_AppendChoice(actions, player, 5, "Previous outfits", n"", this.txexQuickPage - 1);
  }
  if index < ArraySize(names) {
    this.TXEX_AppendChoice(actions, player, 5, "More outfits", n"", this.txexQuickPage + 1);
  }
  return true;
}

@addMethod(WardrobeControllerPS)
public func OnTXEX_ApartmentAction(event: ref<TXEX_ApartmentAction>) -> EntityNotificationType {
  let game = this.GetGameInstance();
  let player = GetPlayer(game);
  let id = PersistentID.ExtractEntityID(this.GetID());
  let devices = ApartmentDevices.Get(game);
  if !IsDefined(player) || !IsDefined(devices) || event.GetExecutor() != player || player.IsDead() || player.IsInCombat() {
    return EntityNotificationType.DoNotNotifyEntity;
  }
  if devices.IsApartmentWardrobe(id) {
    if event.kind == 4 {
      devices.EquipQuickPreset(event.preset);
    } else {
      if event.kind == 5 {
        this.txexQuickPage = event.page;
      }
    }
  }
  this.UseNotifier(event);
  return EntityNotificationType.DoNotNotifyEntity;
}
