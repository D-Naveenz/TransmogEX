module EquipmentEx

import TransmogEX.Wardrobe.{GetTransmogWardrobeSystem, PresetInfo, WardrobeSystem, WardrobeOutfitSnapshot, HideInventoryWardrobe}
import Codeware.UI.*
import TransmogEX.Diagnostics.Info

// Codeware exposes the resolved instance before Ink attaches the widget.
private class TXEX_PresetPanelInstaller extends ScriptableService {
  private let active: wref<TXEX_PresetManager>;

  public static func HandleBack(host: ref<inkIGameController>) -> Bool {
    let installer = GameInstance.GetScriptableServiceContainer()
      .GetService(n"EquipmentEx.TXEX_PresetPanelInstaller") as TXEX_PresetPanelInstaller;
    return IsDefined(installer) && IsDefined(installer.active) && installer.active.CancelFor(host);
  }

  private cb func OnLoad() {
    let target = inkWidgetTarget.Library(r"equipment_ex\\gui\\wardrobe.inkwidget", n"OutfitManager");
    GameInstance.GetCallbackSystem()
      .RegisterCallback(n"InkWidget/Spawn", this, n"OnPresetManagerSpawn")
      .AddTarget(target);
  }

  private cb func OnPresetManagerSpawn(event: ref<inkWidgetSpawnEvent>) {
    let catalog = GetTransmogWardrobeSystem();
    if !IsDefined(catalog) || !catalog.IsOwnedPresetCatalogReady() {
      return;
    }
    let instance = event.GetItemInstance();
    if !IsDefined(instance) || !IsDefined(instance.rootWidget) {
      return;
    }
    let controller = instance.rootWidget.logicController;
    if !IsDefined(controller) {
      return;
    }
    let type = Reflection.GetClassOf(ToVariant(controller), true);
    if !IsDefined(type) || NotEquals(type.GetName(), n"EquipmentEx.OutfitManagerController") {
      return;
    }
    // Codeware delivers this event before the widget attaches. The stock
    // screen will resolve the new controller and call its inherited Setup.
    let manager = new TXEX_PresetManager();
    instance.rootWidget.logicController = manager;
    this.active = manager;
    Info("Wardrobe", "preset_manager_replaced");
  }
}

private class TXEX_PresetRow extends OutfitListEntryData {
  public let revision: Uint32;
}

private class TXEX_PresetManager extends OutfitManagerController {
  private let catalog: wref<WardrobeSystem>;
  private let draft: ref<WardrobeOutfitSnapshot>;
  private let editing: CName;
  private let rowRevision: Uint32;
  private let hasEditAction: Bool;
  private let editError: String;

  public func Setup(system: wref<OutfitSystem>, screen: wref<WardrobeScreenController>, hints: wref<ButtonHints>) {
    this.catalog = GetTransmogWardrobeSystem();
    if IsDefined(this.catalog) {
      this.catalog.InitializePresetSelection(system);
    }
    super.Setup(system, screen, hints);
    if IsDefined(this.catalog) {
      let requested = this.catalog.TakePendingPresetEdit();
      if IsNameValid(requested) {
        this.BeginEdit(requested);
      }
    }
    screen.RegisterToGlobalInputCallback(n"OnPreOnRelease", this, n"OnPresetInput");
  }

  protected cb func OnUninitialize() -> Bool {
    if IsDefined(this.m_wardrobeScreen) {
      this.m_wardrobeScreen.UnregisterFromGlobalInputCallback(n"OnPreOnRelease", this, n"OnPresetInput");
    }
    if IsDefined(this.draft) {
      this.catalog.RetryClosedWardrobeRestore(this.m_outfitSystem, this.draft);
      this.EndEdit();
    }
    if IsDefined(this.m_buttonHints) {
      this.m_buttonHints.RemoveButtonHint(n"TXEX_EditOutfit");
    }
    return true;
  }

  protected func InitializeLayout() {
    super.InitializeLayout();
    let title = this.GetChildWidgetByPath(n"header/title") as inkText;
    if IsDefined(title) {
      title.SetText("TransmogEX Presets");
    }
  }

  private func ActionRow(title: String, position: Int32, action: OutfitListAction) {
    let row = new TXEX_PresetRow();
    row.revision = this.rowRevision;
    row.Title = title;
    row.Postition = position;
    row.Action = action;
    if Equals(action, OutfitListAction.Unequip) {
      row.IsSelectable = true;
      row.IsSelected = !this.m_outfitSystem.IsActive();
    } else {
      row.Color = n"MainColors.ActiveBlue";
    }
    this.m_outfitListDataSource.AppendItem(row);
  }

  protected func PopulateList() {
    this.rowRevision += 1u;
    this.m_outfitListDataSource.Clear();
    this.hasEditAction = false;
    if IsDefined(this.catalog) {
      if IsDefined(this.draft) {
        this.ActionRow(Equals(this.editError, "") ? "Save Outfit" : this.editError, 1, OutfitListAction.Save);
        this.ActionRow("Cancel Editing", 2, OutfitListAction.Save);
        this.PresetRow(this.editing, this.editing, false);
      } else {
        let selected = this.catalog.GetAppliedPreset();
        if this.catalog.CanWriteReservedPresets() {
          this.ActionRow("Create Preset", 1, OutfitListAction.Save);
          this.hasEditAction = this.CanEdit(selected);
          if this.hasEditAction {
            this.ActionRow("Edit Outfit", 2, OutfitListAction.Save);
          }
        }
        this.ActionRow(GetLocalizedTextByKey(n"UI-Wardrobe-NoOutfit"), 3, OutfitListAction.Unequip);
        for id in this.catalog.ListPresets() {
          this.PresetRow(id, selected, this.catalog.CanWriteReservedPresets() && this.CanEdit(id));
        }
      }
    }
    this.m_outfitListDataView.UpdateView();
    // Virtual rows can keep their controllers when the sorted list is rebuilt.
    this.QueueEvent(new OutfitListRefresh());
    this.m_buttonHints.RemoveButtonHint(n"TXEX_EditOutfit");
    if IsDefined(this.draft) || this.hasEditAction {
      this.m_buttonHints.AddButtonHint(n"TXEX_EditOutfit", IsDefined(this.draft) ? "Save Outfit" : "Edit Outfit");
    }
  }

  private func PresetRow(id: CName, selected: CName, removable: Bool) {
    let row = new TXEX_PresetRow();
    row.revision = this.rowRevision;
    row.Name = id;
    let info = this.catalog.GetPresetInfo(id);
    row.Title = info.displayName;
    if info.isReserved {
      row.Color = n"MainColors.Yellow";
    }
    row.Action = OutfitListAction.Equip;
    row.IsSelectable = true;
    row.IsRemovable = removable;
    row.IsSelected = Equals(id, selected);
    this.m_outfitListDataSource.AppendItem(row);
  }

  private func CanEdit(id: CName) -> Bool {
    if !IsNameValid(id) || !this.catalog.HasPreset(id) {
      return false;
    }
    let info = this.catalog.GetPresetInfo(id);
    return !info.isLocked && (!info.isReserved || info.isManaged);
  }

  private func BeginEdit(id: CName) {
    if !this.catalog.CanWriteReservedPresets() || !this.CanEdit(id)
      || this.m_outfitSystem.IsBlocked() || this.catalog.IsDirectWardrobeBusy() {
      return;
    }
    let before = this.catalog.CaptureLiveAppearance(this.m_outfitSystem);
    if !IsDefined(before) {
      Info("Wardrobe", "preset_edit_rejected reason=restore_snapshot_unavailable");
      return;
    }
    // The CET edit entry can request a different outfit. A partial apply
    // cannot open a draft because saving it could discard unavailable items.
    if !Equals(id, before.name) {
      if !this.catalog.ApplyPreset(id) || !this.catalog.IsPresetApplied(id) {
        this.catalog.RetryClosedWardrobeRestore(this.m_outfitSystem, before);
        this.PopulateList();
        return;
      }
    }
    this.draft = before;
    this.editing = id;
    this.editError = "";
    this.catalog.SetPanelEditing(true);
    this.PopulateList();
  }

  private func EndEdit() {
    this.draft = null;
    this.editing = n"";
    this.editError = "";
    this.catalog.SetPanelEditing(false);
  }

  private func FinishEdit(save: Bool) {
    if !IsDefined(this.draft) {
      return;
    }
    if save {
      if !this.catalog.SavePanelPreset(this.editing) {
        this.editError = "Couldn’t save. Retry";
        this.PopulateList();
        return;
      }
    } else {
      if !this.catalog.RestoreActiveOutfit(this.m_outfitSystem, this.draft) {
        Info("Wardrobe", "preset_cancel_deferred reason=outfit_restore_blocked");
        return;
      }
    }
    this.EndEdit();
    this.PopulateList();
  }

  public func CancelFor(host: ref<inkIGameController>) -> Bool {
    if !IsDefined(this.draft) || !IsDefined(host) || !IsDefined(this.m_wardrobeScreen) {
      return false;
    }
    let root: wref<inkWidget> = host.GetRootWidget();
    let widget: wref<inkWidget> = this.m_wardrobeScreen.GetRootWidget();
    while IsDefined(widget) && NotEquals(widget, root) {
      widget = widget.GetParentWidget();
    }
    if !IsDefined(widget) || this.catalog.HasWardrobePopup(this) {
      return false;
    }
    if this.catalog.IsWardrobeSearchFocused(this.m_wardrobeScreen) {
      this.m_wardrobeScreen.RequestSetFocus(null);
    } else {
      this.FinishEdit(false);
    }
    return true;
  }

  private cb func OnPresetInput(event: ref<inkPointerEvent>) -> Bool {
    if !IsDefined(this.catalog) || this.catalog.IsWardrobeSearchFocused(this.m_wardrobeScreen)
      || this.catalog.HasWardrobePopup(this) {
      return false;
    }
    if IsDefined(this.draft) && event.IsAction(n"back") {
      this.FinishEdit(false);
    } else {
      if !event.IsAction(n"TXEX_EditOutfit") {
        return false;
      }
      if IsDefined(this.draft) {
        this.FinishEdit(true);
      } else {
        if !this.hasEditAction {
          return false;
        }
        this.BeginEdit(this.catalog.GetAppliedPreset());
      }
    }
    event.Consume();
    return true;
  }

  protected cb func OnOutfitListEntryClick(event: ref<OutfitListEntryClick>) {
    if !this.m_enabled || !IsDefined(this.catalog) || !IsDefined(event.entry)
      || !this.AccessOutfitSystem() {
      return;
    }
    let entry = event.entry as TXEX_PresetRow;
    // Ink can deliver another callback after the first one refreshed the list.
    if !IsDefined(entry) || entry.revision != this.rowRevision {
      return;
    }
    if event.action.IsAction(n"drop_item") && entry.IsRemovable && !IsDefined(this.draft) {
      this.ShowDeleteOutfitPopup(entry.Name);
      return;
    }
    if !event.action.IsAction(n"click") {
      return;
    }
    if IsDefined(this.draft) {
      if Equals(entry.Action, OutfitListAction.Save) {
        this.FinishEdit(entry.Postition == 1);
      }
      return;
    }
    switch entry.Action {
      case OutfitListAction.Equip:
        if this.catalog.IsPresetApplied(entry.Name) {
          this.DeselectPreset();
        } else {
          this.catalog.ApplyPreset(entry.Name);
        }
        let selected = this.catalog.GetAppliedPreset();
        Info("Wardrobe", s"preset_toggle requested=\(entry.Name) selected=\(selected) active=\(this.m_outfitSystem.IsActive())");
        this.RefreshList(true);
        break;
      case OutfitListAction.Unequip:
        this.DeselectPreset();
        this.RefreshList(true);
        break;
      case OutfitListAction.Save:
        if entry.Postition == 1 {
          TXEX_PresetNamePopup.Show(this.m_wardrobeScreen, this.catalog, this);
        } else {
          this.BeginEdit(this.catalog.GetAppliedPreset());
        }
        break;
    }
  }

  private func DeselectPreset() {
    this.m_outfitSystem.Deactivate();
    if !this.m_outfitSystem.IsActive() {
      this.catalog.ClearPresetSelection();
    }
  }

  protected cb func OnDeleteOutfitPopupClosed(data: ref<inkGameNotificationData>) {
    let result = data as GenericMessageNotificationCloseData;
    let id = this.m_popupOutfit;
    this.ResetPopupState();
    if IsDefined(result) && Equals(result.result, GenericMessageNotificationResult.Confirm)
      && IsDefined(this.catalog) && this.catalog.RemovePanelPreset(id) {
      this.PopulateList();
    }
  }

  protected func RefreshList(opt updateState: Bool) {
    if updateState && IsDefined(this.catalog) && !IsDefined(this.draft) {
      let selected = this.catalog.GetAppliedPreset();
      if NotEquals(this.hasEditAction, this.catalog.CanWriteReservedPresets() && this.CanEdit(selected)) {
        this.PopulateList();
        return;
      }
      for data in this.m_outfitListDataSource.GetArray() {
        let row = data as OutfitListEntryData;
        if row.IsSelectable {
          row.IsSelected = Equals(row.Action, OutfitListAction.Unequip)
            ? !this.m_outfitSystem.IsActive() : Equals(row.Name, selected);
        }
      }
    }
    this.QueueEvent(new OutfitListRefresh());
  }
}

private class TXEX_PresetNamePopup extends InMenuPopup {
  private let input: ref<HubTextInput>;
  private let catalog: wref<WardrobeSystem>;
  private let manager: wref<TXEX_PresetManager>;
  private let content: ref<InMenuPopupContent>;

  public static func Show(screen: ref<inkGameController>, catalog: ref<WardrobeSystem>, manager: ref<TXEX_PresetManager>) {
    let popup = new TXEX_PresetNamePopup();
    popup.catalog = catalog;
    popup.manager = manager;
    popup.Open(screen);
  }

  protected cb func OnCreate() {
    super.OnCreate();
    this.content = InMenuPopupContent.Create();
    this.content.SetTitle("Create Preset");
    this.content.Reparent(this);
    this.input = HubTextInput.Create();
    this.input.SetMaxLength(80);
    this.input.SetWidth(600.0);
    this.input.Reparent(this.content.GetContainerWidget());
    let footer = InMenuPopupFooter.Create();
    footer.Reparent(this);
    let save = PopupButton.Create();
    save.SetText(GetLocalizedTextByKey(n"UI-ResourceExports-Confirm"));
    save.SetInputAction(n"one_click_confirm");
    save.Reparent(footer);
    let cancel = PopupButton.Create();
    cancel.SetText(GetLocalizedText("LocKey#22175"));
    cancel.SetInputAction(n"cancel");
    cancel.Reparent(footer);
  }

  protected cb func OnInitialize() {
    super.OnInitialize();
    this.input.RequestSetFocus();
  }

  protected func Confirm() {
    let title = this.input.GetText();
    if !IsDefined(this.catalog) || !IsDefined(this.manager) {
      return;
    }
    if !this.catalog.CanCreatePresetWithTitle(title) {
      this.content.SetTitle("Enter a unique, valid preset name");
      this.input.RequestSetFocus();
      return;
    }
    let id = this.catalog.CreateManagedPreset(title);
    if !IsNameValid(id) {
      this.content.SetTitle("Couldn’t save preset. Try again");
      this.input.RequestSetFocus();
      return;
    }
    this.manager.OnOutfitSaved(id);
    super.Confirm();
  }
}

@wrapMethod(gameuiInventoryGameController)
private final func SetupSetButton() -> Void {
  wrappedMethod();
  let player = this.GetPlayerControlledObject();
  if IsDefined(player) && HideInventoryWardrobe(player.GetGame()) && IsDefined(this.m_wardrobeButton) {
    this.m_wardrobeButton.SetVisible(false);
  }
}

@wrapMethod(WardrobeUIGameController)
protected cb func OnBack(data: ref<IScriptable>) -> Bool {
  return TXEX_PresetPanelInstaller.HandleBack(this) || wrappedMethod(data);
}

@wrapMethod(gameuiInventoryGameController)
protected cb func OnBack(data: ref<IScriptable>) -> Bool {
  return TXEX_PresetPanelInstaller.HandleBack(this) || wrappedMethod(data);
}

@wrapMethod(InventoryItemModeLogicController)
private final func UpdateOutfitWardrobe(active: Bool, activeSetOverride: Int32) {
  if !HideInventoryWardrobe(GetGameInstance()) {
    wrappedMethod(active, activeSetOverride);
  }
}
