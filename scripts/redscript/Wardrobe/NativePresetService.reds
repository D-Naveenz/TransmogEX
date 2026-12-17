
@addMethod(ScriptableSystem)
public native func TXEX_ValidateModId(id: String) -> Bool;

@addMethod(ScriptableSystem)
public native func TXEX_CheckPresetPart(item: ItemID, slot: TweakDBID) -> Bool;

@addMethod(ScriptableSystem)
public native func TXEX_ReportPresetHandoff(count: Int32, checked: Int32, invalid: Int32) -> Void;

@addMethod(ScriptableSystem)
public native func TXEX_BeginMigration(active: Bool, activeName: CName) -> Bool;

@addMethod(ScriptableSystem)
public native func TXEX_AddMigrationOutfit(name: CName, title: CName, owner: CName, credential: CName, timestamp: Float) -> Void;

@addMethod(ScriptableSystem)
public native func TXEX_AddMigrationPart(active: Bool, item: ItemID, slot: TweakDBID) -> Void;

@addMethod(ScriptableSystem)
public native func TXEX_PrepareMigration() -> Bool;

@addMethod(ScriptableSystem)
public native func TXEX_MigrationName(index: Int32) -> CName;

@addMethod(ScriptableSystem)
public native func TXEX_EndMigration(committed: Bool) -> Void;

@addMethod(ScriptableSystem)
public native func TXEX_DeriveReservedPresetName(owner: CName, title: CName) -> CName;

