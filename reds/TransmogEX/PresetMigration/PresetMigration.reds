module TransmogEX.PresetMigration

import EquipmentEx.{OutfitPart, OutfitSystem, TXEX_StockCatalog, TXEX_StockOutfit}
import TransmogEX.Wardrobe.{PresetCatalogSink, PresetInfo, PresetReservation, SavedPreset, SavedPresetPart, WardrobeSystem}

private enum PresetLoadAction {
  Defer = 0,
  Migrate = 1,
  Attach = 2,
  Hydrate = 3,
  Recover = 4
}

private func ConnectSavedCatalog(system: ref<OutfitSystem>, service: ref<WardrobeSystem>) {
  let sink = new PresetCatalogSink();
  sink.owner = service;
  system.TXEX_AttachCatalogSink(sink);
}

private func SubmitStockCatalog(stock: ref<TXEX_StockCatalog>, service: ref<WardrobeSystem>) -> Bool {
  for outfit in stock.outfits {
    if !IsDefined(outfit) {
      return false;
    }
    service.SubmitLegacyPreset(outfit.name, outfit.timestamp);
    for part in outfit.parts {
      if !IsDefined(part) {
        return false;
      }
      service.TXEX_AddMigrationPart(false, part.GetItemID(), part.GetSlotID());
    }
  }
  for part in stock.activeOutfit.parts {
    if !IsDefined(part) {
      return false;
    }
    service.TXEX_AddMigrationPart(true, part.GetItemID(), part.GetSlotID());
  }
  return true;
}

private func IsValidStock(stock: ref<TXEX_StockCatalog>, service: ref<WardrobeSystem>) -> Bool {
  let names: array<CName>;
  for outfit in stock.outfits {
    if !IsDefined(outfit) || Equals(outfit.name, n"") || ArrayContains(names, outfit.name)
      || NotEquals(outfit.timestamp - outfit.timestamp, 0.0) || !outfit.HasValidParts() {
      return false;
    }
    for part in outfit.parts {
      if !service.TXEX_CheckPresetPart(part.GetItemID(), part.GetSlotID()) {
        return false;
      }
    }
    ArrayPush(names, outfit.name);
  }
  return true;
}

private func ReadSavedMirror(service: ref<WardrobeSystem>, out mirror: array<ref<TXEX_StockOutfit>>) -> Bool {
  let names: array<CName>;
  for record in service.ReadSavedPresetCatalog() {
    if !IsDefined(record) || Equals(record.id, n"") || ArrayContains(names, record.id)
      || NotEquals(record.timestamp - record.timestamp, 0.0) {
      return false;
    }
    let outfit = new TXEX_StockOutfit();
    outfit.name = record.id;
    outfit.timestamp = record.timestamp;
    for source in record.parts {
      if !IsDefined(source) || !service.TXEX_CheckPresetPart(source.item, source.slot) {
        return false;
      }
      ArrayPush(outfit.parts, OutfitPart.Create(source.item, source.slot));
    }
    if !outfit.HasValidParts() {
      return false;
    }
    ArrayPush(names, outfit.name);
    ArrayPush(mirror, outfit);
  }
  return true;
}

private func SamePresetContents(left: array<ref<OutfitPart>>, right: array<ref<OutfitPart>>) -> Bool {
  if ArraySize(left) != ArraySize(right) {
    return false;
  }
  let matched: array<Bool>;
  ArrayResize(matched, ArraySize(right));
  for part in left {
    let index = 0;
    while index < ArraySize(right) {
      if !matched[index] && Equals(part.GetItemID(), right[index].GetItemID())
        && Equals(part.GetSlotID(), right[index].GetSlotID()) {
        break;
      }
      index += 1;
    }
    if index == ArraySize(right) {
      return false;
    }
    matched[index] = true;
  }
  return true;
}

private func MirrorsMatch(stock: ref<TXEX_StockCatalog>, saved: array<ref<TXEX_StockOutfit>>) -> Bool {
  if ArraySize(stock.outfits) != ArraySize(saved) {
    return false;
  }
  for outfit in saved {
    let matched = false;
    for previous in stock.outfits {
      if Equals(previous.name, outfit.name) {
        matched = Equals(previous.timestamp, outfit.timestamp)
          && SamePresetContents(previous.parts, outfit.parts);
        break;
      }
    }
    if !matched {
      return false;
    }
  }
  return true;
}

private func MatchingActive(stock: ref<TXEX_StockCatalog>, mirror: array<ref<TXEX_StockOutfit>>) -> CName {
  if stock.active {
    for outfit in mirror {
      if stock.activeOutfit.HasValidParts() && SamePresetContents(stock.activeOutfit.parts, outfit.parts)
        && Equals(stock.activeOutfit.name, outfit.name) {
        return outfit.name;
      }
    }
  }
  return n"";
}

private func CommitRecoveredCatalog(system: ref<OutfitSystem>, stock: ref<TXEX_StockCatalog>,
    service: ref<WardrobeSystem>) -> Bool {
  let replacement: array<ref<TXEX_StockOutfit>>;
  let records: array<ref<SavedPreset>>;
  let metadata: array<ref<PresetReservation>>;
  let catalogId = service.TXEX_PreparedCatalogId();
  if Equals(catalogId, n"") {
    return false;
  }
  let index = 0;
  while NotEquals(service.TXEX_MigrationName(index), n"") {
    let entry = new PresetReservation();
    let name: CName;
    let title: CName;
    let owner: CName;
    let credential: CName;
    let alias: CName;
    let timestamp: Float;
    let count: Int32;
    if !service.TXEX_ReadRecoveredOutfit(index, name, title, owner, credential, alias, timestamp, count) {
      return false;
    }
    let saved = new SavedPreset();
    saved.id = name;
    saved.timestamp = timestamp;
    let outfit = new TXEX_StockOutfit();
    outfit.name = name;
    outfit.timestamp = timestamp;
    let partIndex = 0;
    while partIndex < count {
      let item: ItemID;
      let slot: TweakDBID;
      if !service.TXEX_ReadRecoveredPart(index, partIndex, item, slot)
        || !service.TXEX_CheckPresetPart(item, slot) {
        return false;
      }
      let part = new SavedPresetPart();
      part.item = item;
      part.slot = slot;
      ArrayPush(saved.parts, part);
      ArrayPush(outfit.parts, OutfitPart.Create(item, slot));
      partIndex += 1;
    }
    if NotEquals(owner, n"") {
      entry.id = name;
      entry.title = title;
      entry.owner = owner;
      entry.credential = credential;
      entry.legacyId = alias;
      entry.replacementHandled = true;
      entry.isLocked = Equals(owner, n"TXEX") && Equals(alias, n"TXEX.NUDE");
      ArrayPush(metadata, entry);
    }
    ArrayPush(replacement, outfit);
    ArrayPush(records, saved);
    index += 1;
  }
  if !system.TXEX_ReplacePresetCatalog(stock, replacement, MatchingActive(stock, replacement), false, true) {
    return false;
  }
  service.CommitRecoveredPresetCatalog(records, metadata, catalogId, service.TXEX_PreparedSourceKey());
  ConnectSavedCatalog(system, service);
  system.TriggerOutfitListEvent();
  return true;
}

private func RecoverMixedCatalog(system: ref<OutfitSystem>, stock: ref<TXEX_StockCatalog>,
    service: ref<WardrobeSystem>) {
  if !service.TXEX_IsPresetRecoveryEnabled() {
    service.TXEX_LogCatalogStep(n"recovery_deferred_disabled", 1, ArraySize(stock.outfits), service.GetSavedPresetCount());
    return;
  }
  if !service.TXEX_HasPresetSource() {
    service.TXEX_LogCatalogStep(n"recovery_deferred_save_identity", 1, ArraySize(stock.outfits), service.GetSavedPresetCount());
    return;
  }
  let step = n"prepare_replacement";
  if service.TXEX_PrepareRecovery(service.GetPresetSourceBackupKey()) {
    if CommitRecoveredCatalog(system, stock, service) {
      service.TXEX_EndMigration(true);
      return;
    }
    step = n"commit_replacement";
  }
  service.TXEX_FailPresetRecovery(step, service.GetPresetCatalogSchema(), ArraySize(stock.outfits), service.GetSavedPresetCount());
}
public func TryMigratePresets(game: GameInstance, service: ref<WardrobeSystem>) {
  if service.IsPresetUninstallPrepared() {
    service
      .TXEX_LogCatalogStep(n"uninstall_prepared_catalog_retained", 0, 0, 0);
    return;
  }
  if NotEquals(EquipmentEx.Version(), "1.3.3") {
    service.TXEX_LogCatalogStep(n"equipment_version_unsupported", 1, 0, 0);
    return;
  }
  let system = OutfitSystem.GetInstance(game);
  if !IsDefined(system) {
    service.TXEX_LogCatalogStep(n"equipment_system_unavailable", 1, 0, 0);
    return;
  }
  let version = system.TXEX_CatalogBridgeVersion();
  service
    .TXEX_LogCatalogStep(n"equipment_bridge_version", version == 2 ? 0 : 1, version, 2);
  if version != 2 {
    return;
  }
  let initialized = service.HasSavedPresetCatalog() || service.HasMigratedPresetCatalog();
  if service.HasUnsupportedPresetCatalog() {
    service
      .TXEX_LogCatalogStep(n"catalog_schema_unsupported", 1, service.GetSavedPresetCount(), 0);
    return;
  }
  let stock = system.TXEX_ReadCatalog();
  if !IsDefined(stock) {
    service.TXEX_LogCatalogStep(n"migration_stock_unavailable", 1, 0, 0);
    return;
  }
  let hasStock = !stock.importedVanilla && ArraySize(stock.outfits) > 0;
  let validStock = IsValidStock(stock, service);
  let mirror: array<ref<TXEX_StockOutfit>>;
  let validSaved = !initialized || service.HasSavedPresetCatalog() && ReadSavedMirror(service, mirror);
  let stockPresence = !hasStock ? 0 : validStock ? 1 : 2;
  let savedPresence = !initialized ? 0 : validSaved ? 1 : 2;
  let matches = hasStock && initialized && validStock && validSaved && MirrorsMatch(stock, mirror);
  let action = IntEnum<PresetLoadAction>(service.TXEX_ClassifyPresetLoad(stockPresence, savedPresence, matches));
  if Equals(action, PresetLoadAction.Recover) {
    if system.IsBlocked() {
      service.TXEX_LogCatalogStep(n"recovery_deferred_equipment_busy", 1, ArraySize(stock.outfits), service.GetSavedPresetCount());
    } else {
      RecoverMixedCatalog(system, stock, service);
    }
    return;
  }
  if Equals(action, PresetLoadAction.Attach) || Equals(action, PresetLoadAction.Hydrate) {
    let hydrate = Equals(action, PresetLoadAction.Hydrate);
    if hydrate
      && !system.TXEX_ReplacePresetCatalog(stock, mirror, MatchingActive(stock, mirror), false, true) {
      service.TXEX_LogCatalogStep(n"restore_mirror_deferred", 1, service.GetSavedPresetCount(), 0);
      return;
    }
    service.AdoptSavedPresetCatalog();
    ConnectSavedCatalog(system, service);
    if hydrate {
      system.TriggerOutfitListEvent();
    }
    return;
  }
  if !Equals(action, PresetLoadAction.Migrate) || !validStock || system.IsBlocked()
    || hasStock && !service.TXEX_HasPresetSource() {
    service.TXEX_LogCatalogStep(n"original_catalog_deferred", 1, ArraySize(stock.outfits), 0);
    return;
  }
  if !service.BeginPresetMigration(stock.active, stock.activeOutfit.name) {
    return;
  }
  if !SubmitStockCatalog(stock, service) || !service.TXEX_PrepareMigration(hasStock) {
    service.TXEX_EndMigration(false);
    return;
  }

  let originals: array<CName>;
  let names: array<CName>;
  let replacement: array<ref<TXEX_StockOutfit>>;
  let records: array<ref<SavedPreset>>;
  for outfit in stock.outfits {
    let name = service.TXEX_MigrationName(ArraySize(replacement));
    if Equals(name, n"") || ArrayContains(names, name) {
      service
        .TXEX_LogCatalogStep(
          n"migration_invalid_converted_record",
          2,
          ArraySize(replacement),
          ArraySize(stock.outfits)
        );
      service.TXEX_EndMigration(false);
      return;
    }
    ArrayPush(originals, outfit.name);
    ArrayPush(names, name);
    ArrayPush(replacement, TXEX_StockOutfit.Capture(name, outfit.timestamp, outfit.parts));
    let record = new SavedPreset();
    record.id = name;
    record.timestamp = outfit.timestamp;
    for source in outfit.parts {
      let part = new SavedPresetPart();
      part.item = source.GetItemID();
      part.slot = source.GetSlotID();
      ArrayPush(record.parts, part);
    }
    ArrayPush(records, record);
  }

  let activeName = stock.activeMatchesPreset ? service.TXEX_MigrationName(-1) : n"";
  let catalogId = service.TXEX_PreparedCatalogId();
  let committed = NotEquals(catalogId, n"")
    && system.TXEX_ReplacePresetCatalog(stock, replacement, activeName, false, true);
  if committed {
    service.MarkPresetCatalogMigrated(originals, names, catalogId);
    service.StorePresetCatalog(records);
    ConnectSavedCatalog(system, service);
    system.TriggerOutfitListEvent();
  } else {
    service
      .TXEX_LogCatalogStep(
        n"migration_replacement_rejected",
        1,
        ArraySize(stock.outfits),
        ArraySize(replacement)
      );
  }
  service.TXEX_EndMigration(committed);
}

public func TryPrepareUninstall(game: GameInstance, service: ref<WardrobeSystem>) -> Bool {
  if !service.HasMigratedPresetCatalog()
    || service.IsPresetUninstallPrepared()
    || NotEquals(EquipmentEx.Version(), "1.3.3") {
    return false;
  }
  let system = OutfitSystem.GetInstance(game);
  if !IsDefined(system)
    || system.TXEX_CatalogBridgeVersion() != 2
    || system.IsBlocked() {
    return false;
  }
  let stock = system.TXEX_ReadCatalog();
  if !IsDefined(stock) {
    return false;
  }
  let activeName = stock.activeMatchesPreset ? stock.activeOutfit.name : n"";
  if !service.BeginPresetUninstall(stock.active, activeName) {
    return false;
  }
  if !SubmitStockCatalog(stock, service) || !service.TXEX_PrepareUninstall() {
    service.TXEX_EndMigration(false);
    return false;
  }
  let replacement: array<ref<TXEX_StockOutfit>>;
  for outfit in stock.outfits {
    if !service.GetPresetInfo(outfit.name).isReserved {
      let name = service.TXEX_MigrationName(ArraySize(replacement));
      if Equals(name, n"") {
        service.TXEX_EndMigration(false);
        return false;
      }
      ArrayPush(
        replacement,
        TXEX_StockOutfit.Capture(name, outfit.timestamp, outfit.parts)
      );
    }
  }
  if NotEquals(service.TXEX_MigrationName(ArraySize(replacement)), n"") {
    service.TXEX_EndMigration(false);
    return false;
  }
  let committed = system
    .TXEX_ReplacePresetCatalog(
      stock,
      replacement,
      service.TXEX_MigrationName(-1),
      service.TXEX_UninstallDeactivatesOutfit()
    );
  if committed {
    service.MarkPresetUninstallPrepared();
    system.TXEX_AttachCatalogSink(null);
  }
  service.TXEX_EndMigration(committed);
  return committed;
}

