module TransmogEX.Wardrobe

import EquipmentEx.OutfitListAction

private enum WardrobeButtonCommand {
  None = 0,
  Edit = 1,
  Save = 2,
  Cancel = 3,
}

private class WardrobeLockedRow {
  public let root: wref<inkWidget>;
  public let interactive: Bool;
  public let focusable: Bool;

  public func Restore() {
    if IsDefined(this.root) {
      this.root.SetInteractive(this.interactive);
      this.root.SetSupportFocus(this.focusable);
      this.root.SetOpacity(1.0);
    }
  }
}

private struct WardrobeStockWidget {
  public let widget: wref<inkWidget>;
  public let visible: Bool;
  public let affectsLayoutWhenHidden: Bool;
}

private class WardrobeActionRow {
  public let root: wref<inkCompoundWidget>;
  public let panel: ref<inkHorizontalPanel>;
  public let save: ref<inkCanvas>;
  public let cancel: ref<inkCanvas>;
  public let mounted: Bool;
  private let stockWidgets: array<WardrobeStockWidget>;

  public func Show() {
    if ArraySize(this.stockWidgets) == 0 {
      let panelWidget: wref<inkWidget> = this.panel;
      let index = 0;
      while index < this.root.GetNumChildren() {
        let child = this.root.GetWidgetByIndex(index);
        if IsDefined(child) && NotEquals(child, panelWidget) {
          ArrayPush(
            this.stockWidgets,
            new WardrobeStockWidget(child, child.IsVisible(), child.GetAffectsLayoutWhenHidden())
          );
        }
        index += 1;
      }
    }
    for stock in this.stockWidgets {
      if IsDefined(stock.widget) {
        stock
          .widget
          .SetAffectsLayoutWhenHidden(stock.visible || stock.affectsLayoutWhenHidden);
        stock.widget.SetVisible(false);
      }
    }
    this.panel.SetVisible(true);
  }

  public func Hide() {
    if IsDefined(this.panel) {
      this.panel.SetVisible(false);
    }
    for stock in this.stockWidgets {
      if IsDefined(stock.widget) {
        stock.widget.SetAffectsLayoutWhenHidden(stock.affectsLayoutWhenHidden);
        stock.widget.SetVisible(stock.visible);
      }
    }
    ArrayClear(this.stockWidgets);
  }
}

public class WardrobeEditControls extends IScriptable {
  private let manager: wref<inkLogicController>;
  private let screen: wref<inkIGameController>;
  private let wardrobe: wref<WardrobeSystem>;
  private let managerRoot: wref<inkWidget>;
  private let list: wref<inkWidget>;
  private let actionRows: array<ref<WardrobeActionRow>>;
  private let lockedRows: array<ref<WardrobeLockedRow>>;
  private let hasSelection: Bool;
  private let editing: Bool;
  private let stockDraftRow: Bool;
  private let draft: CName;
  private let pendingAction: WardrobeButtonCommand;
  private let ready: Bool;
  private let actionRoot: wref<inkCompoundWidget>;
  private let splitVisible: Bool;

  public func Attach(
    manager: ref<inkLogicController>,
    screen: ref<inkIGameController>,
    wardrobe: ref<WardrobeSystem>
  ) -> Bool {
    this.managerRoot = manager.GetRootWidget();
    this.list = manager.GetChildWidgetByPath(n"scroll_wrapper/scroll_area/outfit_list");
    if !IsDefined(this.managerRoot) || !IsDefined(this.list) || !IsDefined(screen) {
      return false;
    }
    this.manager = manager;
    this.screen = screen;
    this.wardrobe = wardrobe;
    screen
      .RegisterToGlobalInputCallback(n"OnPreOnRelease", this, n"OnShortcutRelease");
    return true;
  }

  public static func IsInside(child: wref<inkWidget>, ancestor: wref<inkWidget>) -> Bool {
    if IsDefined(ancestor) {
      while IsDefined(child) {
        if Equals(child, ancestor) {
          return true;
        }
        child = child.GetParentWidget();
      }
    }
    return false;
  }

  public func Owns(row: ref<inkLogicController>) -> Bool {
    return WardrobeEditControls.IsInside(row.GetRootWidget(), this.managerRoot);
  }

  public func IsReady() -> Bool = IsDefined(this.list) && this.ready;

  public func UsesStockDraftRow() -> Bool = this.editing && !this.splitVisible;

  public func RoutePresetClick(actionRow: Bool, primaryClick: Bool) -> Bool {
    if !IsDefined(this.managerRoot) {
      return false;
    }
    if this.editing {
      if actionRow && primaryClick && this.UsesStockDraftRow() && !this.wardrobe.HasWardrobePopup(this.manager)
        && Equals(this.pendingAction, WardrobeButtonCommand.None) {
        this.pendingAction = WardrobeButtonCommand.Save;
      }
      return true;
    }
    if primaryClick && actionRow && this.hasSelection && this.IsReady() {
      if !this.wardrobe.HasWardrobePopup(this.manager) && Equals(this.pendingAction, WardrobeButtonCommand.None) {
        this.pendingAction = WardrobeButtonCommand.Edit;
      }
      return true;
    }
    return false;
  }

  public func IsStockDraftActionRow(row: ref<inkLogicController>) -> Bool {
    return this.UsesStockDraftRow() && WardrobeEditControls.IsActionRow(row);
  }

  public func SetState(hasSelection: Bool, editing: Bool, opt draft: CName) {
    if this.editing && !editing {
      this.splitVisible = false;
      if IsDefined(this.screen)
        && !this.wardrobe.IsWardrobeSearchFocused(this.screen) {
        this.screen.RequestSetFocus(null);
      }
      this.UnlockRows();
      for actionRow in this.actionRows {
        this.HideButtons(actionRow);
      }
    }
    this.hasSelection = hasSelection;
    this.editing = editing;
    this.draft = draft;
  }

  private cb func OnShortcutRelease(event: ref<inkPointerEvent>) -> Bool {
    if !event.IsAction(n"TXEX_EditOutfit")
      || !IsDefined(this.managerRoot)
      || !this.managerRoot.IsInteractive()
      || !(this.editing || this.hasSelection && this.IsReady())
      || this.wardrobe.HasWardrobePopup(this.manager)
      || this.wardrobe.IsWardrobeSearchFocused(this.screen) {
      return false;
    }
    if Equals(this.pendingAction, WardrobeButtonCommand.None) {
      this.pendingAction = (this.editing ? WardrobeButtonCommand.Save : WardrobeButtonCommand.Edit);
    }
    event.Consume();
    return true;
  }

  private static func ReadRowField(row: ref<inkLogicController>, field: CName) -> Variant {
    let item = row as inkVirtualCompoundItemController;
    if IsDefined(item) {
      return WardrobeEditControls.ReadVariantField(item.GetData(), field);
    }
    return ToVariant(null);
  }

  public static func ReadField(object: ref<IScriptable>, field: CName) -> Variant {
    return WardrobeEditControls.ReadVariantField(ToVariant(object), field);
  }

  private static func ReadVariantField(owner: Variant, field: CName) -> Variant {
    let type = Reflection.GetClassOf(owner, true);
    if IsDefined(type) {
      let property = type.GetProperty(field);
      if IsDefined(property) {
        return property.GetValue(owner);
      }
    }
    return ToVariant(null);
  }

  public static func IsActionRow(row: ref<inkLogicController>) -> Bool {
    let value = WardrobeEditControls.ReadRowField(row, n"Action");
    if Equals(FromVariant<OutfitListAction>(value), OutfitListAction.Save) {
      return true;
    }
    // Equipment-EX gives the leading Save Outfit row no checkbox.
    let item = row as inkVirtualCompoundItemController;
    let checkbox = row.GetChildWidgetByPath(n"titleAndCheckbox/checkbox");
    return IsDefined(item)
      && item.GetIndex() == 0u
      && IsDefined(checkbox)
      && !checkbox.IsVisible();
  }

  public static func GetOutfitId(row: ref<inkLogicController>, label: ref<inkText>) -> CName {
    let name = FromVariant<CName>(WardrobeEditControls.ReadRowField(row, n"Name"));
    if NotEquals(name, n"") {
      return name;
    }
    // The legacy renderer writes the ID into a preset's label before decoration.
    let checkbox = row.GetChildWidgetByPath(n"titleAndCheckbox/checkbox");
    return IsDefined(checkbox) && checkbox.IsVisible() ? StringToName(label.GetText()) : n"";
  }

  public func DrawRow(row: ref<inkLogicController>) {
    let label = row.GetChildWidgetByPath(n"titleAndCheckbox/FilterName") as inkText;
    if IsDefined(label) {
      this.DrawKnownRow(row, WardrobeEditControls.IsActionRow(row), WardrobeEditControls.GetOutfitId(row, label));
    }
  }

  public func DrawKnownRow(row: ref<inkLogicController>, isAction: Bool, id: CName) {
    let root = row.GetRootCompoundWidget();
    let title = row.GetChildWidgetByPath(n"titleAndCheckbox");
    let label = row.GetChildWidgetByPath(n"titleAndCheckbox/FilterName") as inkText;
    if !IsDefined(root) || !IsDefined(title) || !IsDefined(label) {
      return;
    }
    let actionRow = this.FindActionRow(root);
    if !isAction {
      if Equals(this.actionRoot, root) {
        this.actionRoot = null;
        this.splitVisible = false;
      }
      if IsDefined(actionRow) {
        this.HideButtons(actionRow);
      }
      if this.editing {
        let check = row.GetChildWidgetByPath(n"titleAndCheckbox/checkbox/checkbox");
        if IsDefined(check) {
          check
            .SetVisible(Equals(id, this.draft));
        }
      }
      return;
    }
    this.actionRoot = root;
    this.ready = true;
    if !this.editing {
      if this.hasSelection {
        label.SetText("Edit Outfit");
      }
      return;
    }
    this.UnlockRow(root);
    if this.stockDraftRow || !IsDefined(actionRow) || !actionRow.mounted {
      this.splitVisible = false;
      label.SetText(GetLocalizedTextByKey(n"UI-Wardrobe-SaveSet"));
      return;
    }
    actionRow.panel.SetVisible(true);
    if !actionRow.save.IsInteractive() || !actionRow.cancel.IsInteractive() {
      this.HideButtons(actionRow);
      this.stockDraftRow = true;
      this.splitVisible = false;
      label.SetText(GetLocalizedTextByKey(n"UI-Wardrobe-SaveSet"));
      this.wardrobe.TXEX_LogCatalogStep(n"wardrobe_split_input_unavailable", 1, 0, 0);
      return;
    }
    root.SetState(n"Default");
    actionRow.Show();
    this.splitVisible = true;
  }

  public func PrepareSplitRow() -> Bool {
    if this.stockDraftRow || !IsDefined(this.actionRoot) {
      return false;
    }
    let actionRow = this.FindActionRow(this.actionRoot);
    if !IsDefined(actionRow) {
      this.MountActionRow(this.actionRoot);
      return false;
    }
    if actionRow.mounted {
      return false;
    }
    let root: wref<inkWidget> = actionRow.root;
    let panel: wref<inkWidget> = actionRow.panel;
    let attached = Equals(actionRow.panel.GetParentWidget(), root);
    let buttons = Equals(actionRow.save.GetParentWidget(), panel) && Equals(actionRow.cancel.GetParentWidget(), panel);
    if !attached || !buttons {
      this.stockDraftRow = true;
      this.wardrobe.TXEX_LogCatalogStep(n"wardrobe_split_mount_failed", 1, attached ? 1 : 0, buttons ? 2 : 0);
      return false;
    }
    actionRow.mounted = true;
    this.wardrobe.TXEX_LogCatalogStep(n"wardrobe_split_mounted", 0, 1, 2);
    return this.editing;
  }

  private func FindActionRow(root: wref<inkCompoundWidget>) -> ref<WardrobeActionRow> {
    for actionRow in this.actionRows {
      if Equals(actionRow.root, root) {
        return actionRow;
      }
    }
    return null;
  }

  private func MountActionRow(root: ref<inkCompoundWidget>) {
    let panel: ref<inkHorizontalPanel>;
    let index = 0;
    while index < root.GetNumChildren() {
      let child = root.GetWidgetByIndex(index);
      if IsDefined(child) && Equals(child.GetName(), n"TXEX_EditActions") {
        panel = child as inkHorizontalPanel;
        if !IsDefined(panel) {
          this.stockDraftRow = true;
          this.wardrobe.TXEX_LogCatalogStep(n"wardrobe_split_invalid_panel", 1, 0, 0);
          return;
        }
        break;
      }
      index += 1;
    }
    let actionRow = new WardrobeActionRow();
    actionRow.root = root;
    if IsDefined(panel) {
      actionRow.save = panel.GetWidgetByIndex(0) as inkCanvas;
      actionRow.cancel = panel.GetWidgetByIndex(1) as inkCanvas;
    } else {
      panel = new inkHorizontalPanel();
      panel.SetName(n"TXEX_EditActions");
      panel.SetAnchor(inkEAnchor.Fill);
      panel.SetChildMargin(inkMargin(0.0, 0.0, 6.0, 0.0));
      panel.SetVisible(false);
      panel.SetAffectsLayoutWhenHidden(false);
      actionRow.save = this.AddButton(panel, n"TXEX_Save", "Save", true);
      actionRow.cancel = this.AddButton(panel, n"TXEX_Cancel", GetLocalizedTextByKey(n"Common-Access-Close"), false);
      panel.Reparent(root);
    }
    if !IsDefined(actionRow.save) || !IsDefined(actionRow.cancel) {
      panel.SetVisible(false);
      this.stockDraftRow = true;
      this.wardrobe.TXEX_LogCatalogStep(n"wardrobe_split_buttons_missing", 1, 0, 0);
      return;
    }
    for button in [actionRow.save, actionRow.cancel] {
      button.RegisterToCallback(n"OnRelease", this, n"OnButtonRelease");
      button.RegisterToCallback(n"OnEnter", this, n"OnButtonEnter");
      button.RegisterToCallback(n"OnLeave", this, n"OnButtonLeave");
    }
    actionRow.panel = panel;
    ArrayPush(this.actionRows, actionRow);
  }

  public func ApplyRowState(row: ref<inkLogicController>) {
    this.ApplyKnownRowState(row, WardrobeEditControls.IsActionRow(row));
  }

  public func ApplyKnownRowState(row: ref<inkLogicController>, isAction: Bool) {
    if !this.editing || isAction {
      return;
    }
    let root = row.GetRootWidget();
    let check = row.GetChildWidgetByPath(n"titleAndCheckbox/checkbox/checkbox");
    let isDraft = IsDefined(check) && check.IsVisible();
    this.LockRow(root, row);
    root.SetState(isDraft ? n"Selected" : n"Default");
    root.SetOpacity(isDraft ? 1.0 : 0.45);
  }

  private func LockRow(root: wref<inkWidget>, row: ref<inkLogicController>) {
    for locked in this.lockedRows {
      if Equals(locked.root, root) {
        return;
      }
    }
    let locked = new WardrobeLockedRow();
    locked.root = root;
    locked.interactive = root.IsInteractive();
    locked.focusable = root.CanSupportFocus();
    ArrayPush(this.lockedRows, locked);
    root.SetInteractive(false);
    root.SetSupportFocus(false);
    // A row can lose pointer input before Equipment-EX receives OnLeave.
    let object: ref<IScriptable> = row;
    let owner = ToVariant(object);
    let hover = Reflection.GetClassOf(owner, true).GetProperty(n"m_isHovered");
    if IsDefined(hover) {
      hover.SetValue(owner, ToVariant(false));
    }
  }

  private func UnlockRow(root: wref<inkWidget>) {
    for locked in this.lockedRows {
      if Equals(locked.root, root) {
        locked.Restore();
        ArrayRemove(this.lockedRows, locked);
        return;
      }
    }
  }

  private func UnlockRows() {
    for locked in this.lockedRows {
      locked.Restore();
    }
    ArrayClear(this.lockedRows);
  }

  private func AddButton(panel: ref<inkHorizontalPanel>, name: CName, label: String, mirrored: Bool) -> ref<inkCanvas> {
    let widget = new inkCanvas();
    widget.SetName(name);
    widget.SetSizeRule(inkESizeRule.Stretch);
    widget.SetSizeCoefficient(1.0);
    widget.SetVAlign(inkEVerticalAlign.Fill);
    widget.SetInteractive(true);
    widget.SetSupportFocus(true);
    this
      .AddShape(
        widget,
        n"background",
        mirrored ? n"cell_flip_bg" : n"cell_bg",
        n"MainColors.Fullscreen_PrimaryBackgroundDarkest"
      );
    this
      .AddShape(
        widget,
        n"frame",
        mirrored ? n"cell_flip_fg" : n"cell_fg",
        n"MainColors.Red"
      );
    let text = new inkText();
    text.SetText(label);
    text.SetFontFamily("base\\gameplay\\gui\\fonts\\raj\\raj.inkfontfamily");
    text.SetFontStyle(n"Medium");
    text.SetFontSize(36);
    text.SetLetterCase(textLetterCase.UpperCase);
    text.SetAnchor(inkEAnchor.Fill);
    text.SetHorizontalAlignment(textHorizontalAlignment.Center);
    text.SetVerticalAlignment(textVerticalAlignment.Center);
    text.SetStyle(r"base\\gameplay\\gui\\common\\main_colors.inkstyle");
    text.BindProperty(n"tintColor", n"MainColors.Blue");
    text.SetInteractive(false);
    text.Reparent(widget);
    widget.Reparent(panel);
    return widget;
  }

  private func AddShape(button: ref<inkCanvas>, name: CName, part: CName, color: CName) {
    let shape = new inkImage();
    shape.SetName(name);
    shape
      .SetAtlasResource(r"base\\gameplay\\gui\\common\\shapes\\atlas_shapes_sync.inkatlas");
    shape.SetTexturePart(part);
    shape.SetAnchor(inkEAnchor.Fill);
    shape.SetNineSliceScale(true);
    shape.SetNineSliceGrid(inkMargin(12.0, 0.0, 12.0, 0.0));
    shape.SetStyle(r"base\\gameplay\\gui\\common\\main_colors.inkstyle");
    shape.BindProperty(n"tintColor", color);
    shape.SetInteractive(false);
    shape.Reparent(button);
  }

  private func TintFrame(button: wref<inkCompoundWidget>, color: CName) {
    if IsDefined(button) {
      button.GetWidget(n"frame").BindProperty(n"tintColor", color);
    }
  }

  private cb func OnButtonEnter(event: ref<inkPointerEvent>) {
    this
      .TintFrame(event.GetCurrentTarget() as inkCompoundWidget, n"MainColors.ActiveBlue");
  }

  private cb func OnButtonLeave(event: ref<inkPointerEvent>) {
    this
      .TintFrame(event.GetCurrentTarget() as inkCompoundWidget, n"MainColors.Red");
  }

  private cb func OnButtonRelease(event: ref<inkPointerEvent>) {
    if this.editing && this.splitVisible && event.IsAction(n"click") {
      let button = event.GetCurrentTarget();
      if IsDefined(button)
        && IsDefined(button.GetParentWidget())
        && button.GetParentWidget().IsVisible() {
        if Equals(this.pendingAction, WardrobeButtonCommand.None) {
          this.pendingAction = (Equals(button.GetName(), n"TXEX_Save") ? WardrobeButtonCommand.Save : WardrobeButtonCommand.Cancel);
        }
        event.Consume();
      }
    }
  }

  public func TakeAction() -> Int32 {
    let command = this.pendingAction;
    this.pendingAction = WardrobeButtonCommand.None;
    return EnumInt(command);
  }

  public func DiscardAction() {
    this.pendingAction = WardrobeButtonCommand.None;
  }

  private func HideButtons(actionRow: ref<WardrobeActionRow>) {
    actionRow.Hide();
    this.TintFrame(actionRow.save, n"MainColors.Red");
    this.TintFrame(actionRow.cancel, n"MainColors.Red");
  }

  public func Detach() {
    this.editing = false;
    this.stockDraftRow = false;
    if IsDefined(this.screen) {
      this
        .screen
        .UnregisterFromGlobalInputCallback(n"OnPreOnRelease", this, n"OnShortcutRelease");
    }
    this.UnlockRows();
    for actionRow in this.actionRows {
      this.HideButtons(actionRow);
      if IsDefined(actionRow.panel) {
        for button in [actionRow.save, actionRow.cancel] {
          if IsDefined(button) {
            button
              .UnregisterFromCallback(n"OnRelease", this, n"OnButtonRelease");
            button.UnregisterFromCallback(n"OnEnter", this, n"OnButtonEnter");
            button.UnregisterFromCallback(n"OnLeave", this, n"OnButtonLeave");
          }
        }
      }
    }
    ArrayClear(this.actionRows);
    this.list = null;
    this.managerRoot = null;
    this.manager = null;
    this.screen = null;
    this.wardrobe = null;
    this.pendingAction = WardrobeButtonCommand.None;
    this.ready = false;
    this.actionRoot = null;
    this.splitVisible = false;
  }
}

