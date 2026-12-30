# Architecture

| Area | Ownership |
| --- | --- |
| `crates/transmogex/` | TransmogEX RED4ext entry points and Rust save-source and apartment-presence state. |
| `crates/immersive-washroom/` | Immersive Washroom RED4ext entry points and Rust camera travel, lift, and drag calculations. |
| `crates/support/` | Shared Rust RED4ext loader and script VM registration. The bindings preserve long signatures and named outputs on the existing `ScriptableSystem` receiver. |
| `reds/TransmogEX/` | Wardrobe, presets, locations, presence, and the shared location prompt host. Preserve the qualified names of save-owned types and documented methods. |
| `reds/ImmersiveWashroom/` | The apartment fixture controller, workspots, camera, fades, standalone shower, and native camera declaration. These stage beside the Washroom DLL. |
| `mod/TransmogEX/` | TransmogEX's game-root overlay, including the CET window, clothing and provider adapters, Input Loader bindings, Equipment-EX replacements, and shared TweakXL prompt records. |
| `mod/ImmersiveWashroom/` | The Washroom's game-root overlay, including scene coordination and camera compatibility in CET, plus camera and exit input bindings. |
| `tools/` | The uv CLI, asset authoring code, archive and stage assembly, and offline tests. |

TransmogEX owns clothing rules, locations, HUD prompts, and its CET window. Immersive Washroom owns washroom devices, workspots, animations, and camera. When Washroom starts an interaction, the clothing request goes through TransmogEX so preset choice, slot changes, and restoration share one owner. Wardrobe owns the physical wardrobe preset list and validates the selected preset before forwarding it to Equipment-EX. The native location registry supplies fixture identity and resolved prompt and animation anchors. Optional NIF calibration uses those anchors and stores edits in its own project JSON.

RED4ext loads the DLL, registers the adjacent `Scripts/` directory, and binds the native methods on the game-owned `ScriptableSystem` receiver after RTTI registration. At Codeware's `Session/Ready`, the Wardrobe feature resolves the restored save system and connects the live Equipment-EX catalog. The migration bridge verifies a native backup before replacing eligible save data. During an edit, TransmogEX owns selection and drafts while Equipment-EX renders the virtual list and applies clothing. The session end callback releases active interaction and editing state. [RED4ext plugin API](https://docs.red4ext.com/mod-developers/creating-a-plugin)

CET waits for a ready session before accessing player-owned state. It resolves the optional Washroom adapter at call time so mod load order in CET can vary. Both install layouts use the same prompt host code. Washroom adds fixture rows and takes over the host during its update. The framework owns TweakXL rows, focus, selection, and Wardrobe choices in both layouts.

The presence service reads stock location districts through queued LocationSystem requests after session readiness. Washroom processes fixtures for the current apartment and keeps an active interaction running through cleanup. Global Wardrobe, clothing, and separately registered prompts use their ordinary session readiness rules. See the [public scripting interfaces](scripting-api.md) and the [verified dependency interfaces](compatibility.md).

The opt-in Rust lifecycle observer tracks playable world generations at the same engine phases that Codeware uses for BeforeStart, Start, BeforeEnd, and End. The observer uses the stock quest system's virtual callbacks and stays internal to the DLL. Scripting consumers continue to use Codeware, including Wardrobe teardown. [Native lifecycle evidence](evidence/rust-cutover-probe.md#rust-session-lifecycle-observer)

Immersive Washroom keeps the original free-roam shower choice appearance and updates the accepted route on each of the five supported scene resources. A per-apartment quest fact hands that accepted request to the standalone shower and keeps the stock choice gated while the shower runs. The shower resolves the registered fixture, owns its workspot and water effect, and reuses the shared fade, camera, and exit prompt. CET applies and finishes the clothing request through the TransmogEX clothing API. The shared fade covers the pose cuts and waits at least one simulation second after an entry outfit change or 0.55 seconds after a restored outfit on exit. When V keeps the interaction outfit, the exit only needs the brief pose-cut fade. A confirmed **Leave Shower** action grants Refreshed once and allows outfit retention. Cancellation and session teardown release the pose, camera, and effects and clear the request.

## Moving the Equipment-EX integration off file replacements

`TransmogEX.EquipmentExOverrides` applies preset parts through Equipment-EX's public appearance methods. Wardrobe owns eligibility, saved preset IDs, and selection. This boundary allows the same application code to run with stock Equipment-EX when the catalog and UI adapters have migrated.

The stock-compatible UI route wraps the game's `WardrobeUIGameController` and uses a TransmogEX controller derived from Equipment-EX's public `WardrobeScreenController`. The TransmogEX preset panel should own its own rows, draft and save actions. The installed Equipment-EX inventory grid, slot rules, and preview can be reused through the screen's public or protected interfaces. Test the physical entry point first, then apply the same selection model through the Inventory entry point.

Move the saved catalog off the Equipment-EX snapshot and write hooks before dropping the overlay. Read the source catalog through `GetOutfits` and `GetOutfitParts`, preserve the existing qualified save types and IDs, and retain the backup and restore gates for migrated saves. Equipment-EX calls made by other mods continue to act on its own outfits while TransmogEX-controlled entry points use the TransmogEX catalog. [Compiler and stock UI checks](evidence/rust-cutover-probe.md#stock-equipment-ex-integration-check)
