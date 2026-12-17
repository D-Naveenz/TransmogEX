module TransmogEX.Wardrobe

import TransmogEX.Player.{NudityPermission, ReadNudityPermission}
import Codeware.UI.{CustomPopupManager, HubTextInput}
import EquipmentEx.{OutfitPart, OutfitSystem}

@if(ModuleExists("TransmogEX.PresetMigration"))
import TransmogEX.PresetMigration.{TryMigratePresets, TryPrepareUninstall}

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
  Busy = 7,
}

public enum InteractionKind {
  Shower = 1,
  Toilet = 2,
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
  public let parts: array<ref<PresetPart>>;
}

private class PresetReservation {
  public persistent let id: CName;
  public persistent let legacyId: CName;
  public persistent let title: CName;
  public persistent let owner: CName;
  public persistent let credential: CName;
  public persistent let replacementHandled: Bool;
}

public class SavedPresetPart {
  public persistent let item: ItemID;
  public persistent let slot: TweakDBID;
}

public class SavedPreset {
  public persistent let id: CName;
  public persistent let timestamp: Float;
  public persistent let parts: array<ref<SavedPresetPart>>;
}

public class PresetCatalogSink {
  public let owner: wref<WardrobeSystem>;

  public func Store(outfits: array<ref<SavedPreset>>) {
    if IsDefined(this.owner) {
      this.owner.StorePresetCatalog(outfits);
    }
  }
}

public class WardrobeSystem extends ScriptableSystem {
  private persistent let reservations: array<ref<PresetReservation>>;
  private persistent let presetCatalogMigrated: Bool;
  private persistent let presetCatalogSchema: Int32;
  private persistent let presetCatalogId: CName;
  private persistent let savedPresets: array<ref<SavedPreset>>;
  private persistent let savedPresetCatalogReady: Bool;
  private persistent let presetUninstallPrepared: Bool;
  private let ready: Bool;
  private let preparedManualSaveConfirmed: Bool;
  private let restored: Bool;
  private let restoredSaveVersion: Int32;
  private let restoredGameVersion: Int32;

  private func OnRestored(saveVersion: Int32, gameVersion: Int32) {
    this.restored = true;
    this.restoredSaveVersion = saveVersion;
    this.restoredGameVersion = gameVersion;
  }

  public static func Get(game: GameInstance) -> ref<WardrobeSystem> {
    let systems = GameInstance.GetScriptableSystemsContainer(game);
    if IsDefined(systems) {
      return systems.Get(n"TransmogEX.Wardrobe.WardrobeSystem") as WardrobeSystem;
    }
    return null;
  }

  public static func IsEquipmentOutfitSystemReady(game: GameInstance) -> Bool = IsDefined(OutfitSystem.GetInstance(game));

  public func IsReady() -> Bool = this.ready;

  public func CanChangeAppearance() -> Bool {
    return this.ready && !this.presetUninstallPrepared
      && Equals(ReadNudityPermission(this.GetGameInstance()), NudityPermission.Allowed);
  }

  @if(ModuleExists("FlushingEtiquette"))
  public func IsAtFlushingEtiquetteToilet(actor: ref<GameObject>) -> Bool {
    return IsDefined(actor) && FEPlaces.IsAtToilet(actor);
  }

  @if(!ModuleExists("FlushingEtiquette"))
  public func IsAtFlushingEtiquetteToilet(actor: ref<GameObject>) -> Bool = false;

  public func IsValidPresetItem(item: ItemID) -> Bool {
    return ItemID.IsValid(item)
      && IsDefined(TweakDBInterface.GetItemRecord(ItemID.GetTDBID(item)));
  }

  public func IsValidSlot(slot: TweakDBID) -> Bool = TDBID.IsValid(slot);

  public func IsSameWardrobeController(left: ref<inkLogicController>, right: ref<inkLogicController>) -> Bool {
    return IsDefined(left) && IsDefined(right) && Equals(left, right);
  }

  public func IsSameWardrobeScreen(left: ref<inkIGameController>, right: ref<inkIGameController>) -> Bool {
    return IsDefined(left) && IsDefined(right) && Equals(left, right);
  }

  public func IsWardrobeHostedBy(screen: ref<inkIGameController>, host: ref<inkIGameController>) -> Bool {
    return IsDefined(screen)
      && IsDefined(host)
      && WardrobeEditControls.IsInside(screen.GetRootWidget(), host.GetRootWidget());
  }

  public func HasWardrobePopup(manager: ref<inkLogicController>) -> Bool {
    if IsDefined(
      FromVariant<ref<inkGameNotificationToken>>(WardrobeEditControls.ReadField(manager, n"m_popupToken"))
    ) {
      return true;
    }
    let popups = CustomPopupManager.GetInstance();
    return IsDefined(popups)
      && ArrayContains(
        FromVariant<array<CName>>(WardrobeEditControls.ReadField(popups, n"m_notificationQueues")),
        n"menu_popup"
      );
  }

  public func CreateWardrobeEditControls(manager: ref<inkLogicController>, screen: ref<inkIGameController>) -> ref<WardrobeEditControls> {
    let controls = new WardrobeEditControls();
    return controls.Attach(manager, screen, this) ? controls : null;
  }

  public func IsWardrobeSearchFocused(controller: ref<IScriptable>) -> Bool {
    let input = FromVariant<ref<HubTextInput>>(WardrobeEditControls.ReadField(controller, n"m_searchInput"));
    return IsDefined(input) && input.IsFocused();
  }

  public func GetWardrobeCloseLabel() -> String = GetLocalizedTextByKey(n"Common-Access-Close");

  public func CaptureSelectedOutfit(system: ref<OutfitSystem>, selected: CName) -> ref<WardrobeOutfitSnapshot> {
    if !system.HasOutfit(selected) || !system.IsEquipped(selected) {
      return null;
    }
    let snapshot = new WardrobeOutfitSnapshot();
    for source in system.GetOutfitParts(selected) {
      let part = new PresetPart();
      part.item = source.GetItemID();
      // Equipment-EX loads the outfit using the current item-to-slot mapping.
      part.slot = system.GetItemSlot(part.item);
      ArrayPush(snapshot.parts, part);
    }
    return snapshot;
  }

  public func RestoreActiveOutfit(system: ref<OutfitSystem>, snapshot: ref<WardrobeOutfitSnapshot>) -> Bool {
    if system.IsBlocked() {
      return false;
    }
    if !system.IsActive() && ArraySize(snapshot.parts) == 0 {
      system.UnequipAll();
    }
    let extraSlots = system.GetOutfitSlots();
    for part in snapshot.parts {
      ArrayRemove(extraSlots, part.slot);
      if !system.IsEquipped(part.item) && !system.EquipItem(part.item, part.slot) {
        return false;
      }
    }
    for slot in extraSlots {
      if system.IsOccupied(slot) && !system.UnequipSlot(slot) {
        return false;
      }
    }
    return true;
  }

  public func DecorateOutfitRow(controller: ref<inkLogicController>) {
    let label = controller.GetChildWidgetByPath(n"titleAndCheckbox/FilterName") as inkText;
    if !IsDefined(label) {
      return;
    }
    let reservation = this.Find(WardrobeEditControls.GetOutfitId(controller, label));
    let visible = IsDefined(reservation);
    if visible {
      label.SetText(NameToString(reservation.title));
      label.BindProperty(n"tintColor", n"MainColors.Yellow");
    }
    let root = controller.GetChildWidgetByPath(n"titleAndCheckbox") as inkCompoundWidget;
    if !IsDefined(root) {
      return;
    }
    let icon = root.GetWidget(n"TXEX_ReservedLock") as inkImage;
    if !IsDefined(icon) && visible {
      icon = new inkImage();
      icon.SetName(n"TXEX_ReservedLock");
      icon
        .SetAtlasResource(r"base\\gameplay\\gui\\common\\icons\\atlas_common.inkatlas");
      icon.SetTexturePart(n"ico_lock");
      icon.SetSize(22.0, 30.0);
      icon.SetFitToContent(false);
      icon.SetVAlign(inkEVerticalAlign.Center);
      icon.SetMargin(16.0, 0.0, 0.0, 0.0);
      icon.SetAffectsLayoutWhenHidden(false);
      icon.SetInteractive(false);
      icon.SetStyle(r"base\\gameplay\\gui\\common\\main_colors.inkstyle");
      icon.BindProperty(n"tintColor", n"MainColors.Yellow");
      icon.Reparent(root, 1);
    }
    if IsDefined(icon) {
      icon.SetVisible(visible);
      if visible {
        label.SetMargin(inkMargin(12.0, 0.0, 0.0, 0.0));
      }
    }
  }

  public func UnsubscribeShowerChoice(board: ref<IBlackboard>, listener: ref<CallbackHandle>) {
    let handle = listener;
    board
      .UnregisterListenerVariant(GetAllBlackboardDefs().UIInteractions.LastAttemptedChoice, handle);
  }

  private func Find(id: CName) -> ref<PresetReservation> {
    if Equals(id, n"") {
      return null;
    }
    for entry in this.reservations {
      if Equals(entry.id, id) {
        return entry;
      }
    }
    for entry in this.reservations {
      if Equals(entry.legacyId, id) {
        return entry;
      }
    }
    return null;
  }

  public func ResolvePresetId(id: CName) -> CName {
    let entry = this.Find(id);
    return IsDefined(entry) ? entry.id : id;
  }

  public func HasMigratedPresetCatalog() -> Bool =
    this.presetCatalogSchema == 1 || (this.presetCatalogSchema == 0 && this.presetCatalogMigrated);

  public func HasUnsupportedPresetCatalog() -> Bool = this.presetCatalogSchema < 0 || this.presetCatalogSchema > 1;

  public func GetPresetCatalogId() -> CName = this.presetCatalogId;

  public func IsPresetUninstallPrepared() -> Bool = this.presetUninstallPrepared;

  public func IsPreparedManualSaveConfirmed() -> Bool = this.preparedManualSaveConfirmed;

  public func ConfirmPreparedManualSave(success: Bool) {
    if !this.ready || !this.presetUninstallPrepared {
      return;
    }
    if success {
      this.preparedManualSaveConfirmed = true;
      this.TXEX_LogCatalogStep(n"uninstall_manual_save_confirmed", 0, 0, 0);
    } else {
      this.TXEX_LogCatalogStep(n"uninstall_manual_save_failed", 1, 0, 0);
    }
  }

  @if(ModuleExists("TransmogEX.PresetMigration"))
  public func PreparePresetUninstall() -> Bool {
    return this.ready && TryPrepareUninstall(this.GetGameInstance(), this);
  }

  @if(!ModuleExists("TransmogEX.PresetMigration"))
  public func PreparePresetUninstall() -> Bool = false;

  public func BeginPresetUninstall(active: Bool, activeName: CName) -> Bool =
    this.TXEX_BeginUninstall(active, activeName, this.presetCatalogId, this.restoredSaveVersion, this.restoredGameVersion);

  public func MarkPresetUninstallPrepared() {
    this.presetUninstallPrepared = true;
    this.preparedManualSaveConfirmed = false;
    this.savedPresetCatalogReady = false;
    ArrayClear(this.savedPresets);
    ArrayClear(this.reservations);
  }

  public func BeginPresetMigration(active: Bool, activeName: CName) -> Bool =
    this.TXEX_BeginMigration(active, activeName, n"", this.restoredSaveVersion, this.restoredGameVersion);

  public func BeginPresetCatalogBackup(active: Bool, activeName: CName) -> Bool =
    this.TXEX_BeginCatalogBackup(active, activeName, this.presetCatalogId, this.restoredSaveVersion, this.restoredGameVersion);

  public func StorePresetCatalog(outfits: array<ref<SavedPreset>>) {
    if this.HasMigratedPresetCatalog() && !this.presetUninstallPrepared {
      let previous = ArraySize(this.savedPresets);
      this.savedPresets = outfits;
      this.savedPresetCatalogReady = true;
      this.TXEX_LogCatalogStep(n"catalog_written", 0, previous, ArraySize(outfits));
    }
  }

  public func GetSavedPresetCount() -> Int32 = ArraySize(this.savedPresets);

  public func HasSavedPresetCatalog() -> Bool =
    this.savedPresetCatalogReady || ArraySize(this.savedPresets) > 0;

  public func ReadSavedPresetCatalog() -> array<ref<SavedPreset>> = this.savedPresets;

  public func DeriveReservedPresetName(owner: String, title: String) -> String {
    let id = this
      .TXEX_DeriveReservedPresetName(StringToName(owner), StringToName(title));
    return Equals(id, n"") ? "" : NameToString(id);
  }

  public func CanRegisterPresetOwner(owner: String, credential: String) -> Bool {
    let ownerId = StringToName(owner);
    let proof = StringToName(credential);
    for entry in this.reservations {
      if Equals(entry.owner, ownerId) && NotEquals(entry.credential, proof) {
        return false;
      }
    }
    return true;
  }

  public func RecordPresetAlias(id: CName, legacyId: CName) {
    let entry = this.Find(id);
    if IsDefined(entry)
      && NotEquals(id, legacyId)
      && !IsDefined(this.Find(legacyId)) {
      entry.legacyId = legacyId;
    }
  }

  public func SubmitLegacyPreset(name: CName, timestamp: Float) {
    let entry = this.Find(name);
    if IsDefined(entry) {
      this
        .TXEX_AddMigrationOutfit(name, entry.title, entry.owner, entry.credential, timestamp);
      if NotEquals(entry.legacyId, n"") {
        this.TXEX_AddSnapshotAlias(entry.legacyId);
      }
    } else {
      this.TXEX_AddMigrationOutfit(name, name, n"", n"", timestamp);
    }
  }

  public func MarkPresetCatalogMigrated(original: array<CName>, converted: array<CName>, catalogId: CName) {
    if ArraySize(original) != ArraySize(converted) || Equals(catalogId, n"") {
      return;
    }
    for entry in this.reservations {
      let index = ArrayFindFirst(original, entry.id);
      if index >= 0 {
        if NotEquals(entry.id, converted[index]) {
          entry.legacyId = entry.id;
          entry.id = converted[index];
        }
        entry.replacementHandled = true;
      }
    }
    this.presetCatalogMigrated = true;
    this.presetCatalogSchema = 1;
    this.presetCatalogId = catalogId;
  }

  public func GetPresetInfo(id: CName) -> ref<PresetInfo> {
    let info = new PresetInfo();
    info.id = id;
    info.displayName = NameToString(id);
    let entry = this.Find(id);
    if IsDefined(entry) {
      info.id = entry.id;
      info.displayName = NameToString(entry.title);
      info.ownerNamespace = NameToString(entry.owner);
      info.isReserved = true;
    }
    return info;
  }

  private func MatchesOwner(id: CName, credential: String) -> Bool {
    let entry = this.Find(id);
    return IsDefined(entry)
      && NotEquals(credential, "")
      && Equals(entry.credential, StringToName(credential));
  }

  private func IsReplacementHandled(id: CName) -> Bool {
    let entry = this.Find(id);
    return IsDefined(entry) && entry.replacementHandled;
  }

  private func MarkReplacementHandled(id: CName) {
    let entry = this.Find(id);
    if IsDefined(entry) {
      entry.replacementHandled = true;
    }
  }

  private func RecordPreset(id: CName, title: String, owner: String, credential: String) {
    if !IsDefined(this.Find(id)) {
      let entry = new PresetReservation();
      entry.id = id;
      entry.title = StringToName(title);
      entry.owner = StringToName(owner);
      entry.credential = StringToName(credential);
      entry.replacementHandled = this.HasMigratedPresetCatalog();
      ArrayPush(this.reservations, entry);
    }
  }

  // The CET adapter implements these operations once its Equipment-EX hooks are installed.
  public func Register(
    ownerNamespace: String,
    presetKey: String,
    displayName: String,
    credential: String,
    initialParts: array<ref<PresetPart>>
  ) -> PresetResult {
    return PresetResult.Unavailable;
  }

  public func UpdateOwned(id: CName, credential: String, parts: array<ref<PresetPart>>) -> PresetResult {
    return PresetResult.Unavailable;
  }

  public func BeginInteraction(actor: ref<GameObject>, kind: InteractionKind, source: CName) -> Int32 {
    return 0;
  }

  public func EndInteraction(handle: Int32) {
  }

  public func SessionReady() {
    this.TXEX_ReportCatalogSession(this.restored, this.restoredSaveVersion, this.restoredGameVersion);
    this.TXEX_ReportSavedCatalog(this.GetSavedPresetCount(), this.HasMigratedPresetCatalog(),
      this.HasSavedPresetCatalog(), this.presetCatalogId, this.presetCatalogSchema);
    this.CheckNativePresetHandoff();
    this.RunOptionalPresetMigration();
    this.ready = true;
  }

  @if(ModuleExists("TransmogEX.PresetMigration"))
  private func RunOptionalPresetMigration() {
    this.TXEX_LogCatalogStep(n"compatibility_module_present", 0, 0, 0);
    TryMigratePresets(this.GetGameInstance(), this);
  }

  @if(!ModuleExists("TransmogEX.PresetMigration"))
  private func RunOptionalPresetMigration() {
    this.TXEX_LogCatalogStep(n"compatibility_module_missing", 0, 0, 0);
  }

  private func CheckNativePresetHandoff() {
    if NotEquals(EquipmentEx.Version(), "1.3.3") {
      return;
    }
    let system = OutfitSystem.GetInstance(this.GetGameInstance());
    if !IsDefined(system)
      || !this.TXEX_ValidateModId("TXEX")
      || this.TXEX_ValidateModId("TXEX.NUDE") {
      return;
    }
    let count = 0;
    let checked = 0;
    let invalid = 0;
    for name in system.GetOutfits() {
      count += 1;
      for part in system.GetOutfitParts(name) {
        checked += 1;
        if !this.TXEX_CheckPresetPart(part.GetItemID(), part.GetSlotID()) {
          invalid += 1;
        }
      }
    }
    this.TXEX_ReportPresetHandoff(count, checked, invalid);
  }

  public func SessionEnding() {
    this.TXEX_LogCatalogStep(n"session_ending", 0, this.GetSavedPresetCount(), 0);
    this.ready = false;
    this.preparedManualSaveConfirmed = false;
    this.restored = false;
    this.restoredSaveVersion = 0;
    this.restoredGameVersion = 0;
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
      }
    }
  }

  private cb func OnEnding(event: ref<GameSessionEvent>) {
    if !event.IsPreGame() {
      let service = WardrobeSystem.Get(GetGameInstance());
      if IsDefined(service) {
        service.SessionEnding();
      }
    }
  }
}

