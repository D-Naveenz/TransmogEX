# Development guide

## Repository layout

| Path | Purpose |
| --- | --- |
| `native/` | The RED4ext DLL and its loader entry points. Put future game-independent C++ logic behind interfaces that can be exercised without loading the game. |
| `scripts/redscript/` | Public player and diagnostics modules, plus feature code under `Features/`. Sources mirror the REDscript namespaces. |
| `scripts/cet/` | CET Lua sources when a feature needs CET input, events, or scripting. |
| `tests/redscript/` | Standalone consumer for checking the public REDscript imports. |
| `vendor/RED4ext.SDK/` | The pinned fork used by the native target. |
| `cmake/` | Build verification. `VerifyPlugin.cmake` inspects the compiled DLL without loading it. |
| `out/stage/` | Repository-local Release package laid out relative to the game root. |

The DLL uses RED4ext's x64 ABI. `Supports` identifies the loader API, `Query` fills in the plugin and runtime metadata, and `Main` logs startup. Script diagnostics use Codeware's `ModLog`. The REDscript features consume the same [public APIs](../scripts/redscript/README.md) available to dependent mods and own their gameplay lifecycle. The pinned Equipment-EX outfit controller delegates left-panel behavior to the TransmogEX redscript panel. The panel owns selection and drafts, applies row state as the virtual list redraws, and processes queued commands after input dispatch. Equipment-EX supplies the scrolling list, applies clothing, and runs the right-hand panel. CET continues to host the uninstall menu, public Lua preset API, and bathroom integrations. [RED4ext plugin API](https://docs.red4ext.com/mod-developers/creating-a-plugin)

## Configure, build, and stage

`native/Plugin.cpp` owns RED4ext startup and initializes the shared logger in `native/Utilities/`. Wardrobe owns preset catalog logic, backups, and the RTTI bridge in `native/Wardrobe/`. The catalog and backup library builds without the RED4ext SDK for engine-independent tests.

Install the Visual Studio 2026 Desktop development with C++ workload with MSVC 14.52 or later and the Windows SDK. Use CMake 4.2 or later and Git. The local setup uses MSVC 14.52 and the Visual Studio-bundled CMake 4.3.1. The Visual Studio installer also provides vcpkg. [Visual Studio 2026 CMake generator](https://cmake.org/cmake/help/v4.2/generator/Visual%20Studio%2018%202026.html)

Run these commands from the repository root in Developer PowerShell for Visual Studio.

```powershell
git submodule update --init --recursive
cmake --preset windows-x64
cmake --build --preset x64-debug
ctest --preset x64-debug
cmake --build --preset x64-release
ctest --preset x64-release
cmake --install out/build/windows-x64 --config Release
```

The submodule pin records the SDK revision so fresh checkouts use the same headers. The plugin and static SDK library both compile with MSVC's production `/std:c++23` mode. The DLL uses `/MTd` in Debug and `/MT` in Release. When the first additional C++ package is needed, add a vcpkg manifest with a pinned baseline and build with the `x64-windows-static` triplet. Keep native third-party code in the DLL. [vcpkg CMake and manifest integration](https://learn.microsoft.com/en-us/vcpkg/users/buildsystems/cmake-integration)

Both CTest presets verify the DLL is x64, exports `Supports`, `Query`, and `Main`, and contains the binding names declared by `NativePresetService.reds`. The name check catches stale DLLs. RED4ext validates registration in game. The import check allows `KERNEL32.dll` and the pinned SDK's `USER32.dll!MessageBoxW` used to report relocation errors. Review any future operating-system imports before widening that list.

Both presets also run the native preset catalog tests. The catalog and backup codec run without engine objects. Backups preserve item records, seeds, counters, flags, slots, outfit timestamps, aliases, ownership, and active clothing. The codec verifies a temporary file before publishing it under a new name.

If CMake finds Lua on PATH, CTest also runs the preset and clothing tests with mocked game interfaces. Set `TRANSMOGEX_LUA` to an explicit executable path when using a repository-local interpreter.

Debug compilation uses `/Z7` to embed debug information in object files. This avoids the compiler's shared PDB writer, which produced C1902 on the local SDK rebuild. The linker still generates a Debug PDB for the plugin.

The Release install command stages the plugin at `out/stage/red4ext/plugins/TransmogEX/TransmogEX.dll`, with the redscript modules in `Scripts/` and the license notices beside it. The CET adapter stages under `out/stage/bin/x64/plugins/cyber_engine_tweaks/mods/TransmogEX/` and the input definition under `out/stage/r6/input/TransmogEX.xml`. Use an empty stage for release packaging. CMake installs the current files and leaves older staged files in place, including any previous `r6/scripts/TransmogEX/` tree.

After building and testing both presets, run `./scripts/Package-Prerelease.ps1` from Developer PowerShell. It installs Release into a fresh directory, adds the tracked Equipment-EX bridge and installer, and writes a versioned ZIP and SHA-256 file under `out/releases/`. Verify the extracted installer against a stock Equipment-EX 1.3.3 fixture before publishing the ZIP on GitHub.

## Compile scripts offline

Use the [redscript 0.5.32 standalone CLI](https://github.com/jac3km4/redscript/releases/tag/v0.5.32) to verify that the dependency is enforced. Copy the vanilla bundle and the installed Codeware scripts into ignored repository output. Run from the repository root.

```powershell
$game = 'C:\Program Files (x86)\Steam\steamapps\common\Cyberpunk 2077'
$check = 'out/redscript-check'
New-Item -ItemType Directory -Force -Path "$check/Codeware" | Out-Null
Copy-Item -LiteralPath "$game/r6/cache/final.redscripts" -Destination "$check/final.redscripts"
Copy-Item -Path "$game/red4ext/plugins/Codeware/Scripts/*.reds" -Destination "$check/Codeware/"
redscript-cli compile -b "$check/final.redscripts" -o "$check/missing-equipment-ex.redscripts" -s "$check/Codeware" -s scripts/redscript -s tests/redscript
```

Expect an unresolved `EquipmentEx` import from the dependency check. To verify the shipping code and its API consumers, run the game's version of `scc.exe` from a repository-local copy. Supply an empty source directory, an output path under the copied cache, and a `-compilePathsFile` listing each copied dependency, local source, and `tests/redscript` source once. Use the repository checkout as the only source of TransmogEX scripts. Game startup runs the installed compiler with the deployed source files.

## Refresh the graph

Graphify 0.9.118 is installed on the development machine. Run these commands from the repository root to refresh the local source graph and check the plugin entry point.

```powershell
graphify extract . --code-only
graphify cluster-only . --no-label
graphify explain Main
```

The repeatable offline graph indexes first-party code supported by Graphify's parsers. The Markdown guides hold source-backed compatibility findings. `.graphifyignore` excludes vendor sources, build output, and local tooling files. Keep external game sources outside the scan. JSON, the report, and the HTML view live in the ignored `graphify-out/` directory. Use `--force` with `graphify extract` for intentional graph shrinkage after removing code.

## Manual runtime smoke test

For a packaging upgrade, remove the previous package's `r6/scripts/TransmogEX/` copies before launching. Check the RED4ext log for the TransmogEX `Scripts` directory in the compiler paths, then open Wardrobe and check that Edit Outfit and its shortcut still work.

To verify reserved preset registration, load a disposable save that has already migrated. Through the v1 API, register `TESTMOD` / `RAIN` with the display name `Rain Outfit`, a test credential, and no parts. Confirm that `GetPresetInfo` resolves `TESTMOD.RAIN` to `TESTMOD.Rain Outfit` and that an ordinary outfit named `Rain Outfit` still exists. Repeat with a different credential and with a period in a new display name. Expect `Denied` and `InvalidInput` respectively. Reload a manual save and verify that the alias still resolves.

For the native preset handoff check, open a disposable 2.51 save with Equipment-EX 1.3.3 and at least one outfit containing clothing. Check the same launch's TransmogEX RED4ext log for `Read-only Equipment-EX handoff` with nonzero outfit and part counts, then exit normally. This verifies that the game-owned Wardrobe system can pass Equipment-EX item and slot data to TransmogEX's native methods. The check reads the loaded outfit list and reports counts.

### Compile the Equipment-EX catalog adapter offline

Read the active launch's `red4ext/logs/transmogex-*.log` to diagnose a catalog load. The `session` number groups events until the next session starts. `session_ready` includes save-format and game version numbers when the engine calls `OnRestored`. This callback does not supply the selected save slot. `catalog_state` reports migration and initialization flags, followed by the compatibility module and bridge checks. Search by `preset_tx` to follow an attempted conversion or restore from begin through backup verification and commit. `catalog_written` reports the previous and new record counts. Counts and backup paths are logged without outfit names, item contents, or credentials.

The compatibility directory tracks both Equipment-EX 1.3.3 replacement scripts and their upstream MIT notice. After staging Release, run `./compatibility/EquipmentEx/Deploy-EquipmentExCompatibility.ps1 -GameRoot '<game root>'` with the game closed. The deployer verifies the installed version, saves the two untouched scripts under `out/equipment-ex-deployments/`, and backs up the previous deployment before installing the new files. If upgrading an earlier trial patch, pass the untouched 1.3.3 script with `-OriginalScript`. The command prints both backup paths.

After confirming the prepared manual save, exit the game and run the deployer with `-StockTest`. It restores both verified stock Equipment-EX scripts and archives the TransmogEX DLL, CET entry point, and input mapping. Load only the prepared disposable save and check the ordinary presets in Wardrobe. Exit the game and deploy the development build again without `-StockTest` to resume testing.

Deploy the tracked Equipment-EX replacement and optional TransmogEX module together. To test the save-owned catalog, load a disposable migrated save and compare `WardrobeSystem.GetSavedPresetCount()` with the number of named Equipment-EX outfits. Create, edit, copy, and delete an outfit, then make and reload a manual save. Check the TransmogEX RED4ext log for the expected restored record count and `initialized: yes` before Equipment-EX sync.

For a separate handoff test, make a copy of a save with an initialized catalog. With the game closed, restore both stock Equipment-EX scripts and move the optional `PresetMigration.reds` out of the game's script directories. Keep the TransmogEX Release build installed. Load the copy, create an outfit, and make a manual save. Close the game and redeploy the compatibility build. Load that manual save and check for a verified catalog backup and for the TransmogEX-saved list to return. The equipped appearance should stay in place.

To test uninstall preparation, use a separate disposable migrated save. Equip a reserved outfit, close Wardrobe, then choose **Prepare for Uninstall** and **Confirm** in the CET overlay. Look for the verified `uninstall-*.txex` backup and committed uninstall transaction in the native log. Reopen Wardrobe and verify that ordinary outfits still equip and the reserved ones are gone. Quick-save and check that the panel still asks for a manual save. Use **Save Game** to create a new manual save in the same session, then check for **Ready to remove** and `uninstall_manual_save_confirmed`. Reload the manual save and look for `uninstall_prepared_catalog_retained` with no migration or reservation recreation. The success notification is session-local, and the preparation state persists in the save.

Use the tracked `EquipmentEx.reds` and `EquipmentEx.Global.reds` from `compatibility/EquipmentEx/` in the patched offline compiler input list. Keep the copied localization scripts. Copy the Equipment-EX catalog consumer from `tests/redscript` into the offline workspace with a `.reds` extension.

For the migration build, include the tracked `compatibility/EquipmentEx/PresetMigration.reds` in the patched compile and deploy it with the tracked replacement. Migration starts automatically on eligible loads. Use two disposable saves with different Equipment-EX outfit lists. For each, check the native log for a verified backup and a committed replacement, then make a manual save and reload it. Expect different catalog IDs and backup directories for the two saves. Each reload should report the corresponding restored ID and schema. Backups under the plugin's `cache/<catalog-id>/` directory record the engine's save-format and game version numbers from the source restore. Backups of any later catalog differences are stored alongside the original.

1. Build, run CTest, and stage the Release artifact. Keep it in the repository until a runtime test is agreed.
2. With the game closed, install the staged TransmogEX directories for the agreed test, including its CET folder for wardrobe and bathroom tests. The tester disables the reference underwear remover and overlapping shower and toilet clothing features in their mod manager. Keep Make Immersive Showers Hygienic (Again) enabled when testing hygiene.
3. The user launches and exits the game. Check `red4ext/logs/` for `TransmogEX initialized`, `r6/logs/redscript_rCURRENT.log` for compiler success, and Codeware's TransmogEX log under `r6/logs/mods/` for the `[Underwear]` permission and suppression logs. Use logs from the same launch. [RED4ext logging](https://docs.red4ext.com/mod-developers/logging)
4. Test both V body variants on new and existing saves. Toggle **Off → On → Off** across returns to the main menu in one launch. Compare character creation and gameplay with the game baseline while the censor is on. With it off, check first person, Immersive Third Person, mirrors, inventory and store previews, Photo Mode, and character creation.
5. Reproduce the Immersive Way shower after the clone respawns. Exercise a quest dress and undress transition, change outfits, return from the wardrobe preview, then reload. Confirm custom garments and unrelated characters retain their appearance.
6. Verify the required Equipment-EX import through the offline missing-dependency check. Record the runtime results and the clone's observed path in [compatibility notes](compatibility.md) before marking the feature release-ready.
7. Open Wardrobe from Inventory and an apartment wardrobe. With **No Outfit** selected, confirm **Save Outfit** opens the original dialog. Select a regular preset, hover a different row, and start editing with **Edit Outfit**. Change clothing and check that the chosen preset stays checked, other rows offer no hover or actions, and the list still scrolls. Save and verify persistence. Repeat with reserved **Nude**, check the yellow label while scrolling and after reopening, and verify **Close** restores the prior appearance. Outside editing, change clothing and confirm **Save Outfit** returns. Check regular and reserved deletion behavior and use a disposable save for bulk deletion and mod-removal tests. With two consumer mods, verify owner updates and rejected writes from the other mod.
8. Exercise the vanilla H10 shower, its scripted Playing for Time shower, apartment showers recognized by their enter action, a standard NIF shower, a Flushing Etiquette seated toilet, and The Immersive Way and Lizzie's variants. Check accessory retention, pose switching, immediate exit, save reload, and the censor setting. Verify that standing flushes leave clothing alone and that hygiene and relief still run once through the original integration.
9. Confirm the input loader merged `TXEX_EditOutfit` into the UI menu context. Use the loader log under `red4ext/plugins/input_loader/` and inspect its generated context and mapping files from the same launch. With Z or Y/Triangle, check that **Edit** changes to **Save**, that **Cancel Editing** appears, and that both hints stay visible over the clothing grid. Check that only the split controls are visible in the action row. Use **Close** and repeat the shortcut on the same preset. Repeat with **Z → Esc → Z** without changing clothing. Confirm the draft reopens with the saved appearance. Test saving by shortcut. Test Back with a popup open, with search focused, and during a draft on both Wardrobe entry points. After a successful cancellation, the next Back should close Wardrobe. If the installed loader fails on 2.51, use Input Loader 0.2.7 through the mod manager. [Input Loader 0.2.7](https://www.nexusmods.com/cyberpunk2077/mods/4575?tab=files)
10. For the 2.51 preview deformation comparison, launch the currently deployed build with the full All The Rigs – Fem V package disabled in Vortex. Compare Inventory and Wardrobe on the same save before installing the staged UI build. If deformation persists, repeat with TransmogEX and any dependents disabled and record the results in the compatibility notes.

## Isolate wardrobe UI crashes

With the game closed, use the compatibility deployer with `-StockTest` to restore both verified Equipment-EX scripts and archive the TransmogEX entry points. Use a disposable save to compare the same wardrobe action. Exit the game and deploy again without `-StockTest` to restore the development build.
