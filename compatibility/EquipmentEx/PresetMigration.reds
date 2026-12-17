module TransmogEX.PresetMigration

import EquipmentEx.{OutfitPart, OutfitSystem, TXEX_StockCatalog, TXEX_StockOutfit}
import TransmogEX.Wardrobe.{PresetCatalogSink, PresetInfo, SavedPreset, SavedPresetPart, WardrobeSystem}

private func ConnectSavedCatalog(system: ref<OutfitSystem>, service: ref<WardrobeSystem>) {
  let sink = new PresetCatalogSink();
  sink.owner = service;
  system.TXEX_AttachCatalogSink(sink);
}

private func SubmitStockCatalog(stock: ref<TXEX_StockCatalog>, service: ref<WardrobeSystem>) -> Bool {
  for outfit in stock.outfits {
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

private func RestoreSavedCatalog(system: ref<OutfitSystem>, service: ref<WardrobeSystem>) -> Bool {
  let stock = system.TXEX_ReadCatalog();
  if !IsDefined(stock) {
    service.TXEX_LogCatalogStep(n"restore_stock_unavailable", 1, 0, 0);
    return false;
  }
  let saved = service.ReadSavedPresetCatalog();
  let replacement: array<ref<TXEX_StockOutfit>>;
  let names: array<CName>;
  let identical = ArraySize(saved) == ArraySize(stock.outfits);
  let activeName: CName;
  for record in saved {
    if !IsDefined(record)
      || Equals(record.id, n"")
      || ArrayContains(names, record.id) {
      service
        .TXEX_LogCatalogStep(
          n"restore_invalid_saved_record",
          2,
          ArraySize(replacement),
          ArraySize(saved)
        );
      return false;
    }
    let outfit = new TXEX_StockOutfit();
    outfit.name = record.id;
    outfit.timestamp = record.timestamp;
    for source in record.parts {
      if !IsDefined(source)
        || !service.TXEX_CheckPresetPart(source.item, source.slot) {
        service
          .TXEX_LogCatalogStep(
            n"restore_invalid_saved_part",
            2,
            ArraySize(replacement),
            ArraySize(outfit.parts)
          );
        return false;
      }
      let part = new OutfitPart();
      part.SetItemID(source.item);
      part.SetSlotID(source.slot);
      ArrayPush(outfit.parts, part);
    }
    if identical {
      let previous = stock.outfits[ArraySize(replacement)];
      identical = Equals(previous.name, outfit.name)
        && Equals(previous.timestamp, outfit.timestamp)
        && TXEX_StockOutfit.SameParts(previous.parts, outfit.parts);
    }
    if stock.activeMatchesPreset
      && Equals(stock.activeOutfit.name, outfit.name)
      && TXEX_StockOutfit.SameParts(stock.activeOutfit.parts, outfit.parts) {
      activeName = outfit.name;
    }
    ArrayPush(names, outfit.name);
    ArrayPush(replacement, outfit);
  }
  if identical {
    service
      .TXEX_LogCatalogStep(
        n"restore_catalogs_identical",
        0,
        ArraySize(stock.outfits),
        ArraySize(replacement)
      );
    return true;
  }
  service
    .TXEX_LogCatalogStep(
      n"restore_catalogs_differ",
      0,
      ArraySize(stock.outfits),
      ArraySize(replacement)
    );
  if system.IsBlocked() {
    service
      .TXEX_LogCatalogStep(
        n"restore_equipment_blocked",
        1,
        ArraySize(stock.outfits),
        ArraySize(replacement)
      );
    return false;
  }
  if !service.BeginPresetCatalogBackup(stock.active, stock.activeOutfit.name) {
    return false;
  }
  let backedUp = SubmitStockCatalog(stock, service) && service.TXEX_PrepareCatalogBackup();
  let committed = backedUp && system.TXEX_ReplacePresetCatalog(stock, replacement, activeName);
  if backedUp && !committed {
    service
      .TXEX_LogCatalogStep(
        n"restore_replacement_rejected",
        1,
        ArraySize(stock.outfits),
        ArraySize(replacement)
      );
  }
  service.TXEX_EndMigration(committed);
  return committed;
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
  let migrated = service.HasMigratedPresetCatalog();
  let initialized = service.HasSavedPresetCatalog();
  if service.HasUnsupportedPresetCatalog() {
    service
      .TXEX_LogCatalogStep(n"catalog_schema_unsupported", 1, service.GetSavedPresetCount(), 0);
    return;
  }
  if migrated {
    if initialized && !RestoreSavedCatalog(system, service) {
      service
        .TXEX_LogCatalogStep(n"restore_deferred_stock_retained", 1, service.GetSavedPresetCount(), 0);
      return;
    }
    ConnectSavedCatalog(system, service);
    return;
  }
  if system.IsBlocked() {
    service.TXEX_LogCatalogStep(n"migration_equipment_blocked", 1, 0, 0);
    return;
  }
  let stock = system.TXEX_ReadCatalog();
  if !IsDefined(stock) {
    service.TXEX_LogCatalogStep(n"migration_stock_unavailable", 1, 0, 0);
    return;
  }
  if !service.BeginPresetMigration(stock.active, stock.activeOutfit.name) {
    return;
  }
  if !SubmitStockCatalog(stock, service) || !service.TXEX_PrepareMigration() {
    service.TXEX_EndMigration(false);
    return;
  }

  let originals: array<CName>;
  let names: array<CName>;
  let replacement: array<ref<TXEX_StockOutfit>>;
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
  }

  let activeName = stock.activeMatchesPreset ? service.TXEX_MigrationName(-1) : n"";
  let catalogId = service.TXEX_PreparedCatalogId();
  let committed = NotEquals(catalogId, n"")
    && system.TXEX_ReplacePresetCatalog(stock, replacement, activeName);
  if committed {
    service.MarkPresetCatalogMigrated(originals, names, catalogId);
    ConnectSavedCatalog(system, service);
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

