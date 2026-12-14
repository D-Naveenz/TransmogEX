# TransmogEX

TransmogEX (Transmog Extended) is a Cyberpunk 2077 mod project that will extend Equipment-EX's wardrobe and outfit features. The current foundation provides a RED4ext plugin that logs its startup. Wardrobe features are planned for later releases.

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

The resulting DLL and license notices are staged under `out/stage/`. The current plugin targets Cyberpunk 2077 2.50 (`3.0.88.46235`) with RED4ext 1.31.1. See the [development guide](docs/development.md) for the Debug build and manual smoke test.

## Contributing

Read the [development guide](docs/development.md) and the [compatibility notes](docs/compatibility.md) before making changes to the plugin or script integrations.

## Credits

TransmogEX builds on the Cyberpunk modding ecosystem, including RED4ext and psiberx's Equipment-EX and Codeware. [RED4ext](https://docs.red4ext.com/) · [Equipment-EX](https://github.com/psiberx/cp2077-equipment-ex) · [Codeware](https://github.com/psiberx/cp2077-codeware)

## License

[GNU General Public License v3.0](LICENSE.txt). The staged plugin includes the RED4ext.SDK license and third-party notices.
