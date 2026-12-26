# Deployment and releases

## Create a local stage

Use the same game-root layout for local testing and release. The stage contains the bathroom archive under `archive/pc/mod/`, the DLL and adjacent scripts under `red4ext/plugins/TransmogEX/`, and the CET adapter under `bin/`. The `r6/` directory contains the input XML, TweakXL prompt catalog, and mandatory Equipment-EX replacements. Install using the [Vortex or manual instructions](../README.md#install).

```powershell
$stage = ./scripts/Build.ps1 -Task Stage
```

## Upgrade from an older layout

If Vortex managed the previous TransmogEX installation, replace that version. If the old PowerShell deployer or a manual copy placed loose files in the game, close Cyberpunk, save a copy of the TransmogEX preset backups, and remove the old TransmogEX plugin directory, CET mod directory, input XML, and any legacy `r6/scripts/TransmogEX/` folder. Reinstall Equipment-EX 1.3.3 before installing the new TransmogEX ZIP. Removing the old plugin directory clears superseded scripts under its `Scripts/Wardrobe/` folder that a copy-over upgrade would leave behind.

## Capture and restore stock scripts for development

With stock Equipment-EX 1.3.3 deployed, run the checkout-only backup command with `$gameRoot` set to the development installation or a fixture.

```powershell
./scripts/Backup-EquipmentEx.ps1 -GameRoot $gameRoot
```

The command checks both originals against the stock hashes and creates `EquipmentEx.transmogex-stock.bak` and `EquipmentEx.Global.transmogex-stock.bak` beside them. It reuses matching backups and stops if a backup conflicts.

For a stock comparison, follow the [uninstall procedure](../README.md#uninstall). In Vortex, disable TransmogEX and redeploy. In a manual test setup, copy the verified backup files over their corresponding `.reds` files or reinstall stock Equipment-EX. After the comparison, install the staged build again using the same deployment method.

## Release pipeline

PRs into `development` or `master` run Debug and Release checks on Windows. A merge into `master` queues a separate prerelease workflow. The workflow commits the next alpha number to `VERSION` on `master` before packaging. CMake uses that version for the DLL metadata and package name.

After building and testing the recorded version commit, the workflow tags that commit and opens a GitHub draft with the ZIP and SHA-256. Download the matching Release PDB from the separate symbols workflow artifact. Review the draft and move the appropriate changelog entries from Unreleased when publishing. Set a new base version in a PR to start a new alpha series. Stable releases are handled by the maintainer from a commit with a stable version in `VERSION`. [GitHub Actions runs](https://github.com/D-Naveenz/TransmogEX/actions)

The version job needs permission to write to `master` and the draft job needs permission to create its tag and release. If branch rules reject the version commit, the job stops before packaging. To retry after correcting the failure, run **Draft prerelease** on `master` with the original merged PR number. This also works for the first merge that installs the workflow. A retry reuses the version commit and resumes the draft. Use `./scripts/Build.ps1 -Task Package` for a local package from the checked-out `VERSION`.
