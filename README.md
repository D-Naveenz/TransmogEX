# TransmogEX

TransmogEX (Transmog Extended) is a Cyberpunk 2077 mod for wardrobe editing and temporary outfit changes during showers and seated toilet interactions.

The first core feature suppresses V's built-in default underwear when **Nudity Censor** is off. It uses the game's setting and leaves custom garments and the original item records available. The [compatibility notes](docs/compatibility.md#default-underwear-removal) track in-game verification by view and mod.

## Install

**TransmogEX 0.2.0-alpha.1** targets Cyberpunk 2077 2.51 (`3.0.88.65183`). Install Equipment-EX 1.3.3 and its dependencies, RED4ext 1.32.1, redscript 0.5.32, Codeware 1.22.1, Cyber Engine Tweaks 1.39.2, and an Input Loader build for 2.51. These are the versions used for verification. [Input Loader 0.2.7](https://www.nexusmods.com/cyberpunk2077/mods/4575?tab=files)

1. Quit Cyberpunk 2077 and extract the ZIP outside the game folder.
2. If upgrading from an old TransmogEX package, remove its loose `r6/scripts/TransmogEX/` scripts. If using a previous development compatibility patch, restore both original Equipment-EX scripts before running the packaged installer.
3. Run this command in PowerShell 7 from the extracted folder.

```powershell
./compatibility/EquipmentEx/Deploy-EquipmentExCompatibility.ps1 -GameRoot 'C:/Program Files (x86)/Steam/steamapps/common/Cyberpunk 2077'
```

Use your own game path if it differs. The installer verifies both Equipment-EX 1.3.3 scripts and backs them up before replacement. Keep the backup under `red4ext/transmogex-backups/equipment-ex-deployments/`. If your mod manager later restores the original Equipment-EX scripts, run the TransmogEX installer again.

## Wardrobe and bathroom settings

With the Equipment-EX compatibility build installed, TransmogEX migrates eligible presets automatically when loading a save. It verifies an original backup before making changes. The next successful game save records the catalog ID and schema, and the original backup stays under `red4ext/plugins/TransmogEX/cache/`.

Select a saved outfit and click **Edit Outfit** above the preset list or press **Z** (**Y** on Xbox, **Triangle** on PlayStation). Make changes in the clothing grid, then press the same shortcut to save or choose **Save** or **Close** when the split controls are available. During an edit, Esc or controller Back cancels the draft and keeps Wardrobe open. Reserved outfits have a yellow label. The **Nude** preset starts empty and can include any Equipment-EX clothing or accessories you want to keep during showers. A regular **Nude** outfit and the reserved **Nude** preset can coexist.

The **TransmogEX** CET overlay shows **Preset: Nude** when the reserved outfit is available. If it reports **Preset unavailable**, TransmogEX skips the shower outfit change. The toilet controls default to legwear. These settings apply to supported apartment and scripted showers, Native Interactions Framework showers, Flushing Etiquette seated toilets, and The Immersive Way shower and toilet scenes including Lizzie's variants. Use the existing hygiene add-on for hygiene and relief. Disable Immersive Striptease's toilet clothing option and other shower outfit switching while testing these features.

## Uninstall

Close Wardrobe, open the TransmogEX CET overlay, and choose **Prepare for Uninstall**. Make a manual save and wait for **Ready to remove**. Prepare each save you want to keep playing that still has reserved presets.

Exit the game, then run the installer command again with `-StockTest` to restore both original Equipment-EX scripts and disable TransmogEX. Remove TransmogEX and any mods that require it before continuing from the prepared save. Keep the preset and script backups separately if you delete the TransmogEX plugin folder.

See the [changelog](CHANGELOG.md) for project changes.

## Build

Use Visual Studio 2026 with the Desktop development with C++ workload, MSVC 14.52 or later for C++23, and CMake 4.2 or later. Run these commands from the repository root in a Developer PowerShell for Visual Studio.

```powershell
git submodule update --init --recursive
cmake --preset windows-x64
cmake --build --preset x64-release
ctest --preset x64-release
cmake --install out/build/windows-x64 --config Release
```

The resulting DLL, REDscript modules, CET adapter, and license notices are staged under `out/stage/`. See the [development guide](docs/development.md) for Debug builds, script compilation, and runtime tests.

## Contributing

Read the [development guide](docs/development.md) and the [compatibility notes](docs/compatibility.md) before making changes to the plugin or script integrations.

Other mods can register reserved outfits and apply temporary interaction clothing through the [TransmogEX APIs](scripts/redscript/README.md).

## Credits

TransmogEX builds on the Cyberpunk modding ecosystem, including RED4ext and psiberx's Equipment-EX and Codeware. [RED4ext](https://docs.red4ext.com/) · [Equipment-EX](https://github.com/psiberx/cp2077-equipment-ex) · [Codeware](https://github.com/psiberx/cp2077-codeware)

Immersive Striptease by pruneface78 is the reference for toilet clothing behavior and garment checkboxes. Its companion hygiene add-on integrates The Immersive Way with Flushing Etiquette. [Immersive Striptease](https://www.nexusmods.com/cyberpunk2077/mods/39268) · [Make Immersive Showers Hygienic (Again)](https://www.nexusmods.com/cyberpunk2077/mods/39263)

## License

[GNU General Public License v3.0](LICENSE.txt). The staged plugin includes the RED4ext.SDK license and third-party notices.
