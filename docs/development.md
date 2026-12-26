# Development guide

Install Visual Studio 2026 with the Desktop development with C++ workload, MSVC 14.52 or newer, the Windows SDK, Git, CMake 4.2 or newer, Ninja, and uv. Install Rust via rustup so it can select the 1.101.0 toolchain pinned by the repository. Start an x64 Developer PowerShell and run commands from the repository root. Choose the libclang DLL directory with `LIBCLANG_PATH` if bindgen cannot locate it. Libclang 22.1.8 was verified with the 14.52 headers. [Pinned Windows libclang package](https://www.nuget.org/packages/libclang.runtime.win-x64/22.1.8)

## Cargo workspace and uv CLI

```powershell
git submodule update --init --recursive
uv sync --project tooling --locked
uv run --project tooling --locked transmogex check
uv run --project tooling --locked transmogex build --profile release
uv run --project tooling --locked transmogex stage
```

The workspace builds `TransmogEX.dll` and `ImmersiveWashroom.dll`. The stage merges `mod/TransmogEX/` and `mod/ImmersiveWashroom/` and copies each tree under `reds/` to the matching plugin's `Scripts/` directory. Use `--plugin-archives` to test ArchiveXL registration from each DLL's directory. The default stage uses `archive/pc/mod/`. Use `--probe` on a development build to observe source fingerprints with save recovery disabled.

`transmogex package` builds the ZIP from a fresh Release stage with its SHA-256 sidecar. Update `VERSION` and the Cargo workspace version together when preparing a version PR. Keep the matching Release PDBs from the Cargo output directory alongside the test artifacts.

## CMake comparison build

```powershell
./scripts/Build.ps1 -Task Check
$stage = ./scripts/Build.ps1 -Task Stage
./scripts/Build.ps1 -Task Package
```

| Task | Output |
| --- | --- |
| Check | Debug and Release builds and CTest results. |
| Stage | A verified Release build in a fresh game-root layout under `out/staging/`. The command returns the stage path. |
| Package | Debug and Release checks, followed by a direct-install ZIP and SHA-256 sidecar in `out/releases/`. |
| FormatCheck | Report formatting differences in tracked first-party C++ with clang-format 22.1.3. |
| Format | Apply the same formatting locally. Use `-ClangFormat` to select the executable. |
| Clean | Run CMake's clean target for Debug and Release in the selected build tree. Packages, stages, backups, and the game installation remain available. |

Use `-CMake` with the full executable path if the Developer Shell has an older CMake on PATH. Supply `-Lua` with a Lua executable to require the Lua tests. Pass `-Ninja` to use the Ninja Multi-Config presets from the x64 MSVC environment. GitHub Actions builds Lua 5.4.8 from its checksum-verified source tarball. Use `-ReleaseDirectory` under `out/` for another package with the same version. The staged CET mod contains the optional NIF calibration files under `nif/`. Install the example JSON once and keep the editor-owned project during upgrades.

The existing `windows-x64` CMake preset and `x64-debug` and `x64-release` build and test presets remain available. The default CMake install prefix is `out/stage/`. CMake overlays files, so use the Stage command for a fresh install. The tests verify the x64 exports, native binding names, system DLL imports, and preset catalog and backup behavior. Debug uses embedded object debug information to avoid shared PDB writer errors. See [deployment](deployment.md) and [offline and runtime testing](testing.md).

Open `assets/TransmogEX_Bathroom/TransmogEX_Bathroom.cpmodproj` in WolvenKit 10.0.0-beta.1. The editable CR2W JSON is under `source/raw`. Save Blender projects and any other authored inputs inside the WolvenKit project. WolvenKit's `source/archive` contains intermediate resources. The builder produces the release archive from the editable JSON, and all files under `out/` can be regenerated.

```powershell
uv run --project tooling --locked transmogex assets build --output out/washroom-assets
```

Extract [WolvenKit Console 10.0.0-beta.1](https://github.com/WolvenKit/WolvenKit/releases/tag/10.0.0-beta.1) into `tools/WolvenKit.Console-10.0.0-beta.1`. It requires the .NET 10 runtime. Use `-WolvenKit` and `-ArchivePython` with `Build.ps1` to choose different executable paths. Stage and Package build the archive through CMake and install it at `archive/pc/mod/TransmogEX_Bathroom.archive`. CI downloads the same verified tool. The release build consumes project files using the pinned Console and can run without the game.

The framework archive packs the PNGs in `assets/icons/` into a tintable texture and Ink atlas. Pillow crops transparent margins, resamples the alpha masks, and centers white glyphs on padded tiles. Use lowercase hyphenated filenames to name atlas parts. Preview the raw atlas and textures with `uv run --project tooling --locked transmogex atlas assets/icons out/icon-preview`. The generator makes 2160p, 1080p, and 720p textures with 64, 32, and 22 pixel tiles. [Atlas layout reference](https://github.com/DoctorPresto/Cyberpunk-Helper-Scripts/blob/main/generate_inkatlas.py)

Use the `extract` subcommand with an explicit game or mod archive and a depot wildcard. It writes reference resources and JSON into the project's ignored `reference/` directory. To include an edited resource in the mod, give it a TransmogEX depot path, update its dependencies, and save its CR2W JSON under `source/raw`.

## Choosing an implementation layer

Evaluate Archive → ArchiveXL and TweakXL → RED4ext → redscript → CET for each feature. Use archive resources for asset behavior and ArchiveXL or TweakXL for safe extensions and database edits. Put standalone features and shared TransmogEX logic in RED4ext where the engine exposes suitable interfaces. Evaluate replacing a weak framework dependency with a small native implementation. Use redscript and CET for features that depend on another mod's APIs, compatibility hooks, or UI.

Record the engine or framework interface that drives the choice in [compatibility notes](compatibility.md) when it affects support. A feature can span layers. For example, a workspot can define a pose while native code tracks interaction state and a script adapter calls a documented clothing API.

## Debug and Release

Debug uses the static debug CRT, unoptimized code, and a PDB. Release uses the static release CRT, MSVC link-time optimization, and linker folding and removal of unused code. The Release PDB stays outside the game ZIP. To compare size with IPO disabled, configure a separate build directory with `-DTRANSMOGEX_RELEASE_IPO=OFF`.

Build with `./scripts/Build.ps1 -Task Check -Ninja` before using **Debug preset catalog tests (Ninja)** in VS Code with the C/C++ extension. For game debugging, start Cyberpunk manually and choose **Attach to Cyberpunk 2077**. Select its running process and point the debugger to the PDB from the exact build deployed to the game.

## Save identity and preset recovery

The preset backup tests run under CTest. To build the isolated 2.51 trace configuration, run these commands from an x64 Developer PowerShell.

```powershell
cmake --preset windows-x64-ninja -B out/build/save-source-probe -DTRANSMOGEX_SAVE_STREAM_PROBE=ON -DTRANSMOGEX_ENABLE_SAVE_RECOVERY=OFF
cmake --build out/build/save-source-probe --config Release --target TransmogEX transmogex_save_source_tests transmogex_preset_catalog_tests transmogex_interaction_camera_tests transmogex_location_tests
ctest --preset ninja-x64-release --test-dir out/build/save-source-probe
```

Both options default to OFF. The probe DLL and its PDB are under `out/build/save-source-probe/native/Release/`. Use the DLL with matching TransmogEX scripts. Keep the regular DLL available to restore after the test. The [2.51 binary evidence](evidence/2.51-save-stream.md) records the verified method targets. Follow the [load-route matrix](testing.md#trace-save-load-routes) before considering recovery for a test build.

Build the [recovery test](testing.md#verify-save-specific-preset-recovery) in a separate directory so the diagnostic DLL stays available.

```powershell
cmake --preset windows-x64-ninja -B out/build/save-recovery-test -DTRANSMOGEX_SAVE_STREAM_PROBE=ON -DTRANSMOGEX_ENABLE_SAVE_RECOVERY=ON
cmake --build out/build/save-recovery-test --config Release --target TransmogEX transmogex_save_source_tests transmogex_preset_catalog_tests transmogex_interaction_camera_tests transmogex_location_tests
ctest --preset ninja-x64-release --test-dir out/build/save-recovery-test
```

Use `out/build/save-recovery-test/native/Release/TransmogEX.dll` with the matching TransmogEX scripts. Its startup log records `phase=probe recovery=1`.

When the fingerprint is unavailable, the loaded Equipment-EX catalog stays available and TransmogEX defers migration or mixed-catalog recovery. The adapter reads `sav.dat` and game saves still go through the normal save flow. The original catalog cache uses `red4ext/plugins/TransmogEX/cache/originals/<sha256>.txex`. Older timestamped backups remain readable for manual recovery and are never selected automatically.

## Refresh the graph

Graphify 0.9.118 is installed on the development machine. Run these commands from the repository root to refresh the local source graph and check the plugin entry point.

```powershell
graphify extract . --code-only
graphify cluster-only . --no-label
graphify explain Main
```

The repeatable offline graph indexes first-party code supported by Graphify's parsers. The Markdown guides hold source-backed compatibility findings. `.graphifyignore` excludes vendor sources, build output, and local tooling files. Keep external game sources outside the scan. JSON, the report, and the HTML view live in the ignored `graphify-out/` directory. Use `--force` with `graphify extract` for intentional graph shrinkage after removing code.

To verify redscript separately, point the compiler at a repository-local copy of the vanilla 2.51 cache and a source list containing the staged scripts and dependency declarations. Compile once with the required dependencies and once with the optional bathroom providers. Keep outputs under `out/`.
