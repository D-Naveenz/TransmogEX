# Changelog

This file tracks changes that affect players, mod integrators, and people building TransmogEX.

## Unreleased

### Fixed

- Add a dedicated Input Loader action for Equipment-EX's Edit hint and shortcut. Render managed labels and lock icons after Equipment-EX finishes drawing each row.
- Keep Equipment-EX wardrobe labels visible if a decoration hook fails, and convert controller handles to variants inside redscript.
- Restore the Equipment-EX edit controls through the live list data source. Display every reserved preset by its registered label with a yellow tint and lock icon.
- Use stable Equipment-EX outfit IDs when checking write protection, capture wardrobe controls after setup, and show readable reservation and shower status labels.
- Release the CET shower choice listener through redscript when leaving a session.

### Added

- Windows x64 RED4ext plugin foundation for Cyberpunk 2077 2.50 (`3.0.88.46235`) and RED4ext 1.31.1. The plugin reports successful initialization through the RED4ext logger.
- Debug and Release build presets, offline DLL checks, and a locally staged Release package with license notices.
- Core default underwear suppression for V, controlled by the game's Nudity Censor setting. Smoke-tested in Photo Mode and Immersive Way's shower with a custom outfit also checked in the Equipment-EX wardrobe.
- Reusable REDscript player and diagnostics modules. The core package stages these modules and uses redscript and Codeware.
- Optional Equipment-EX outfit-service detection through the native compatibility module, reported once per gameplay session at readiness.
- Equipment-EX wardrobe editing and reserved outfits, starting with the editable **Nude** shower preset. Equipment-EX retains the outfits if TransmogEX is removed.
- Temporary shower and seated toilet clothing with a CET settings panel, Equipment-EX preset support, and manual slot groups.
- Versioned APIs for other mods to register and update their reserved outfits and manage temporary interaction clothing.

### Changed

- Reserved preset registration now replaces a regular outfit with the same display label once per save and managed preset. The regular outfit's contents are discarded.

- The native plugin and pinned RED4ext.SDK now build in production C++23 mode. Building from source requires MSVC 14.52 or later.
