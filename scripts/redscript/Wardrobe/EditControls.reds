module TransmogEX.Wardrobe

import EquipmentEx.OutfitListAction

private enum WardrobeButtonCommand {
  None = 0,
  Save = 2,
  Cancel = 3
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
    };
  }
}

public class WardrobeEditControls extends inkLogicController {
  private let managerRoot: wref<inkWidget>;
  private let list: wref<inkWidget>;
  private let pair: ref<inkHorizontalPanel>;
  private let actionTitle: wref<inkWidget>;
  private let actionTitleOpacity: Float;
  private let lockedRows: array<ref<WardrobeLockedRow>>;
  private let hasSelection: Bool;
  private let editing: Bool;
  private let draft: CName;
  private let pendingAction: WardrobeButtonCommand;
  private let ready: Bool;

  public func Attach(manager: ref<inkLogicController>) -> Bool {
    this.managerRoot = manager.GetRootWidget();
    this.list = manager.GetChildWidgetByPath(n"scroll_wrapper/scroll_area/outfit_list");
    return IsDefined(this.managerRoot) && IsDefined(this.list);
  }

  public static func IsInside(child: wref<inkWidget>, ancestor: wref<inkWidget>) -> Bool {
    if IsDefined(ancestor) {
      while IsDefined(child) {
        if Equals(child, ancestor) {
          return true;
        };
        child = child.GetParentWidget();
      };
    };
    return false;
  }

  public func Owns(row: ref<inkLogicController>) -> Bool {
    return WardrobeEditControls.IsInside(row.GetRootWidget(), this.managerRoot);
  }

  public func IsReady() -> Bool = IsDefined(this.list) && this.ready;

  public func SetState(hasSelection: Bool, editing: Bool, opt draft: CName) {
    if this.editing && !editing {
      this.UnlockRows();
      this.HideButtons();
    };
    this.hasSelection = hasSelection;
    this.editing = editing;
    this.draft = draft;
  }

  private static func ReadRowField(row: ref<inkLogicController>, field: CName) -> Variant {
    let item = row as inkVirtualCompoundItemController;
    if IsDefined(item) {
      return WardrobeEditControls.ReadVariantField(item.GetData(), field);
    };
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
      };
    };
    return ToVariant(null);
  }

  public static func IsActionRow(row: ref<inkLogicController>) -> Bool {
    let value = WardrobeEditControls.ReadRowField(row, n"Action");
    if Equals(FromVariant<OutfitListAction>(value), OutfitListAction.Save) {
      return true;
    };
    // Equipment-EX gives the leading Save Outfit row no checkbox.
    let item = row as inkVirtualCompoundItemController;
    let checkbox = row.GetChildWidgetByPath(n"titleAndCheckbox/checkbox");
    return IsDefined(item) && item.GetIndex() == 0u && IsDefined(checkbox) && !checkbox.IsVisible();
  }

  public static func GetOutfitId(row: ref<inkLogicController>, label: ref<inkText>) -> CName {
    let name = FromVariant<CName>(WardrobeEditControls.ReadRowField(row, n"Name"));
    if NotEquals(name, n"") {
      return name;
    };
    // The legacy renderer writes the ID into a preset's label before decoration.
    let checkbox = row.GetChildWidgetByPath(n"titleAndCheckbox/checkbox");
    return IsDefined(checkbox) && checkbox.IsVisible() ? StringToName(label.GetText()) : n"";
  }

  public func DrawRow(row: ref<inkLogicController>) {
    let root = row.GetRootCompoundWidget();
    let title = row.GetChildWidgetByPath(n"titleAndCheckbox");
    let label = row.GetChildWidgetByPath(n"titleAndCheckbox/FilterName") as inkText;
    if !IsDefined(root) || !IsDefined(title) || !IsDefined(label) {
      return;
    };
    if !WardrobeEditControls.IsActionRow(row) {
      if IsDefined(this.pair) && Equals(this.pair.GetParentWidget() as inkCompoundWidget, root) {
        this.HideButtons();
      };
      if this.editing {
        let check = row.GetChildWidgetByPath(n"titleAndCheckbox/checkbox/checkbox");
        if IsDefined(check) {
          check.SetVisible(Equals(WardrobeEditControls.GetOutfitId(row, label), this.draft));
        };
      };
      return;
    };
    this.ready = true;
    if !this.editing {
      if this.hasSelection {
        label.SetText("Edit Outfit");
      };
      return;
    };
    if !IsDefined(this.pair) {
      this.pair = new inkHorizontalPanel();
      this.pair.SetName(n"TXEX_EditActions");
      this.pair.SetAnchor(inkEAnchor.Fill);
      this.pair.SetChildMargin(inkMargin(0.0, 0.0, 6.0, 0.0));
      this.pair.SetVisible(false);
      this.pair.SetAffectsLayoutWhenHidden(false);
      this.pair.AttachController(this);
      this.AddButton(n"TXEX_Save", "Save", true);
      this.AddButton(n"TXEX_Cancel", GetLocalizedTextByKey(n"Common-Access-Close"), false);
    };
    if NotEquals(this.pair.GetParentWidget() as inkCompoundWidget, root) {
      this.HideButtons();
      this.pair.Reparent(root);
    };
    if NotEquals(this.pair.GetParentWidget() as inkCompoundWidget, root) {
      return;
    };
    if !IsDefined(this.actionTitle) {
      this.actionTitle = title;
      this.actionTitleOpacity = title.GetOpacity();
      title.SetOpacity(0.0);
    };
    this.pair.SetVisible(true);
  }

  public func ApplyRowState(row: ref<inkLogicController>) {
    if !this.editing {
      return;
    };
    let root = row.GetRootWidget();
    if WardrobeEditControls.IsActionRow(row) {
      this.UnlockRow(root);
      root.SetState(n"Default");
      return;
    };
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
      };
    };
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
    };
  }

  private func UnlockRow(root: wref<inkWidget>) {
    for locked in this.lockedRows {
      if Equals(locked.root, root) {
        locked.Restore();
        ArrayRemove(this.lockedRows, locked);
        return;
      };
    };
  }

  private func UnlockRows() {
    for locked in this.lockedRows {
      locked.Restore();
    };
    ArrayClear(this.lockedRows);
  }

  private func AddButton(name: CName, label: String, mirrored: Bool) {
    let widget = new inkCanvas();
    widget.SetName(name);
    widget.SetSizeRule(inkESizeRule.Stretch);
    widget.SetSizeCoefficient(1.0);
    widget.SetVAlign(inkEVerticalAlign.Fill);
    widget.SetInteractive(true);
    widget.SetSupportFocus(true);
    this.AddShape(widget, n"background", mirrored ? n"cell_flip_bg" : n"cell_bg",
      n"MainColors.Fullscreen_PrimaryBackgroundDarkest");
    this.AddShape(widget, n"frame", mirrored ? n"cell_flip_fg" : n"cell_fg", n"MainColors.Red");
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
    widget.Reparent(this.pair);
    widget.RegisterToCallback(n"OnRelease", this, n"OnButtonRelease");
    widget.RegisterToCallback(n"OnEnter", this, n"OnButtonEnter");
    widget.RegisterToCallback(n"OnLeave", this, n"OnButtonLeave");
  }

  private func AddShape(button: ref<inkCanvas>, name: CName, part: CName, color: CName) {
    let shape = new inkImage();
    shape.SetName(name);
    shape.SetAtlasResource(r"base\\gameplay\\gui\\common\\shapes\\atlas_shapes_sync.inkatlas");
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
    };
  }

  private cb func OnButtonEnter(event: ref<inkPointerEvent>) {
    this.TintFrame(event.GetCurrentTarget() as inkCompoundWidget, n"MainColors.ActiveBlue");
  }

  private cb func OnButtonLeave(event: ref<inkPointerEvent>) {
    this.TintFrame(event.GetCurrentTarget() as inkCompoundWidget, n"MainColors.Red");
  }

  private cb func OnButtonRelease(event: ref<inkPointerEvent>) {
    if this.editing && this.pair.IsVisible() && event.IsAction(n"click") {
      let button = event.GetCurrentTarget();
      if IsDefined(button) {
        if Equals(this.pendingAction, WardrobeButtonCommand.None) {
          this.pendingAction = Equals(button.GetName(), n"TXEX_Save")
            ? WardrobeButtonCommand.Save
            : WardrobeButtonCommand.Cancel;
        };
        event.Consume();
      };
    };
  }

  public func TakeAction() -> Int32 {
    let command = this.pendingAction;
    this.pendingAction = WardrobeButtonCommand.None;
    return EnumInt(command);
  }

  private func HideButtons() {
    if IsDefined(this.actionTitle) {
      this.actionTitle.SetOpacity(this.actionTitleOpacity);
      this.actionTitle = null;
    };
    if IsDefined(this.pair) {
      this.pair.SetVisible(false);
      this.TintFrame(this.pair.GetWidget(n"TXEX_Save") as inkCompoundWidget, n"MainColors.Red");
      this.TintFrame(this.pair.GetWidget(n"TXEX_Cancel") as inkCompoundWidget, n"MainColors.Red");
      let parent = this.pair.GetParentWidget() as inkCompoundWidget;
      if IsDefined(parent) {
        parent.RemoveChild(this.pair);
      };
    };
  }

  public func Detach() {
    this.UnlockRows();
    this.HideButtons();
    if IsDefined(this.pair) {
      for button in [this.pair.GetWidget(n"TXEX_Save"), this.pair.GetWidget(n"TXEX_Cancel")] {
        if IsDefined(button) {
          button.UnregisterFromCallback(n"OnRelease", this, n"OnButtonRelease");
          button.UnregisterFromCallback(n"OnEnter", this, n"OnButtonEnter");
          button.UnregisterFromCallback(n"OnLeave", this, n"OnButtonLeave");
        };
      };
      this.pair = null;
    };
    this.list = null;
    this.managerRoot = null;
    this.pendingAction = WardrobeButtonCommand.None;
    this.ready = false;
  }
}
