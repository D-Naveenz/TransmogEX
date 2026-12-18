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
  private let seatTraceNext: Float;
  private let seatTraceSamples: Int32;
  private let seatApproach: Vector4;
  private let seatFacing: Quaternion;
  private let seatEntryFacing: Quaternion;
  private let seatEntryUsable: Bool;
  private let seatExitTarget: Vector4;
  private let seatExitSettleAt: Float;
  private let seatExitSlideIssued: Bool;
  private let seatAlignmentReady: Bool;
  private let seatApproachIssued: Bool;
  private let seatTurnIssued: Bool;
  private let seatAlignmentUntil: Float;
  private let seatFallback: Bool;
  private let seatCompleted: Bool;
  private let seatRequestedAt: Float;
  private let seatPhaseAt: Float;
  private let seatStableAt: Float;
  private let seatEntryStopping: Bool;
  private let seatOwnedWorkspot: Bool;
  private let seatCamera: ref<ToiletCamera>;
  private let seatCameraPending: Bool;
  private let bathroomShot: ref<BathroomShot>;
  private let shotPlayer: wref<PlayerPuppet>;
  private let shotForToilet: Bool;
  private let seatRoot: Vector4;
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
    r"transmogex\\bathroom\\seat.ent";

  private static func SeatTag(apartment: CName) -> CName =
    StringToName("TXEX_Bench_" + NameToString(apartment));

  public func EnsureNearby(player: ref<PlayerPuppet>) {
    let game = this.GetGameInstance();
    let entities = GameInstance.GetDynamicEntitySystem();
    let locations = LocationSystem.Get(game);
    if !IsDefined(locations) || !IsDefined(entities) || !entities.IsReady() || !IsDefined(player) {
      return;
    }
    this.toiletsEnabled = GameInstance.GetResourceDepot().ResourceExists(ApartmentDevices.SeatMarker());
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
    if this.toiletsEnabled {
      this.SuspendNativeFlushPrompts();
    } else {
      this.RestoreNativeFlushPrompts();
    }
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
    root.Z = ClampF(root.Z - 0.38, floor.Z, floor.Z + 0.22);
    spec.position = root;
    spec.orientation = fixture.animation.orientation;
    spec.tags = [tag];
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

  private func ShowStandChoice() -> Bool = this.sitConfirmed && !this.exitRequested && IsDefined(this.seatedPlayer);

  public func RenderPrompt(data: DialogChoiceHubs) -> DialogChoiceHubs {
    let standing = this.ShowStandChoice();
    this.promptRendered = ArraySize(data.choiceHubs) == 0 && !this.NativePromptActive()
      && (standing || IsDefined(this.focused) && ArraySize(this.hub.choices) > 0);
    if this.promptRendered {
      let hub = this.hub;
      if standing {
        let stand: ListChoiceData;
        stand.localizedName = "Stand Up";
        ChoiceTypeWrapper.SetType(stand.type, gameinteractionsChoiceType.Blueline);
        hub.title = "Toilet";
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
      && (IsDefined(this.focused) || this.ShowStandChoice());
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
    if (!this.ShowStandChoice() && (!IsDefined(this.focused) || ArraySize(this.hub.choices) == 0)) || this.NativePromptActive() {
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
    if !this.promptRendered || (!this.ShowStandChoice() && !IsDefined(this.focused)) || this.NativePromptActive() {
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
    if !this.FindSeatFloor(standing, 0.40, floor) {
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
    this.seatFallback = false;
    this.seatCompleted = false;
    this.seatRequestedAt = this.SeatTime();
    this.seatPhaseAt = this.seatRequestedAt;
    this.seatStableAt = 0.0;
    this.seatEntryStopping = false;
    this.seatOwnedWorkspot = false;
    this.seatEntryUsable = false;
    this.seatExitSettleAt = 0.0;
    this.seatExitSlideIssued = false;
    this.seatCameraPending = false;
    this.seatRoot = fixture.animation.position;
    this.seatApproach = standing;
    this.sitConfirmed = false;
    this.exitRequested = false;
    this.focused = null;
    this.cursor = 0;
    this.BuildPrompt(this.QuickPresets());
    player.RegisterInputListener(this, n"TXEX_LeaveToilet");
    player.RegisterInputListener(this, n"back");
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
      Info("Toilet", NameToString(this.seatGroup) + " approach blocked or not grounded");
      this.ClearSeat();
      return;
    }
    let ready = !this.SeatAlignmentMoving() && this.IsAtSeatApproach(this.seatedPlayer.GetWorldPosition())
      && this.IsFacingEntry(this.seatedPlayer);
    if this.seatCameraPending || (!ready && this.SeatTime() - this.seatPhaseAt < 3.5) {
      return;
    }
    this.selectedDevice = id;
    this.seatRoot = root;
    this.seatFloor = this.seatApproach.Z;
    this.PlaySeat(device, !ready || !this.seatEntryUsable);
  }

  private func SeatTime() -> Float = EngineTime.ToFloat(GameInstance.GetSimTime(this.GetGameInstance()));

  private func TraceSeat(step: String) {
    let position = this.seatedPlayer.GetWorldPosition();
    let facing = Quaternion.GetForward(this.seatedPlayer.GetWorldOrientation());
    let elapsed = this.SeatTime() - this.seatRequestedAt;
    let root = this.seatRoot;
    let approach = this.seatApproach;
    Info("Toilet", NameToString(this.seatGroup)
      + s" +\(elapsed)s \(step); V (\(position.X), \(position.Y), \(position.Z)), heading (\(facing.X), \(facing.Y)), approach (\(approach.X), \(approach.Y), \(approach.Z)), root (\(root.X), \(root.Y), \(root.Z))");
  }

  private func PlaySeat(device: ref<GameObject>, fallback: Bool) {
    let component = fallback ? n"TXEX_SeatIdle" : n"TXEX_Seat";
    if !IsDefined(device.FindComponentByName(component)) {
      this.ClearSeat();
      return;
    }
    this.seatFallback = fallback;
    this.seatStarted = true;
    this.seatOwnedWorkspot = false;
    this.seatPhaseAt = this.SeatTime();
    this.seatStableAt = 0.0;
    this.seatTraceNext = this.seatPhaseAt;
    this.seatTraceSamples = 5;
    this.TraceSeat(fallback ? "binding seated fallback" : "binding bench entry");
    let placement = fallback ? WorkspotSlidingBehaviour.PlayAtResourcePosition
      : WorkspotSlidingBehaviour.DontPlayAtResourcePosition;
    GameInstance.GetWorkspotSystem(this.GetGameInstance()).PlayInDeviceSimple(
      device, this.seatedPlayer, true, component, component, n"", 0.0, placement);
  }

  private func PrepareSeatApproach(device: ref<GameObject>) -> Bool {
    let root = device.GetWorldPosition();
    let facing = device.GetWorldOrientation();
    let up = new Vector4(0.0, 0.0, 0.40, 0.0);
    let spatial = GameInstance.GetSpatialQueriesSystem(this.GetGameInstance());
    let forward = Quaternion.GetForward(facing);
    // Invert the turn-and-sit clip's extracted end transform: -157.67 degrees
    // of yaw and (-0.059, 0.542) metres in its starting frame.
    let entryForward = forward * -0.925 - Quaternion.GetRight(facing) * 0.380;
    let entryFacing = Quaternion.BuildFromDirectionVector(entryForward, Vector4.UP());
    let entryStart = root - Quaternion.Transform(entryFacing, new Vector4(-0.059, 0.542, 0.0, 0.0));
    let candidates = [entryStart + forward * 0.15, entryStart, root + forward * 0.72, root + forward * 0.90, root + forward * 1.05];
    let index = 0;
    for approach in candidates {
      approach.W = 1.0;
      let floor: Vector4;
      let trace: TraceResult;
      if this.FindSeatFloor(approach, 0.55, floor) && AbsF(floor.Z - (this.seatReturnPosition.Z - 0.08)) <= 0.16 {
        if Vector4.Distance(this.seatReturnPosition, floor) <= 0.25
          || !spatial.SyncRaycastByCollisionGroup(this.seatReturnPosition + up, floor + up, n"Static", trace, true, false) {
          this.seatApproach = floor;
          this.seatFacing = facing;
          this.seatEntryFacing = entryFacing;
          this.seatEntryUsable = index < 2 || Vector4.Distance(approach, entryStart) <= 0.29;
          this.seatAlignmentReady = true;
          return true;
        }
      }
      index += 1;
    }
    return false;
  }

  private func SeatAlignmentMoving() -> Bool =
    EngineTime.ToFloat(GameInstance.GetSimTime(this.GetGameInstance())) < this.seatAlignmentUntil;

  private func IsAtSeatApproach(position: Vector4) -> Bool {
    let offset = position - this.seatApproach;
    // Capsule collision can stop V short of the exact point. Check the floor and approach separately.
    let tolerance = this.seatEntryUsable ? 0.21 : 0.35;
    return offset.X * offset.X + offset.Y * offset.Y <= tolerance * tolerance && AbsF(offset.Z) <= 0.23;
  }

  private func SeatHeading(player: ref<GameObject>) -> Float {
    let forward = Quaternion.GetForward(player.GetWorldOrientation());
    let facing = Quaternion.GetForward(this.seatFacing);
    return forward.X * facing.X + forward.Y * facing.Y;
  }

  private func IsFacingEntry(player: ref<GameObject>) -> Bool =
    Vector4.Dot(player.GetWorldForward(), Quaternion.GetForward(this.seatEntryFacing)) >= 0.97;

  public func ApplySeatAlignment(player: ref<GameObject>, context: ref<StateContext>) {
    if !this.seatAlignmentReady || !IsDefined(this.seatedPlayer)
      || player != this.seatedPlayer || this.SeatAlignmentMoving()
      || IsDefined(context.GetTemporaryScriptableParameter(n"adjustTransform")) {
      return;
    }
    if this.seatExitSettleAt > 0.0 && !this.seatExitSlideIssued {
      let exitSlide = new AdjustTransformWithDurations();
      exitSlide.SetPosition(this.seatExitTarget);
      exitSlide.SetRotation(this.seatFacing);
      exitSlide.SetSlideDuration(0.35);
      exitSlide.SetRotationDuration(0.35);
      this.seatExitSlideIssued = true;
      context.SetTemporaryScriptableParameter(n"adjustTransform", exitSlide, true);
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
      if this.seatTurnIssued {
        return;
      }
      request.SetPosition(new Vector4(0.0, 0.0, 0.0, 0.0));
      request.SetSlideDuration(-1.0);
      request.SetRotation(this.seatEntryFacing);
      request.SetRotationDuration(0.40);
      this.seatTurnIssued = true;
      this.seatAlignmentUntil = now + 0.40;
      this.TraceSeat("aligning to the bench entry");
    }
    context.SetTemporaryScriptableParameter(n"adjustTransform", request, true);
  }

  public func HasPendingSeat() -> Bool = IsNameValid(this.seatGroup);

  public func SetToiletCameraPending(pending: Bool) {
    this.seatCameraPending = pending;
  }

  public func SetBathroomShot(player: ref<PlayerPuppet>, toilet: Bool) {
    this.shotPlayer = player;
    this.shotForToilet = toilet;
  }

  public func TickBathroomShot() -> Bool {
    let player = this.shotPlayer;
    if !IsDefined(player) || (this.shotForToilet && !this.HasPendingSeat()) {
      if IsDefined(this.bathroomShot) {
        this.bathroomShot.Update(null, false, new Vector4(0.0, 0.0, 0.0, 0.0), false);
        return this.bathroomShot.HasEntity();
      }
      return false;
    }
    if this.shotForToilet && !this.seatAlignmentReady {
      return true;
    }
    if !IsDefined(this.bathroomShot) {
      this.bathroomShot = new BathroomShot();
    }
    let forward = this.shotForToilet ? Quaternion.GetForward(this.seatFacing) : player.GetWorldForward();
    this.bathroomShot.Update(player, true, forward, this.shotForToilet && this.sitConfirmed && !this.exitRequested);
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
    if (!this.seatFallback && this.SeatTime() - this.seatPhaseAt < 3.65)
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
    this.seatCamera = new ToiletCamera();
    this.seatCamera.Open(this.seatedPlayer);
    this.TraceSeat("seated and stable");
    this.RefreshPrompt();
    return true;
  }

  public func CheckSeatPosition() {
    if !IsDefined(this.seatedPlayer) {
      return;
    }
    if this.seatedPlayer.IsDead() {
      this.ClearSeat(true);
      return;
    }
    let now = this.SeatTime();
    let age = now - this.seatPhaseAt;
    if !this.seatStarted {
      if age >= 5.0 {
        this.TraceSeat("workspot marker or approach unavailable");
        this.ClearSeat();
      }
      return;
    }
    let game = this.GetGameInstance();
    let spots = GameInstance.GetWorkspotSystem(game);
    let active = spots.IsActorInWorkspot(this.seatedPlayer);
    let position = this.seatedPlayer.GetWorldPosition();
    if position.Z < this.seatFloor - 0.30 || Vector4.Distance(position, this.seatReturnPosition) > 4.0 {
      this.TraceSeat("actor left bathroom bounds");
      this.ClearSeat();
      return;
    }
    if this.seatTraceSamples > 0 && now >= this.seatTraceNext {
      this.seatTraceSamples -= 1;
      this.seatTraceNext = now + 0.30;
      this.TraceSeat(s"workspot active \(active)");
    }
    if this.exitRequested || this.sitConfirmed {
      if this.exitRequested && active && age >= 4.8 && !this.seatEntryStopping {
        this.seatEntryStopping = true;
        this.TraceSeat("stand-up timed out; requesting fast exit");
        spots.SendFastExitSignal(this.seatedPlayer);
      }
      if !active || (this.exitRequested && age >= 5.8) {
        this.seatCompleted = this.sitConfirmed && this.exitRequested;
        if this.seatCompleted && !active && this.SettleSeatExit(position, now) {
          return;
        }
        this.TraceSeat(this.seatCompleted ? "stand-up ended" : "seated workspot interrupted");
        this.ClearSeat();
      }
      return;
    }
    if age < (this.seatFallback ? 2.0 : 4.8) {
      return;
    }
    if !this.seatFallback {
      if active {
        if age < 5.8 {
          if this.seatOwnedWorkspot && !this.seatEntryStopping {
            this.seatEntryStopping = true;
            spots.StopInDevice(this.seatedPlayer);
          }
          return;
        }
      } else {
        let marker = GameInstance.GetDynamicEntitySystem().GetEntity(this.selectedDevice) as GameObject;
        if IsDefined(marker) {
          this.TraceSeat("entry timed out; trying seated fallback");
          this.PlaySeat(marker, true);
          return;
        }
      }
    }
    this.TraceSeat("seat could not be confirmed");
    this.ClearSeat();
  }

  private func SettleSeatExit(position: Vector4, now: Float) -> Bool {
    if this.seatExitSettleAt > 0.0 {
      return now < this.seatExitSettleAt;
    }
    let forward = Quaternion.GetForward(this.seatFacing);
    let offset = position - this.seatRoot;
    let distance = Vector4.Dot(offset, forward);
    let side = AbsF(Vector4.Dot(offset, Quaternion.GetRight(this.seatFacing)));
    if distance >= 0.43 && side <= 0.12 && this.SeatHeading(this.seatedPlayer) >= 0.95 {
      return false;
    }
    let goal = this.seatRoot + forward * ClampF(distance, 0.50, 0.72);
    let floor: Vector4;
    let trace: TraceResult;
    let up = new Vector4(0.0, 0.0, 0.55, 0.0);
    let spatial = GameInstance.GetSpatialQueriesSystem(this.GetGameInstance());
    if !this.FindSeatFloor(goal, 0.40, floor) || AbsF(floor.Z - this.seatFloor) > 0.13
      || spatial.SyncRaycastByCollisionGroup(position + up, floor + up, n"Static", trace, true, false) {
      return false;
    }
    this.seatExitTarget = floor;
    this.seatExitSettleAt = now + 0.55;
    this.TraceSeat("settling onto centered exit point");
    return true;
  }

  private func ReturnToSeatStandingPoint() {
    let player = this.seatedPlayer;
    let standing = this.seatExitSettleAt > 0.0 ? this.seatExitTarget
      : this.seatRoot + Quaternion.GetForward(this.seatFacing) * 0.55;
    let floor: Vector4;
    if this.seatCompleted && this.FindSeatFloor(standing, 0.25, floor) && AbsF(floor.Z - this.seatFloor) <= 0.13 {
      let position = player.GetWorldPosition();
      let offset = position - this.seatRoot;
      if Vector4.Dot(offset, Quaternion.GetForward(this.seatFacing)) >= 0.40
        && AbsF(Vector4.Dot(offset, Quaternion.GetRight(this.seatFacing))) <= 0.16
        && AbsF(position.Z - floor.Z) <= 0.17 && this.SeatHeading(player) >= 0.90 {
        return;
      }
      standing = floor;
      standing.Z += 0.08;
      GameInstance.GetTeleportationFacility(this.GetGameInstance()).Teleport(player, standing, Quaternion.ToEulerAngles(this.seatFacing));
    } else {
      GameInstance.GetTeleportationFacility(this.GetGameInstance()).Teleport(player, this.seatReturnPosition, this.seatReturnRotation);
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
    if IsDefined(this.seatCamera) {
      this.seatCamera.Close();
    }
    this.seatPhaseAt = this.SeatTime();
    this.RefreshPrompt();
    this.TraceSeat("stand-up requested");
    GameInstance.GetWorkspotSystem(this.GetGameInstance()).SendSlowExitSignal(this.seatedPlayer);
  }

  protected cb func OnAction(action: ListenerAction, consumer: ListenerActionConsumer) -> Bool {
    let name = ListenerAction.GetName(action);
    let type = ListenerAction.GetType(action);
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
    if IsDefined(this.seatCamera) {
      this.seatCamera.Close();
      this.seatCamera = null;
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
    if IsDefined(this.bathroomShot) {
      this.bathroomShot.Close(true);
      this.bathroomShot = null;
    }
    this.shotPlayer = null;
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

@wrapMethod(PlayerPuppet)
protected cb func OnWorkspotStartedEvent(event: ref<WorkspotStartedEvent>) -> Bool {
  let result = wrappedMethod(event);
  let devices = ApartmentDevices.Get(this.GetGame());
  if IsDefined(devices) {
    devices.OnSeatWorkspotStarted(this, event);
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
