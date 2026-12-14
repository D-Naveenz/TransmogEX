module TransmogEX.Wardrobe

import TransmogEX.Player.{NudityPermission, ReadNudityPermission}
@if(ModuleExists("FlushingEtiquette"))
import FlushingEtiquette.FEPlaces

public enum PresetResult {
  Unavailable = 0,
  Created = 1,
  AlreadyRegistered = 2,
  Updated = 3,
  InvalidInput = 4,
  Conflict = 5,
  Denied = 6,
  Busy = 7
}

public enum InteractionKind {
  Shower = 1,
  Toilet = 2
}

public class PresetPart {
  public let item: ItemID;
  public let slot: TweakDBID;
}

public class PresetInfo {
  public let id: CName;
  public let displayName: String;
  public let ownerNamespace: String;
  public let isReserved: Bool;
}

private class PresetReservation {
  public persistent let id: CName;
  public persistent let title: CName;
  public persistent let owner: CName;
  public persistent let credential: CName;
  public persistent let replacementHandled: Bool;
}

public class WardrobeSystem extends ScriptableSystem {
  private persistent let reservations: array<ref<PresetReservation>>;
  private let ready: Bool;

  public static func Get(game: GameInstance) -> ref<WardrobeSystem> {
    let systems = GameInstance.GetScriptableSystemsContainer(game);
    if IsDefined(systems) {
      return systems.Get(n"TransmogEX.Wardrobe.WardrobeSystem") as WardrobeSystem;
    };
    return null;
  }

  public func IsReady() -> Bool = this.ready;

  public func CanChangeAppearance() -> Bool {
    return this.ready && Equals(ReadNudityPermission(this.GetGameInstance()), NudityPermission.Allowed);
  }

  @if(ModuleExists("FlushingEtiquette"))
  public func IsAtFlushingEtiquetteToilet(actor: ref<GameObject>) -> Bool {
    return IsDefined(actor) && FEPlaces.IsAtToilet(actor);
  }

  @if(!ModuleExists("FlushingEtiquette"))
  public func IsAtFlushingEtiquetteToilet(actor: ref<GameObject>) -> Bool = false;

  public func IsValidPresetItem(item: ItemID) -> Bool {
    return ItemID.IsValid(item) && IsDefined(TweakDBInterface.GetItemRecord(ItemID.GetTDBID(item)));
  }

  public func IsValidSlot(slot: TweakDBID) -> Bool = TDBID.IsValid(slot);

  public func IsSameWardrobeController(left: ref<inkLogicController>, right: ref<inkLogicController>) -> Bool {
    return IsDefined(left) && IsDefined(right) && Equals(left, right);
  }

  public func ReadWardrobeField(object: Variant, field: CName) -> Variant {
    let type = Reflection.GetClassOf(object, true);
    if IsDefined(type) {
      let property = type.GetProperty(field);
      if IsDefined(property) {
        return property.GetValue(object);
      };
    };
    return ToVariant(null);
  }

  public func ShowReservedIcon(controller: ref<inkLogicController>, visible: Bool) {
    let root = controller.GetRootCompoundWidget();
    if !IsDefined(root) {
      return;
    };
    let icon = root.GetWidget(n"TXEX_ReservedLock") as inkImage;
    if !IsDefined(icon) && visible {
      icon = new inkImage();
      icon.SetName(n"TXEX_ReservedLock");
      icon.SetAtlasResource(r"base\\gameplay\\gui\\common\\icons\\atlas_common.inkatlas");
      icon.SetTexturePart(n"ico_locked");
      icon.SetSize(22.0, 22.0);
      icon.SetAnchor(inkEAnchor.CenterRight);
      icon.SetAnchorPoint(1.0, 0.5);
      icon.SetMargin(0.0, 0.0, 14.0, 0.0);
      icon.SetInteractive(false);
      icon.SetStyle(r"base\\gameplay\\gui\\common\\main_colors.inkstyle");
      icon.BindProperty(n"tintColor", n"MainColors.Yellow");
      icon.Reparent(root);
    };
    if IsDefined(icon) {
      icon.SetVisible(visible);
    };
  }

  public func UnsubscribeShowerChoice(board: ref<IBlackboard>, listener: ref<CallbackHandle>) {
    let handle = listener;
    board.UnregisterListenerVariant(GetAllBlackboardDefs().UIInteractions.LastAttemptedChoice, handle);
  }

  private func Find(id: CName) -> ref<PresetReservation> {
    for entry in this.reservations {
      if Equals(entry.id, id) {
        return entry;
      };
    };
    return null;
  }

  public func GetPresetInfo(id: CName) -> ref<PresetInfo> {
    let info = new PresetInfo();
    info.id = id;
    info.displayName = NameToString(id);
    let entry = this.Find(id);
    if IsDefined(entry) {
      info.displayName = NameToString(entry.title);
      info.ownerNamespace = NameToString(entry.owner);
      info.isReserved = true;
    };
    return info;
  }

  private func MatchesOwner(id: CName, credential: String) -> Bool {
    let entry = this.Find(id);
    return IsDefined(entry) && NotEquals(credential, "") && Equals(entry.credential, StringToName(credential));
  }

  private func IsReplacementHandled(id: CName) -> Bool {
    let entry = this.Find(id);
    return IsDefined(entry) && entry.replacementHandled;
  }

  private func MarkReplacementHandled(id: CName) {
    let entry = this.Find(id);
    if IsDefined(entry) {
      entry.replacementHandled = true;
    };
  }

  private func RecordPreset(id: CName, title: String, owner: String, credential: String) {
    if !IsDefined(this.Find(id)) {
      let entry = new PresetReservation();
      entry.id = id;
      entry.title = StringToName(title);
      entry.owner = StringToName(owner);
      entry.credential = StringToName(credential);
      ArrayPush(this.reservations, entry);
    };
  }

  // The CET adapter implements these operations once its Equipment-EX hooks are installed.
  public func Register(ownerNamespace: String, presetKey: String, displayName: String, credential: String, initialParts: array<ref<PresetPart>>) -> PresetResult {
    return PresetResult.Unavailable;
  }

  public func UpdateOwned(id: CName, credential: String, parts: array<ref<PresetPart>>) -> PresetResult {
    return PresetResult.Unavailable;
  }

  public func BeginInteraction(actor: ref<GameObject>, kind: InteractionKind, source: CName) -> Int32 {
    return 0;
  }

  public func EndInteraction(handle: Int32) {}

  public func SessionReady() {
    this.ready = true;
  }

  public func SessionEnding() {
    this.ready = false;
  }
}

private class WardrobeLifecycle extends ScriptableService {
  private cb func OnLoad() {
    let callbacks = GameInstance.GetCallbackSystem();
    callbacks.RegisterCallback(n"Session/Ready", this, n"OnReady");
    callbacks.RegisterCallback(n"Session/BeforeEnd", this, n"OnEnding");
  }

  private cb func OnReady(event: ref<GameSessionEvent>) {
    if !event.IsPreGame() {
      let service = WardrobeSystem.Get(GetGameInstance());
      if IsDefined(service) {
        service.SessionReady();
      };
    };
  }

  private cb func OnEnding(event: ref<GameSessionEvent>) {
    if !event.IsPreGame() {
      let service = WardrobeSystem.Get(GetGameInstance());
      if IsDefined(service) {
        service.SessionEnding();
      };
    };
  }
}
