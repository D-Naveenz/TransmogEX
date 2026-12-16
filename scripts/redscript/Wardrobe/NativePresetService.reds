@addMethod(ScriptableSystem)
public native func TXEX_ValidateModId(id: String) -> Bool;

@addMethod(ScriptableSystem)
public native func TXEX_CheckPresetPart(item: ItemID, slot: TweakDBID) -> Bool;

@addMethod(ScriptableSystem)
public native func TXEX_ReportPresetHandoff(count: Int32, checked: Int32, invalid: Int32) -> Void;
