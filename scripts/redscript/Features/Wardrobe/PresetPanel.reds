module TransmogEX.Features.Wardrobe

import TransmogEX.Wardrobe.{GetTransmogWardrobeSystem, PresetInfo, WardrobeOutfitSnapshot, WardrobeSystem}

import EquipmentEx.OutfitSystem

public class WardrobePresetPanel {
  private let service: wref<WardrobeSystem>;
  private let system: wref<OutfitSystem>;
  private let manager: wref<inkLogicController>;
  private let hints: wref<ButtonHints>;
  private let controls: ref<WardrobeEditControls>;
  private let selected: CName;
  private let draft: ref<WardrobeOutfitSnapshot>;
  private let editHint: String;
  private let cancelHint: Bool;

  public static func Create(
    manager: ref<inkLogicController>,
    screen: ref<inkIGameController>,
    system: ref<OutfitSystem>,
    hints: ref<ButtonHints>
  ) -> ref<WardrobePresetPanel> {
    let service = GetTransmogWardrobeSystem();
    if !IsDefined(service)
      || !IsDefined(system)
      || !IsDefined(hints)
      || service.IsPresetUninstallPrepared() {
      return null;
    }
    let controls = service.CreateDirectWardrobeControls(manager, screen);
    if !IsDefined(controls) {
      return null;
    }
    let panel = new WardrobePresetPanel();
    panel.service = service;
    panel.system = system;
    panel.manager = manager;
    panel.hints = hints;
    panel.controls = controls;
    panel.Select(system.GetLastUsedOutfit());
    service.TXEX_LogCatalogStep(n"wardrobe_direct_panel_attached", 0, 0, 0);
    return panel;
  }

  public func GetControls() -> ref<WardrobeEditControls> = this.controls;

  public static func RejectNewPresetName(name: String) -> Bool {
    let service = GetTransmogWardrobeSystem();
    return IsDefined(service)
      && service.HasMigratedPresetCatalog()
      && StrContains(name, ".");
  }

  public func IsEditing() -> Bool = IsDefined(this.draft);

  public func GetSelectedPreset() -> CName = this.selected;

  public func CanDelete(id: CName) -> Bool = !this.service.GetPresetInfo(id).isReserved;

  public func ShowsInPhysicalWardrobe(id: CName) -> Bool {
    let info = this.service.GetPresetInfo(id);
    return !info.isManaged || info.showInPhysicalWardrobes;
  }

  private func CanEditSelected() -> Bool =
    NotEquals(this.selected, n"") && !this.service.GetPresetInfo(this.selected).isLocked;

  public func BeginManagedEdit(id: CName) -> Bool {
    let info = this.service.GetPresetInfo(id);
    if this.IsEditing() || !info.isManaged || info.isLocked || this.system.IsBlocked() {
      return false;
    }
    let before = this.service.CaptureLiveAppearance(this.system);
    if !this.system.LoadOutfit(id) {
      return false;
    }
    this.selected = id;
    this.draft = before;
    this.Sync();
    this.controls.RequestPanelUpdate();
    return true;
  }

  public func Select(id: CName) {
    if this.IsEditing() {
      return;
    }
    this.selected = (this.system.HasOutfit(id) && this.system.IsEquipped(id) ? id : n"");
    this.controls.DiscardAction();
    this.Sync();
  }

  public func CheckSelection() {
    if !this.IsEditing()
      && NotEquals(this.selected, n"")
      && (!this.system.HasOutfit(this.selected)
        || !this.system.IsEquipped(this.selected)) {
      this.Select(n"");
    }
  }

  public func Sync() {
    let editing = this.IsEditing();
    let selected = this.CanEditSelected();
    this.controls.SetState(selected, editing, this.selected);
    if !IsDefined(this.hints) {
      return;
    }
    let label = editing ? "Save" : selected && this.controls.IsReady() ? "Edit" : "";
    if NotEquals(label, this.editHint) {
      this.editHint = label;
      if Equals(label, "") {
        this.hints.RemoveButtonHint(n"TXEX_EditOutfit");
      } else {
        this.hints.AddButtonHint(n"TXEX_EditOutfit", label);
      }
    }
    if NotEquals(editing, this.cancelHint) {
      this.cancelHint = editing;
      this.hints.RemoveButtonHint(n"click");
      this.hints.RemoveButtonHint(n"drop_item");
      this
        .hints
        .AddButtonHint(
          n"back",
          editing ? "Cancel Editing" : this.service.GetWardrobeCloseLabel()
        );
    }
  }

  public func ActionHint() -> String {
    return this.controls.UsesStockDraftRow() ? "Save Outfit" : !this.IsEditing() && this.CanEditSelected() && this.controls.IsReady() ? "Edit Outfit" : "";
  }

  public func Update() -> Bool {
    this.controls.PanelUpdateStarted();
    let refresh = this.controls.PrepareSplitRow();
    let command = this.controls.TakeAction();
    if command == 0 || this.service.HasWardrobePopup(this.manager) {
      this.Sync();
      return refresh;
    }
    if command
      == 1
      && !this.IsEditing()
      && this.CanEditSelected()
      && !this.service.HasPendingWardrobeRestore()
      && !this.system.IsBlocked() {
      this.CheckSelection();
      this.draft = this.service.CaptureSelectedOutfit(this.system, this.selected);
    } else {
      if this.IsEditing()
        && (command
          == 2
          && this.service.SaveDirectDraft(this.system, this.selected)
          || command
            == 3
            && this.service.RestoreActiveOutfit(this.system, this.draft)) {
        this.draft = null;
      }
    }
    this.Sync();
    return true;
  }

  public func Close() {
    if this.IsEditing() {
      this.service.RetryClosedWardrobeRestore(this.system, this.draft);
      this.draft = null;
    }
    this.selected = n"";
    this.Sync();
    this.controls.Detach();
    this.service.ReleaseDirectWardrobeControls(this.controls);
  }
}

