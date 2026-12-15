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

The DLL uses RED4ext's x64 ABI. `Supports` identifies the loader API, `Query` fills in the plugin and runtime metadata, and `Main` logs startup. Script diagnostics use Codeware's `ModLog`. The REDscript features consume the same [public APIs](../scripts/redscript/README.md) available to dependent mods and own their gameplay lifecycle. The wardrobe adapter adds ink widgets to the existing Equipment-EX header after outfit-manager setup. The pointer callback records an action on that wardrobe instance. CET polls it after input dispatch and routes both pointer actions and the shortcut through the same draft state. [RED4ext plugin API](https://docs.red4ext.com/mod-developers/creating-a-plugin)

## Configure, build, and stage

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

Both CTest presets verify the DLL is x64 and exports `Supports`, `Query`, and `Main`. The import check allows `KERNEL32.dll` and the pinned SDK's `USER32.dll!MessageBoxW` used to report relocation errors. Review any future operating-system imports before widening that list.

If CMake finds Lua on PATH, CTest also runs the preset and clothing tests with mocked game interfaces. Set `TRANSMOGEX_LUA` to an explicit executable path when using a repository-local interpreter.

Debug compilation uses `/Z7` to embed debug information in object files. This avoids the compiler's shared PDB writer, which produced C1902 on the local SDK rebuild. The linker still generates a Debug PDB for the plugin.

The Release install command stages the plugin at `out/stage/red4ext/plugins/TransmogEX/TransmogEX.dll` with its license notices, the REDscript modules at `out/stage/r6/scripts/TransmogEX/`, the CET adapter at `out/stage/bin/x64/plugins/cyber_engine_tweaks/mods/TransmogEX/`, and the input definition at `out/stage/r6/input/TransmogEX.xml`. Build, CTest, and staging run entirely in the repository.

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

1. Build, run CTest, and stage the Release artifact. Keep it in the repository until a runtime test is agreed.
2. With the game closed, install the staged TransmogEX directories for the agreed test, including its CET folder for wardrobe and bathroom tests. The tester disables the reference underwear remover and overlapping shower and toilet clothing features in their mod manager. Keep Make Immersive Showers Hygienic (Again) enabled when testing hygiene.
3. The user launches and exits the game. Check `red4ext/logs/` for `TransmogEX initialized`, `r6/logs/redscript_rCURRENT.log` for compiler success, and Codeware's TransmogEX log under `r6/logs/mods/` for the `[Underwear]` permission and suppression logs. Use logs from the same launch. [RED4ext logging](https://docs.red4ext.com/mod-developers/logging)
4. Test both V body variants on new and existing saves. Toggle **Off → On → Off** across returns to the main menu in one launch. Compare character creation and gameplay with the game baseline while the censor is on. With it off, check first person, Immersive Third Person, mirrors, inventory and store previews, Photo Mode, and character creation.
5. Reproduce the Immersive Way shower after the clone respawns. Exercise a quest dress and undress transition, change outfits, return from the wardrobe preview, then reload. Confirm custom garments and unrelated characters retain their appearance.
6. Verify the required Equipment-EX import through the offline missing-dependency check. Record the runtime results and the clone's observed path in [compatibility notes](compatibility.md) before marking the feature release-ready.
7. Open the wardrobe with a saved outfit equipped. Try **Edit** in the header and the shortcut on a regular outfit and the reserved **Nude**. Check **Save**, **Cancel**, and closing the screen during a draft. Try closing after editing from an unsaved active appearance. Verify preset persistence and individual and bulk deletion. With two consumer mods, verify owner updates and rejected writes from the other mod. Use a disposable save to verify that the outfits are ordinary Equipment-EX outfits after removing TransmogEX and its dependents.
8. Exercise the vanilla H10 shower, its scripted Playing for Time shower, apartment showers recognized by their enter action, a standard NIF shower, a Flushing Etiquette seated toilet, and The Immersive Way and Lizzie's variants. Check accessory retention, pose switching, immediate exit, save reload, and the censor setting. Verify that standing flushes leave clothing alone and that hygiene and relief still run once through the original integration.
9. Confirm the input loader merged `TXEX_EditOutfit` into the UI menu context. Use the loader log under `red4ext/plugins/input_loader/` and inspect its generated context and mapping files from the same launch. If the installed loader fails on 2.51, use Input Loader 0.2.7 through the mod manager. Start a draft with Z or Y/Triangle and check that the hint changes to **Save** and stays visible over the clothing grid. Press the same shortcut again to save and confirm **Edit** returns. Repeat using the header buttons and check search-box focus. [Input Loader 0.2.7](https://www.nexusmods.com/cyberpunk2077/mods/4575?tab=files)
