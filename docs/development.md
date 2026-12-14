# Development guide

## Repository layout

| Path | Purpose |
| --- | --- |
| `native/` | The RED4ext DLL and its loader entry points. Put future game-independent C++ logic behind interfaces that can be exercised without loading the game. |
| `scripts/redscript/` | Adapters for Equipment-EX and other redscript APIs when a feature requires them. |
| `scripts/cet/` | CET Lua sources when a feature needs CET input, events, or scripting. |
| `vendor/RED4ext.SDK/` | The pinned fork used by the native target. |
| `cmake/` | Build verification. `VerifyPlugin.cmake` inspects the compiled DLL without loading it. |
| `out/stage/` | Repository-local Release package laid out relative to the game root. |

The DLL uses RED4ext's x64 ABI. `Supports` identifies the loader API, `Query` fills in the plugin and runtime metadata, and `Main` logs startup on `Load`. This foundation has a single runtime artifact, `TransmogEX.dll`. RED4ext provides its logger through the SDK pointer passed to the plugin. Script bridges and any lifecycle hooks belong to the features that need them. [RED4ext plugin API](https://docs.red4ext.com/mod-developers/creating-a-plugin)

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

Both CTest presets verify the DLL is x64 and exports `Supports`, `Query`, and `Main`. The import check allows `KERNEL32.dll`, the Windows dependency used by this bootstrap. Review any future operating-system imports before widening that list. Add ordinary unit tests for game-independent behavior as it is introduced.

Debug compilation uses `/Z7` to embed debug information in object files. This avoids the compiler's shared PDB writer, which produced C1902 on the local SDK rebuild. The linker still generates a Debug PDB for the plugin.

The Release install command stages the plugin at `out/stage/red4ext/plugins/TransmogEX/TransmogEX.dll` and places the project's GPLv3 text and SDK notices in the adjacent `licenses/` directory. Build, CTest, and staging run entirely in the repository.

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
2. With the game closed, install or update the staged files under the game's `red4ext/plugins/TransmogEX/`. Limit replacements and removals to files confirmed to belong to a TransmogEX deployment.
3. The user launches Cyberpunk 2077 to the main menu and exits. The assistant can then inspect fresh logs under the game's `red4ext/logs/`.
4. Look for `TransmogEX initialized` in the plugin log and successful loading of TransmogEX in the RED4ext loader log. Confirm both logs are from the same launch. If a line is missing, record the actual loader or runtime message and the tested versions in [compatibility notes](compatibility.md). [RED4ext logging](https://docs.red4ext.com/mod-developers/logging)
