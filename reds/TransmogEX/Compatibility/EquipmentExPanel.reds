module EquipmentEx

import TransmogEX.Wardrobe.{GetTransmogWardrobeSystem, PresetInfo, WardrobeSystem, WardrobeOutfitSnapshot, HideInventoryWardrobe}
import Codeware.UI.*
import TransmogEX.Features.Wardrobe.{WardrobeEditControls, WardrobePanelUpdate}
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
  private let controls: ref<WardrobeEditControls>;

  public func Setup(system: wref<OutfitSystem>, screen: wref<WardrobeScreenController>, hints: wref<ButtonHints>) {
    this.catalog = GetTransmogWardrobeSystem();
    if IsDefined(this.catalog) {
      this.catalog.InitializePresetSelection(system);
    }
    this.controls = new WardrobeEditControls();
    this.controls.Attach(this, screen, this.catalog);
    super.Setup(system, screen, hints);
    if IsDefined(this.catalog) {
      let requested = this.catalog.TakePendingPresetEdit();
      if IsNameValid(requested) {
        this.BeginEdit(requested);
      }
    }
  }

  protected cb func OnUninitialize() -> Bool {
    if IsDefined(this.controls) {
      this.controls.Detach();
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
      title.SetText("TransmogEX Outfits");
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
      row.IsSelected = !IsDefined(this.draft) && !this.m_outfitSystem.IsActive();
    } else {
      row.Color = n"MainColors.ActiveBlue";
    }
    this.m_outfitListDataSource.AppendItem(row);
  }

  protected func PopulateList() {
    this.rowRevision += 1u;
    this.m_outfitListDataSource.Clear();
    if !IsDefined(this.catalog) {
      return;
    }
    let editing = IsDefined(this.draft);
    let selected = editing ? this.editing : this.catalog.GetAppliedPreset();
    let writable = this.catalog.CanWriteReservedPresets();
    this.hasEditAction = writable && this.CanEdit(selected);
    this.controls.SetState(this.hasEditAction, editing, this.editing);
    if writable || editing {
      let title = editing ? "" : this.hasEditAction ? "Edit Outfit" : "Create Outfit";
      this.ActionRow(title, 1, OutfitListAction.Save);
    }
    this.ActionRow(GetLocalizedTextByKey(n"UI-Wardrobe-NoOutfit"), 2, OutfitListAction.Unequip);
    for id in this.catalog.ListPresets() {
      this.PresetRow(id, selected, !editing && writable);
    }
    this.m_outfitListDataView.UpdateView();
    this.RefreshList();
    this.ShowButtonHints(null);
    this.m_buttonHints.RemoveButtonHint(n"back");
    this.m_buttonHints.AddButtonHint(n"back", editing ? "Cancel Editing" : this.catalog.GetWardrobeCloseLabel());
  }

  protected func ShowButtonHints(entry: wref<OutfitListEntryData>) {
    let editing = IsDefined(this.draft);
    super.ShowButtonHints(editing ? null : entry);
    this.m_buttonHints.RemoveButtonHint(n"TXEX_EditOutfit");
    if editing ? this.controls.CanSave() : this.hasEditAction {
      this.m_buttonHints.AddButtonHint(n"TXEX_EditOutfit", editing ? "Save" : "Edit");
    }
    if !editing && IsDefined(entry) && Equals(entry.Action, OutfitListAction.Save) {
      this.m_buttonHints.AddButtonHint(n"click", entry.Title);
    }
  }

  // Ink recycles stock controllers as the list scrolls. Resolve their current
  // data after a refresh, so the split buttons follow the action row and only
  // the draft keeps its checkmark while the clothing grid changes.
  private func DrawVisibleRows() {
    let rows: array<ref<inkLogicController>>;
    inkWidgetHelper.GetControllersByType(this.GetRootWidget(), n"EquipmentEx.OutfitListEntryController", rows);
    for controller in rows {
      let row = controller as OutfitListEntryController;
      let data = IsDefined(row) ? row.m_data as TXEX_PresetRow : null;
      if IsDefined(data) && data.revision == this.rowRevision {
        let action = Equals(data.Action, OutfitListAction.Save);
        this.controls.DrawKnownRow(row, action, data.Name);
        this.controls.ApplyKnownRowState(row, action);
      }
    }
  }

  protected cb func OnWardrobePanelUpdate(event: ref<WardrobePanelUpdate>) {
    let source: wref<WardrobeEditControls> = this.controls;
    if !IsDefined(source) || NotEquals(event.source, source) {
      return;
    }
    this.controls.PanelUpdateStarted();
    let command = this.controls.TakeAction();
    if command != 0 && !this.catalog.HasWardrobePopup(this) {
      if command == 1 {
        this.BeginEdit(this.catalog.GetAppliedPreset());
      } else {
        this.FinishEdit(command == 2);
      }
    }
    this.DrawVisibleRows();
    if this.controls.PrepareSplitRow() {
      this.DrawVisibleRows();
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
    row.IsRemovable = removable && !info.isReserved && !info.isLocked;
    row.IsSelected = Equals(id, selected);
    this.m_outfitListDataSource.AppendItem(row);
  }

  private func CanEdit(id: CName) -> Bool {
    if !IsNameValid(id) || !this.catalog.HasPreset(id) {
      return false;
    }
    let info = this.catalog.GetPresetInfo(id);
    return info.canEditContents;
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
    Info("Wardrobe", s"preset_edit_started id=\(id)");
    this.catalog.SetPanelDraft(id);
    // Reuse the mounted action row. Rebuilding the virtual list here leaves
    // the new controllers unbound until the next clothing or scroll event.
    this.controls.SetState(true, true, id);
    for data in this.m_outfitListDataSource.GetArray() {
      let row = data as OutfitListEntryData;
      row.IsRemovable = false;
      row.IsSelected = Equals(row.Name, id);
      if Equals(row.Action, OutfitListAction.Save) {
        row.Title = "";
      }
    }
    this.RefreshList(true);
    this.DrawVisibleRows();
    this.m_buttonHints.RemoveButtonHint(n"back");
    this.m_buttonHints.AddButtonHint(n"back", "Cancel Editing");
  }

  private func EndEdit() {
    this.draft = null;
    this.editing = n"";
    this.catalog.SetPanelDraft(n"");
  }

  private func FinishEdit(save: Bool) {
    if !IsDefined(this.draft) {
      return;
    }
    if save {
      if !this.controls.CanSave() || this.catalog.IsPresetApplied(this.editing) {
        return;
      }
      if !this.catalog.SavePanelPreset(this.editing) {
        Info("Wardrobe", "preset_edit_save_rejected");
        return;
      }
    } else {
      if !this.catalog.RestoreActiveOutfit(this.m_outfitSystem, this.draft) {
        Info("Wardrobe", "preset_cancel_deferred reason=outfit_restore_blocked");
        return;
      }
    }
    Info("Wardrobe", s"preset_edit_finished id=\(this.editing) saved=\(save)");
    this.EndEdit();
    this.PopulateList();
  }

  public func CancelFor(host: ref<inkIGameController>) -> Bool {
    return IsDefined(this.controls) && this.controls.HandleHostBack(host);
  }

  protected cb func OnOutfitListEntryClick(event: ref<OutfitListEntryClick>) {
    if !this.m_enabled || !IsDefined(this.catalog) || !IsDefined(event.entry) || IsDefined(this.draft) {
      return;
    }
    let entry = event.entry as TXEX_PresetRow;
    // Ink can deliver another callback after the first one refreshed the list.
    if !IsDefined(entry) || entry.revision != this.rowRevision {
      return;
    }
    // A checkmark indicates the current choice. Only No Outfit deactivates
    // the override. Delete remains available on a selected ordinary outfit.
    if event.action.IsAction(n"click") && entry.IsSelected {
      return;
    }
    if !this.AccessOutfitSystem() {
      return;
    }
    if event.action.IsAction(n"drop_item") && entry.IsRemovable {
      this.ShowDeleteOutfitPopup(entry.Name);
      return;
    }
    if !event.action.IsAction(n"click") {
      return;
    }
    switch entry.Action {
      case OutfitListAction.Equip:
        if this.catalog.IsPresetApplied(entry.Name) {
          return;
        }
        this.catalog.ApplyPreset(entry.Name);
        this.PopulateList();
        break;
      case OutfitListAction.Unequip:
        if !this.m_outfitSystem.IsActive() {
          return;
        }
        this.DeselectPreset();
        this.PopulateList();
        break;
      case OutfitListAction.Save:
        if !this.hasEditAction {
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
    if IsDefined(this.draft) {
      // Compare the current outfit each time so undoing the last change
      // also removes the shortcut and restores the disabled button.
      this.controls.SetSaveEnabled(!this.catalog.IsPresetApplied(this.editing));
      this.ShowButtonHints(null);
    }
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
    this.controls.RequestPanelUpdate();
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
    this.content.SetTitle("Create Outfit");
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
      this.content.SetTitle("Enter a unique, valid outfit name");
      this.input.RequestSetFocus();
      return;
    }
    let id = this.catalog.CreateManagedPreset(title);
    if !IsNameValid(id) {
      this.content.SetTitle("Couldn’t save outfit. Try again");
      this.input.RequestSetFocus();
      return;
    }
    this.catalog.ApplyPreset(id);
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
