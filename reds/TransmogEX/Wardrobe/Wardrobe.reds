module TransmogEX.Wardrobe

import TransmogEX.Features.Wardrobe.WardrobeEditControls
import TransmogEX.Diagnostics.Info
import TransmogEX.Utilities.ReadScriptableField
import TransmogEX.Player.{NudityPermission, ReadNudityPermission}
import TransmogEX.Features.Underwear.ReadGameplaySnapshot
import Codeware.UI.{CustomPopupManager, HubTextInput}
import EquipmentEx.{OutfitPart, OutfitSystem, TXEX_ReadAppearance, TXEX_ActivePartCount}
import TransmogEX.EquipmentExOverrides.ApplyAvailableOutfitParts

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
  public let isLocked: Bool;
  // The reservation lock protects the built-in identity. Players can still
  // choose which Equipment-EX items belong to their baseline appearance.
  public let canEditContents: Bool;
  public let isManaged: Bool;
  public let showInPhysicalWardrobes: Bool;
  public let wardrobeTitle: String;
}

public class WardrobeOutfitSnapshot {
  public let parts: array<ref<PresetPart>>;
  public let active: Bool;
  public let name: CName;
}

public class PresetReservation {
  public persistent let id: CName;
  public persistent let legacyId: CName;
  public persistent let title: CName;
  public persistent let owner: CName;
  public persistent let credential: CName;
  public persistent let replacementHandled: Bool;
  public persistent let isLocked: Bool;
  public persistent let isManaged: Bool;
  public persistent let showInPhysicalWardrobes: Bool;
  public persistent let wardrobeTitle: CName;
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

public func HideInventoryWardrobe(game: GameInstance) -> Bool {
  let wardrobe = WardrobeSystem.Get(game);
  return IsDefined(wardrobe) && wardrobe.IsInventoryWardrobeHidden();
}

public class WardrobeSystem extends ScriptableSystem {
  private let hideInventoryWardrobe: Bool;

  public func SetHideInventoryWardrobe(hidden: Bool) {
    this.hideInventoryWardrobe = hidden;
  }

  public func IsInventoryWardrobeHidden() -> Bool = this.hideInventoryWardrobe;

  private persistent let reservations: array<ref<PresetReservation>>;
  private persistent let presetCatalogMigrated: Bool;
  private persistent let presetCatalogSchema: Int32;
  private persistent let presetCatalogId: CName;
  private persistent let presetSourceBackupKey: CName;
  private persistent let savedPresets: array<ref<SavedPreset>>;
  private persistent let savedPresetCatalogReady: Bool;
  private persistent let presetUninstallPrepared: Bool;
  private persistent let managedPresetSequence: Int32;
  private persistent let showerPreset: CName;
  private let ready: Bool;
  private let catalogConnected: Bool;
  private let preparedManualSaveConfirmed: Bool;
  private let directControls: wref<WardrobeEditControls>;
  private let directDraftWrite: CName;
  private let pendingWardrobeRestore: Bool;
  private let restored: Bool;
  private let restoredSaveVersion: Int32;
  private let restoredGameVersion: Int32;
  private let pendingPresetEdit: CName;
  private let authorizedPresetWrite: CName;
  private let presetRevision: Int32;
  private let quickPresetRevision: Int32;
  private let quickPresetsReady: Bool;
  private let cachedQuickPresets: array<CName>;
  private let openingPhysicalWardrobe: Bool;
  private let apartmentPresetGeneration: Uint32;
  private persistent let appliedPreset: CName;
  private persistent let presetSelectionInitialized: Bool;
  private let panelDraft: CName;

  public func UnderwearSnapshot() -> Int32 = ReadGameplaySnapshot();

  public func GetShowerPreset() -> CName =
    this.ResolvePresetId(Equals(this.showerPreset, n"") ? n"TXEX.NUDE" : this.showerPreset);

  public func SetShowerPreset(id: CName) -> Bool {
    let info = this.GetPresetInfo(id);
    let system = OutfitSystem.GetInstance(this.GetGameInstance());
    if !this.CanWriteReservedPresets() || !info.isReserved || !IsDefined(system) || !this.HasPreset(info.id) {
      return false;
    }
    this.showerPreset = info.id;
    return true;
  }

  private func NextManagedPresetId() -> CName {
    if !this.CanWriteReservedPresets() {
      return n"";
    }
    let system = OutfitSystem.GetInstance(this.GetGameInstance());
    if !IsDefined(system) {
      return n"";
    }
    let id: CName;
    while this.managedPresetSequence < 2147483647 {
      this.managedPresetSequence += 1;
      id = StringToName("TXEX.User" + ToString(this.managedPresetSequence));
      if !IsDefined(this.Find(id)) && !this.HasPreset(id) && !system.HasOutfit(id) {
        return id;
      }
    }
    return n"";
  }

  private func RecordManagedPreset(id: CName, title: String) {
    this.RecordPreset(id, title, "TXEX", "TransmogEX");
    let entry = this.Find(id);
    if IsDefined(entry) {
      entry.isManaged = true;
    }
  }

  private func LockBuiltInPreset(id: CName) {
    let entry = this.Find(id);
    if IsDefined(entry) && Equals(entry.owner, n"TXEX") && Equals(entry.credential, n"TransmogEX")
      && Equals(this.ResolvePresetId(n"TXEX.NUDE"), entry.id) {
      entry.isLocked = true;
    }
  }

  public func RenameManagedPreset(id: CName, title: String) -> Bool {
    let entry = this.Find(id);
    if !this.CanWriteReservedPresets() || !IsDefined(entry) || !entry.isManaged || entry.isLocked {
      return false;
    }
    if !this.CanManageTitle(id, title) || this.IsDirectWardrobeBusy() {
      return false;
    }
    entry.title = StringToName(title);
    this.presetRevision += 1;
    return true;
  }

  public func SetPhysicalWardrobeVisibility(id: CName, visible: Bool) -> Bool {
    let entry = this.Find(id);
    return IsDefined(entry) && this.SetPhysicalWardrobeOptions(id, visible,
      Equals(entry.wardrobeTitle, n"") ? "" : NameToString(entry.wardrobeTitle));
  }

  public func SetPhysicalWardrobeOptions(id: CName, visible: Bool, title: String) -> Bool {
    let entry = this.Find(id);
    if !this.CanWriteReservedPresets() || !IsDefined(entry) || !entry.isManaged || entry.isLocked {
      return false;
    }
    if this.IsDirectWardrobeBusy() || !this.IsWardrobeTitleValid(title) {
      return false;
    }
    entry.showInPhysicalWardrobes = visible;
    entry.wardrobeTitle = Equals(title, "") ? n"" : StringToName(title);
    this.presetRevision += 1;
    return true;
  }

  private func ForgetManagedPreset(id: CName) {
    let entry = this.Find(id);
    if IsDefined(entry) && entry.isManaged && !entry.isLocked {
      if Equals(this.GetShowerPreset(), entry.id) {
        this.showerPreset = n"";
      }
      ArrayRemove(this.reservations, entry);
      this.presetRevision += 1;
    }
  }

  public func RequestPresetEdit(id: CName) -> Bool {
    let info = this.GetPresetInfo(id);
    if !this.CanWriteReservedPresets() || this.IsDirectWardrobeBusy() || !info.canEditContents
      || (!info.isManaged && !info.isLocked) || !this.HasPreset(info.id) {
      return false;
    }
    this.pendingPresetEdit = info.id;
    return true;
  }

  public func GetPendingPresetEdit() -> CName = this.pendingPresetEdit;

  public func HasPendingPresetEdit() -> Bool = NotEquals(this.pendingPresetEdit, n"");

  public func IsOpeningPhysicalWardrobe() -> Bool = this.openingPhysicalWardrobe;

  public func SetOpeningPhysicalWardrobe(value: Bool) {
    this.openingPhysicalWardrobe = value;
  }

  public func TakePendingPresetEdit() -> CName {
    let id = this.pendingPresetEdit;
    this.pendingPresetEdit = n"";
    return id;
  }

  // Compare the engine's scriptable-system detach with Codeware's BeforeEnd
  // notification before assigning cleanup to this callback. A late detach must
  // leave the next load attempt alone. See docs/evidence/2.51-save-stream.md.
  private func OnDetach() {
    this.TXEX_LogCatalogStep(n"wardrobe_detach_candidate", 0, this.GetSavedPresetCount(), 0);
  }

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

  public func IsOwnedPresetCatalogReady() -> Bool =
    this.ready && this.catalogConnected && !this.presetUninstallPrepared;

  public func CanWriteReservedPresets() -> Bool =
    this.ready && !this.HasUnsupportedPresetCatalog() && !this.IsPresetUninstallPrepared()
    && this.IsCatalogAvailableForReservedWrites();

  @if(ModuleExists("TransmogEX.PresetMigration"))
  private func IsCatalogAvailableForReservedWrites() -> Bool = this.catalogConnected;

  @if(!ModuleExists("TransmogEX.PresetMigration"))
  private func IsCatalogAvailableForReservedWrites() -> Bool = true;

  public func CanChangeAppearance() -> Bool {
    return this.ready
      && !this.presetUninstallPrepared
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

  public func HasWardrobePopup(manager: ref<inkLogicController>) -> Bool {
    if IsDefined(
      FromVariant<ref<inkGameNotificationToken>>(ReadScriptableField(manager, n"m_popupToken"))
    ) {
      return true;
    }
    let popups = CustomPopupManager.GetInstance();
    return IsDefined(popups)
      && ArrayContains(
        FromVariant<array<CName>>(ReadScriptableField(popups, n"m_notificationQueues")),
        n"menu_popup"
      );
  }

  public func CreateDirectWardrobeControls(manager: ref<inkLogicController>, screen: ref<inkIGameController>) -> ref<WardrobeEditControls> {
    let controls = new WardrobeEditControls();
    if controls.Attach(manager, screen, this) {
      this.directControls = controls;
      return controls;
    }
    return null;
  }

  public func ReleaseDirectWardrobeControls(controls: ref<WardrobeEditControls>) {
    let closing: wref<WardrobeEditControls> = controls;
    if Equals(this.directControls, closing) {
      this.directControls = null;
    }
  }

  public func IsDirectWardrobeBusy() -> Bool = IsDefined(this.directControls) || this.pendingWardrobeRestore || IsNameValid(this.panelDraft);

  public func HandleWardrobeBack(host: ref<inkIGameController>) -> Bool = IsDefined(this.directControls) && this.directControls.HandleHostBack(host);

  public func HasPendingWardrobeRestore() -> Bool = this.pendingWardrobeRestore;

  public func IsEditingDirectDraft(id: CName) -> Bool =
    (IsNameValid(id) && Equals(id, this.panelDraft))
    || (IsDefined(this.directControls) && this.directControls.IsEditingPreset(id));

  public func IsSavingDirectDraft(id: CName) -> Bool = NotEquals(id, n"") && Equals(this.directDraftWrite, id);

  public func SaveDirectDraft(system: ref<OutfitSystem>, id: CName) -> Bool {
    if !IsDefined(this.directControls)
      || !this.directControls.IsEditingPreset(id)
      || !this.HasPreset(id)
      || system.IsBlocked() || !this.GetPresetInfo(id).canEditContents {
      return false;
    }
    this.directDraftWrite = id;
    let saved = this.SaveAppearance(id, true);
    this.directDraftWrite = n"";
    return saved;
  }

  public func RetryClosedWardrobeRestore(system: ref<OutfitSystem>, snapshot: ref<WardrobeOutfitSnapshot>) {
    if !this.ready
      || !IsDefined(system)
      || this.RestoreActiveOutfit(system, snapshot) {
      this.pendingWardrobeRestore = false;
      return;
    }
    this.pendingWardrobeRestore = true;
    let callback = new WardrobeRestoreCallback();
    callback.service = this;
    callback.system = system;
    callback.snapshot = snapshot;
    GameInstance
      .GetDelaySystem(this.GetGameInstance())
      .DelayCallback(callback, 0.25, false);
  }

  public func IsWardrobeSearchFocused(controller: ref<IScriptable>) -> Bool {
    let input = FromVariant<ref<HubTextInput>>(ReadScriptableField(controller, n"m_searchInput"));
    return IsDefined(input) && input.IsFocused();
  }

  public func GetWardrobeCloseLabel() -> String = GetLocalizedTextByKey(n"Common-Access-Close");

  public func CaptureSelectedOutfit(system: ref<OutfitSystem>, selected: CName) -> ref<WardrobeOutfitSnapshot> {
    if !this.HasPreset(selected) || !this.IsPresetApplied(selected) {
      return null;
    }
    let snapshot = new WardrobeOutfitSnapshot();
    snapshot.active = true;
    snapshot.name = selected;
    for source in this.GetPresetParts(selected) {
      let part = new PresetPart();
      part.item = source.GetItemID();
      // Equipment-EX loads the outfit using the current item-to-slot mapping.
      part.slot = system.GetItemSlot(part.item);
      ArrayPush(snapshot.parts, part);
    }
    return snapshot;
  }

  public func CaptureLiveAppearance(system: ref<OutfitSystem>) -> ref<WardrobeOutfitSnapshot> {
    if !IsDefined(system) {
      return null;
    }
    let snapshot = new WardrobeOutfitSnapshot();
    snapshot.active = system.IsActive();
    snapshot.name = this.GetAppliedPreset();
    if snapshot.active {
      let parts = TXEX_ReadAppearance(this.GetGameInstance(), system);
      if ArraySize(parts) != TXEX_ActivePartCount(system) {
        return null;
      }
      for source in parts {
        let part = new PresetPart();
        part.item = source.GetItemID();
        part.slot = source.GetSlotID();
        ArrayPush(snapshot.parts, part);
      }
    }
    return snapshot;
  }

  public func RestoreActiveOutfit(system: ref<OutfitSystem>, snapshot: ref<WardrobeOutfitSnapshot>) -> Bool {
    if !IsDefined(snapshot) || system.IsBlocked() {
      return false;
    }
    if !snapshot.active {
      system.Deactivate();
      if system.IsActive() {
        return false;
      }
      this.ClearPresetSelection();
      return true;
    }
    if !system.IsActive() {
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
    this.appliedPreset = snapshot.name;
    return true;
  }

  public func DrawReservedPresetLabel(label: ref<inkText>, id: CName) {
    let reservation = this.Find(id);
    if IsDefined(reservation) {
      label.SetText(NameToString(reservation.title));
      label.BindProperty(n"tintColor", n"MainColors.Yellow");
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
      if IsDefined(entry) && Equals(entry.id, id) {
        return entry;
      }
    }
    for entry in this.reservations {
      if IsDefined(entry) && Equals(entry.legacyId, id) {
        return entry;
      }
    }
    return null;
  }

  public func ResolvePresetId(id: CName) -> CName {
    let entry = this.Find(id);
    return IsDefined(entry) ? entry.id : id;
  }

  public func HasMigratedPresetCatalog() -> Bool = this.presetCatalogSchema
    == 1
    || this.presetCatalogSchema == 0 && this.presetCatalogMigrated;

  public func HasUnsupportedPresetCatalog() -> Bool = this.presetCatalogSchema < 0 || this.presetCatalogSchema > 1;

  public func GetPresetCatalogId() -> CName = this.presetCatalogId;

  public func GetPresetSourceBackupKey() -> CName = this.presetSourceBackupKey;

  public func GetPresetCatalogSchema() -> Int32 = this.presetCatalogSchema;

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
    return this.ready
      && !this.IsDirectWardrobeBusy()
      && TryPrepareUninstall(this.GetGameInstance(), this);
  }

  @if(!ModuleExists("TransmogEX.PresetMigration"))
  public func PreparePresetUninstall() -> Bool = false;

  public func BeginPresetUninstall(active: Bool, activeName: CName) -> Bool = this
    .TXEX_BeginUninstall(
      active,
      activeName,
      this.presetCatalogId,
      this.restoredSaveVersion,
      this.restoredGameVersion
    );

  public func MarkPresetUninstallPrepared() {
    this.presetUninstallPrepared = true;
    this.preparedManualSaveConfirmed = false;
    this.savedPresetCatalogReady = false;
    this.presetSourceBackupKey = n"";
    ArrayClear(this.savedPresets);
    ArrayClear(this.reservations);
  }

  public func BeginPresetMigration(active: Bool, activeName: CName) -> Bool = this
    .TXEX_BeginMigration(active, activeName, n"", this.restoredSaveVersion, this.restoredGameVersion);

  public func StorePresetCatalog(outfits: array<ref<SavedPreset>>) {
    if this.HasMigratedPresetCatalog() && !this.presetUninstallPrepared {
      let previous = ArraySize(this.savedPresets);
      this.savedPresets = outfits;
      this.savedPresetCatalogReady = true;
      this.catalogConnected = true;
      this
        .TXEX_LogCatalogStep(n"catalog_written", 0, previous, ArraySize(outfits));
    }
  }

  public func ConnectOwnedPresetCatalog() {
    this.catalogConnected = true;
  }

  // Older saves have an appearance but may lack a TransmogEX selection.
  // Resolve it once after Equipment-EX has restored the live clothing.
  // An explicit deselection or partial application must survive reopening.
  public func InitializePresetSelection(system: ref<OutfitSystem>) {
    if this.presetSelectionInitialized || !IsDefined(system) {
      return;
    }
    this.presetSelectionInitialized = true;
    if IsNameValid(this.appliedPreset) || !system.IsActive() {
      return;
    }
    // A stock hash can match several empty outfits. Only an explicit
    // TransmogEX selection can distinguish one of them from the default.
    if TXEX_ActivePartCount(system) == 0 {
      return;
    }
    system.UpdateLastUsedOutfit();
    let stock = this.ResolvePresetId(system.GetLastUsedOutfit());
    if this.MatchesPresetAppearance(stock, system) {
      this.appliedPreset = stock;
      return;
    }
    let match: CName;
    for id in this.ListPresets() {
      if this.MatchesPresetAppearance(id, system) {
        if IsNameValid(match) {
          return;
        }
        match = id;
      }
    }
    this.appliedPreset = match;
  }

  public func GetSavedPresetCount() -> Int32 = ArraySize(this.savedPresets);

  public func HasSavedPresetCatalog() -> Bool = this.savedPresetCatalogReady || ArraySize(this.savedPresets) > 0;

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
      if IsDefined(entry) && Equals(entry.owner, ownerId) && NotEquals(entry.credential, proof) {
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
      if IsDefined(entry) {
        let index = ArrayFindFirst(original, entry.id);
        if index >= 0 {
          if NotEquals(entry.id, converted[index]) {
            entry.legacyId = entry.id;
            entry.id = converted[index];
          }
          entry.replacementHandled = true;
        }
      }
    }
    this.presetCatalogMigrated = true;
    this.presetCatalogSchema = 1;
    this.presetCatalogId = catalogId;
    this.presetSourceBackupKey = this.TXEX_PreparedSourceKey();
  }

  public func AdoptSavedPresetCatalog() {
    this.presetCatalogMigrated = true;
    this.presetCatalogSchema = 1;
  }

  public func CommitRecoveredPresetCatalog(records: array<ref<SavedPreset>>, metadata: array<ref<PresetReservation>>,
      catalogId: CName, backupKey: CName) {
    this.reservations = metadata;
    this.savedPresets = records;
    this.savedPresetCatalogReady = true;
    this.presetCatalogId = catalogId;
    this.presetSourceBackupKey = backupKey;
    this.AdoptSavedPresetCatalog();
    if !IsDefined(this.FindSavedPreset(this.showerPreset)) {
      this.showerPreset = n"";
    }
  }

  private func FindSavedPreset(id: CName) -> ref<SavedPreset> {
    for record in this.savedPresets {
      if IsDefined(record) && Equals(record.id, id) {
        return record;
      }
    }
    return null;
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
      let builtInNude = Equals(entry.owner, n"TXEX")
        && Equals(entry.id, this.ResolvePresetId(n"TXEX.NUDE"));
      info.isLocked = entry.isLocked || builtInNude;
      info.canEditContents = !info.isLocked || builtInNude;
      info.isManaged = entry.isManaged;
      info.showInPhysicalWardrobes = entry.showInPhysicalWardrobes;
      info.wardrobeTitle = Equals(entry.wardrobeTitle, n"") ? "" : NameToString(entry.wardrobeTitle);
    } else {
      info.canEditContents = this.HasPreset(id);
    }
    return info;
  }

  public func GetPhysicalWardrobeTitle(id: CName) -> String {
    let info = this.GetPresetInfo(id);
    if info.isLocked && Equals(info.id, this.ResolvePresetId(n"TXEX.NUDE")) {
      return "Take off clothes";
    }
    return Equals(info.wardrobeTitle, "") ? info.displayName : info.wardrobeTitle;
  }

  private func MatchesOwner(id: CName, credential: String) -> Bool {
    let entry = this.Find(id);
    return IsDefined(entry)
      && NotEquals(credential, "")
      && Equals(entry.credential, StringToName(credential));
  }

  private func RecordPreset(id: CName, title: String, owner: String, credential: String) {
    if !IsDefined(this.Find(id)) {
      let entry = new PresetReservation();
      entry.id = id;
      entry.title = StringToName(title);
      entry.owner = StringToName(owner);
      entry.credential = StringToName(credential);
      ArrayPush(this.reservations, entry);
      this.presetRevision += 1;
    }
  }

  public func IsReservedPreset(id: CName) -> Bool = IsDefined(this.Find(id));

  public func CanMutatePreset(id: CName, allowDirectDraft: Bool) -> Bool {
    if !this.IsReservedPreset(id) || NotEquals(id, n"") && Equals(id, this.authorizedPresetWrite) {
      return true;
    }
    return allowDirectDraft && this.IsSavingDirectDraft(id) && this.GetPresetInfo(id).canEditContents;
  }

  public func GetPresetRevision() -> Int32 = this.presetRevision;

  private func IsPhysicalWardrobePreset(id: CName, nude: CName) -> Bool {
    let info = this.GetPresetInfo(id);
    return Equals(id, nude) ? info.isLocked : info.showInPhysicalWardrobes;
  }

  // Call after session readiness. The locked undress preset comes first when
  // present, followed by Equipment-EX outfits enabled for physical wardrobes.
  // The list is cached by catalog revision for per-frame prompt consumers.
  public func ListApartmentPresets() -> array<CName> {
    let names: array<CName>;
    let system = OutfitSystem.GetInstance(this.GetGameInstance());
    if !this.IsReady() || this.IsPresetUninstallPrepared() || !IsDefined(system) || system.IsBlocked() {
      return names;
    }
    if this.quickPresetsReady && this.quickPresetRevision == this.presetRevision {
      return this.cachedQuickPresets;
    }
    let nude = this.ResolvePresetId(n"TXEX.NUDE");
    if this.HasPreset(nude) && this.IsPhysicalWardrobePreset(nude, nude) {
      ArrayPush(names, nude);
    }
    for id in this.ListPresets() {
      if NotEquals(id, nude) && this.IsPhysicalWardrobePreset(id, nude) {
        ArrayPush(names, id);
      }
    }
    this.cachedQuickPresets = names;
    this.quickPresetRevision = this.presetRevision;
    this.quickPresetsReady = true;
    return names;
  }

  // Recheck eligibility when the player selects a row. The displayed list can
  // outlive an outfit edit or the readiness window in which it was built.
  public func EquipApartmentPreset(id: CName) -> Bool {
    let system = OutfitSystem.GetInstance(this.GetGameInstance());
    if !this.ready || this.IsPresetUninstallPrepared() || !IsDefined(system) {
      Info("Wardrobe", s"apartment_preset_selection id=\(id) applied=false reason=unavailable");
      return false;
    }
    if this.IsDirectWardrobeBusy() {
      Info("Wardrobe", s"apartment_preset_selection id=\(id) applied=false reason=wardrobe_busy");
      return false;
    }
    if !this.IsPhysicalWardrobePreset(id, this.ResolvePresetId(n"TXEX.NUDE")) || !this.HasPreset(id) {
      Info("Wardrobe", s"apartment_preset_selection id=\(id) applied=false reason=preset_ineligible");
      return false;
    }
    if system.IsBlocked() {
      Info("Wardrobe", s"apartment_preset_selection id=\(id) applied=false reason=equipment_blocked");
      return false;
    }
    let accepted = this.ApplyPreset(id);
    Info("Wardrobe", s"apartment_preset_selection id=\(id) applied=\(accepted)");
    return accepted;
  }

  // Scene choices can arrive through a blackboard listener on a worker.
  // Queue the equipment operation on the Wardrobe system and recheck the
  // player and session when the request is delivered.
  public func QueueApartmentPreset(id: CName, player: ref<PlayerPuppet>) {
    if !this.ready || !IsDefined(player) {
      return;
    }
    let request = new ApartmentPresetRequest();
    request.id = id;
    request.player = player;
    request.generation = this.apartmentPresetGeneration;
    this.QueueRequest(request);
  }

  private final func OnApartmentPresetRequest(request: ref<ApartmentPresetRequest>) {
    let player = GetPlayer(this.GetGameInstance());
    if request.generation != this.apartmentPresetGeneration || !IsDefined(player)
      || player != request.player || player.IsDead() || player.IsInCombat() {
      return;
    }
    this.EquipApartmentPreset(request.id);
  }

  // SavedPreset is the authoritative catalog for TransmogEX. Keep the
  // persisted types and copy parts at the Equipment-EX boundary.
  public func ListPresets() -> array<CName> {
    let names: array<CName>;
    for record in this.savedPresets {
      if IsDefined(record) {
        ArrayPush(names, record.id);
      }
    }
    return names;
  }

  public func HasPreset(id: CName) -> Bool = IsDefined(this.FindSavedPreset(this.ResolvePresetId(id)));

  public func GetPresetParts(id: CName) -> array<ref<OutfitPart>> {
    let parts: array<ref<OutfitPart>>;
    let preset = this.FindSavedPreset(this.ResolvePresetId(id));
    if IsDefined(preset) {
      for part in preset.parts {
        if IsDefined(part) {
          ArrayPush(parts, OutfitPart.Create(part.item, part.slot));
        }
      }
    }
    return parts;
  }

  public func ReadAppearance() -> array<ref<OutfitPart>> =
    TXEX_ReadAppearance(this.GetGameInstance(), OutfitSystem.GetInstance(this.GetGameInstance()));

  public func ApplyAppearance(parts: array<ref<OutfitPart>>, name: CName) -> Bool {
    let system = OutfitSystem.GetInstance(this.GetGameInstance());
    if !this.ready || !IsDefined(system) || system.IsBlocked() {
      return false;
    }
    if !system.IsActive() {
      system.UnequipAll();
    }
    let skipped = ApplyAvailableOutfitParts(system, parts);
    this.presetSelectionInitialized = true;
    this.appliedPreset = skipped == 0 ? name : n"";
    return skipped == 0;
  }

  public func ApplyPreset(id: CName) -> Bool {
    let system = OutfitSystem.GetInstance(this.GetGameInstance());
    id = this.ResolvePresetId(id);
    if !this.ready || !this.HasPreset(id) || !IsDefined(system) || system.IsBlocked() {
      return false;
    }
    let complete = this.ApplyAppearance(this.GetPresetParts(id), id);
    Info("Wardrobe", s"preset_applied id=\(id) complete=\(complete)");
    return true;
  }

  public func ClearPresetSelection() {
    this.presetSelectionInitialized = true;
    this.appliedPreset = n"";
  }

  // No Outfit means Equipment-EX is inactive. Prefer explicit selections,
  // then match the player's saved Nude outfit, including any accessories.
  public func GetAppliedPreset() -> CName {
    let system = OutfitSystem.GetInstance(this.GetGameInstance());
    if !IsDefined(system) || !system.IsActive() {
      return n"";
    }
    if this.MatchesPresetAppearance(this.appliedPreset, system) {
      return this.appliedPreset;
    }
    let nude = this.ResolvePresetId(n"TXEX.NUDE");
    if this.GetPresetInfo(nude).isLocked && this.MatchesPresetAppearance(nude, system) {
      return nude;
    }
    return n"";
  }

  public func IsPresetApplied(id: CName) -> Bool {
    return IsNameValid(id) && Equals(this.ResolvePresetId(id), this.GetAppliedPreset());
  }

  private func MatchesPresetAppearance(id: CName, system: ref<OutfitSystem>) -> Bool {
    if !IsNameValid(id) || !this.HasPreset(id) || !IsDefined(system) || !system.IsActive() {
      return false;
    }
    let parts = this.GetPresetParts(id);
    if ArraySize(parts) != TXEX_ActivePartCount(system) {
      return false;
    }
    for part in parts {
      if !system.IsEquipped(part.GetItemID()) {
        return false;
      }
    }
    return true;
  }

  private func SaveAppearance(id: CName, overwrite: Bool) -> Bool {
    let system = OutfitSystem.GetInstance(this.GetGameInstance());
    let parts = this.ReadAppearance();
    if !IsDefined(system) || system.IsBlocked() {
      return false;
    }
    let expected = TXEX_ActivePartCount(system);
    if system.IsActive() && ArraySize(parts) != expected {
      Info("Wardrobe", s"preset_write_rejected reason=appearance_unavailable expected=\(expected) captured=\(ArraySize(parts))");
      return false;
    }
    return this.StoreParts(id, parts, overwrite);
  }

  private func StoreParts(id: CName, parts: array<ref<OutfitPart>>, overwrite: Bool) -> Bool {
    let previous = this.FindSavedPreset(id);
    if NotEquals(IsDefined(previous), overwrite) {
      return false;
    }
    let record = new SavedPreset();
    record.id = id;
    record.timestamp = EngineTime.ToFloat(GameInstance.GetPlaythroughTime(this.GetGameInstance()));
    for item in parts {
      let part = new SavedPresetPart();
      part.item = item.GetItemID();
      part.slot = item.GetSlotID();
      ArrayPush(record.parts, part);
    }
    if IsDefined(previous) {
      previous.parts = record.parts;
      previous.timestamp = record.timestamp;
    } else {
      ArrayPush(this.savedPresets, record);
    }
    this.presetRevision += 1;
    return true;
  }

  // Keep owner updates out of the outfit being edited until Save or Cancel.
  public func SetPanelDraft(id: CName) { this.panelDraft = id; }

  public func SavePanelPreset(id: CName) -> Bool {
    let info = this.GetPresetInfo(id);
    let system = OutfitSystem.GetInstance(this.GetGameInstance());
    if !IsNameValid(id) || NotEquals(this.panelDraft, id) || !this.CanWriteReservedPresets() || !IsDefined(system)
      || system.IsBlocked() || !info.canEditContents
      || !this.SaveAppearance(id, true) {
      return false;
    }
    this.appliedPreset = id;
    this.presetSelectionInitialized = true;
    Info("Wardrobe", s"preset_edited id=\(id)");
    return true;
  }

  public func RemovePanelPreset(id: CName) -> Bool {
    let info = this.GetPresetInfo(id);
    if !this.CanWriteReservedPresets() || this.IsDirectWardrobeBusy()
      || info.isLocked || info.isReserved {
      return false;
    }
    return this.DeleteOwnedPreset(id);
  }

  private func DeleteOwnedPreset(id: CName) -> Bool {
    let record = this.FindSavedPreset(id);
    if !IsDefined(record) || !ArrayRemove(this.savedPresets, record) {
      return false;
    }
    this.ForgetManagedPreset(id);
    if Equals(id, this.appliedPreset) {
      this.ClearPresetSelection();
    }
    this.presetRevision += 1;
    OutfitSystem.GetInstance(this.GetGameInstance()).TriggerOutfitListEvent();
    return true;
  }

  private func CanManageTitle(id: CName, title: String) -> Bool {
    if StrLen(title) < 1 || StrLen(title) > 80 || StrContains(title, "##") {
      return false;
    }
    let folded = UTF8StrLower(title);
    for entry in this.reservations {
      if IsDefined(entry) && entry.isManaged && NotEquals(entry.id, id)
        && Equals(UTF8StrLower(NameToString(entry.title)), folded) {
        return false;
      }
    }
    return true;
  }

  public func CreateManagedPreset(title: String) -> CName {
    return this.CreateManagedPresetWithWardrobeOptions(title, false, "");
  }

  // The interactive popup keeps the name and focus when validation fails.
  public func CanCreatePresetWithTitle(title: String) -> Bool {
    return this.CanManageTitle(n"", title);
  }

  private func IsWardrobeTitleValid(title: String) -> Bool =
    StrLen(title) <= 80 && !StrContains(title, "##");

  public func CreateManagedPresetWithWardrobeOptions(title: String, visible: Bool, wardrobeTitle: String) -> CName {
    return this.SaveManagedPreset(n"", title, visible, wardrobeTitle);
  }

  public func CopyManagedPreset(source: CName, title: String, visible: Bool, wardrobeTitle: String) -> CName {
    if !IsNameValid(source) || !this.GetPresetInfo(source).isManaged {
      return n"";
    }
    return this.SaveManagedPreset(source, title, visible, wardrobeTitle);
  }

  private func SaveManagedPreset(source: CName, title: String, visible: Bool, wardrobeTitle: String) -> CName {
    let system = OutfitSystem.GetInstance(this.GetGameInstance());
    if !this.CanWriteReservedPresets() || this.IsDirectWardrobeBusy() || !IsDefined(system)
      || system.IsBlocked() || !this.CanManageTitle(n"", title) || !this.IsWardrobeTitleValid(wardrobeTitle) {
      return n"";
    }
    let id = this.NextManagedPresetId();
    if Equals(id, n"") {
      return n"";
    }
    let saved = IsNameValid(source)
      ? this.StoreParts(id, this.GetPresetParts(source), false)
      : this.SaveAppearance(id, false);
    if !saved {
      return n"";
    }
    this.RecordManagedPreset(id, title);
    let entry = this.Find(id);
    entry.showInPhysicalWardrobes = visible;
    entry.wardrobeTitle = Equals(wardrobeTitle, "") ? n"" : StringToName(wardrobeTitle);
    system.TriggerOutfitListEvent();
    Info("Wardrobe", s"preset_created id=\(id)");
    return id;
  }

  public func DeleteManagedPreset(id: CName) -> Bool {
    let info = this.GetPresetInfo(id);
    let system = OutfitSystem.GetInstance(this.GetGameInstance());
    if !this.CanWriteReservedPresets() || this.IsDirectWardrobeBusy() || !info.isManaged || info.isLocked
      || !IsDefined(system) || system.IsBlocked() {
      return false;
    }
    return this.DeleteOwnedPreset(info.id);
  }

  private func ValidReservationKey(value: String) -> Bool {
    let length = StrLen(value);
    if length == 0 || length > 31 {
      return false;
    }
    let index = 0;
    while index < length {
      if !StrContains("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_", StrMid(value, index, 1)) {
        return false;
      }
      index += 1;
    }
    return true;
  }

  private func WriteParts(system: ref<OutfitSystem>, id: CName, requested: array<ref<PresetPart>>, overwrite: Bool) -> PresetResult {
    let converted: array<ref<OutfitPart>>;
    let occupied: array<TweakDBID>;
    let items: array<ItemID>;
    for part in requested {
      if !IsDefined(part) || !this.IsValidPresetItem(part.item) {
        return PresetResult.InvalidInput;
      }
      let slot = this.IsValidSlot(part.slot) ? part.slot : system.GetItemSlot(part.item);
      if !this.IsValidSlot(slot) || !system.IsEquippable(part.item, slot)
        || ArrayContains(occupied, slot) || ArrayContains(items, part.item) {
        return PresetResult.InvalidInput;
      }
      ArrayPush(occupied, slot);
      ArrayPush(items, part.item);
      ArrayPush(converted, OutfitPart.Create(part.item, slot));
    }
    return this.StoreParts(id, converted, overwrite)
      ? (overwrite ? PresetResult.Updated : PresetResult.Created) : PresetResult.Conflict;
  }

  public func Register(ownerNamespace: String, presetKey: String, displayName: String, credential: String,
    initialParts: array<ref<PresetPart>>) -> PresetResult {
    return this.RegisterInternal(ownerNamespace, presetKey, displayName, credential, initialParts, false);
  }

  private func RegisterInternal(ownerNamespace: String, presetKey: String, title: String, credential: String,
    parts: array<ref<PresetPart>>, builtIn: Bool) -> PresetResult {
    let system = OutfitSystem.GetInstance(this.GetGameInstance());
    if !this.CanWriteReservedPresets() || !IsDefined(system) {
      return PresetResult.Unavailable;
    }
    if !this.ValidReservationKey(ownerNamespace) || !this.ValidReservationKey(presetKey)
      || StrLen(ownerNamespace) + StrLen(presetKey) + 1 > 32 || Equals(credential, "") || Equals(title, "") {
      return PresetResult.InvalidInput;
    }
    let owner = UTF8StrUpper(ownerNamespace);
    if Equals(owner, "TXEX") && !builtIn {
      return PresetResult.Denied;
    }
    let legacy = StringToName(owner + "." + UTF8StrUpper(presetKey));
    let id = this.ResolvePresetId(legacy);
    if !this.IsReservedPreset(id) {
      let name = this.DeriveReservedPresetName(owner, title);
      if Equals(name, "") {
        return PresetResult.InvalidInput;
      }
      if !this.CanRegisterPresetOwner(owner, credential) {
        return PresetResult.Denied;
      }
      if this.HasPreset(legacy) {
        return PresetResult.Conflict;
      }
      if this.HasMigratedPresetCatalog() {
        id = StringToName(name);
        if this.IsReservedPreset(id) || this.HasPreset(id) {
          return PresetResult.Conflict;
        }
      }
    }
    if this.IsReservedPreset(id) && !this.MatchesOwner(id, credential) {
      return PresetResult.Denied;
    }
    if this.HasPreset(id) {
      return this.IsReservedPreset(id) ? PresetResult.AlreadyRegistered : PresetResult.Conflict;
    }
    let result = this.WriteParts(system, id, parts, false);
    if Equals(result, PresetResult.Created) {
      this.RecordPreset(id, title, owner, credential);
      if this.HasMigratedPresetCatalog() {
        this.RecordPresetAlias(id, legacy);
      }
      system.TriggerOutfitListEvent();
    }
    return result;
  }

  // Only the first registration starts empty. Session startup must preserve
  // saved parts, even if a mod that supplies one of them is temporarily absent.
  public func SeedNudePreset() -> PresetResult {
    let result = this.RegisterInternal("TXEX", "NUDE", "Nude", "TransmogEX", [], true);
    if Equals(result, PresetResult.Created) || Equals(result, PresetResult.AlreadyRegistered) {
      this.LockBuiltInPreset(this.ResolvePresetId(n"TXEX.NUDE"));
    }
    return result;
  }

  public func UpdateOwned(id: CName, credential: String, parts: array<ref<PresetPart>>) -> PresetResult {
    let system = OutfitSystem.GetInstance(this.GetGameInstance());
    if !this.CanWriteReservedPresets() || !IsDefined(system) {
      return PresetResult.Unavailable;
    }
    id = this.ResolvePresetId(id);
    if this.GetPresetInfo(id).isLocked || !this.MatchesOwner(id, credential) {
      return PresetResult.Denied;
    }
    if this.IsEditingDirectDraft(id) {
      return PresetResult.Busy;
    }
    if !this.HasPreset(id) {
      return PresetResult.Conflict;
    }
    let result = this.WriteParts(system, id, parts, true);
    if Equals(result, PresetResult.Updated) {
      system.TriggerOutfitListEvent();
    }
    return result;
  }

  public func BeginInteraction(actor: ref<GameObject>, kind: InteractionKind, source: CName) -> Int32 {
    return 0;
  }

  public func EndInteraction(handle: Int32) {
  }

  public func CompleteInteraction(handle: Int32) {
  }

  public func SessionReady(opt restoredSession: Bool) {
    if this.ready {
      return;
    }
    this.TXEX_SetPresetSession(true, restoredSession);
    this
      .TXEX_ReportCatalogSession(this.restored, this.restoredSaveVersion, this.restoredGameVersion);
    this
      .TXEX_ReportSavedCatalog(
        this.GetSavedPresetCount(),
        this.HasMigratedPresetCatalog(),
        this.HasSavedPresetCatalog(),
        this.presetCatalogId,
        this.presetCatalogSchema
      );
    this.RunOptionalPresetMigration(restoredSession);
    if this.catalogConnected {
      this.CheckNativePresetHandoff();
    }
    this.ready = true;
  }

  @if(ModuleExists("TransmogEX.PresetMigration"))
  private func RunOptionalPresetMigration(restoredSession: Bool) {
    this.TXEX_LogCatalogStep(n"compatibility_module_present", 0, 0, 0);
    TryMigratePresets(this.GetGameInstance(), this, restoredSession);
  }

  @if(!ModuleExists("TransmogEX.PresetMigration"))
  private func RunOptionalPresetMigration(restoredSession: Bool) {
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
    this.TXEX_SetPresetSession(false, false);
    this.pendingPresetEdit = n"";
    this.openingPhysicalWardrobe = false;
    this.panelDraft = n"";
    this.apartmentPresetGeneration += 1u;
    this.TXEX_LogCatalogStep(n"session_ending", 0, this.GetSavedPresetCount(), 0);
    this.ready = false;
    this.quickPresetsReady = false;
    ArrayClear(this.cachedQuickPresets);
    this.catalogConnected = false;
    this.preparedManualSaveConfirmed = false;
    this.directControls = null;
    this.directDraftWrite = n"";
    this.pendingWardrobeRestore = false;
    this.restored = false;
    this.restoredSaveVersion = 0;
    this.restoredGameVersion = 0;
  }
}

private class ApartmentPresetRequest extends ScriptableSystemRequest {
  public let id: CName;
  public let player: wref<PlayerPuppet>;
  public let generation: Uint32;
}

private class WardrobeRestoreCallback extends DelayCallback {
  public let service: wref<WardrobeSystem>;
  public let system: wref<OutfitSystem>;
  public let snapshot: ref<WardrobeOutfitSnapshot>;

  public func Call() {
    if IsDefined(this.service) {
      this.service.RetryClosedWardrobeRestore(this.system, this.snapshot);
    }
  }
}

public func GetTransmogWardrobeSystem() -> ref<WardrobeSystem> = WardrobeSystem.Get(GetGameInstance());

public func TakeManagedEditRequest() -> CName {
  let service = GetTransmogWardrobeSystem();
  return IsDefined(service) ? service.TakePendingPresetEdit() : n"";
}

public func IsOpeningPhysicalWardrobe() -> Bool {
  let service = GetTransmogWardrobeSystem();
  return IsDefined(service) && service.IsOpeningPhysicalWardrobe();
}

public func SetOpeningPhysicalWardrobe(value: Bool) {
  let service = GetTransmogWardrobeSystem();
  if IsDefined(service) {
    service.SetOpeningPhysicalWardrobe(value);
  }
}


public func RouteWardrobeBack(host: ref<inkIGameController>) -> Bool {
  let service = GetTransmogWardrobeSystem();
  return IsDefined(service) && service.HandleWardrobeBack(host);
}

public func DrawEquipmentPresetRow(label: ref<inkText>, id: CName) {
  let wardrobe = WardrobeSystem.Get(GetGameInstance());
  if IsDefined(wardrobe) && IsDefined(label) {
    wardrobe.DrawReservedPresetLabel(label, id);
  }
}

public func IsReservedPreset(id: CName) -> Bool {
  let service = GetTransmogWardrobeSystem();
  return IsDefined(service) && service.IsReservedPreset(id);
}

public func CanMutatePreset(id: CName, allowDirectDraft: Bool) -> Bool {
  let service = GetTransmogWardrobeSystem();
  return !IsDefined(service) || service.CanMutatePreset(id, allowDirectDraft);
}
