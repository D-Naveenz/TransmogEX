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

The build workflow runs on Windows with the same commands as `Build.ps1`. Download the `transmogex-windows-x64` workflow artifact for the versioned ZIP and checksum. For local packaging, use `./scripts/Build.ps1 -Task Package`. [GitHub Actions runs](https://github.com/D-Naveenz/TransmogEX/actions)

Set the project version in CMake and set `TRANSMOGEX_ALPHA_NUMBER` to a positive prerelease number or zero for stable. Move the appropriate changelog entries from Unreleased to the dated release heading. Push a new tag matching the generated version exactly, such as `1.0.0-alpha.1` or `1.0.0`. After verification the workflow checks the ZIP checksum and creates a draft. Review the draft assets and notes and publish it through GitHub when ready. If a retry encounters an existing draft, review that draft and its assets before publishing.
