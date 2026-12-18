module TransmogEX.Locations

import EquipmentEx.OutfitSystem
import TransmogEX.Wardrobe.{PresetInfo, WardrobeSystem}

public class TXEX_ApartmentAction extends ActionBool {
  public let kind: Int32;
  public let preset: CName;
  public let page: Int32;
  public let apartment: CName;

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
    let icon = TweakDBInterface.GetChoiceCaptionIconPartRecord(kind == 3
      ? ApartmentDevices.ToiletIcon() : ApartmentDevices.OutfitIcon());
    if IsDefined(icon) {
      InteractionChoiceCaption.AddPartFromRecord(this.interactionChoice.captionParts, icon);
    }
  }


}

private class ApartmentWorkspotInstaller extends ScriptableService {
  private cb func OnLoad() {
    GameInstance.GetCallbackSystem().RegisterCallback(n"Entity/Assemble", this, n"OnAssemble");
  }

  private cb func OnAssemble(event: ref<EntityLifecycleEvent>) {
    let entity = event.GetEntity();
    if IsDefined(entity) && ApartmentDevices.IsSeat(entity.GetEntityID()) {
      ApartmentDevices.InstallSeat(entity);
    }
  }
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
  private let nativePromptVisible: Bool;
  private let cachedQuickPresets: array<CName>;
  private let quickRevision: Int32;
  private let quickReady: Bool;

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
    this.UpdatePrompt(player, presets);
    let nativeVisible = this.NativePromptActive();
    if NotEquals(nativeVisible, this.nativePromptVisible) {
      this.nativePromptVisible = nativeVisible;
      this.RefreshPrompt();
    }
  }

  private func EnsureSeatMarker(entities: ref<DynamicEntitySystem>, fixture: ref<LocationInfo>) {
    let tag = ApartmentDevices.SeatTag(fixture.group);
    if entities.IsPopulated(tag) {
      return;
    }
    let spec = new DynamicEntitySpec();
    spec.templatePath = ApartmentDevices.SeatMarker();
    spec.position = fixture.animation.position;
    spec.orientation = fixture.animation.orientation;
    spec.tags = [tag, n"TXEX_BenchSeat"];
    spec.spawnInView = true;
    spec.active = true;
    let id = entities.CreateEntity(spec);
    if EntityID.IsDefined(id) {
      ArrayPush(this.handles, id);
    }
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

  public func FindNativeToilet(id: EntityID) -> CName {
    let entity = GameInstance.FindEntityByID(this.GetGameInstance(), id) as Toilet;
    if IsDefined(entity) {
      for fixture in this.fixtures {
        if fixture.kind == 3 && Equals(fixture.prompt.source, AnchorSource.Engine)
          && Vector4.Distance(entity.GetWorldPosition(), fixture.position) < 0.50 {
          return fixture.group;
        }
      }
    }
    return n"";
  }

  public func RenderPrompt(data: DialogChoiceHubs) -> DialogChoiceHubs {
    if IsDefined(this.focused) && ArraySize(data.choiceHubs) == 0 && !this.NativePromptActive()
      && ArraySize(this.hub.choices) > 0 {
      ArrayPush(data.choiceHubs, this.hub);
    }
    return data;
  }

  public func SyncPromptSelection(data: DialogChoiceHubs) {
    let board = this.Board();
    if !IsDefined(board) {
      return;
    }
    let key = GetAllBlackboardDefs().UIInteractions.ActiveChoiceHubID;
    let ownsHub = ArraySize(data.choiceHubs) == 1 && data.choiceHubs[0].id == this.hub.id
      && IsDefined(this.focused);
    let active = board.GetInt(key);
    if ownsHub && active != this.hub.id {
      board.SetInt(key, this.hub.id, true);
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
    let bestDot = 0.78;
    for fixture in this.fixtures {
      if Equals(fixture.prompt.source, AnchorSource.Registry)
        && (fixture.kind == 4 && hasPresets || fixture.kind == 3 && this.CanOfferSeat(fixture.group)) {
        let delta = fixture.prompt.position - origin;
        delta.W = 0.0;
        let dot = Vector4.Dot(Vector4.Normalize(delta), forward);
        if Vector4.Distance(feet, fixture.prompt.position) < 2.0 && dot > bestDot {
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
      if IsDefined(next) && next.kind == 4 {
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
      } else {
        this.hub.title = "TransmogEX Wardrobe";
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
      let board = this.Board();
      if IsDefined(this.focused) && IsDefined(board) && !this.NativePromptActive() {
        board.SetInt(GetAllBlackboardDefs().UIInteractions.SelectedIndex, 0, true);
      }
    }
  }

  private func AddPromptRow(label: String, icon: TweakDBID) {
    let choice: ListChoiceData;
    choice.localizedName = label;
    choice.inputActionName = n"ChoiceApply";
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

  public func CanOfferSeat(apartment: CName) -> Bool {
    if !this.toiletsEnabled || this.HasPendingSeat() {
      return false;
    }
    let entities = GameInstance.GetDynamicEntitySystem();
    let device = entities.GetEntity(entities.GetTaggedID(ApartmentDevices.SeatTag(apartment))) as GameObject;
    return IsDefined(device) && IsDefined(device.FindComponentByName(n"TXEX_Seat"));
  }

  public func StartToilet(player: ref<PlayerPuppet>, apartment: CName) {
    let game = this.GetGameInstance();
    let spots = GameInstance.GetWorkspotSystem(game);
    let fixture = LocationSystem.Get(game).GetApartmentLocation(apartment, n"Toilet");
    if !IsDefined(player) || !IsDefined(fixture) || !this.CanOfferSeat(apartment) || spots.IsActorInWorkspot(player)
      || player.IsDead() || player.IsInCombat() || Vector4.Distance(player.GetWorldPosition(), fixture.position) > 2.5 {
      return;
    }
    let entities = GameInstance.GetDynamicEntitySystem();
    let id = entities.GetTaggedID(ApartmentDevices.SeatTag(apartment));
    let device = entities.GetEntity(id) as GameObject;
    this.selectedDevice = id;
    this.seatGroup = apartment;
    this.seatedPlayer = player;
    this.sitConfirmed = false;
    this.exitRequested = false;
    this.seatStarted = true;
    this.focused = null;
    this.BuildPrompt(this.QuickPresets());
    player.RegisterInputListener(this, n"TXEX_LeaveToilet");
    spots.PlayInDeviceSimple(device, player, false, n"TXEX_Seat", n"TXEX_Seat", n"", 0.0,
      WorkspotSlidingBehaviour.SlideActorAndRotateDevice);
  }

  public func HasPendingSeat() -> Bool = this.seatStarted;

  public func CurrentSeatApartment() -> CName = this.seatGroup;

  public func ConfirmSeat() -> Bool {
    if !IsDefined(this.seatedPlayer) || !IsDefined(GameInstance.GetDynamicEntitySystem().GetEntity(this.selectedDevice)) {
      return false;
    }
    if GameInstance.GetWorkspotSystem(this.GetGameInstance()).IsActorInWorkspot(this.seatedPlayer) {
      if !this.exitRequested {
        this.sitConfirmed = true;
      }
      return this.sitConfirmed && !this.exitRequested;
    }
    return false;
  }

  public func SeatWorkspotActive() -> Bool =
    IsDefined(this.seatedPlayer) && GameInstance.GetWorkspotSystem(this.GetGameInstance()).IsActorInWorkspot(this.seatedPlayer);

  public func CompletedSeat() -> Bool = this.sitConfirmed && this.exitRequested;

  protected cb func OnAction(action: ListenerAction, consumer: ListenerActionConsumer) -> Bool {
    let name = ListenerAction.GetName(action);
    let type = ListenerAction.GetType(action);
    if IsDefined(this.seatedPlayer) && Equals(name, n"TXEX_LeaveToilet") && Equals(type, gameinputActionType.BUTTON_RELEASED) {
      this.exitRequested = true;
      GameInstance.GetWorkspotSystem(this.GetGameInstance()).StopInDevice(this.seatedPlayer);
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
        board.SetInt(defs.SelectedIndex, this.cursor, true);
        ListenerActionConsumer.Consume(consumer);
        return true;
      }
    }
    if NotEquals(name, n"ChoiceApply") || NotEquals(type, gameinputActionType.BUTTON_PRESSED)
      || this.FindPrompt(this.promptPlayer, ArraySize(this.rackRows) > 0) != this.focused {
      return false;
    }
    if this.focused.kind == 3 {
      this.StartToilet(this.promptPlayer, this.focused.group);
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

  public func ClearSeat() {
    if IsDefined(this.seatedPlayer) {
      GameInstance.GetWorkspotSystem(this.GetGameInstance()).StopInDevice(this.seatedPlayer);
      this.seatedPlayer.UnregisterInputListener(this);
      if this.seatedPlayer == this.promptPlayer {
        this.promptPlayer.RegisterInputListener(this, n"ChoiceApply");
        this.promptPlayer.RegisterInputListener(this, n"ChoiceScrollDown");
        this.promptPlayer.RegisterInputListener(this, n"ChoiceScrollUp");
      }
    }
    this.seatStarted = false;
    this.seatGroup = n"";
    this.seatedPlayer = null;
    this.sitConfirmed = false;
    this.exitRequested = false;
  }

  public func Reset() {
    this.ClearSeat();
    if IsDefined(this.promptPlayer) {
      this.promptPlayer.UnregisterInputListener(this);
    }
    this.promptPlayer = null;
    this.focused = null;
    this.BuildPrompt(this.rackRows);
    this.ClearMarkers();
    this.nativePromptVisible = false;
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

@wrapMethod(ToiletControllerPS)
public func GetActions(out actions: array<ref<DeviceAction>>, context: GetActionsContext) -> Bool {
  let result = wrappedMethod(actions, context);
  if NotEquals(context.requestType, gamedeviceRequestType.Direct) {
    return result;
  }
  let canFlush = false;
  for action in actions {
    if IsDefined(action as Flush) {
      canFlush = true;
      break;
    }
  }
  if !canFlush {
    return result;
  }
  let game = this.GetGameInstance();
  let player = GetPlayer(game);
  let devices = ApartmentDevices.Get(game);
  if !IsDefined(devices) || !IsDefined(player) || context.processInitiatorObject != player
    || player.IsDead() || player.IsInCombat() {
    return result;
  }
  let apartment = devices.FindNativeToilet(PersistentID.ExtractEntityID(this.GetID()));
  if IsNameValid(apartment) && devices.CanOfferSeat(apartment) {
    let action = new TXEX_ApartmentAction();
    action.clearanceLevel = 2;
    action.SetUp(this);
    action.SetExecutor(player);
    action.SetupChoice(3, "Use toilet", n"", 0);
    action.apartment = apartment;
    ArrayPush(actions, action);
    return true;
  }
  return result;
}

@addMethod(ToiletControllerPS)
public func OnTXEX_ApartmentAction(event: ref<TXEX_ApartmentAction>) -> EntityNotificationType {
  let game = this.GetGameInstance();
  let player = GetPlayer(game);
  let devices = ApartmentDevices.Get(game);
  if IsDefined(devices) && IsDefined(player) && event.GetExecutor() == player
    && Equals(event.apartment, devices.FindNativeToilet(PersistentID.ExtractEntityID(this.GetID()))) {
    devices.StartToilet(player, event.apartment);
  }
  this.UseNotifier(event);
  return EntityNotificationType.DoNotNotifyEntity;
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
