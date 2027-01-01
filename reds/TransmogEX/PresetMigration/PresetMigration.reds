module TransmogEX.PresetMigration

import EquipmentEx.{OutfitSystem, OutfitPart, TXEX_ReadAppearance, TXEX_ReadOutfitTimestamp}
import TransmogEX.Wardrobe.{PresetInfo, SavedPreset, SavedPresetPart, WardrobeSystem}

// Import once into the existing TransmogEX save fields. Equipment-EX keeps its
// original catalog. A legacy migrated save already has an authoritative mirror.
public func TryMigratePresets(game: GameInstance, service: ref<WardrobeSystem>, restoredSession: Bool) {
  if service.IsPresetUninstallPrepared() || service.HasUnsupportedPresetCatalog()
    || NotEquals(EquipmentEx.Version(), "1.3.3") {
    return;
  }
  if service.HasSavedPresetCatalog() {
    if !ValidateSavedCatalog(service) {
      service.TXEX_LogCatalogStep(n"owned_catalog_invalid", 1, service.GetSavedPresetCount(), 0);
      return;
    }
    service.AdoptSavedPresetCatalog();
    service.ConnectOwnedPresetCatalog();
    return;
  }
  let system = OutfitSystem.GetInstance(game);
  if !IsDefined(system) || service.HasMigratedPresetCatalog() {
    return;
  }
  let names = system.GetOutfits();
  let backupOriginal = restoredSession && ArraySize(names) > 0;
  if backupOriginal && !service.TXEX_HasPresetSource() {
    return;
  }
  let activeName = system.GetLastUsedOutfit();
  if !system.IsEquipped(activeName) {
    activeName = n"";
  }
  if !service.BeginPresetMigration(system.IsActive(), activeName) {
    return;
  }
  let records: array<ref<SavedPreset>>;
  for name in names {
    let record = new SavedPreset();
    record.id = name;
    record.timestamp = TXEX_ReadOutfitTimestamp(system, name);
    service.SubmitLegacyPreset(name, record.timestamp);
    for source in system.GetOutfitParts(name) {
      if !IsDefined(source) || !service.TXEX_CheckPresetPart(source.GetItemID(), source.GetSlotID()) {
        service.TXEX_EndMigration(false);
        return;
      }
      let part = new SavedPresetPart();
      part.item = source.GetItemID();
      part.slot = source.GetSlotID();
      ArrayPush(record.parts, part);
      service.TXEX_AddMigrationPart(false, part.item, part.slot);
    }
    ArrayPush(records, record);
  }
  if system.IsActive() {
    for part in TXEX_ReadAppearance(game, system) {
      service.TXEX_AddMigrationPart(true, part.GetItemID(), part.GetSlotID());
    }
  }
  if !service.TXEX_PrepareMigration(backupOriginal) {
    service.TXEX_EndMigration(false);
    return;
  }
  let ids: array<CName>;
  for record in records {
    let id = service.TXEX_MigrationName(ArraySize(ids));
    if !IsNameValid(id) || ArrayContains(ids, id) {
      service.TXEX_EndMigration(false);
      return;
    }
    record.id = id;
    ArrayPush(ids, id);
  }
  let catalog = service.TXEX_PreparedCatalogId();
  if !IsNameValid(catalog) {
    service.TXEX_EndMigration(false);
    return;
  }
  service.MarkPresetCatalogMigrated(names, ids, catalog);
  service.StorePresetCatalog(records);
  service.ConnectOwnedPresetCatalog();
  service.TXEX_EndMigration(true);
}

private func ValidateSavedCatalog(service: ref<WardrobeSystem>) -> Bool {
  let names: array<CName>;
  for record in service.ReadSavedPresetCatalog() {
    if !IsDefined(record) || !IsNameValid(record.id) || ArrayContains(names, record.id)
      || NotEquals(record.timestamp - record.timestamp, 0.0) {
      return false;
    }
    for part in record.parts {
      if !IsDefined(part) || !service.TXEX_CheckPresetPart(part.item, part.slot) {
        return false;
      }
    }
    ArrayPush(names, record.id);
  }
  return true;
}

// Export user outfits additively before dropping the TransmogEX save data.
// Failure keeps the source catalog intact and a retry skips identical exports.
public func TryPrepareUninstall(game: GameInstance, service: ref<WardrobeSystem>) -> Bool {
  let system = OutfitSystem.GetInstance(game);
  if !IsDefined(system) || system.IsBlocked() || !service.HasSavedPresetCatalog()
    || service.IsPresetUninstallPrepared() || service.HasUnsupportedPresetCatalog() {
    return false;
  }
  let ids: array<CName>;
  for id in service.ListPresets() {
    let info = service.GetPresetInfo(id);
    if !info.isReserved || info.isManaged {
      let name = info.isManaged ? StringToName(info.displayName) : id;
      if !IsNameValid(name) || ArrayContains(ids, name) {
        return false;
      }
      if system.HasOutfit(name) && !SameParts(system.GetOutfitParts(name), service.GetPresetParts(id)) {
        name = StringToName(NameToString(name) + " (TransmogEX)");
        if ArrayContains(ids, name)
          || (system.HasOutfit(name) && !SameParts(system.GetOutfitParts(name), service.GetPresetParts(id))) {
          return false;
        }
      }
      ArrayPush(ids, name);
    }
  }
  let index = 0;
  for id in service.ListPresets() {
    let info = service.GetPresetInfo(id);
    if !info.isReserved || info.isManaged {
      let name = ids[index];
      if !system.HasOutfit(name) && !system.AddOutfit(name, service.GetPresetParts(id), false) {
        return false;
      }
      index += 1;
    }
  }
  let selected = service.GetPresetInfo(service.GetAppliedPreset());
  if selected.isReserved && !selected.isManaged {
    system.Deactivate();
  }
  service.MarkPresetUninstallPrepared();
  return true;
}

private func SameParts(left: array<ref<OutfitPart>>, right: array<ref<OutfitPart>>) -> Bool {
  if ArraySize(left) != ArraySize(right) {
    return false;
  }
  let index = 0;
  while index < ArraySize(left) {
    if !IsDefined(left[index]) || !Equals(left[index].GetItemID(), right[index].GetItemID())
      || !Equals(left[index].GetSlotID(), right[index].GetSlotID()) {
      return false;
    }
    index += 1;
  }
  return true;
}
