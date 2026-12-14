# TransmogEX

TransmogEX (Transmog Extended) is a Cyberpunk 2077 mod with independent core features and planned Equipment-EX wardrobe extensions.

The first core feature suppresses V's built-in default underwear when **Nudity Censor** is off. It uses the game's setting and leaves custom garments and the original item records available. The [compatibility notes](docs/compatibility.md#default-underwear-removal) track in-game verification by view and mod.

## Install

The current build targets Cyberpunk 2077 2.50 (`3.0.88.46235`). The development baseline uses RED4ext 1.31.1, redscript 0.5.32, and Codeware 1.21.6. Install those dependencies and merge the package's `red4ext/` and `r6/` folders into the game root. Use a single underwear remover during testing. The core feature runs independently of Equipment-EX and CET.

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

The resulting DLL, REDscript modules, and license notices are staged under `out/stage/`. See the [development guide](docs/development.md) for Debug builds, script compilation, and runtime tests.

## Contributing

Read the [development guide](docs/development.md) and the [compatibility notes](docs/compatibility.md) before making changes to the plugin or script integrations.

Other REDscript mods can import the [TransmogEX player and diagnostics APIs](scripts/redscript/README.md) after declaring a TransmogEX dependency.

## Credits

TransmogEX builds on the Cyberpunk modding ecosystem, including RED4ext and psiberx's Equipment-EX and Codeware. [RED4ext](https://docs.red4ext.com/) · [Equipment-EX](https://github.com/psiberx/cp2077-equipment-ex) · [Codeware](https://github.com/psiberx/cp2077-codeware)

## License

[GNU General Public License v3.0](LICENSE.txt). The staged plugin includes the RED4ext.SDK license and third-party notices.
