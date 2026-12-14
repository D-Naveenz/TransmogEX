# Changelog

This file tracks changes that affect players, mod integrators, and people building TransmogEX.

## Unreleased

### Added

- Windows x64 RED4ext plugin foundation for Cyberpunk 2077 2.50 (`3.0.88.46235`) and RED4ext 1.31.1. The plugin reports successful initialization through the RED4ext logger.
- Debug and Release build presets, offline DLL checks, and a locally staged Release package with license notices.

### Changed

- The native plugin and pinned RED4ext.SDK now build in production C++23 mode. Building from source requires MSVC 14.52 or later.
