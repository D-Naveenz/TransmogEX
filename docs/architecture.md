# Architecture

| Area | Ownership |
| --- | --- |
| `native/` | RED4ext API v1 entry points, loader logging, and the native preset bridge. The preset catalog and backup codec belong to the engine-independent static library. |
| `scripts/redscript/Features/Wardrobe/` | Wardrobe panel, editing controls, save confirmation, and Codeware session callbacks in `TransmogEX.Features.Wardrobe`. |
| `scripts/redscript/Features/Underwear/` | Default underwear suppression, permission checks, equipment hooks, and preview hooks in `TransmogEX.Features.Underwear`. |
| `scripts/redscript/Wardrobe/` | The save-owned `WardrobeSystem`, persistent catalog records, and public Wardrobe types. Keep their qualified names stable for saves, CET reflection, and callers. |
| `scripts/redscript/` | Public modules use directories matching their existing namespaces. `Utilities/` holds shared implementation helpers. The root-level `NativePresetService.reds` declares the global native methods added to `ScriptableSystem`. |
| `scripts/cet/` | Lua preset and bathroom integrations, and the uninstall menu. |
| `compatibility/EquipmentEx/` | Source for the mandatory Equipment-EX replacements and preset migration adapter, plus the upstream MIT notice. CMake installs these into their runtime paths. |

RED4ext loads the DLL, registers the adjacent `Scripts/` directory, and binds the native methods on the game-owned `ScriptableSystem` receiver after RTTI registration. At Codeware's `Session/Ready`, the Wardrobe feature resolves the restored save system and connects the live Equipment-EX catalog. The migration bridge verifies a native backup before replacing eligible save data. During an edit, TransmogEX owns selection and drafts while Equipment-EX renders the virtual list and applies clothing. The session end callback releases active interaction and editing state. [RED4ext plugin API](https://docs.red4ext.com/mod-developers/creating-a-plugin)

CET resolves reflected types and other mods from `onInit` and waits for a ready session before accessing player-owned state. Resolving a compiled dependency and verifying that its live system is available happen at separate lifecycle stages. See the [public scripting interfaces](../scripts/redscript/README.md) and the [verified dependency interfaces](compatibility.md).
