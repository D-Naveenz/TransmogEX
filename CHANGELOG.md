# Changelog

This file tracks changes that affect players, mod integrators, and people building TransmogEX.

## Unreleased

### Added

- Windows x64 RED4ext plugin foundation for Cyberpunk 2077 2.50 (`3.0.88.46235`) and RED4ext 1.31.1. The plugin reports successful initialization through the RED4ext logger.
- Debug and Release build presets, offline DLL checks, and a locally staged Release package with license notices.
- Core default underwear suppression for V, controlled by the game's Nudity Censor setting. Smoke-tested in Photo Mode and Immersive Way's shower with a custom outfit also checked in the Equipment-EX wardrobe.
- Reusable REDscript player and diagnostics modules. The core package stages these modules and uses redscript and Codeware.
- Optional Equipment-EX outfit-service detection through the native compatibility module, reported once per gameplay session at readiness.

### Changed

- The native plugin and pinned RED4ext.SDK now build in production C++23 mode. Building from source requires MSVC 14.52 or later.
