module TransmogEX.Locations

import TransmogEX.Diagnostics.Info
import TransmogEX.Wardrobe.WardrobeSystem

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

/// Renders one location prompt at a time. The framework can run this host
/// alone, and a scene provider can reuse it while overriding the device rows.
/// An empty provider reference leaves registered outdoor prompts available.
public class LocationPromptHost extends ScriptableSystem {
  protected let fixtures: array<ref<LocationInfo>>;
  protected let useMarkers: array<ref<ApartmentUseMarker>>;
  protected let activatedDevice: wref<LocationInfo>;
  protected let activatedDeviceUntil: Float;
  protected let refreshFixtures: Bool;
  protected let focused: ref<LocationInfo>;
  protected let promptDefinitions: array<ref<PromptDefinition>>;
  protected let configuredRows: array<ref<PromptDefinition>>;
  protected let hub: ListChoiceHubData;
  protected let cursor: Int32;
  protected let promptPlayer: wref<PlayerPuppet>;
  protected let nativePromptVisible: Bool;
  protected let promptRendered: Bool;
  private let provider: wref<LocationPromptHost>;
  private let fixturesLoaded: Bool;

  public static func GetDefault(game: GameInstance) -> ref<LocationPromptHost> =
    GameInstance.GetScriptableSystemsContainer(game).Get(n"TransmogEX.Locations.LocationPromptHost") as LocationPromptHost;

  public static func Active(game: GameInstance) -> ref<LocationPromptHost> {
    let host = LocationPromptHost.GetDefault(game);
    if IsDefined(host) && IsDefined(host.provider) { return host.provider; }
    return host;
  }

  /// A provider takes over the host for the current session. Its own update
  /// calls still run the shared selection, input, and marker code.
  protected func ActivateProvider() {
    let host = LocationPromptHost.GetDefault(this.GetGameInstance());
    if IsDefined(host) && host.provider != this {
      host.ResetPromptHost();
      host.provider = this;
    }
  }

  public func GetApiVersion() -> Int32 = 1;

  public func InvalidateFixtures() { this.refreshFixtures = true; }

  public func EnsureNearby(player: ref<PlayerPuppet>, opt debugPrompts: Bool) {
    this.PreparePromptHost(player);
    this.TickPromptHost(player, debugPrompts);
  }

  protected func PreparePromptHost(player: ref<PlayerPuppet>) {
    let game = this.GetGameInstance();
    let locations = LocationSystem.Get(game);
    if !IsDefined(locations) || !IsDefined(player) { return; }
    if this.refreshFixtures && !this.BlocksLocationPrompts() {
      this.ClearUseMarkers();
      ArrayClear(this.fixtures);
      this.fixturesLoaded = false;
      this.refreshFixtures = false;
    }
    if !this.fixturesLoaded {
      this.LoadBuiltInFixtures(locations);
      this.promptDefinitions = PromptDefinition.Load();
      for definition in this.promptDefinitions {
        if !this.HasConfiguredFixture(definition) {
          let fixture = definition.ResolveLocation(locations);
          if IsDefined(fixture) { ArrayPush(this.fixtures, fixture); }
        }
      }
      this.fixturesLoaded = true;
    }
    let choices = ApartmentWardrobeChoices.Get();
    if IsDefined(choices) { choices.Refresh(game, this.QuickPresets()); }
    if this.promptPlayer != player {
      if IsDefined(this.promptPlayer) { this.promptPlayer.UnregisterInputListener(this); }
      this.promptPlayer = player;
      player.RegisterInputListener(this, n"ChoiceApply");
      player.RegisterInputListener(this, n"ChoiceScrollDown");
      player.RegisterInputListener(this, n"ChoiceScrollUp");
      player.RegisterInputListener(this, n"back");
    }
  }

  protected func TickPromptHost(player: ref<PlayerPuppet>, debugPrompts: Bool) {
    if !IsDefined(player) { return; }
    this.UpdatePrompt(player);
    this.UpdateUseMarkers(player.GetWorldPosition(), !player.IsDead() && !player.IsInCombat(), debugPrompts);
    let nativeVisible = this.NativePromptActive();
    if NotEquals(nativeVisible, this.nativePromptVisible) {
      this.nativePromptVisible = nativeVisible;
      this.RefreshPrompt();
    }
    this.RecoverPromptFocus();
  }

  protected func LoadBuiltInFixtures(locations: ref<LocationSystem>) {}
  protected func OwnsExitChoice() -> Bool = false;
  protected func BlocksLocationPrompts() -> Bool = false;
  protected func AddExitChoice(out hub: ListChoiceHubData) {}
  protected func AllowsFixtureWork(fixture: ref<LocationInfo>) -> Bool = true;
  protected func OffersDeviceRows(fixture: ref<LocationInfo>) -> Bool = false;
  protected func IsDeviceFixture(fixture: ref<LocationInfo>) -> Bool = false;
  protected func ShowsDeviceMarker(fixture: ref<LocationInfo>, position: Vector4) -> Bool = false;
  protected func AppendDeviceRows(fixture: ref<LocationInfo>) {}
  protected func ActivateDeviceRow(fixture: ref<LocationInfo>) {}
  protected func HandleSceneInput(name: CName, actionType: gameinputActionType) -> Bool = false;
  protected func DeviceMarkerPosition(fixture: ref<LocationInfo>) -> Vector4 = fixture.position;
  protected func DeviceMarkerIcon(fixture: ref<LocationInfo>) -> TweakDBID = t"ChoiceIcons.UseIcon";

  public func Reset() {
    this.ResetPromptHost();
    let choices = ApartmentWardrobeChoices.Get();
    if IsDefined(choices) { choices.Clear(this.GetGameInstance()); }
  }

  protected func ResetPromptHost() {
    if IsDefined(this.promptPlayer) { this.promptPlayer.UnregisterInputListener(this); }
    this.promptPlayer = null;
    this.focused = null;
    this.BuildPrompt();
    this.ClearUseMarkers();
    this.nativePromptVisible = false;
    this.promptRendered = false;
    ArrayClear(this.fixtures);
    ArrayClear(this.promptDefinitions);
    this.fixturesLoaded = false;
  }

  public func QuickPresets() -> array<CName> {
    let names: array<CName>;
    let wardrobe = WardrobeSystem.Get(this.GetGameInstance());
    return IsDefined(wardrobe) ? wardrobe.ListApartmentPresets() : names;
  }

  private func HasConfiguredFixture(definition: ref<PromptDefinition>) -> Bool {
    for fixture in this.fixtures {
      if definition.Matches(fixture) {
        return true;
      }
    }
    return false;
  }

  protected func HasConfiguredRows(fixture: ref<LocationInfo>) -> Bool {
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
        || (marker.debug ? !debugPrompts : !this.ShowsDeviceMarker(marker.fixture, position)) {
        mappins.UnregisterMappin(marker.id);
        ArrayErase(this.useMarkers, i);
      }
      i -= 1;
    }
    if !enabled {
      return;
    }
    for fixture in this.fixtures {
      let awake = this.AllowsFixtureWork(fixture);
      let device = awake && this.IsDeviceFixture(fixture);
      if device && this.ShowsDeviceMarker(fixture, position) {
        let anchor = this.DeviceMarkerPosition(fixture);
        if Vector4.Distance(position, anchor) < 11.0 {
          this.EnsureUseMarker(mappins, fixture, anchor, this.DeviceMarkerIcon(fixture), false);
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

  protected func ClearUseMarkers() {
    let mappins = GameInstance.GetMappinSystem(this.GetGameInstance());
    for marker in this.useMarkers {
      mappins.UnregisterMappin(marker.id);
    }
    ArrayClear(this.useMarkers);
  }

  public func RenderPrompt(data: DialogChoiceHubs) -> DialogChoiceHubs {
    let standing = this.OwnsExitChoice();
    if this.BlocksLocationPrompts() {
      ArrayClear(data.choiceHubs);
    }
    this.promptRendered = standing || ArraySize(data.choiceHubs) == 0 && !this.NativePromptActive()
      && !this.BlocksLocationPrompts() && IsDefined(this.focused) && ArraySize(this.hub.choices) > 0;
    if this.promptRendered {
      let hub = this.hub;
      if standing { this.AddExitChoice(hub); }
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

  protected func RefreshPrompt() {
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

  private func FindPrompt(player: ref<PlayerPuppet>) -> ref<LocationInfo> {
    if player.IsDead() || player.IsInCombat() || this.BlocksLocationPrompts()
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
      if this.AllowsFixtureWork(fixture) && (this.OffersDeviceRows(fixture) || this.HasConfiguredRows(fixture)) {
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

  protected func BuildPrompt() {
    let last = this.hub.choices;
    ArrayClear(this.hub.choices);
    ArrayClear(this.configuredRows);
    if IsDefined(this.focused) {
      this.hub.id = -72031;
      this.hub.activityState = EVisualizerActivityState.Active;
      this.hub.title = NameToString(this.focused.key);
      this.AppendDeviceRows(this.focused);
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

  protected func AddPromptRow(label: String, icon: TweakDBID, opt used: Bool, opt important: Bool) {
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

  protected cb func OnAction(action: ListenerAction, consumer: ListenerActionConsumer) -> Bool {
    let name = ListenerAction.GetName(action);
    let type = ListenerAction.GetType(action);
    if this.HandleSceneInput(name, type) {
      ListenerActionConsumer.Consume(consumer);
      return true;
    }
    if this.BlocksLocationPrompts() { return false; }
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
      this.BuildPrompt();
      this.RefreshPrompt();
    } else {
      this.ActivateDeviceRow(this.focused);
    }
    ListenerActionConsumer.Consume(consumer);
    return true;
  }
}

@wrapMethod(dialogWidgetGameController)
protected cb func OnDialogsSelectIndex(index: Int32) -> Bool {
  let devices = LocationPromptHost.Active(GetGameInstance());
  return wrappedMethod(IsDefined(devices) && devices.OwnsPromptSelection() ? devices.SelectedPromptIndex() : index);
}

@wrapMethod(dialogWidgetGameController)
protected cb func OnDialogsActivateHub(id: Int32) -> Bool {
  let devices = LocationPromptHost.Active(GetGameInstance());
  return wrappedMethod(IsDefined(devices) && devices.OwnsPromptSelection() ? devices.FocusedPromptID() : id);
}

