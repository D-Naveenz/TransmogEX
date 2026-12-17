module TransmogEX.PresetMigration

import EquipmentEx.{OutfitPart, OutfitSystem, TXEX_StockCatalog, TXEX_StockOutfit}
import TransmogEX.Diagnostics.Info
import TransmogEX.Wardrobe.{PresetCatalogSink, WardrobeSystem}

private func ConnectSavedCatalog(system: ref<OutfitSystem>, service: ref<WardrobeSystem>) {
  let sink = new PresetCatalogSink();
  sink.owner = service;
  system.TXEX_AttachCatalogSink(sink);
}

public func TryMigratePresets(game: GameInstance, service: ref<WardrobeSystem>) {
  if NotEquals(EquipmentEx.Version(), "1.3.3") {
    return;
  }
  let system = OutfitSystem.GetInstance(game);
  if !IsDefined(system) || NotEquals(system.TXEX_CatalogBridgeVersion(), 2) {
    return;
  }
  if service.HasMigratedPresetCatalog() {
    Info(
      "PresetCatalog",
      s"Restored \(service.GetSavedPresetCount()) saved outfit records before sync."
    );
    ConnectSavedCatalog(system, service);
    return;
  }
  if system.IsBlocked() {
    return;
  }
  let stock = system.TXEX_ReadCatalog();
  if !IsDefined(stock)
    || !service.TXEX_BeginMigration(stock.active, stock.activeOutfit.name) {
    return;
  }
  for outfit in stock.outfits {
    service.SubmitLegacyPreset(outfit.name, outfit.timestamp);
    for part in outfit.parts {
      if !IsDefined(part) {
        service.TXEX_EndMigration(false);
        return;
      }
      service.TXEX_AddMigrationPart(false, part.GetItemID(), part.GetSlotID());
    }
  }
  for part in stock.activeOutfit.parts {
    if !IsDefined(part) {
      service.TXEX_EndMigration(false);
      return;
    }
    service.TXEX_AddMigrationPart(true, part.GetItemID(), part.GetSlotID());
  }
  if !service.TXEX_PrepareMigration() {
    service.TXEX_EndMigration(false);
    return;
  }

  let originals: array<CName>;
  let names: array<CName>;
  let replacement: array<ref<TXEX_StockOutfit>>;
  for outfit in stock.outfits {
    let name = service.TXEX_MigrationName(ArraySize(replacement));
    if Equals(name, n"") || ArrayContains(names, name) {
      service.TXEX_EndMigration(false);
      return;
    }
    ArrayPush(originals, outfit.name);
    ArrayPush(names, name);
    ArrayPush(replacement, TXEX_StockOutfit.Capture(name, outfit.timestamp, outfit.parts));
  }

  let activeName = stock.activeMatchesPreset ? service.TXEX_MigrationName(-1) : n"";
  let committed = system.TXEX_ReplacePresetCatalog(stock, replacement, activeName);
  if committed {
    service.MarkPresetCatalogMigrated(originals, names);
    ConnectSavedCatalog(system, service);
  }
  service.TXEX_EndMigration(committed);
}

