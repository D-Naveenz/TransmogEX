# Architecture

| Area | Ownership |
| --- | --- |
| `crates/transmogex/` | TransmogEX RED4ext entry points and Rust save-source and apartment-presence state. |
| `crates/immersive-washroom/` | Immersive Washroom RED4ext entry points and Rust camera travel, lift, and drag calculations. |
| `native/` | Current SDK adapters for the script VM, the existing wardrobe and location services, and the CMake comparison build. Adapter registration preserves long signatures and named output parameters on the game-owned `ScriptableSystem`. |
| `reds/TransmogEX/` | Wardrobe, preset, location, and HUD integrations, with the shared device controller used during the migration. Preserve the qualified names of save-owned types and documented methods. |
| `reds/ImmersiveWashroom/` | The camera and fade controllers and the native camera declaration. These stage beside the Washroom DLL in the two-plugin build. |
| `mod/TransmogEX/` | TransmogEX's game-root overlay, including the CET window, clothing and provider adapters, Input Loader bindings, Equipment-EX replacements, and shared TweakXL prompt records. |
| `mod/ImmersiveWashroom/` | The Washroom's game-root overlay, including its camera and exit input bindings. |
| `tooling/` | The uv CLI, asset authoring code, archive and stage assembly, and offline tests. |

TransmogEX owns clothing rules, locations, HUD prompts, and its CET window. Immersive Washroom owns washroom devices, workspots, animations, and camera. When Washroom starts an interaction, the clothing request goes through TransmogEX so preset choice, slot changes, and restoration share one owner. Wardrobe owns the physical wardrobe preset list and validates the selected preset before forwarding it to Equipment-EX. The native location registry supplies fixture identity and resolved prompt and animation anchors. Optional NIF calibration uses those anchors and stores edits in its own project JSON.

RED4ext loads the DLL, registers the adjacent `Scripts/` directory, and binds the native methods on the game-owned `ScriptableSystem` receiver after RTTI registration. At Codeware's `Session/Ready`, the Wardrobe feature resolves the restored save system and connects the live Equipment-EX catalog. The migration bridge verifies a native backup before replacing eligible save data. During an edit, TransmogEX owns selection and drafts while Equipment-EX renders the virtual list and applies clothing. The session end callback releases active interaction and editing state. [RED4ext plugin API](https://docs.red4ext.com/mod-developers/creating-a-plugin)

CET resolves reflected types and other mods from `onInit` and waits for a ready session before accessing player-owned state. The presence probe reads stock location districts through queued LocationSystem requests after session readiness. The Washroom processes fixtures for the current apartment and keeps an active toilet sequence running through cleanup. Global wardrobe and clothing calls use their ordinary session readiness rules. See the [public scripting interfaces](scripting-api.md) and the [verified dependency interfaces](compatibility.md).
