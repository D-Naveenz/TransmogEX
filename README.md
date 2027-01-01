# TransmogEX

TransmogEX (Transmog Extended) extends Equipment-EX with wardrobe editing, temporary outfit rules, and APIs for apartment locations and HUD prompts. The same ZIP includes **Immersive Washroom**, which uses TransmogEX for apartment showers, seated toilets, and towel racks.

The first core feature suppresses V's built-in default underwear when **Nudity Censor** is off. It uses the game's setting and leaves custom garments and the original item records available. The [compatibility notes](https://github.com/D-Naveenz/TransmogEX/blob/master/docs/compatibility.md#default-underwear-removal) track in-game verification by view and mod.

## Install

**TransmogEX** targets Cyberpunk 2077 2.51 (`3.0.88.65183`). Install Equipment-EX 1.3.3 and its dependencies, RED4ext 1.32.1, redscript 0.5.32, Codeware 1.22.1, Cyber Engine Tweaks 1.39.2, and an Input Loader build for 2.51. Third-party YAML prompt catalogs use TweakXL. [Input Loader 0.2.7](https://www.nexusmods.com/cyberpunk2077/mods/4575?tab=files)

Install the bundle alongside stock Equipment-EX 1.3.3. Close Cyberpunk 2077 before installing or upgrading.

- **Vortex** Install the ZIP and deploy with Equipment-EX enabled.
- **Manual** Extract the ZIP and copy its `archive/`, `bin/`, `r6/`, and `red4ext/` folders into the game root. [Cyberpunk manual installation](https://wiki.redmodding.org/cyberpunk-2077-modding/for-mod-users/users-modding-cyberpunk-2077)

If upgrading a build installed with the old PowerShell deployer or by hand, save a copy of your preset backups, then remove the old TransmogEX plugin directory, CET mod directory, input XML, and any legacy `r6/scripts/TransmogEX/` folder. Reinstall Equipment-EX 1.3.3 before installing the ZIP. [Upgrade instructions](https://github.com/D-Naveenz/TransmogEX/blob/master/docs/deployment.md#upgrade-from-an-older-layout)

## Wardrobe and bathroom settings

TransmogEX imports eligible Equipment-EX presets into its own save catalog when loading a save. It verifies an original-catalog backup before importing an existing save. The next successful game save records the catalog ID and schema, and the backup stays under `red4ext/plugins/TransmogEX/cache/`.

Choose **Create Outfit** to save and select the current appearance. Selecting a writable outfit changes the same button to **Edit Outfit**. Clicking a checked outfit keeps it selected. Choose **No Outfit** to turn off the override. With overrides active, the default appearance comes from the yellow **Nude** outfit. To edit, click **Edit Outfit** or press **Z** (**Y** on Xbox, **Triangle** on PlayStation). Both **Save** and **Cancel** appear when editing starts. Changing clothes in the grid enables **Save** and its shortcut. Undoing all changes disables both again. **Cancel** or Back restores your previous appearance.

The built-in **Nude** outfit starts empty. Select the yellow row and choose **Edit Outfit** to keep Equipment-EX items such as hair, piercings, custom rigs, body parts or accessories. **Take off clothes** and the default shower use these saved items. The built-in name and reservation are protected. An outfit with unavailable clothing applies the pieces that are installed and preserves the saved parts.

Open **Features** in the TransmogEX CET window to choose a shower preset and toggle which clothing V hides while seated. Showers default to **Nude** and keep the resulting appearance. Toilets default to hiding legwear and restoring the previous appearance. Wardrobe lets you edit yellow outfits and delete ordinary outfits. Delete your managed presets under **Presets** in CET. Built-in and mod-owned reservations are protected from deletion. **Edit** opens the draft the next time V uses a physical wardrobe. **Display in physical wardrobes** adds a direct outfit choice at apartment wardrobes and towel racks. Open **Settings** to change the game's nudity censorship setting. Underwear Removal follows the change on the next save load or new game.

**Hide wardrobe in the inventory window** is off by default. Open Inventory again after changing it to refresh the Equipment-EX shortcuts.

At an apartment toilet, choose **Use toilet**, then **Get up** or press **Back**. For a shower, choose **Take Shower**, then **Leave Shower** to finish and receive Refreshed. The **Keep outfit** settings control whether V restores the prior outfit on exit. The towel rack can restore an outfit that was kept. Immersive Washroom requests a camera lease from Immersive Third Person when its compatibility API is available.

### Optional bathroom calibration

Native Interactions Framework 1.1.5 can edit bathroom anchors for all five apartments. In the CET mods directory, copy `TransmogEX/nif/transmogex_calibration.lua` to `nativeInteractions/modules/classes/interactions/`. Copy `TransmogEX/nif/TransmogEX.json` to `nativeInteractions/projects/` for the initial setup. Keep the edited JSON when updating TransmogEX.

In the NIF editor, use **Icon Position** to adjust a freestanding prompt and **Workspot Position** and **Workspot Orientation** to adjust the animation. At H10 and Japantown, the **Toilet** menu also offers the game’s original **Flush** action. TransmogEX ships default placement for games without NIF.

## Uninstall

Close Wardrobe, open **Settings** in the TransmogEX CET window, and choose **Prepare for Uninstall**. Make a manual save and wait for **Ready to remove**. Prepare each save you want to keep playing that still has reserved presets.

Exit the game and disable any mods that require TransmogEX. Preparation exports user outfits to Equipment-EX. A changed outfit whose original still exists is exported with a TransmogEX suffix. In Vortex, disable the bundle and redeploy with Equipment-EX enabled. For manual removal, keep a copy of the preset backups and remove the files listed in the deployment guide. Continue from the prepared save. [Deployment guide](docs/deployment.md)

See the [changelog](CHANGELOG.md) for project changes.

## Build

Install Rust through rustup, uv, libclang, CMake 4.2 or newer, Ninja, and Visual Studio 2026 or newer with MSVC 14.52 or newer and the Windows SDK. Run these commands from the repository root in an x64 Developer PowerShell for Visual Studio.

```powershell
git submodule update --init --recursive vendor/red4ext-rs
uv sync --project tools --locked
uv run --project tools --locked transmogex check
uv run --project tools --locked transmogex build
$stage = uv run --project tools --locked transmogex stage
```

The stage command prints the path to a fresh game-layout directory. See the [development guide](https://github.com/D-Naveenz/TransmogEX/blob/master/docs/development.md) and the [deployment and release guide](https://github.com/D-Naveenz/TransmogEX/blob/master/docs/deployment.md).

## Contributing

Start at the [documentation index](https://github.com/D-Naveenz/TransmogEX/blob/master/docs/README.md) for architecture, compatibility, testing, and release procedures.

Other mods can look up apartment locations, register custom runtime locations and reserved outfits, and request interaction clothing changes. [TransmogEX APIs](docs/scripting-api.md)

## Credits

TransmogEX builds on the Cyberpunk modding ecosystem, including RED4ext and psiberx's Equipment-EX and Codeware. [RED4ext](https://docs.red4ext.com/) · [Equipment-EX](https://github.com/psiberx/cp2077-equipment-ex) · [Codeware](https://github.com/psiberx/cp2077-codeware)

Immersive Striptease by pruneface78 is the reference for toilet clothing behavior and garment checkboxes. Its companion hygiene add-on integrates The Immersive Way with Flushing Etiquette. [Immersive Striptease](https://www.nexusmods.com/cyberpunk2077/mods/39268) · [Make Immersive Showers Hygienic (Again)](https://www.nexusmods.com/cyberpunk2077/mods/39263)

## License

[GNU General Public License v3.0](LICENSE.txt). The staged plugin includes the RED4ext.SDK license and third-party notices.
