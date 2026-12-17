# Deployment and releases

## Local deployment

Create a fresh Release stage. With Cyberpunk closed, deploy to an explicitly selected game root. Set `$gameRoot` to the agreed installation or a repository-local fixture.

```powershell
$stage = ./scripts/Build.ps1 -Task Stage
./compatibility/EquipmentEx/Deploy-EquipmentExCompatibility.ps1 -GameRoot $gameRoot -StageRoot $stage
```

The stage mirrors the game root. The DLL, scripts and notices go under `red4ext/plugins/TransmogEX/`, the Lua adapter goes under CET's `mods/TransmogEX/`, and input goes in `r6/input/TransmogEX.xml`. The packaged installer uses the ZIP's `game/` directory. The checkout installer also accepts the default CMake stage at `out/stage/`.

The installer checks both Equipment-EX 1.3.3 scripts and verifies the original backups before replacement. Checkout backups live under `out/equipment-ex-deployments/`. Packaged backups live under `red4ext/transmogex-backups/equipment-ex-deployments/` in the game root. If upgrading the older trial patch without a recorded stock backup, supply untouched Equipment-EX 1.3.3 with `-OriginalScript`.

The installer archives the recognized alpha.1 files from their retired script paths with the rest of the previous deployment. If a retired file was locally modified, move the reviewed copy outside the scanned directories before retrying. For packages that predate DLL-registered scripts, archive the legacy `r6/scripts/TransmogEX/` directory before deploying. The runtime cache and save data remain available to the upgraded plugin.

## Stock restoration

Follow the [uninstall procedure](../README.md#uninstall) for saves you want to keep. With the game closed, invoke the same installer with `-StockTest`. It restores verified stock Equipment-EX scripts and archives the TransmogEX entry points. For development, redeploy without that switch after closing the game.

## Release pipeline

PRs into `development` or `master` run Debug and Release checks on Windows. A merge into `master` queues a separate prerelease workflow. The workflow commits the next alpha number to [VERSION](../VERSION) on `master` before packaging. The release includes everything merged before that version commit. CMake uses the same file for the DLL metadata and package name.

After building and testing the recorded version commit, the workflow tags that commit and opens a GitHub draft with the ZIP and SHA-256. Download the matching Release PDB from the separate symbols workflow artifact. Review the draft and move the appropriate changelog entries from Unreleased when publishing. Set a new base version in a PR to start a new alpha series. Stable releases are handled by the maintainer from a commit with a stable version in `VERSION`. [GitHub Actions runs](https://github.com/D-Naveenz/TransmogEX/actions)

The version job needs permission to write to `master` and the draft job needs permission to create its tag and release. If branch rules reject the version commit, the job stops before packaging. To retry after correcting the failure, run **Draft prerelease** on `master` with the original merged PR number. This also works for the first merge that installs the workflow. A retry reuses the version commit and resumes the draft. Use `./scripts/Build.ps1 -Task Package` for a local package from the checked-out `VERSION`.
