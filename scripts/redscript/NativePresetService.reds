
@addMethod(ScriptableSystem)
public native func TXEX_ValidateModId(id: String) -> Bool;

@addMethod(ScriptableSystem)
public native func TXEX_CheckPresetPart(item: ItemID, slot: TweakDBID) -> Bool;

@addMethod(ScriptableSystem)
public native func TXEX_ReportPresetHandoff(count: Int32, checked: Int32, invalid: Int32) -> Void;

@addMethod(ScriptableSystem)
public native func TXEX_BeginMigration(
    active: Bool,
    activeName: CName,
    catalogId: CName,
    saveVersion: Int32,
    gameVersion: Int32
) -> Bool;

@addMethod(ScriptableSystem)
public native func TXEX_BeginCatalogBackup(
    active: Bool,
    activeName: CName,
    catalogId: CName,
    saveVersion: Int32,
    gameVersion: Int32
) -> Bool;

@addMethod(ScriptableSystem)
public native func TXEX_BeginUninstall(
    active: Bool,
    activeName: CName,
    catalogId: CName,
    saveVersion: Int32,
    gameVersion: Int32
) -> Bool;

@addMethod(ScriptableSystem)
public native func TXEX_AddMigrationOutfit(name: CName, title: CName, owner: CName, credential: CName, timestamp: Float) -> Void;

@addMethod(ScriptableSystem)
public native func TXEX_AddMigrationPart(active: Bool, item: ItemID, slot: TweakDBID) -> Void;

@addMethod(ScriptableSystem)
public native func TXEX_AddSnapshotAlias(alias: CName) -> Void;

@addMethod(ScriptableSystem)
public native func TXEX_PrepareMigration() -> Bool;

@addMethod(ScriptableSystem)
public native func TXEX_PrepareCatalogBackup() -> Bool;

@addMethod(ScriptableSystem)
public native func TXEX_PrepareUninstall() -> Bool;

@addMethod(ScriptableSystem)
public native func TXEX_UninstallDeactivatesOutfit() -> Bool;

@addMethod(ScriptableSystem)
public native func TXEX_ReportSavedCatalog(count: Int32, migrated: Bool, initialized: Bool, catalogId: CName, schema: Int32) -> Void;

@addMethod(ScriptableSystem)
public native func TXEX_ReportCatalogSession(restored: Bool, saveVersion: Int32, gameVersion: Int32) -> Void;

@addMethod(ScriptableSystem)
public native func TXEX_LogCatalogStep(event: CName, severity: Int32, input: Int32, output: Int32) -> Void;

@addMethod(ScriptableSystem)
public native func TXEX_MigrationName(index: Int32) -> CName;

@addMethod(ScriptableSystem)
public native func TXEX_PreparedCatalogId() -> CName;

@addMethod(ScriptableSystem)
public native func TXEX_EndMigration(committed: Bool) -> Void;

@addMethod(ScriptableSystem)
public native func TXEX_DeriveReservedPresetName(owner: CName, title: CName) -> CName;

@addMethod(ScriptableSystem)
public native func TXEX_LocationKind(owner: CName, group: CName, key: CName) -> Int32;

@addMethod(ScriptableSystem)
public native func TXEX_LocationPosition(owner: CName, group: CName, key: CName) -> Vector4;

@addMethod(ScriptableSystem)
public native func TXEX_LocationOrientation(owner: CName, group: CName, key: CName) -> Quaternion;

@addMethod(ScriptableSystem)
public native func TXEX_LocationNode(owner: CName, group: CName, key: CName) -> CName;

@addMethod(ScriptableSystem)
public native func TXEX_LocationKeys(owner: CName, group: CName) -> array<CName>;

@addMethod(ScriptableSystem)
public native func TXEX_RegisterLocation(owner: CName, group: CName, key: CName, kind: Int32,
    position: Vector4, orientation: Quaternion, node: CName, credential: CName) -> Int32;
