# Changelog

This file tracks changes that affect players, mod integrators, and people building TransmogEX.

## Unreleased

### Changed

- Handle Esc and controller Back in both Equipment-EX Wardrobe hosts so cancelling a draft stays in Wardrobe.

- Let the pinned Equipment-EX controller hand the Wardrobe preset panel directly to TransmogEX redscript. The panel owns draft input, selection, row state, and the split controls, with the stock action row available as a fallback. Reserved presets keep their yellow labels.
- Show **Ready to remove** after the game's Save Game menu confirms a manual save of the prepared outfit catalog.
- Add **Prepare for Uninstall** to the CET overlay for migrated saves. Preparation verifies a backup, preserves ordinary outfits, removes reserved outfits, and pauses TransmogEX preset registration for the prepared save.
- Migrate compatible Equipment-EX saves automatically after verifying a backup. Each newly migrated save carries a TransmogEX catalog ID and schema version. The backup records that ID and the source save versions.
- Log preset catalog sessions, migration decisions, backups, and transaction outcomes in the TransmogEX RED4ext log. Save restores report the game and save-format versions supplied by the engine.
- On migrated saves, use TransmogEX's saved catalog to initialize Equipment-EX. If the catalogs differ, verify a backup before replacing Equipment-EX's outfit list.
- Track the Equipment-EX compatibility replacement in the repository. The deploy command verifies and backs up the original 1.3.3 script before installing the replacement.
- The optional Equipment-EX 1.3.3 bridge now saves a TransmogEX copy of migrated outfit IDs, timestamps, items, and slots and refreshes it when an outfit is saved, copied, or deleted.
- On migrated saves, new reserved outfits use the mod ID and display name for their identity. Existing integrations can still use the old preset key, and a mod ID keeps the same owner credential across its presets.
- Bundle redscript sources beside `TransmogEX.dll` and register them through RED4ext. When upgrading from the old layout, uninstall the previous package or remove its `r6/scripts/TransmogEX/` copies before launching.

### Fixed

- Mount Wardrobe's split draft controls outside virtual row redraws and keep stock Save Outfit usable until the game attaches both buttons.
- Use the stock action row to save an outfit draft if the two-button bar cannot mount. The Edit, Save, and Cancel Editing shortcuts still work in that session.
- Defer mounting the wardrobe's split controls until a draft opens and compare the panel's parent using the same widget reference type.
- Keep the wardrobe's draft controls mounted when cancelling and reopening a draft on the same preset.
- Avoid re-equipping the selected outfit when starting a draft. Cancelling an unchanged draft now leaves its equipment in place.
- Hide the stock outfit row behind **Save / Close** and let the Edit shortcut reopen the same preset immediately after clicking **Close**.
- Keep **Save / Close** hidden until an outfit draft starts, and route **Edit** and **Save** shortcuts without passing an empty name through CET.
- Restore **Edit Outfit**, its hint, and reserved preset labels when Equipment-EX draws or refreshes its virtual list.
- Keep the edited preset checked while you change clothing. Preset rows stay locked until you save or cancel, and reserved rows have space for a lock icon beside their label.
- Switch the wardrobe shortcut and its hint from **Edit** to **Save** during an outfit draft, then restore **Edit** after saving or cancelling.
- Handle wardrobe header clicks through ink pointer events and apply them after input dispatch to avoid the native custom-callback crash.
- Add a dedicated Input Loader action for Equipment-EX's Edit hint and shortcut. Render managed labels and lock icons after Equipment-EX finishes drawing each row.
- Keep Equipment-EX wardrobe labels visible if a decoration hook fails, and convert controller handles to variants inside redscript.
- Add **Edit**, **Save**, and **Cancel** buttons to the Equipment-EX wardrobe header. The shortcut uses the same edit flow, and cancelling or closing restores the pre-edit appearance.
- Use stable Equipment-EX outfit IDs when checking write protection, capture wardrobe controls after setup, and show readable reservation and shower status labels.
- Release the CET shower choice listener through redscript when leaving a session.

### Added

- Preserve existing TransmogEX preset IDs as aliases when migrating Equipment-EX 1.3.3 presets.

- Windows x64 RED4ext plugin foundation for Cyberpunk 2077 2.50 (`3.0.88.46235`) and RED4ext 1.31.1. The plugin reports successful initialization through the RED4ext logger.
- Debug and Release build presets, offline DLL checks, and a locally staged Release package with license notices.
- Core default underwear suppression for V, controlled by the game's Nudity Censor setting. Smoke-tested in Photo Mode and Immersive Way's shower with a custom outfit also checked in the Equipment-EX wardrobe.
- Reusable REDscript player and diagnostics modules. The core package stages these modules and uses redscript and Codeware.
- Equipment-EX wardrobe editing and reserved outfits, starting with the editable **Nude** shower preset. Equipment-EX retains the outfits if TransmogEX is removed.
- Temporary shower and seated toilet clothing with a CET settings panel and configurable toilet slot groups.
- Versioned APIs for other mods to register and update their reserved outfits and manage temporary interaction clothing.

### Changed

- Put **Edit Outfit** and the draft's **Save** and **Close** controls in Equipment-EX’s **Save Outfit** row. During editing, Back cancels the draft and keeps Wardrobe open.
- Target Cyberpunk 2077 2.51 with RED4ext 1.32.0. REDscript diagnostics now use Codeware's TransmogEX mod log.
- Require Equipment-EX at redscript compile time. Shower clothing uses the reserved **Nude** preset and skips the clothing change if the preset is unavailable.
- Reserved preset registration now replaces a regular outfit with the same display label once per save and managed preset. The regular outfit's contents are discarded.

- The native plugin and pinned RED4ext.SDK now build in production C++23 mode. Building from source requires MSVC 14.52 or later.
