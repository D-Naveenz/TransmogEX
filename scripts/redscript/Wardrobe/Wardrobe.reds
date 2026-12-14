module TransmogEX.Wardrobe

import TransmogEX.Player.{NudityPermission, ReadNudityPermission}
import Codeware.UI.HubTextInput
import EquipmentEx.{OutfitPart, OutfitSystem}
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

public class WardrobeOutfitSnapshot {
  public let active: Bool;
  public let parts: array<ref<PresetPart>>;
}

public class WardrobeEditControls extends inkLogicController {
  private let header: wref<inkCompoundWidget>;
  private let title: wref<inkWidget>;
  private let row: ref<inkHorizontalPanel>;
  private let edit: wref<inkWidget>;
  private let save: wref<inkWidget>;
  private let cancel: wref<inkWidget>;
  private let pendingAction: CName;

  public func Attach(manager: ref<inkLogicController>) -> Bool {
    this.header = manager.GetChildWidgetByPath(n"header") as inkCompoundWidget;
    if !IsDefined(this.header) {
      return false;
    };
    this.title = this.header.GetWidget(n"title");
    if !IsDefined(this.title) {
      return false;
    };
    this.row = new inkHorizontalPanel();
    this.row.SetName(n"TXEX_EditActions");
    this.row.SetChildMargin(inkMargin(0.0, 0.0, 8.0, 0.0));
    this.row.Reparent(this.header, 0);
    this.row.AttachController(this);
    this.title.Reparent(this.row, 0);
    this.edit = this.AddButton(n"TXEX_Edit", "Edit", n"OnEditRelease");
    this.save = this.AddButton(n"TXEX_Save", "Save", n"OnSaveRelease");
    this.cancel = this.AddButton(n"TXEX_Cancel", "Cancel", n"OnCancelRelease");
    if !this.SetState(false, false) {
      this.Detach();
      return false;
    };
    return true;
  }

  private func AddButton(name: CName, label: String, callback: CName) -> wref<inkWidget> {
    let widget = new inkCanvas();
    widget.SetName(name);
    widget.SetSize(108.0, 42.0);
    widget.SetAffectsLayoutWhenHidden(false);
    widget.SetInteractive(true);
    this.AddButtonShape(widget, n"cell_bg", n"MainColors.Fullscreen_PrimaryBackgroundDarkest");
    this.AddButtonShape(widget, n"cell_fg", n"MainColors.Red");
    let text = new inkText();
    text.SetName(n"label");
    text.SetText(label);
    text.SetFontFamily("base\\gameplay\\gui\\fonts\\raj\\raj.inkfontfamily");
    text.SetFontStyle(n"Medium");
    text.SetFontSize(28);
    text.SetAnchor(inkEAnchor.Fill);
    text.SetHorizontalAlignment(textHorizontalAlignment.Center);
    text.SetVerticalAlignment(textVerticalAlignment.Center);
    text.SetStyle(r"base\\gameplay\\gui\\common\\main_colors.inkstyle");
    text.BindProperty(n"tintColor", n"MainColors.Blue");
    text.SetInteractive(false);
    text.Reparent(widget);
    widget.Reparent(this.row);
    widget.RegisterToCallback(n"OnRelease", this, callback);
    return widget;
  }

  private func AddButtonShape(button: ref<inkCanvas>, part: CName, color: CName) {
    let shape = new inkImage();
    shape.SetAtlasResource(r"base\\gameplay\\gui\\common\\shapes\\atlas_shapes_sync.inkatlas");
    shape.SetTexturePart(part);
    shape.SetAnchor(inkEAnchor.Fill);
    shape.SetNineSliceScale(true);
    shape.SetNineSliceGrid(inkMargin(0.0, 0.0, 10.0, 0.0));
    shape.SetStyle(r"base\\gameplay\\gui\\common\\main_colors.inkstyle");
    shape.BindProperty(n"tintColor", color);
    shape.SetInteractive(false);
    shape.Reparent(button);
  }

  public func SetState(hasSelection: Bool, editing: Bool) -> Bool {
    if !this.IsAttached() {
      return false;
    };
    this.edit.SetVisible(hasSelection && !editing);
    this.save.SetVisible(editing);
    this.cancel.SetVisible(editing);
    return true;
  }

  public func IsAttached() -> Bool {
    return IsDefined(this.header) && IsDefined(this.row)
      && Equals(this.row.GetParentWidget() as inkCompoundWidget, this.header)
      && this.HasButton(this.edit) && this.HasButton(this.save) && this.HasButton(this.cancel);
  }

  private func HasButton(button: wref<inkWidget>) -> Bool {
    let row: wref<inkWidget> = this.row;
    return IsDefined(button) && Equals(button.GetParentWidget(), row);
  }

  public func Detach() {
    if IsDefined(this.edit) {
      this.edit.UnregisterFromCallback(n"OnRelease", this, n"OnEditRelease");
    };
    if IsDefined(this.save) {
      this.save.UnregisterFromCallback(n"OnRelease", this, n"OnSaveRelease");
    };
    if IsDefined(this.cancel) {
      this.cancel.UnregisterFromCallback(n"OnRelease", this, n"OnCancelRelease");
    };
    if IsDefined(this.header) && IsDefined(this.row) {
      if IsDefined(this.title) {
        this.title.Reparent(this.header, 0);
      };
      this.header.RemoveChild(this.row);
    };
    this.row = null;
    this.edit = null;
    this.save = null;
    this.cancel = null;
    this.header = null;
    this.title = null;
    this.pendingAction = n"";
  }

  private cb func OnEditRelease(event: ref<inkPointerEvent>) { this.QueueAction(this.edit, event); }
  private cb func OnSaveRelease(event: ref<inkPointerEvent>) { this.QueueAction(this.save, event); }
  private cb func OnCancelRelease(event: ref<inkPointerEvent>) { this.QueueAction(this.cancel, event); }

  private func QueueAction(button: wref<inkWidget>, event: ref<inkPointerEvent>) {
    if event.IsAction(n"click") && IsDefined(button) && button.IsVisible() {
      this.pendingAction = button.GetName();
      event.Consume();
    };
  }

  // CET reads this after pointer dispatch, so it can safely change the wardrobe UI.
  public func TakeAction() -> CName {
    let command = this.pendingAction;
    this.pendingAction = n"";
    return command;
  }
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

  public static func IsEquipmentOutfitSystemReady(game: GameInstance) -> Bool =
    IsDefined(OutfitSystem.GetInstance(game));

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

  private func ReadWardrobeField(object: ref<IScriptable>, field: CName) -> Variant {
    return this.ReadField(ToVariant(object), field);
  }

  private func ReadField(owner: Variant, field: CName) -> Variant {
    let type = Reflection.GetClassOf(owner, true);
    if IsDefined(type) {
      let property = type.GetProperty(field);
      if IsDefined(property) {
        return property.GetValue(owner);
      };
    };
    return ToVariant(null);
  }

  public func CreateWardrobeEditControls(manager: ref<inkLogicController>) -> ref<WardrobeEditControls> {
    let controls = new WardrobeEditControls();
    return controls.Attach(manager) ? controls : null;
  }

  public func IsWardrobeSearchFocused(controller: ref<IScriptable>) -> Bool {
    let input = FromVariant<ref<HubTextInput>>(this.ReadWardrobeField(controller, n"m_searchInput"));
    return IsDefined(input) && input.IsFocused();
  }

  public func CaptureActiveOutfit(system: ref<OutfitSystem>, temporary: CName) -> ref<WardrobeOutfitSnapshot> {
    let snapshot = new WardrobeOutfitSnapshot();
    snapshot.active = system.IsActive();
    if snapshot.active {
      if system.HasOutfit(temporary) || !system.SaveOutfit(temporary, false) {
        return null;
      };
      let parts = system.GetOutfitParts(temporary);
      if !system.DeleteOutfit(temporary) {
        return null;
      };
      for source in parts {
        let part = new PresetPart();
        part.item = source.GetItemID();
        part.slot = source.GetSlotID();
        ArrayPush(snapshot.parts, part);
      };
    };
    return snapshot;
  }

  public func RestoreActiveOutfit(system: ref<OutfitSystem>, snapshot: ref<WardrobeOutfitSnapshot>) -> Bool {
    if system.IsBlocked() {
      return false;
    };
    if !snapshot.active {
      system.Deactivate();
      return true;
    };
    system.UnequipAll();
    for part in snapshot.parts {
      system.EquipItem(part.item, part.slot);
    };
    system.UpdateLastUsedOutfit();
    return true;
  }

  public func DecorateOutfitRow(controller: ref<inkLogicController>) {
    let label = controller.GetChildWidgetByPath(n"titleAndCheckbox/FilterName") as inkText;
    if !IsDefined(label) {
      return;
    };
    // Equipment-EX has just drawn its own label, which contains the outfit ID.
    let reservation = this.Find(StringToName(label.GetText()));
    let visible = IsDefined(reservation);
    if visible {
      label.SetText(NameToString(reservation.title));
      label.BindProperty(n"tintColor", n"MainColors.Yellow");
    };
    let root = controller.GetChildWidgetByPath(n"titleAndCheckbox") as inkCompoundWidget;
    if !IsDefined(root) {
      return;
    };
    let icon = root.GetWidget(n"TXEX_ReservedLock") as inkImage;
    if !IsDefined(icon) && visible {
      icon = new inkImage();
      icon.SetName(n"TXEX_ReservedLock");
      icon.SetAtlasResource(r"base\\gameplay\\gui\\common\\icons\\atlas_common.inkatlas");
      icon.SetTexturePart(n"ico_lock");
      icon.SetSize(20.0, 28.0);
      icon.SetVAlign(inkEVerticalAlign.Center);
      icon.SetMargin(4.0, 0.0, 4.0, 0.0);
      icon.SetAffectsLayoutWhenHidden(false);
      icon.SetInteractive(false);
      icon.SetStyle(r"base\\gameplay\\gui\\common\\main_colors.inkstyle");
      icon.BindProperty(n"tintColor", n"MainColors.Yellow");
      icon.Reparent(root, 1);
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
