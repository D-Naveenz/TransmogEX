module TransmogEX.Locations

import EquipmentEx.OutfitSystem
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
  }

  public func GetTweakDBChoiceRecord() -> String = "OpenWardrobeUI";
}

private class ApartmentWorkspotInstaller extends ScriptableService {
  private cb func OnLoad() {
    GameInstance.GetCallbackSystem().RegisterCallback(n"Entity/Assemble", this, n"OnAssemble");
  }

  private cb func OnAssemble(event: ref<EntityLifecycleEvent>) {
    let entity = event.GetEntity();
    if IsDefined(entity) && ApartmentDevices.Kind(entity.GetEntityID()) == 3 {
      ApartmentDevices.InstallSeat(entity);
    }
  }
}

public class ApartmentDevices extends ScriptableSystem {
  private let selectedDevice: EntityID;
  private let seatedPlayer: wref<PlayerPuppet>;
  private let sitConfirmed: Bool;
  private let exitRequested: Bool;
  private let spawned: array<CName>;
  private let toiletsEnabled: Bool;
  private let fixtures: array<ref<LocationInfo>>;

  public static func Get(game: GameInstance) -> ref<ApartmentDevices> =
    GameInstance.GetScriptableSystemsContainer(game).Get(n"TransmogEX.Locations.ApartmentDevices") as ApartmentDevices;

  public static func SeatResource() -> ResRef =
    r"base\\workspots\\quest\\main_quests\\part1\\q103\\q103_03_rogue\\q103__player__sit_bench_lean_back__sit_around__01.workspot";

  public static func InstallSeat(entity: ref<Entity>) {
    if !IsDefined(entity.FindComponentByName(n"TXEX_Seat")) {
      let seat = new WorkspotResourceComponent();
      seat.name = n"TXEX_Seat";
      seat.workspotResource = ResourceAsyncRef.FromPath(ApartmentDevices.SeatResource());
      entity.AddComponent(seat);
    }
  }

  public static func Kind(id: EntityID) -> Int32 {
    let entities = GameInstance.GetDynamicEntitySystem();
    if IsDefined(entities) {
      if entities.IsTagged(id, n"TXEX_Toilet") {
        return 3;
      }
      if entities.IsTagged(id, n"TXEX_Rack") {
        return 4;
      }
    }
    return 0;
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
    let nude = wardrobe.ResolvePresetId(n"TXEX.NUDE");
    if system.HasOutfit(nude) && wardrobe.GetPresetInfo(nude).isLocked {
      ArrayPush(names, nude);
    }
    for id in system.GetOutfits() {
      if NotEquals(id, nude) && wardrobe.GetPresetInfo(id).showInPhysicalWardrobes {
        ArrayPush(names, id);
      }
    }
    return names;
  }

  public func EnsureNearby(player: ref<PlayerPuppet>) {
    let entities = GameInstance.GetDynamicEntitySystem();
    let locations = LocationSystem.Get(this.GetGameInstance());
    if !IsDefined(locations) || !IsDefined(entities) || !entities.IsReady() || !IsDefined(player) {
      return;
    }
    let seat = GameInstance.GetResourceDepot().ResourceExists(ApartmentDevices.SeatResource());
    this.toiletsEnabled = seat;
    let presets = this.QuickPresets();
    let rack = ArraySize(presets) > 0;
    let choices = ApartmentWardrobeChoices.Get();
    if IsDefined(choices) {
      choices.Refresh(this.GetGameInstance(), presets);
    }
    if ArraySize(this.fixtures) == 0 {
      let apartments = [n"H10", n"Northside", n"Japantown", n"Glen", n"CorpoPlaza"];
      for apartment in apartments {
        for fixture in locations.ListLocations(n"TXEX", apartment) {
          if fixture.kind == 1 || fixture.kind == 3 || fixture.kind == 4 {
            ArrayPush(this.fixtures, fixture);
          }
        }
      }
    }
    let position = player.GetWorldPosition();
    for fixture in this.fixtures {
      if (fixture.kind == 3 && seat || fixture.kind == 4 && rack)
        && Vector4.Distance(position, fixture.position) < 40.0 {
        this.EnsureFixture(entities, fixture);
      }
    }
  }

  private func EnsureFixture(entities: ref<DynamicEntitySystem>, fixture: ref<LocationInfo>) {
    let tag = StringToName("TXEX_" + NameToString(fixture.group) + "_" + NameToString(fixture.key));
    if ArrayContains(this.spawned, tag) || entities.IsPopulated(tag) {
      return;
    }
    let spec = new DynamicEntitySpec();
    spec.templatePath = r"base\\gameplay\\devices\\wardrobe\\wardrobe.ent";
    spec.appearanceName = n"wardrobe_invisible";
    spec.position = fixture.position;
    if fixture.kind == 4 {
      let locations = LocationSystem.Get(this.GetGameInstance());
      let toilet = locations.GetApartmentLocation(fixture.group, n"Toilet");
      if IsDefined(toilet) {
        let direction = toilet.position - fixture.position;
        direction.Z = 0.0;
        direction.W = 0.0;
        if Vector4.Length(direction) > 0.10 {
          spec.position = spec.position + Vector4.Normalize(direction) * 0.25;
        }
      }
      spec.position.Z = fixture.position.Z - 1.40;
    }
    if fixture.kind == 4 && Equals(fixture.group, n"Glen") {
      spec.position.X -= 0.40;
    }
    let facing = fixture.orientation;
    // The bowl frame faces the wall. The seated actor faces away from it.
    spec.orientation = fixture.kind == 3 ? new Quaternion(0.0, 0.0, facing.r, -facing.k) : facing;
    spec.tags = [tag, fixture.kind == 3 ? n"TXEX_Toilet" : n"TXEX_Rack"];
    spec.spawnInView = true;
    spec.active = true;
    if EntityID.IsDefined(entities.CreateEntity(spec)) {
      ArrayPush(this.spawned, tag);
    }
  }

  public func IsApartmentWardrobe(id: EntityID) -> Bool {
    let entity = GameInstance.FindEntityByID(this.GetGameInstance(), id) as Wardrobe;
    if !IsDefined(entity) || ApartmentDevices.Kind(id) != 0 {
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

  public func StartToilet(player: ref<PlayerPuppet>, id: EntityID) {
    let entities = GameInstance.GetDynamicEntitySystem();
    let device = entities.GetEntity(id) as GameObject;
    let spots = GameInstance.GetWorkspotSystem(this.GetGameInstance());
    if !this.toiletsEnabled || !IsDefined(device) || !IsDefined(device.FindComponentByName(n"TXEX_Seat"))
      || IsDefined(this.seatedPlayer) || spots.IsActorInWorkspot(player)
      || Vector4.Distance(player.GetWorldPosition(), device.GetWorldPosition()) > 2.5 {
      return;
    }
    this.selectedDevice = id;
    this.seatedPlayer = player;
    this.sitConfirmed = false;
    this.exitRequested = false;
    player.RegisterInputListener(this, n"TXEX_LeaveToilet");
    spots.PlayInDeviceSimple(device, player, false, n"TXEX_Seat", n"TXEX_Seat", n"", 0.0,
      WorkspotSlidingBehaviour.SlideActorAndRotateDevice);
  }

  public func HasPendingSeat() -> Bool = IsDefined(this.seatedPlayer);
  public func CanOfferSeat() -> Bool = this.toiletsEnabled && !this.HasPendingSeat();

  public func ConfirmSeat() -> Bool {
    if !IsDefined(this.seatedPlayer) || !IsDefined(GameInstance.GetDynamicEntitySystem().GetEntity(this.selectedDevice)) {
      return false;
    }
    if GameInstance.GetWorkspotSystem(this.GetGameInstance()).IsActorInWorkspot(this.seatedPlayer) {
      this.sitConfirmed = true;
      return true;
    }
    return false;
  }

  public func CompletedSeat() -> Bool = this.sitConfirmed && this.exitRequested;

  protected cb func OnAction(action: ListenerAction, consumer: ListenerActionConsumer) -> Bool {
    if IsDefined(this.seatedPlayer) && Equals(ListenerAction.GetName(action), n"TXEX_LeaveToilet")
      && Equals(ListenerAction.GetType(action), gameinputActionType.BUTTON_RELEASED) {
      this.exitRequested = true;
      GameInstance.GetWorkspotSystem(this.GetGameInstance()).StopInDevice(this.seatedPlayer);
      return true;
    }
    return false;
  }

  public func ClearSeat() {
    if IsDefined(this.seatedPlayer) {
      this.seatedPlayer.UnregisterInputListener(this);
    }
    this.seatedPlayer = null;
    this.sitConfirmed = false;
    this.exitRequested = false;
  }

  public func Reset() {
    if IsDefined(this.seatedPlayer) {
      GameInstance.GetWorkspotSystem(this.GetGameInstance()).StopInDevice(this.seatedPlayer);
    }
    this.ClearSeat();
    let entities = GameInstance.GetDynamicEntitySystem();
    if IsDefined(entities) {
      for tag in this.spawned {
        entities.DeleteTagged(tag);
      }
    }
    ArrayClear(this.spawned);
    ArrayClear(this.fixtures);
    this.toiletsEnabled = false;
    let choices = ApartmentWardrobeChoices.Get();
    if IsDefined(choices) {
      choices.Clear(this.GetGameInstance());
    }
  }
}

@wrapMethod(Wardrobe)
protected cb func OnGameAttached() -> Bool {
  let kind = ApartmentDevices.Kind(this.GetEntityID());
  if kind > 0 {
    this.GetDevicePS().TXEX_EnableApartmentInteraction();
    if kind == 3 {
      ApartmentDevices.InstallSeat(this);
    }
  }
  return wrappedMethod();
}

@addMethod(WardrobeControllerPS)
public func TXEX_EnableApartmentInteraction() {
  this.m_hasInteraction = true;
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
  let kind = ApartmentDevices.Kind(id);
  let baseResult = true;
  if kind == 0 {
    baseResult = wrappedMethod(actions, context);
  } else {
    ArrayClear(actions);
  }
  let game = this.GetGameInstance();
  let player = GetPlayer(game);
  let devices = ApartmentDevices.Get(game);
  if !IsDefined(player) || !IsDefined(devices) || context.processInitiatorObject != player
    || NotEquals(context.requestType, gamedeviceRequestType.Direct) || player.IsDead() || player.IsInCombat() {
    return baseResult;
  }
  if kind == 3 {
    if devices.CanOfferSeat() {
      this.TXEX_AppendChoice(actions, player, 3, "Use toilet", n"", 0);
    }
    return true;
  }
  let nativeWardrobe = false;
  for action in actions {
    if IsDefined(action as OpenWardrobeUI) {
      nativeWardrobe = true;
    }
  }
  if kind != 4 && (!nativeWardrobe || !devices.IsApartmentWardrobe(id)) {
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
  let kind = ApartmentDevices.Kind(id);
  if kind == 3 && event.kind == 3 {
    devices.StartToilet(player, id);
  } else {
    if kind == 4 || devices.IsApartmentWardrobe(id) {
      if event.kind == 4 {
        devices.EquipQuickPreset(event.preset);
      } else {
        if event.kind == 5 {
          this.txexQuickPage = event.page;
        }
      }
    }
  }
  this.UseNotifier(event);
  return EntityNotificationType.DoNotNotifyEntity;
}
