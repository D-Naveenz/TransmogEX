# Architecture

| Area | Ownership |
| --- | --- |
| `native/` | RED4ext API v1 entry points, loader logging, and native preset and location bindings. The catalog, backup codec, and location registry run outside REDengine. |
| `native/Camera/` | Interaction Camera orbit, height, zoom, and reset. Redscript handles the camera component lifecycle, collision queries, player representation, game actions, and HUD hint events. |
| `scripts/redscript/Features/Wardrobe/` | Wardrobe panel, editing controls, save confirmation, and Codeware session callbacks in `TransmogEX.Features.Wardrobe`. |
| `scripts/redscript/Features/Underwear/` | Default underwear suppression, permission checks, equipment hooks, and preview hooks in `TransmogEX.Features.Underwear`. |
| `scripts/redscript/Wardrobe/` | The save-owned `WardrobeSystem`, persistent catalog records, and public Wardrobe types. Keep their qualified names stable for saves, CET reflection, and callers. |
| `scripts/redscript/` | Public modules use directories matching their existing namespaces. `Utilities/` holds shared implementation helpers. The root-level `NativePresetService.reds` declares the global native methods added to `ScriptableSystem`. |
| `scripts/redscript/Locations/` | Location API, apartment device lifecycle, seated toilet workspot, and direct outfit choices at physical wardrobes and towel racks. |
| `scripts/cet/` | Scene matching, temporary clothing and outfit retention, and the tabbed overlay. Preset commands call typed wardrobe methods and refresh the displayed list on revision changes. |
| `compatibility/EquipmentEx/` | Source for the mandatory Equipment-EX replacements and preset migration adapter, plus the upstream MIT notice. CMake installs these into their runtime paths. |

The native location registry retains fixture identity and resolves prompt and animation transforms in its lookup snapshot. Redscript appends choices to stock wardrobe interactions and runs independent bathroom menus. At supported toilets, it suspends the stock prompt and calls the original flush action from the menu. The optional NIF project publishes calibration changes through CET. It stores edits in the separate NIF project JSON.

RED4ext loads the DLL, registers the adjacent `Scripts/` directory, and binds the native methods on the game-owned `ScriptableSystem` receiver after RTTI registration. At Codeware's `Session/Ready`, the Wardrobe feature resolves the restored save system and connects the live Equipment-EX catalog. The migration bridge verifies a native backup before replacing eligible save data. During an edit, TransmogEX owns selection and drafts while Equipment-EX renders the virtual list and applies clothing. The session end callback releases active interaction and editing state. [RED4ext plugin API](https://docs.red4ext.com/mod-developers/creating-a-plugin)

CET resolves reflected types and other mods from `onInit` and waits for a ready session before accessing player-owned state. Resolving a compiled dependency and verifying that its live system is available happen at separate lifecycle stages. See the [public scripting interfaces](../scripts/redscript/README.md) and the [verified dependency interfaces](compatibility.md).
