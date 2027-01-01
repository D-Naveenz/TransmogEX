module EquipmentEx

import TransmogEX.EquipmentExOverrides.ApplyAvailableOutfitParts
import TransmogEX.Diagnostics.Info

// Opt-in fixture for the unmodified Equipment-EX 1.3.3 scripts. The class
// lives in EquipmentEx so redscript can resolve the package-private manager
// and row types. The fixture itself ships from a TransmogEX path.
private class TXEX_StockWardrobeProbe extends ScriptableService {
  private cb func OnLoad() {
    let target = inkWidgetTarget.Library(r"equipment_ex\\gui\\wardrobe.inkwidget", n"OutfitManager");
    GameInstance.GetCallbackSystem()
      .RegisterCallback(n"InkWidget/Spawn", this, n"OnPresetManagerSpawn")
      .AddTarget(target);
  }

  private cb func OnPresetManagerSpawn(event: ref<inkWidgetSpawnEvent>) {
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
    instance.rootWidget.logicController = new TXEX_StockPresetManager();
    Info("StockWardrobeProbe", "preset_manager_replaced");
  }
}

private class TXEX_StockPresetManager extends OutfitManagerController {
  protected func InitializeLayout() {
    super.InitializeLayout();
    let title = this.GetChildWidgetByPath(n"header/title") as inkText;
    if IsDefined(title) {
      title.SetText("TransmogEX Presets");
    }
  }

  protected func PopulateList() {
    this.m_outfitListDataSource.Clear();
    let clear = new OutfitListEntryData();
    clear.Title = GetLocalizedTextByKey(n"UI-Wardrobe-NoOutfit");
    clear.Action = OutfitListAction.Unequip;
    clear.Postition = 1;
    clear.IsSelectable = true;
    clear.IsSelected = !this.m_outfitSystem.IsActive();
    this.m_outfitListDataSource.AppendItem(clear);

    let names = this.m_outfitSystem.GetOutfits();
    for id in names {
      let row = new OutfitListEntryData();
      row.Name = id;
      row.Title = NameToString(id);
      row.Action = OutfitListAction.Equip;
      row.IsSelectable = true;
      row.IsSelected = this.m_outfitSystem.IsEquipped(id);
      this.m_outfitListDataSource.AppendItem(row);
    }
    this.m_outfitListDataView.UpdateView();
    Info("StockWardrobeProbe", s"preset_manager_ready outfits=\(ArraySize(names))");
  }

  protected cb func OnOutfitListEntryClick(event: ref<OutfitListEntryClick>) {
    if !this.m_enabled || !IsDefined(event.entry) || !event.action.IsAction(n"click")
      || !this.AccessOutfitSystem() {
      return;
    }
    if Equals(event.entry.Action, OutfitListAction.Unequip) {
      this.m_outfitSystem.Deactivate();
    } else {
      if !this.m_outfitSystem.HasOutfit(event.entry.Name) {
        return;
      }
      if !this.m_outfitSystem.IsActive() {
        this.m_outfitSystem.UnequipAll();
      }
      let parts = this.m_outfitSystem.GetOutfitParts(event.entry.Name);
      let skipped = ApplyAvailableOutfitParts(this.m_outfitSystem, parts);
      Info("StockWardrobeProbe", s"preset_applied skipped=\(skipped)");
    }
    this.RefreshList(true);
    this.ShowButtonHints(event.entry);
  }

  // The fixture reads the stock catalog and only changes the live outfit.
  protected cb func ShowDeleteOutfitPopup(outfitName: CName) {}

  // The stock refresh treats any selectable row as a named outfit. The
  // unnamed row represents deactivation even when the active outfit is empty.
  protected func RefreshList(opt updateState: Bool) {
    super.RefreshList(updateState);
    if updateState {
      for data in this.m_outfitListDataSource.GetArray() {
        let row = data as OutfitListEntryData;
        if Equals(row.Action, OutfitListAction.Unequip) {
          row.IsSelected = !this.m_outfitSystem.IsActive();
          break;
        }
      }
    }
  }
}
