# Development guide

Install the Visual Studio 2026 or newer Desktop development with C++ workload, MSVC 14.52 or newer, the Windows SDK, Git, CMake 4.2 or newer, and PowerShell 7. Start an x64 Developer PowerShell for Visual Studio and run these commands from the repository root.

```powershell
git submodule update --init --recursive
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

The bathroom archive contains TransmogEX’s workspot marker, two workspot graphs with references to stock bench animations, and a camera entity. CMake stages the checked-in archive. Rebuild it from its source with Python and WolvenKit Console 9.1.1 after changing the assets.

```powershell
python assets/bathroom/build.py tools/WolvenKit.Console-9.1.1/WolvenKit.CLI.exe out/bathroom-assets assets/bathroom
```

## Debug and Release

Debug uses the static debug CRT, unoptimized code, and a PDB. Release uses the static release CRT, MSVC link-time optimization, and linker folding and removal of unused code. The Release PDB stays outside the game ZIP. To compare size with IPO disabled, configure a separate build directory with `-DTRANSMOGEX_RELEASE_IPO=OFF`.

Build with `./scripts/Build.ps1 -Task Check -Ninja` before using **Debug preset catalog tests (Ninja)** in VS Code with the C/C++ extension. For game debugging, start Cyberpunk manually and choose **Attach to Cyberpunk 2077**. Select its running process and point the debugger to the PDB from the exact build deployed to the game.

## Refresh the graph

Graphify 0.9.118 is installed on the development machine. Run these commands from the repository root to refresh the local source graph and check the plugin entry point.

```powershell
graphify extract . --code-only
graphify cluster-only . --no-label
graphify explain Main
```

The repeatable offline graph indexes first-party code supported by Graphify's parsers. The Markdown guides hold source-backed compatibility findings. `.graphifyignore` excludes vendor sources, build output, and local tooling files. Keep external game sources outside the scan. JSON, the report, and the HTML view live in the ignored `graphify-out/` directory. Use `--force` with `graphify extract` for intentional graph shrinkage after removing code.

To verify redscript separately, point the compiler at a repository-local copy of the vanilla 2.51 cache and a source list containing the staged scripts and dependency declarations. Compile once with the required dependencies and once with the optional bathroom providers. Keep outputs under `out/`.
