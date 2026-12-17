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
| Stage | A verified Release build in a fresh directory under `out/staging/`. The command returns the stage path. |
| Package | Debug and Release checks, followed by a verified ZIP and SHA-256 sidecar in `out/releases/`. |

Use -CMake with the full executable path if the Developer Shell has an older CMake on PATH. Supply -Lua with a Lua executable to require both Lua tests. Pass -Ninja to use the Ninja Multi-Config presets from the x64 MSVC environment. GitHub Actions builds Lua 5.4.8 from its checksum-verified source tarball. Use -ReleaseDirectory under `out/` for another package with the same version.

The existing `windows-x64` CMake preset and `x64-debug` and `x64-release` build and test presets remain available. The default CMake install prefix is `out/stage/`. CMake overlays files, so use the Stage command for a fresh install. The tests verify the x64 exports, native binding names, system DLL imports, and preset catalog and backup behavior. Debug uses embedded object debug information to avoid shared PDB writer errors. See [deployment](deployment.md) and [offline and runtime testing](testing.md).

## Refresh the graph

Graphify 0.9.118 is installed on the development machine. Run these commands from the repository root to refresh the local source graph and check the plugin entry point.

```powershell
graphify extract . --code-only
graphify cluster-only . --no-label
graphify explain Main
```

The repeatable offline graph indexes first-party code supported by Graphify's parsers. The Markdown guides hold source-backed compatibility findings. `.graphifyignore` excludes vendor sources, build output, and local tooling files. Keep external game sources outside the scan. JSON, the report, and the HTML view live in the ignored `graphify-out/` directory. Use `--force` with `graphify extract` for intentional graph shrinkage after removing code.
