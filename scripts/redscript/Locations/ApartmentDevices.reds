module TransmogEX.Locations

import Codeware.UI.{CustomPopup, CustomPopupManager, InGamePopup, InGamePopupHeader, SimpleButton}
import EquipmentEx.OutfitSystem
import TransmogEX.Wardrobe.{PresetInfo, WardrobeSystem}

public class TXEX_ApartmentAction extends ActionBool {
  public let kind: Int32;

  public func SetupChoice(kind: Int32) {
    this.kind = kind;
    this.actionName = n"TXEX_Apartment";
    let label = kind == 3 ? "Use toilet" : "Change outfit";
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
    r"base\\workspots\\player\\chair\\player__sit_chair__sit_around__01.workspot";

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

  public func RackPresets() -> array<CName> {
    let names: array<CName>;
    let game = this.GetGameInstance();
    let wardrobe = WardrobeSystem.Get(game);
    let system = OutfitSystem.GetInstance(game);
    if !IsDefined(wardrobe) || !wardrobe.IsReady() || wardrobe.IsPresetUninstallPrepared()
      || !IsDefined(system) || system.IsBlocked() {
      return names;
    }
    for id in system.GetOutfits() {
      if wardrobe.GetPresetInfo(id).showInPhysicalWardrobes {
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
    let rack = ArraySize(this.RackPresets()) > 0;
    if ArraySize(this.fixtures) == 0 {
      let apartments = [n"H10", n"Northside", n"Japantown", n"Glen", n"CorpoPlaza"];
      for apartment in apartments {
        for fixture in locations.ListLocations(n"TXEX", apartment) {
          if fixture.kind == 3 || fixture.kind == 4 {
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
    spec.orientation = fixture.orientation;
    spec.tags = [tag, fixture.kind == 3 ? n"TXEX_Toilet" : n"TXEX_Rack"];
    spec.spawnInView = true;
    spec.active = true;
    if EntityID.IsDefined(entities.CreateEntity(spec)) {
      ArrayPush(this.spawned, tag);
    }
  }

  public func OpenRack() {
    let names = this.RackPresets();
    if ArraySize(names) > 0 {
      let manager = GameInstance.GetScriptableServiceContainer().GetService(n"Codeware.UI.CustomPopupManager") as CustomPopupManager;
      if IsDefined(manager) {
        let popup = new TowelRackPopup();
        popup.SetPresets(names);
        manager.ShowPopup(popup);
      }
    }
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
  }
}

private class TowelRackPopup extends InGamePopup {
  private let names: array<CName>;
  private let page: Int32;
  private let rows: array<ref<SimpleButton>>;
  private let previous: ref<SimpleButton>;
  private let next: ref<SimpleButton>;

  public func SetPresets(names: array<CName>) {
    this.names = names;
  }

  public func UseCursor() -> Bool = true;

  protected cb func OnCreate() {
    super.OnCreate();
    let title = InGamePopupHeader.Create();
    title.GetRootWidget().Reparent(this.m_container);
    title.SetTitle("Change outfit");
    let index = 0;
    while index < 6 {
      let row = this.MakeButton(450.0, Cast<Float>(index) * 90.0 + 125.0, 650.0);
      row.RegisterToCallback(n"OnBtnClick", this, n"OnPick");
      ArrayPush(this.rows, row);
      index += 1;
    }
    this.previous = this.MakeButton(450.0, 690.0, 260.0);
    this.previous.SetText("Previous");
    this.previous.RegisterToCallback(n"OnBtnClick", this, n"OnPrevious");
    this.next = this.MakeButton(840.0, 690.0, 260.0);
    this.next.SetText("Next");
    this.next.RegisterToCallback(n"OnBtnClick", this, n"OnNext");
    this.Refresh();
  }

  private func MakeButton(x: Float, y: Float, width: Float) -> ref<SimpleButton> {
    let button = SimpleButton.Create();
    button.SetWidth(width);
    button.SetPosition(x, y);
    button.GetRootWidget().Reparent(this.m_container);
    return button;
  }

  private func Refresh() {
    let wardrobe = WardrobeSystem.Get(this.GetGame());
    let index = 0;
    while index < ArraySize(this.rows) {
      let item = this.page * 6 + index;
      let visible = item < ArraySize(this.names);
      this.rows[index].GetRootWidget().SetVisible(visible);
      if visible && IsDefined(wardrobe) {
        this.rows[index].SetText(wardrobe.GetPresetInfo(this.names[item]).displayName);
      }
      index += 1;
    }
    this.previous.SetDisabled(this.page == 0);
    this.next.SetDisabled((this.page + 1) * 6 >= ArraySize(this.names));
  }

  protected cb func OnPick(widget: wref<inkWidget>) {
    let index = 0;
    while index < ArraySize(this.rows) && this.rows[index].GetRootWidget() != widget {
      index += 1;
    }
    let item = this.page * 6 + index;
    let devices = ApartmentDevices.Get(this.GetGame());
    if index >= ArraySize(this.rows) || item >= ArraySize(this.names) || !IsDefined(devices) {
      return;
    }
    let id = this.names[item];
    if ArrayContains(devices.RackPresets(), id) && OutfitSystem.GetInstance(this.GetGame()).LoadOutfit(id) {
      this.Close();
    }
  }

  protected cb func OnPrevious(widget: wref<inkWidget>) {
    if this.page > 0 {
      this.page -= 1;
      this.Refresh();
    }
  }

  protected cb func OnNext(widget: wref<inkWidget>) {
    if (this.page + 1) * 6 < ArraySize(this.names) {
      this.page += 1;
      this.Refresh();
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

@wrapMethod(WardrobeControllerPS)
public func GetActions(out actions: array<ref<DeviceAction>>, context: GetActionsContext) -> Bool {
  let id = PersistentID.ExtractEntityID(this.GetID());
  let kind = ApartmentDevices.Kind(id);
  if kind == 0 {
    return wrappedMethod(actions, context);
  }
  let game = this.GetGameInstance();
  let player = GetPlayer(game);
  let devices = ApartmentDevices.Get(game);
  ArrayClear(actions);
  if IsDefined(player) && IsDefined(devices) && context.processInitiatorObject == player
    && Equals(context.requestType, gamedeviceRequestType.Direct) && !player.IsDead() && !player.IsInCombat()
    && (kind == 3 && devices.CanOfferSeat() || kind == 4 && ArraySize(devices.RackPresets()) > 0) {
    let action = new TXEX_ApartmentAction();
    action.clearanceLevel = 2;
    action.SetUp(this);
    action.SetExecutor(player);
    action.SetupChoice(kind);
    ArrayPush(actions, action);
  }
  return true;
}

@addMethod(WardrobeControllerPS)
public func OnTXEX_ApartmentAction(event: ref<TXEX_ApartmentAction>) -> EntityNotificationType {
  let game = this.GetGameInstance();
  let player = GetPlayer(game);
  let id = PersistentID.ExtractEntityID(this.GetID());
  let devices = ApartmentDevices.Get(game);
  if IsDefined(player) && IsDefined(devices) && event.GetExecutor() == player && ApartmentDevices.Kind(id) == event.kind
    && !player.IsDead() && !player.IsInCombat() {
    if event.kind == 3 {
      devices.StartToilet(player, id);
    } else {
      devices.OpenRack();
    }
    this.UseNotifier(event);
  }
  return EntityNotificationType.DoNotNotifyEntity;
}
