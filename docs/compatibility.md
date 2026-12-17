# Cyberpunk 2077 compatibility

## Supported stack

TransmogEX targets Cyberpunk 2077 2.51, executable version `3.0.88.65183`, and Equipment-EX 1.3.3. The published alpha.1 baseline and manual launch results are recorded in the [2.51 prerelease evidence](evidence/2.51.md). Older source and runtime findings are in the [2.50 baseline](evidence/2.50.md).

| Component | Version or interface | Evidence |
| --- | --- | --- |
| Cyberpunk 2077 | 2.51, executable `3.0.88.65183` | Fixed numeric file version and the December 17 20:54 RED4ext log. |
| RED4ext | 1.32.1, loader API v1 | The same loader log. The plugin registers its adjacent `Scripts/` directory through the loader script API. |
| RED4ext SDK | `a8387fdd343564c0d5bf6fe6e0b9d9dc666ba551` | The 2.51 header provides the runtime constant and switches native callbacks to `const rtti::IType*` for the result type parameter. |
| Equipment-EX | 1.3.3 | Installed scripts and the two pinned stock hashes in the development backup command. The patched bridge uses `OutfitSystem` and delegates its left Wardrobe panel to TransmogEX. |
| redscript | 0.5.32 | Copied installed compiler. Stock and patched 2.51 stacks compiled offline with the public API consumers. |
| Codeware | 1.22.1 prerelease baseline, 1.22.2 observed locally | The December 17 20:54 loader log records 1.22.2. Session events, player previews, Ink widgets, reflection, and mod logging use Codeware's script interfaces. |
| Cyber Engine Tweaks | 1.39.2 | Installed 2.51 prerelease stack. CET provides the Lua adapter and uninstall UI. |
| Input Loader | Use a 2.51-compatible build | `TXEX_EditOutfit` is merged into the menu context. Inspect the input loader logs for the active launch. |

The rebuild passed the native, offline script, and direct-install fixture checks. The updated SDK bridge still needs a user-launched runtime check. [Cleanup verification](evidence/cleanup.md) · [SDK 2.51 change](https://github.com/wopss/RED4ext.SDK/pull/241) · [RED4ext 1.32.1](https://github.com/WopsS/RED4ext/releases/tag/v1.32.1) · [Input Loader files](https://www.nexusmods.com/cyberpunk2077/mods/4575?tab=files)

## Equipment-EX and session lifecycle

Resolve `OutfitSystem.GetInstance(game)` after `Session/Ready`. `GetOutfits()`, `HasOutfit(name)`, and `GetOutfitParts(name)` read the live outfit list. `EquipItem`, `LoadOutfit`, and `SaveOutfit` apply or save clothing and can decline a request. The package overlays the 1.3.3 main and global scripts. Equipment-EX supplies localization. See the [architecture](architecture.md) and [public APIs](../scripts/redscript/README.md). [Equipment-EX source](https://github.com/psiberx/cp2077-equipment-ex)

## Default underwear removal

The feature reads `IsNudityAllowed()` at readiness and main-menu character creation. It suppresses V's known built-in underwear through the equipment and preview hooks. The historical checks and open camera and preview cases are recorded in the [underwear evidence](evidence/2.50.md#default-underwear-removal). Recheck the game setting and appearance on the current build using the [runtime procedure](testing.md#manual-runtime-smoke-test).
