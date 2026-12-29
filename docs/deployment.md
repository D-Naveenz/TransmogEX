# Deployment and releases

## Two-plugin probe deployment

Build and stage the Rust probe with the commands in the [development guide](development.md#cargo-workspace-and-uv-cli). For an agreed runtime test, close the game and pass the staged game-root directory and an unused rollback path to the uv CLI. The probe installer operates on the two mods' runtime paths. It requires the installed Equipment-EX overlays to match byte for byte and preserves edited NIF calibration and CET data.

```powershell
uv run --project tools --locked transmogex deploy-probe $stage $gameRoot --rollback out/rollback/rust-probe
uv run --project tools --locked transmogex restore-probe out/rollback/rust-probe $gameRoot
```

Use the restore command with the game closed to roll back the probe. The manifest records the previous version of each changed file and the digest installed by the probe. Restore checks those digests before applying the backup. Use the [runtime checks](testing.md#two-plugin-rust-probe) to compare the callbacks and verify the archive mounts.

## Create a local stage

Use the same game-root layout for local testing and release. The stage contains both archives under `archive/pc/mod/`, each DLL and its scripts under its own `red4ext/plugins/` directory, and a CET directory for each mod under `bin/x64/plugins/cyber_engine_tweaks/mods/`. The `r6/` directory contains both input XML files, the TransmogEX TweakXL prompt catalog, and the two mandatory Equipment-EX replacements. Install using the [Vortex or manual instructions](../README.md#install).

```powershell
uv run --project tools --locked transmogex build
$stage = uv run --project tools --locked transmogex stage
```

## Upgrade from an older layout

If Vortex managed the previous TransmogEX installation, replace that version. If the old PowerShell deployer or a manual copy placed loose files in the game, close Cyberpunk, save a copy of the TransmogEX preset backups, and remove the old TransmogEX plugin directory, CET mod directory, input XML, and any legacy `r6/scripts/TransmogEX/` folder. Reinstall Equipment-EX 1.3.3 before installing the new TransmogEX ZIP. Removing the old plugin directory clears superseded scripts under its `Scripts/Wardrobe/` folder that a copy-over upgrade would leave behind.

When upgrading from an earlier two-DLL probe, remove the superseded `TransmogEX/Scripts/Locations/ApartmentDevices.reds` under RED4ext and `TransmogEX/bathroom_camera.lua` under the CET mods directory. The Washroom ships both files in its own directories. Preserve CET settings, preset backups, and the edited NIF project. `deploy-probe` recognizes those two migrated paths and backs them up before replacement.

## Remove a manual install

Follow the save preparation in the [uninstall instructions](../README.md#uninstall), then close Cyberpunk and keep a copy of the preset backups. Remove the `TransmogEX` and `ImmersiveWashroom` directories from `red4ext/plugins/` and the CET mods directory. Remove both named archives from `archive/pc/mod/`, both named XML files from `r6/input/`, and the TransmogEX catalog from `r6/tweaks/TransmogEX/`. Reinstall Equipment-EX 1.3.3 to restore its original scripts.

## Capture and restore stock scripts for development

With stock Equipment-EX 1.3.3 deployed, run the checkout-only backup command with `$gameRoot` set to the development installation or a fixture.

```powershell
uv run --project tools --locked transmogex backup-stock $gameRoot
```

The command checks both originals against the stock hashes and creates `EquipmentEx.transmogex-stock.bak` and `EquipmentEx.Global.transmogex-stock.bak` beside them. It reuses matching backups and stops if a backup conflicts.

For a stock comparison, follow the [uninstall procedure](../README.md#uninstall). In Vortex, disable TransmogEX and redeploy. In a manual test setup, copy the verified backup files over their corresponding `.reds` files or reinstall stock Equipment-EX. After the comparison, install the staged build again using the same deployment method.

## Release pipeline

PRs into `development` or `master` run Debug and Release tests on Windows and build and stage both Rust DLLs. Set the full prerelease version in both `VERSION` and the Cargo workspace manifest in the version PR. The CLI verifies that the DLL metadata and package version come from the same workspace version.

After merging the version PR, open **Draft prerelease** in Actions, select `master` under **Run workflow**, and enter that PR number. The workflow checks the merged PR, builds and tests its merge commit, then creates a tag and a GitHub draft with the ZIP and SHA-256. Download the matching Release PDB from the separate symbols workflow artifact. Review the draft and move the appropriate changelog entries from Unreleased when publishing. [GitHub Actions runs](https://github.com/D-Naveenz/TransmogEX/actions)

The version job reads the merged commit, so `master` can require a PR for every change. The draft job uses GitHub’s built-in token to create the tag and draft release. Retry with the same PR number to reuse the merge commit and resume the draft. Run `uv run --project tools --locked transmogex package` after the Release build to create the ZIP locally.
