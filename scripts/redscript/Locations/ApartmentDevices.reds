module TransmogEX.Locations

import EquipmentEx.OutfitSystem
import TransmogEX.Diagnostics.Info
import TransmogEX.Wardrobe.{PresetInfo, WardrobeSystem}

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
    let icon = TweakDBInterface.GetChoiceCaptionIconPartRecord(ApartmentDevices.OutfitIcon());
    if IsDefined(icon) {
      InteractionChoiceCaption.AddPartFromRecord(this.interactionChoice.captionParts, icon);
    }
  }
}

private class ApartmentWorkspotInstaller extends ScriptableService {
  private cb func OnLoad() {
    let callbacks = GameInstance.GetCallbackSystem();
    callbacks.RegisterCallback(n"Entity/Assemble", this, n"OnAssemble");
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

  private cb func OnAssemble(event: ref<EntityLifecycleEvent>) {
    let entity = event.GetEntity();
    if IsDefined(entity) && ApartmentDevices.IsSeat(entity.GetEntityID()) {
      ApartmentDevices.InstallSeat(entity);
    }
  }
}

private class ApartmentFlushTarget {
  public let toilet: wref<Toilet>;
  public let apartment: CName;
  public let interaction: wref<InteractionComponent>;
  public let suspended: Bool;
}

public class ApartmentDevices extends ScriptableSystem {
  private let selectedDevice: EntityID;
  private let seatedPlayer: wref<PlayerPuppet>;
  private let sitConfirmed: Bool;
  private let exitRequested: Bool;
  private let toiletsEnabled: Bool;
  private let fixtures: array<ref<LocationInfo>>;
  private let handles: array<EntityID>;
  private let refreshFixtures: Bool;
  private let focused: ref<LocationInfo>;
  private let rackRows: array<CName>;
  private let hub: ListChoiceHubData;
  private let cursor: Int32;
  private let rackOffset: Int32;
  private let promptPlayer: wref<PlayerPuppet>;
  private let seatStarted: Bool;
  private let seatGroup: CName;
  private let seatReturnPosition: Vector4;
  private let seatReturnRotation: EulerAngles;
  private let seatFloor: Float;
  private let seatRecovered: Bool;
  private let seatTraceNext: Float;
  private let seatTraceSamples: Int32;
  private let seatApproach: Vector4;
  private let seatFacing: Quaternion;
  private let seatAlignmentReady: Bool;
  private let seatApproachIssued: Bool;
  private let seatTurnIssued: Bool;
  private let seatAlignmentUntil: Float;
  private let seatPoseRequested: Bool;
  private let seatRoot: Vector4;
  private let seatReturnedToStanding: Bool;
  private let nativePromptVisible: Bool;
  private let promptRendered: Bool;
  private let cachedQuickPresets: array<CName>;
  private let quickRevision: Int32;
  private let quickReady: Bool;
  private let flushTargets: array<ref<ApartmentFlushTarget>>;

  public static func OutfitIcon() -> TweakDBID {
    let clothing = t"ChoiceCaptionParts.ClothesIcon";
    return IsDefined(TweakDBInterface.GetChoiceCaptionIconPartRecord(clothing))
      ? clothing : t"ChoiceCaptionParts.UseIcon";
  }

  public static func ToiletIcon() -> TweakDBID {
    let toilet = t"ChoiceCaptionParts.ToiletIcon";
    return IsDefined(TweakDBInterface.GetChoiceCaptionIconPartRecord(toilet))
      ? toilet : t"ChoiceCaptionParts.UseIcon";
  }

  public static func Get(game: GameInstance) -> ref<ApartmentDevices> =
    GameInstance.GetScriptableSystemsContainer(game).Get(n"TransmogEX.Locations.ApartmentDevices") as ApartmentDevices;

  public static func SeatResource() -> ResRef {
    let playerBench = r"base\\workspots\\quest\\main_quests\\part1\\q103\\q103_03_rogue\\q103__player__sit_bench_lean_back__sit_around__01.workspot";
    return GameInstance.GetResourceDepot().ResourceExists(playerBench) ? playerBench
      : r"base\\workspots\\common\\bench\\generic__sit_bench_lean_back__sit_around__01.workspot";
  }

  public static func InstallSeat(entity: ref<Entity>) {
    if !IsDefined(entity.FindComponentByName(n"TXEX_Seat")) {
      let seat = new WorkspotResourceComponent();
      seat.name = n"TXEX_Seat";
      seat.workspotResource = ResourceAsyncRef.FromPath(ApartmentDevices.SeatResource());
      entity.AddComponent(seat);
    }
  }

  public static func IsSeat(id: EntityID) -> Bool {
    let entities = GameInstance.GetDynamicEntitySystem();
    return IsDefined(entities) && entities.IsTagged(id, n"TXEX_BenchSeat");
  }

  public func InvalidateBathroomFixtures() {
    this.refreshFixtures = true;
  }

  public func QuickPresets() -> array<CName> {
    let names: array<CName>;
    let game = this.GetGameInstance();
    let wardrobe = WardrobeSystem.Get(game);
    let system = OutfitSystem.GetInstance(game);
    if !IsDefined(wardrobe) || !wardrobe.IsReady() || wardrobe.IsPresetUninstallPrepared()
      || !IsDefined(system) || system.IsBlocked() {
      return names;
    }
    let revision = wardrobe.GetPresetRevision();
    if this.quickReady && this.quickRevision == revision {
      return this.cachedQuickPresets;
    }
    let nude = wardrobe.ResolvePresetId(n"TXEX.NUDE");
    if system.HasOutfit(nude) && wardrobe.GetPresetInfo(nude).isLocked {
      ArrayPush(names, nude);
    }
    for id in system.GetOutfits() {
      if NotEquals(id, nude) && wardrobe.GetPresetInfo(id).showInPhysicalWardrobes {
        ArrayPush(names, id);
      }
    }
    this.cachedQuickPresets = names;
    this.quickRevision = revision;
    this.quickReady = true;
    return names;
  }

  private static func SeatMarker() -> ResRef =
    r"base\\quest\\side_quests\\sq027\\entities\\sq027_empty_lookat.ent";

  private static func SeatTag(apartment: CName) -> CName =
    StringToName("TXEX_Bench_" + NameToString(apartment));

  public func EnsureNearby(player: ref<PlayerPuppet>) {
    let game = this.GetGameInstance();
    let entities = GameInstance.GetDynamicEntitySystem();
    let locations = LocationSystem.Get(game);
    if !IsDefined(locations) || !IsDefined(entities) || !entities.IsReady() || !IsDefined(player) {
      return;
    }
    this.toiletsEnabled = GameInstance.GetResourceDepot().ResourceExists(ApartmentDevices.SeatResource())
      && GameInstance.GetResourceDepot().ResourceExists(ApartmentDevices.SeatMarker());
    if this.refreshFixtures && !this.HasPendingSeat() {
      this.ClearMarkers();
      ArrayClear(this.fixtures);
      this.refreshFixtures = false;
    }
    if ArraySize(this.fixtures) == 0 {
      let apartments = [n"H10", n"Northside", n"Japantown", n"Glen", n"CorpoPlaza"];
      for apartment in apartments {
        for fixture in locations.ListLocations(n"TXEX", apartment) {
          ArrayPush(this.fixtures, fixture);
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
    }
    let position = player.GetWorldPosition();
    if this.toiletsEnabled {
      for fixture in this.fixtures {
        if fixture.kind == 3 && Vector4.Distance(position, fixture.position) < 15.0 {
          this.EnsureSeatMarker(entities, fixture);
        }
      }
    }
    this.TryStartSeat();
    this.SuspendNativeFlushPrompts();
    this.UpdatePrompt(player, presets);
    let nativeVisible = this.NativePromptActive();
    if NotEquals(nativeVisible, this.nativePromptVisible) {
      this.nativePromptVisible = nativeVisible;
      this.RefreshPrompt();
    }
    this.RecoverPromptFocus();
  }

  private func EnsureSeatMarker(entities: ref<DynamicEntitySystem>, fixture: ref<LocationInfo>) {
    let tag = ApartmentDevices.SeatTag(fixture.group);
    if entities.IsPopulated(tag) {
      let marker = entities.GetEntity(entities.GetTaggedID(tag)) as GameObject;
      if IsDefined(marker) && !IsDefined(marker.FindComponentByName(n"TXEX_Seat")) {
        ApartmentDevices.InstallSeat(marker);
      }
      return;
    }
    let spec = new DynamicEntitySpec();
    spec.templatePath = ApartmentDevices.SeatMarker();
    let floor: Vector4;
    let approach = fixture.animation.position + Quaternion.GetForward(fixture.animation.orientation) * 0.60;
    approach.Z = fixture.position.Z + 0.40;
    approach.W = 1.0;
    if !this.FindSeatFloor(approach, 0.80, floor) {
      return;
    }
    let root = fixture.animation.position;
    // Workspot coordinates place V's root. The seated clip supplies the height over the floor.
    root.Z = ClampF(root.Z, floor.Z, floor.Z + 0.10);
    spec.position = root;
    spec.orientation = fixture.animation.orientation;
    spec.tags = [tag, n"TXEX_BenchSeat"];
    spec.alwaysSpawned = true;
    spec.active = true;
    let id = entities.CreateEntity(spec);
    if EntityID.IsDefined(id) {
      ArrayPush(this.handles, id);
    }
  }

  private func FindSeatFloor(position: Vector4, distance: Float, out floor: Vector4) -> Bool {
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
    for target in this.flushTargets {
      if target.toilet == toilet {
        return target.suspended;
      }
    }
    return false;
  }

  private func SuspendNativeFlushPrompts() {
    for target in this.flushTargets {
      if IsDefined(target.interaction) && !target.suspended {
        target.interaction.Toggle(false);
        target.suspended = true;
        Info("Toilet", NameToString(target.apartment) + " stock prompt suspended");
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

  public func RenderPrompt(data: DialogChoiceHubs) -> DialogChoiceHubs {
    this.promptRendered = IsDefined(this.focused) && ArraySize(data.choiceHubs) == 0 && !this.NativePromptActive()
      && ArraySize(this.hub.choices) > 0;
    if this.promptRendered {
      let hub = this.hub;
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
      && IsDefined(this.focused);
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
    if !IsDefined(this.focused) || ArraySize(this.hub.choices) == 0 || this.NativePromptActive() {
      return;
    }
    let board = this.Board();
    if !IsDefined(board) {
      return;
    }
    let defs = GetAllBlackboardDefs().UIInteractions;
    let raw = FromVariant<DialogChoiceHubs>(board.GetVariant(defs.DialogChoiceHubs));
    if ArraySize(raw.choiceHubs) == 0
      && (board.GetInt(defs.ActiveChoiceHubID) != this.hub.id || board.GetInt(defs.SelectedIndex) != this.cursor) {
      this.RefreshPrompt();
    }
  }

  public func OwnsPromptSelection() -> Bool {
    if !this.promptRendered || !IsDefined(this.focused) || this.NativePromptActive() {
      return false;
    }
    let board = this.Board();
    if !IsDefined(board) {
      return false;
    }
    let defs = GetAllBlackboardDefs().UIInteractions;
    let raw = FromVariant<DialogChoiceHubs>(board.GetVariant(defs.DialogChoiceHubs));
    return ArraySize(raw.choiceHubs) == 0;
  }

  public func SelectedPromptIndex() -> Int32 = this.cursor;
  public func FocusedPromptID() -> Int32 = this.hub.id;

  private func FindPrompt(player: ref<PlayerPuppet>, hasPresets: Bool) -> ref<LocationInfo> {
    if player.IsDead() || player.IsInCombat() || this.HasPendingSeat()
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
      if fixture.kind == 4 && hasPresets || fixture.kind == 3 && this.CanOfferSeat() {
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

  private func UpdatePrompt(player: ref<PlayerPuppet>, presets: array<CName>) {
    let next = this.FindPrompt(player, ArraySize(presets) > 0);
    if next != this.focused {
      this.focused = next;
      this.cursor = 0;
      this.rackOffset = 0;
      this.BuildPrompt(presets);
    } else {
      if IsDefined(next) {
        this.BuildPrompt(presets);
      }
    }
  }

  private func BuildPrompt(presets: array<CName>) {
    let last = this.hub.choices;
    ArrayClear(this.hub.choices);
    ArrayClear(this.rackRows);
    if IsDefined(this.focused) {
      this.rackOffset = this.rackOffset < ArraySize(presets) ? this.rackOffset : 0;
      this.hub.id = -72031;
      this.hub.activityState = EVisualizerActivityState.Active;
      if this.focused.kind == 3 {
        this.hub.title = "Toilet";
        this.AddPromptRow("Use toilet", ApartmentDevices.ToiletIcon());
        if IsDefined(this.FindFlushTarget(this.focused.group)) {
          this.AddPromptRow("Flush", t"ChoiceCaptionParts.UseIcon");
        }
      } else {
        this.hub.title = "Towel Rack";
        let wardrobe = WardrobeSystem.Get(this.GetGameInstance());
        let nude = wardrobe.ResolvePresetId(n"TXEX.NUDE");
        let i = 0;
        for id in presets {
          if i >= this.rackOffset && ArraySize(this.rackRows) < 6 {
            this.AddPromptRow(Equals(id, nude) ? "Get naked" : wardrobe.GetPresetInfo(id).displayName, ApartmentDevices.OutfitIcon());
            ArrayPush(this.rackRows, id);
          }
          i += 1;
        }
        if this.rackOffset > 0 {
          this.AddPromptRow("Previous outfits", ApartmentDevices.OutfitIcon());
          ArrayPush(this.rackRows, n"TXEX.PreviousRackPage");
        }
        if this.rackOffset + 6 < ArraySize(presets) {
          this.AddPromptRow("More outfits", ApartmentDevices.OutfitIcon());
          ArrayPush(this.rackRows, n"TXEX.NextRackPage");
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

  private func AddPromptRow(label: String, icon: TweakDBID) {
    let choice: ListChoiceData;
    choice.localizedName = label;
    choice.inputActionName = n"None";
    let record = TweakDBInterface.GetChoiceCaptionIconPartRecord(icon);
    if IsDefined(record) {
      InteractionChoiceCaption.AddPartFromRecord(choice.captionParts, record);
    }
    ChoiceTypeWrapper.SetType(choice.type, gameinteractionsChoiceType.Blueline);
    ArrayPush(this.hub.choices, choice);
  }

  public func IsApartmentWardrobe(id: EntityID) -> Bool {
    let entity = GameInstance.FindEntityByID(this.GetGameInstance(), id) as Wardrobe;
    if !IsDefined(entity) {
      return false;
    }
    for fixture in this.fixtures {
      if fixture.kind == 1 && Vector4.Distance(entity.GetWorldPosition(), fixture.position) < 0.75 {
        return true;
      }
    }
    return false;
  }

  public func EquipQuickPreset(id: CName) -> Bool {
    let wardrobe = WardrobeSystem.Get(this.GetGameInstance());
    return IsDefined(wardrobe) && !wardrobe.IsDirectWardrobeBusy() && ArrayContains(this.QuickPresets(), id)
      && OutfitSystem.GetInstance(this.GetGameInstance()).LoadOutfit(id);
  }

  public func CanOfferSeat() -> Bool = !this.HasPendingSeat();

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
    if !this.FindSeatFloor(standing, 0.40, floor) {
      Info("Toilet", NameToString(apartment) + " seat selection declined because V has no floor beneath them");
      return;
    }
    this.seatGroup = apartment;
    this.seatedPlayer = player;
    this.seatReturnPosition = standing;
    this.seatReturnPosition.Z = floor.Z + 0.08;
    this.seatReturnRotation = Quaternion.ToEulerAngles(player.GetWorldOrientation());
    this.seatRecovered = false;
    this.seatAlignmentReady = false;
    this.seatApproachIssued = false;
    this.seatTurnIssued = false;
    this.seatAlignmentUntil = 0.0;
    this.seatPoseRequested = false;
    this.seatReturnedToStanding = false;
    this.sitConfirmed = false;
    this.exitRequested = false;
    this.focused = null;
    this.BuildPrompt(this.QuickPresets());
    player.RegisterInputListener(this, n"TXEX_LeaveToilet");
    Info("Toilet", NameToString(apartment) + " seat requested");
    this.TryStartSeat();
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
      this.exitRequested = true;
      this.ClearSeat();
      return;
    }
    if !this.seatAlignmentReady && !this.PrepareSeatApproach(device) {
      Info("Toilet", NameToString(this.seatGroup) + " approach blocked or not grounded");
      this.exitRequested = true;
      this.ClearSeat();
      return;
    }
    if this.SeatAlignmentMoving() || !this.IsAtSeatApproach(this.seatedPlayer.GetWorldPosition())
      || !this.IsFacingAwayFromBowl(this.seatedPlayer) {
      return;
    }
    this.selectedDevice = id;
    this.seatStarted = true;
    this.seatRoot = root;
    this.seatFloor = root.Z;
    this.seatTraceNext = 0.0;
    this.seatTraceSamples = 8;
    let fixture = LocationSystem.Get(game).GetApartmentLocation(this.seatGroup, n"Toilet");
    let calibratedZ = fixture.animation.position.Z;
    Info("Toilet", NameToString(this.seatGroup) + s" bench playback requested at (\(root.X), \(root.Y), \(root.Z)), calibrated Z \(calibratedZ)");
    GameInstance.GetTeleportationFacility(game).Teleport(this.seatedPlayer, root, Quaternion.ToEulerAngles(this.seatFacing));
    spots.PlayInDeviceSimple(device, this.seatedPlayer, true, n"TXEX_Seat", n"TXEX_Seat", n"", 0.0,
      WorkspotSlidingBehaviour.DontPlayAtResourcePosition);
  }

  private func PrepareSeatApproach(device: ref<GameObject>) -> Bool {
    let root = device.GetWorldPosition();
    let facing = device.GetWorldOrientation();
    let up = new Vector4(0.0, 0.0, 0.40, 0.0);
    let spatial = GameInstance.GetSpatialQueriesSystem(this.GetGameInstance());
    let forward = Quaternion.GetForward(facing);
    for offset in [0.72, 0.90, 1.05] {
      let approach = root + forward * offset;
      approach.W = 1.0;
      let floor: Vector4;
      let trace: TraceResult;
      if this.FindSeatFloor(approach, 0.55, floor) && AbsF(floor.Z - (this.seatReturnPosition.Z - 0.08)) <= 0.16 {
        if Vector4.Distance(this.seatReturnPosition, floor) <= 0.25
          || !spatial.SyncRaycastByCollisionGroup(this.seatReturnPosition + up, floor + up, n"Static", trace, true, false) {
          this.seatApproach = floor;
          this.seatFacing = facing;
          this.seatAlignmentReady = true;
          return true;
        }
      }
    }
    return false;
  }

  private func SeatAlignmentMoving() -> Bool =
    EngineTime.ToFloat(GameInstance.GetSimTime(this.GetGameInstance())) < this.seatAlignmentUntil;

  private func IsAtSeatApproach(position: Vector4) -> Bool {
    let offset = position - this.seatApproach;
    // Capsule collision can stop V short of the exact point. Check the floor and approach separately.
    return offset.X * offset.X + offset.Y * offset.Y <= 0.35 * 0.35 && AbsF(offset.Z) <= 0.40;
  }

  private func IsFacingAwayFromBowl(player: ref<GameObject>) -> Bool {
    let forward = Quaternion.GetForward(player.GetWorldOrientation());
    let facing = Quaternion.GetForward(this.seatFacing);
    return forward.X * facing.X + forward.Y * facing.Y >= 0.90;
  }

  public func ApplySeatAlignment(player: ref<GameObject>, context: ref<StateContext>) {
    if !this.seatAlignmentReady || this.seatStarted || this.exitRequested || !IsDefined(this.seatedPlayer)
      || player != this.seatedPlayer || this.SeatAlignmentMoving()
      || IsDefined(context.GetTemporaryScriptableParameter(n"adjustTransform")) {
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
      Info("Toilet", "approaching the standing point");
    } else {
      if this.seatTurnIssued {
        return;
      }
      request.SetPosition(new Vector4(0.0, 0.0, 0.0, 0.0));
      request.SetSlideDuration(-1.0);
      request.SetRotation(this.seatFacing);
      request.SetRotationDuration(0.40);
      this.seatTurnIssued = true;
      this.seatAlignmentUntil = now + 0.40;
      Info("Toilet", "turning to face away from the bowl");
    }
    context.SetTemporaryScriptableParameter(n"adjustTransform", request, true);
  }

  public func HasPendingSeat() -> Bool = IsNameValid(this.seatGroup);

  public func CurrentSeatApartment() -> CName = this.seatGroup;

  public func ConfirmSeat() -> Bool {
    if !IsDefined(this.seatedPlayer) || !this.seatStarted || this.seatRecovered
      || !IsDefined(GameInstance.GetDynamicEntitySystem().GetEntity(this.selectedDevice)) {
      return false;
    }
    let spots = GameInstance.GetWorkspotSystem(this.GetGameInstance());
    if spots.IsActorInWorkspot(this.seatedPlayer) && !this.exitRequested {
      if !this.seatPoseRequested {
        spots.SendJumpToAnimEnt(this.seatedPlayer, n"sit_bench_lean180__2h_on_lap__01", false);
        this.seatPoseRequested = true;
        return false;
      }
      let offset = this.seatedPlayer.GetWorldPosition() - this.seatRoot;
      if !this.sitConfirmed && offset.X * offset.X + offset.Y * offset.Y <= 0.30 * 0.30 {
        this.sitConfirmed = true;
        Info("Toilet", NameToString(this.seatGroup) + " seated within the calibrated anchor");
      }
      return this.sitConfirmed;
    }
    return false;
  }

  public func CheckSeatPosition() {
    if (!this.seatStarted && !this.seatAlignmentReady) || this.seatRecovered
      || !IsDefined(this.seatedPlayer) || this.seatedPlayer.IsDead() {
      return;
    }
    let position = this.seatedPlayer.GetWorldPosition();
    let game = this.GetGameInstance();
    let spots = GameInstance.GetWorkspotSystem(game);
    if this.seatStarted && this.sitConfirmed && !this.seatReturnedToStanding && !spots.IsActorInWorkspot(this.seatedPlayer) {
      this.ReturnToSeatStandingPoint();
      return;
    }
    let now = EngineTime.ToFloat(GameInstance.GetSimTime(game));
    if this.seatTraceSamples > 0 && now >= this.seatTraceNext {
      let active = spots.IsActorInWorkspot(this.seatedPlayer);
      this.seatTraceSamples -= 1;
      this.seatTraceNext = now + 0.35;
      Info("Toilet", s"V position (\(position.X), \(position.Y), \(position.Z)), bench root Z \(this.seatFloor), workspot active \(active)");
    }
    let expectedFloor = this.seatStarted ? this.seatFloor : this.seatApproach.Z;
    if position.Z >= expectedFloor - 0.30 && Vector4.Distance(position, this.seatReturnPosition) <= 4.0 {
      return;
    }
    this.seatRecovered = true;
    this.sitConfirmed = false;
    this.exitRequested = true;
    if this.seatStarted {
      spots.StopInDevice(this.seatedPlayer);
    }
    GameInstance.GetTeleportationFacility(game).Teleport(this.seatedPlayer, this.seatReturnPosition, this.seatReturnRotation);
    Info("Toilet", s"workspot left the bathroom bounds at (\(position.X), \(position.Y), \(position.Z)); returned V to the approach point");
  }

  private func ReturnToSeatStandingPoint() {
    let standing = this.seatApproach;
    standing.Z += 0.08;
    GameInstance.GetTeleportationFacility(this.GetGameInstance()).Teleport(this.seatedPlayer, standing, Quaternion.ToEulerAngles(this.seatFacing));
    this.seatReturnedToStanding = true;
  }

  public func SeatWorkspotActive() -> Bool =
    IsDefined(this.seatedPlayer) && !this.seatRecovered
      && GameInstance.GetWorkspotSystem(this.GetGameInstance()).IsActorInWorkspot(this.seatedPlayer);

  public func SeatAttemptRecovered() -> Bool = this.seatRecovered;

  public func CompletedSeat() -> Bool = this.sitConfirmed && this.exitRequested;

  protected cb func OnAction(action: ListenerAction, consumer: ListenerActionConsumer) -> Bool {
    let name = ListenerAction.GetName(action);
    let type = ListenerAction.GetType(action);
    if IsDefined(this.seatedPlayer) && Equals(name, n"TXEX_LeaveToilet") && Equals(type, gameinputActionType.BUTTON_RELEASED) {
      this.exitRequested = true;
      if this.seatStarted && !this.seatRecovered {
        GameInstance.GetWorkspotSystem(this.GetGameInstance()).StopInDevice(this.seatedPlayer);
      } else {
        this.ClearSeat();
      }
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
        this.cursor = (this.cursor + count + (Equals(name, n"ChoiceScrollDown") ? 1 : -1)) % count;
        this.RefreshPrompt();
        ListenerActionConsumer.Consume(consumer);
        return true;
      }
    }
    if NotEquals(name, n"ChoiceApply") || NotEquals(type, gameinputActionType.BUTTON_PRESSED)
      || this.FindPrompt(this.promptPlayer, ArraySize(this.rackRows) > 0) != this.focused {
      return false;
    }
    if this.focused.kind == 3 {
      if this.cursor == 0 {
        this.StartToilet(this.promptPlayer, this.focused.group);
      } else {
        let target = this.FindFlushTarget(this.focused.group);
        if IsDefined(target) && this.cursor == 1 {
          let state = target.toilet.GetDevicePS();
          if IsDefined(state) {
            state.TXEX_QueueFlush(this.promptPlayer);
          }
        }
      }
    } else {
      if this.cursor < ArraySize(this.rackRows) {
        let id = this.rackRows[this.cursor];
        if Equals(id, n"TXEX.NextRackPage") || Equals(id, n"TXEX.PreviousRackPage") {
          this.rackOffset += Equals(id, n"TXEX.NextRackPage") ? 6 : -6;
          this.BuildPrompt(this.QuickPresets());
        } else {
          this.EquipQuickPreset(id);
        }
      }
    }
    ListenerActionConsumer.Consume(consumer);
    return true;
  }

  public func ClearSeat(opt leavePlayerInPlace: Bool) {
    if this.HasPendingSeat() && !this.sitConfirmed && !this.exitRequested {
      let reason = this.seatStarted ? "workspot did not start" : "bench marker unavailable";
      if this.seatAlignmentReady && !this.seatStarted && IsDefined(this.seatedPlayer) {
        let position = this.seatedPlayer.GetWorldPosition();
        let remaining = this.seatApproach - position;
        reason = this.IsAtSeatApproach(position) ? "turn did not finish"
          : s"approach stopped with offset (\(remaining.X), \(remaining.Y), \(remaining.Z))";
      }
      Info("Toilet", NameToString(this.seatGroup) + " " + reason);
    }
    if IsDefined(this.seatedPlayer) {
      if this.seatStarted && !this.seatRecovered && (!this.sitConfirmed || this.SeatWorkspotActive()) {
        GameInstance.GetWorkspotSystem(this.GetGameInstance()).StopInDevice(this.seatedPlayer);
      }
      if !leavePlayerInPlace && this.seatStarted && !this.seatRecovered && !this.seatReturnedToStanding && !this.seatedPlayer.IsDead() {
        this.ReturnToSeatStandingPoint();
      }
      this.seatedPlayer.UnregisterInputListener(this);
      if this.seatedPlayer == this.promptPlayer {
        this.promptPlayer.RegisterInputListener(this, n"ChoiceApply");
        this.promptPlayer.RegisterInputListener(this, n"ChoiceScrollDown");
        this.promptPlayer.RegisterInputListener(this, n"ChoiceScrollUp");
      }
    }
    this.seatStarted = false;
    this.seatRecovered = false;
    this.seatAlignmentReady = false;
    this.seatGroup = n"";
    this.seatedPlayer = null;
    this.sitConfirmed = false;
    this.exitRequested = false;
  }

  public func Reset() {
    this.ClearSeat(true);
    if IsDefined(this.promptPlayer) {
      this.promptPlayer.UnregisterInputListener(this);
    }
    this.promptPlayer = null;
    this.focused = null;
    this.BuildPrompt(this.rackRows);
    this.ClearMarkers();
    this.RestoreNativeFlushPrompts();
    this.nativePromptVisible = false;
    this.promptRendered = false;
    this.quickReady = false;
    ArrayClear(this.cachedQuickPresets);
    ArrayClear(this.fixtures);
    this.toiletsEnabled = false;
    let choices = ApartmentWardrobeChoices.Get();
    if IsDefined(choices) {
      choices.Clear(this.GetGameInstance());
    }
  }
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
public func TXEX_QueueFlush(player: ref<PlayerPuppet>) {
  if this.m_isFlushing || !IsDefined(player) {
    return;
  }
  let action = this.ActionFlush();
  action.SetExecutor(player);
  GameInstance.GetPersistencySystem(this.GetGameInstance()).QueuePSEvent(this.GetID(), this.GetClassName(), action);
  Info("Toilet", "vanilla flush action queued");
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
    this.TXEX_AppendChoice(actions, player, 4, "Get naked", nude, 0);
  }
  if this.txexQuickPage * 6 >= ArraySize(names) {
    this.txexQuickPage = 0;
  }
  let index = this.txexQuickPage * 6;
  let stop = index + 6;
  while index < stop && index < ArraySize(names) {
    let preset = names[index];
    this.TXEX_AppendChoice(actions, player, 4, wardrobe.GetPresetInfo(preset).displayName, preset, 0);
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
