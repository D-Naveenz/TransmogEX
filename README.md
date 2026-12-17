# TransmogEX

TransmogEX (Transmog Extended) is a Cyberpunk 2077 mod for wardrobe editing and temporary outfit changes during showers and seated toilet interactions.

The first core feature suppresses V's built-in default underwear when **Nudity Censor** is off. It uses the game's setting and leaves custom garments and the original item records available. The [compatibility notes](docs/compatibility.md#default-underwear-removal) track in-game verification by view and mod.

## Install

The current build targets Cyberpunk 2077 2.51 (`3.0.88.65183`). The development baseline uses RED4ext 1.32.0, redscript 0.5.32, Codeware 1.22.1, and Equipment-EX 1.3.3. Equipment-EX is required for redscript compilation. Merge the package's `red4ext/`, `r6/`, and `bin/` folders into the game root. Wardrobe editing uses the pinned Equipment-EX 1.3.3 replacement in the repository. The uninstall menu, Lua preset API, and bathroom outfit changes use Cyber Engine Tweaks 1.39.2. The wardrobe shortcut uses `r6/input/TransmogEX.xml` and requires an input loader compatible with 2.51. [Input Loader 0.2.7](https://www.nexusmods.com/cyberpunk2077/mods/4575?tab=files)

TransmogEX's redscript files live in `red4ext/plugins/TransmogEX/Scripts/`. When upgrading from an older package, uninstall that package in your mod manager or remove the old `r6/scripts/TransmogEX/` copies before launching. If you installed the optional preset migration module, move it to `red4ext/plugins/TransmogEX/Scripts/Wardrobe/`.

## Wardrobe and bathroom settings

With the Equipment-EX compatibility build installed, TransmogEX migrates eligible presets automatically when loading a save. It verifies an original backup before making changes. The next successful game save records the catalog ID and schema, and the original backup stays under `red4ext/plugins/TransmogEX/cache/`.

Select a saved outfit and click **Edit Outfit** above the preset list or press **Z** (**Y** on Xbox, **Triangle** on PlayStation). Make changes in the clothing grid, then press the same shortcut to save or choose **Save** or **Close** when the split controls are available. During an edit, Esc or controller Back cancels the draft and keeps Wardrobe open. Reserved outfits have a yellow label. The **Nude** preset starts empty and can include any Equipment-EX clothing or accessories you want to keep during showers. On registration, TransmogEX replaces a regular **Nude** with its reserved outfit and discards the regular outfit's contents. The same replacement applies to presets registered by other mods.

The **TransmogEX** CET overlay shows **Preset: Nude** when the reserved outfit is available. If it reports **Preset unavailable**, TransmogEX skips the shower outfit change. The toilet controls default to legwear. These settings apply to supported apartment and scripted showers, Native Interactions Framework showers, Flushing Etiquette seated toilets, and The Immersive Way shower and toilet scenes including Lizzie's variants. Use the existing hygiene add-on for hygiene and relief. Disable Immersive Striptease's toilet clothing option and other shower outfit switching while testing these features.

Equipment-EX saves the outfits in the game save. If you remove TransmogEX, outfits such as `TXEX.NUDE` appear under their internal names as ordinary Equipment-EX outfits. See the [compatibility notes](docs/compatibility.md#wardrobe-and-bathroom-interactions) for verification status.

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
