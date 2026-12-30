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

private class TXEX_PresetManager extends OutfitManagerController {
  private let catalog: wref<WardrobeSystem>;
  private let draft: ref<WardrobeOutfitSnapshot>;
  private let editing: CName;

  public func Setup(system: wref<OutfitSystem>, screen: wref<WardrobeScreenController>, hints: wref<ButtonHints>) {
    this.catalog = GetTransmogWardrobeSystem();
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
    let row = new OutfitListEntryData();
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
    this.m_outfitListDataSource.Clear();
    if IsDefined(this.catalog) {
      if IsDefined(this.draft) {
        this.ActionRow("Save Outfit", 1, OutfitListAction.Save);
        this.ActionRow("Cancel Editing", 2, OutfitListAction.Save);
      } else {
        if this.catalog.CanWriteReservedPresets() {
          this.ActionRow("Create Preset", 1, OutfitListAction.Save);
          if this.CanEdit(this.catalog.GetAppliedPreset()) {
            this.ActionRow("Edit Outfit", 2, OutfitListAction.Save);
          }
        }
        this.ActionRow(GetLocalizedTextByKey(n"UI-Wardrobe-NoOutfit"), 3, OutfitListAction.Unequip);
        for id in this.catalog.ListPresets() {
          let row = new OutfitListEntryData();
          row.Name = id;
          let info = this.catalog.GetPresetInfo(id);
          row.Title = info.displayName;
          if info.isReserved {
            row.Color = n"MainColors.Yellow";
          }
          row.Action = OutfitListAction.Equip;
          row.IsSelectable = true;
          row.IsRemovable = this.catalog.CanWriteReservedPresets() && this.CanEdit(id);
          row.IsSelected = this.catalog.IsPresetApplied(id);
          this.m_outfitListDataSource.AppendItem(row);
        }
      }
    }
    this.m_outfitListDataView.UpdateView();
  }

  private func CanEdit(id: CName) -> Bool {
    if !IsNameValid(id) || !this.catalog.HasPreset(id) {
      return false;
    }
    let info = this.catalog.GetPresetInfo(id);
    return !info.isLocked && (!info.isReserved || info.isManaged);
  }

  private func BeginEdit(id: CName) {
    if IsDefined(this.draft) || !this.catalog.CanWriteReservedPresets() || !this.CanEdit(id)
      || this.m_outfitSystem.IsBlocked() || this.catalog.HasPendingWardrobeRestore() {
      return;
    }
    let before = this.catalog.CaptureLiveAppearance(this.m_outfitSystem);
    if !this.catalog.ApplyPreset(id) || !this.catalog.IsPresetApplied(id) {
      this.catalog.RetryClosedWardrobeRestore(this.m_outfitSystem, before);
      return;
    }
    this.draft = before;
    this.editing = id;
    this.catalog.SetPanelEditing(true);
    this.PopulateList();
  }

  private func EndEdit() {
    this.draft = null;
    this.editing = n"";
    this.catalog.SetPanelEditing(false);
  }

  private func FinishEdit(save: Bool) {
    if !IsDefined(this.draft) {
      return;
    }
    if save {
      if !this.catalog.SavePanelPreset(this.editing) {
        return;
      }
    } else {
      if !this.catalog.RestoreActiveOutfit(this.m_outfitSystem, this.draft) {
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
    let entry = event.entry;
    // Ink can deliver another callback after the first one refreshed the list.
    if !ArrayContains(this.m_outfitListDataSource.GetArray(), entry as IScriptable) {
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
        this.catalog.ApplyPreset(entry.Name);
        this.PopulateList();
        break;
      case OutfitListAction.Unequip:
        this.m_outfitSystem.Deactivate();
        this.catalog.ClearPresetSelection();
        this.PopulateList();
        break;
      case OutfitListAction.Save:
        if entry.Postition == 1 {
          TXEX_PresetNamePopup.Show(this.m_wardrobeScreen, this.catalog);
        } else {
          this.BeginEdit(this.catalog.GetAppliedPreset());
        }
        break;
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
    if updateState && IsDefined(this.catalog) {
      for data in this.m_outfitListDataSource.GetArray() {
        let row = data as OutfitListEntryData;
        if row.IsSelectable {
          row.IsSelected = Equals(row.Action, OutfitListAction.Unequip)
            ? !this.m_outfitSystem.IsActive() : this.catalog.IsPresetApplied(row.Name);
        }
      }
    }
    this.QueueEvent(new OutfitListRefresh());
  }
}

private class TXEX_PresetNamePopup extends InMenuPopup {
  private let input: ref<HubTextInput>;
  private let catalog: wref<WardrobeSystem>;

  public static func Show(screen: ref<inkGameController>, catalog: ref<WardrobeSystem>) {
    let popup = new TXEX_PresetNamePopup();
    popup.catalog = catalog;
    popup.Open(screen);
  }

  protected cb func OnCreate() {
    super.OnCreate();
    let content = InMenuPopupContent.Create();
    content.SetTitle("Create preset");
    content.Reparent(this);
    this.input = HubTextInput.Create();
    this.input.SetMaxLength(80);
    this.input.SetWidth(600.0);
    this.input.Reparent(content.GetContainerWidget());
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

  protected cb func OnConfirm() {
    if IsDefined(this.catalog) {
      this.catalog.CreateManagedPreset(this.input.GetText());
    }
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
