# Development guide

Install Visual Studio 2026 with the Desktop development with C++ workload, MSVC 14.52 or newer, the Windows SDK, Git, CMake 4.2 or newer, Ninja, and uv. Install Rust via rustup so it can select the 1.101.0 toolchain pinned by the repository. Start an x64 Developer PowerShell and run commands from the repository root. Choose the libclang DLL directory with `LIBCLANG_PATH` if bindgen cannot locate it. Libclang 22.1.8 was verified with the 14.52 headers. [Pinned Windows libclang package](https://www.nuget.org/packages/libclang.runtime.win-x64/22.1.8)

If bindgen reports an undeclared intrinsic such as `__builtin_ia32_sqrtss`, check the header path in the diagnostic. Bindgen can load the pinned libclang DLL and independently discover headers from another LLVM installation on `PATH`. The Windows action sets `$env:BINDGEN_EXTRA_CLANG_ARGS = '--target=x86_64-pc-windows-msvc -nobuiltininc'` so the Visual Studio developer shell supplies the intrinsic headers. Use the same setting in your shell to reproduce the CI build.

## Cargo workspace and uv CLI

The uv project lives in `tools/`. Its `transmogex` command loads `src.cli` from `tools/src/`, and uv installs the package into `tools/.venv/`.

```powershell
git submodule update --init --recursive vendor/red4ext-rs
uv sync --project tools --locked
uv run --project tools --locked transmogex check
uv run --project tools --locked transmogex build --profile release
uv run --project tools --locked transmogex stage
```

The workspace builds `TransmogEX.dll` and `ImmersiveWashroom.dll`. The stage merges `mod/TransmogEX/` and `mod/ImmersiveWashroom/`, copies each tree under `reds/` to the matching plugin's `Scripts/` directory, and puts both archives in `archive/pc/mod/`. Use `transmogex stage --framework-only` to stage the framework without Washroom for the dependency test. Standard builds include the checked 2.51 save-source observer for ordinary Wardrobe migration. Automatic mixed-catalog recovery remains opt-in through the Cargo feature.

`transmogex package` builds the ZIP from a fresh Release stage with its SHA-256 sidecar. Update `VERSION` and the Cargo workspace version together when preparing a version PR. Keep the matching Release PDBs from the Cargo output directory alongside the test artifacts.

## Test runner and bindings

Cargo builds both first-party DLLs from Rust. MSVC, CMake, and libclang build and bind the C++ SDK inside the `red4ext-rs` dependency. A recursive submodule checkout supplies the fork's Rust bindings and the pinned 2.51 SDK. CI uses the same submodule revisions.

The CMake preset runs the same workspace checks through CTest without building a separate plugin.

```powershell
cmake --preset workspace-checks
ctest --preset workspace-checks
```

Use `transmogex check --lua <lua.exe>` to include the CET fixtures. Both Release PDBs remain outside the game package.

## Archive authoring

Open `assets/TransmogEX_Bathroom/TransmogEX_Bathroom.cpmodproj` in WolvenKit 10.0.0-beta.1. The editable CR2W JSON is under `source/raw`. Save Blender projects and any other authored inputs inside the WolvenKit project. WolvenKit's `source/archive` contains intermediate resources. The builder produces the release archive from the editable JSON, and all files under `out/` can be regenerated.

```powershell
uv run --project tools --locked transmogex assets build --output out/washroom-assets
```

Extract [WolvenKit Console 10.0.0-beta.1](https://github.com/WolvenKit/WolvenKit/releases/tag/10.0.0-beta.1) into `tools/bin/WolvenKit.Console-10.0.0-beta.1`. It requires the .NET 10 runtime. Use `--wolvenkit` to choose another installation. Stage and package cook both archives and install them under `archive/pc/mod/`. CI downloads the same verified tool. The release build consumes project files using the pinned Console and can run without the game.

The framework archive packs the PNGs in `assets/icons/` into a tintable texture and Ink atlas. Pillow crops transparent margins, resamples the alpha masks, and centers white glyphs on padded tiles. Use lowercase hyphenated filenames to name atlas parts. Preview the raw atlas and textures with `uv run --project tools --locked transmogex atlas assets/icons out/icon-preview`. The generator makes 2160p, 1080p, and 720p textures with 64, 32, and 22 pixel tiles. [Atlas layout reference](https://github.com/DoctorPresto/Cyberpunk-Helper-Scripts/blob/main/generate_inkatlas.py)

Use the `extract` subcommand with an explicit game or mod archive and a depot wildcard. It writes reference resources and JSON into the project's ignored `reference/` directory. To include an edited resource in the mod, give it a TransmogEX depot path, update its dependencies, and save its CR2W JSON under `source/raw`.

## Choosing an implementation layer

Evaluate Archive → ArchiveXL and TweakXL → RED4ext → redscript → CET for each feature. Use archive resources for asset behavior and ArchiveXL or TweakXL for safe extensions and database edits. Put standalone features and shared TransmogEX logic in RED4ext where the engine exposes suitable interfaces. Evaluate replacing a weak framework dependency with a small native implementation. Use redscript and CET for features that depend on another mod's APIs, compatibility hooks, or UI.

Record the engine or framework interface that drives the choice in [compatibility notes](compatibility.md) when it affects support. A feature can span layers. For example, a workspot can define a pose while native code tracks interaction state and a script adapter calls a documented clothing API.

## Debug and Release

The Windows target links the static CRT. Release uses thin LTO and keeps a filename-relative PDB for each DLL. For game debugging, start Cyberpunk manually and attach Visual Studio or the VS Code Windows debugger. Load the PDB that came from the exact deployed build.

## Save identity and preset recovery

```powershell
uv run --project tools --locked transmogex build --profile release --probe
```

The probe logs save fingerprints with recovery disabled. For the separately authorized recovery test build, set a distinct Cargo target directory and enable the recovery feature.

```powershell
cargo build --locked --workspace --release --target x86_64-pc-windows-msvc --target-dir out/recovery-test --features transmogex/save-recovery
```

Use the [2.51 binary evidence](evidence/2.51-save-stream.md) and the [load-route matrix](testing.md#trace-save-load-routes) to verify the runtime before exercising recovery.

When the fingerprint is unavailable, the loaded Equipment-EX catalog stays available and TransmogEX defers migration or mixed-catalog recovery. The adapter reads `sav.dat` and game saves still go through the normal save flow. The original catalog cache uses `red4ext/plugins/TransmogEX/cache/originals/<sha256>.txex`. Older timestamped backups remain readable for manual recovery and are never selected automatically.

## Native lifecycle probe

Build the internal observer into a disposable framework stage on the supported Steam 2.51 executable.

```powershell
cargo build --locked -p transmogex --release --target x86_64-pc-windows-msvc --target-dir out/native-session-probe --features native-session-probe
uv run --project tools --locked transmogex stage --framework-only --binaries out/native-session-probe/x86_64-pc-windows-msvc/release --stage-dir out/native-session-stage
```

Follow the [lifecycle smoke test](testing.md#native-session-observer) and retain deployment rollback data. Standard release builds leave the observer off.

## Refresh the graph

Graphify 0.9.118 is installed on the development machine. Run these commands from the repository root to refresh the local source graph and check the plugin entry point.

```powershell
graphify extract . --code-only
graphify cluster-only . --no-label
graphify explain Main
```

The repeatable offline graph indexes first-party code supported by Graphify's parsers. The Markdown guides hold source-backed compatibility findings. `.graphifyignore` excludes vendor sources, build output, and local tooling files. Keep external game sources outside the scan. JSON, the report, and the HTML view live in the ignored `graphify-out/` directory. Use `--force` with `graphify extract` for intentional graph shrinkage after removing code.

To verify redscript separately, point the compiler at a repository-local copy of the vanilla 2.51 cache and a source list containing the staged scripts and dependency declarations. Compile once with the required dependencies and once with the optional bathroom providers. Keep outputs under `out/`.
