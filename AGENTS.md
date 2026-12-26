# Working on TransmogEX

TransmogEX (Transmog Extended) is a Cyberpunk 2077 script mod that will extend Equipment-EX. The foundation ships a Windows x64 RED4ext bootstrap. Add gameplay behavior and cross-language APIs when a feature calls for them.

## Game installation

The local game root is `C:\Program Files (x86)\Steam\steamapps\common\Cyberpunk 2077`. You may read game files, installed mods, and logs at any time. You may edit, replace, or remove deployed TransmogEX files during requested work. Limit writes and removals to files you can confirm belong to TransmogEX. Add new TransmogEX deliverables for an agreed runtime test. The user launches and exits the game manually.

Keep development and staging inside this repository. Use the CMake presets and CTest before requesting an in-game check. Avoid running the redscript compiler against the installed game because that can modify its cache. Add engine-independent tests for new behavior where they can replace repeated manual tests.

## Architecture and dependencies

- Evaluate implementation layers in this order: Archive → ArchiveXL and TweakXL → RED4ext → redscript → CET. Use assets or tweaks when they safely cover the feature. Put standalone features and the shared TransmogEX framework in RED4ext when the engine interfaces support them. Prefer a small native implementation when it can remove a weak framework dependency. Use redscript and CET for integrations, compatibility, and UI that depend on those environments.
- `crates/transmogex/` and `crates/immersive-washroom/` build the Rust RED4ext plugins. `native/` contains the existing Windows SDK adapters and the CMake comparison build. Keep logic that can run outside the game independent of REDengine objects, and use the loader's logger for native startup diagnostics.
- `reds/TransmogEX/` and `reds/ImmersiveWashroom/` supply the scripts that are staged beside each DLL. `mod/` contains per-mod game mirrors, including the TransmogEX CET window and Equipment-EX replacements. Use Codeware through its documented scripting interfaces. Check availability at the relevant game or session lifecycle stage.
- Use the uv project in `tooling/` for Python work and Cargo for Rust dependencies. TransmogEX owns clothing, locations, and prompts. Immersive Washroom consumes those services and owns the washroom scenes and devices.
- `vendor/RED4ext.SDK` is the pinned Git submodule. Build it and the plugin in production C++23 mode and use the SDK's static CMake target. Statically link third-party C++ libraries and the MSVC runtime. When a package is needed, add a pinned vcpkg manifest with `x64-windows-static`. Keep vendor and reference mods out of the runtime package.

## Durable project records

- Use the [TransmogEX documentation skill](tooling/skills/transmogex-documentation/SKILL.md) when changing public APIs, save contracts, engine bindings, lifecycle behavior, or developer workflows. Update the skill when verified project work reveals reusable documentation guidance.
- Keep [README.md](README.md) for users and contributors. Use this file for durable agent instructions.
- Update [CHANGELOG.md](CHANGELOG.md) in the same change as user-visible features, fixes, or changes to compatibility, build requirements, or installation. Add entries under `Unreleased`. Move those entries to a dated version heading when that release is published.
- Update [the development guide](docs/development.md) when build commands, architecture, staged output, or the smoke-test procedure change.
- Update [compatibility notes](docs/compatibility.md) when you verify an installed version, upstream interface, lifecycle behavior, or runtime result. Record the source, version or commit where available, and verification status. Keep useful paths and small interface references, and avoid copying installed mod source or whole logs into the repository.
- Use the [documentation index](docs/README.md) to place architecture, deployment, tests, troubleshooting, and dated evidence. Preserve qualified names for save data and documented scripting APIs during source moves.

## Graphify

If `graphify-out/graph.json` exists, start repository architecture questions with `graphify query`, then verify the relevant source. Refresh the graph after structural changes using [the documented workflow](docs/development.md#refresh-the-graph). Keep generated output local and honor the repository's `.graphifyignore`.
