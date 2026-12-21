# Changelog

This file tracks changes that affect players, mod integrators, and people building TransmogEX.

## Unreleased

- Move the H10 seated pose 8 cm forward and 5 cm left. Turn V outward while standing before playing the straight sit, and use a player stand-up clip with minimal sideways motion.

- Play the turn-and-sit clip from the standing approach and use a centered stand-up clip. Blend the final step when V still needs clearance from the bowl.

- Frame V from the front during supported bathroom interactions when Immersive Third Person grants its lease and the room has a clear angle.

- Wait briefly for Immersive Third Person to confirm the toilet workspot exemption. Show when its API Access setting is off.

- Allow a wider first-person view while seated and release the camera limits before standing up. Request Immersive Third Person's perspective lease before the toilet workspot starts.

- Route the seated **Stand Up** choice to the toilet workspot even after fixture focus clears. Keep Back available and retry an exit that stalls.

- Start toilet seating from a grounded approach point. Use a collision-free marker, a bench turn-and-sit entry, a direct seated fallback, and a **Stand Up** choice while seated.

- Preserve and reframe an active Immersive Third Person view during supported showers and toilets when the optional API grants access.

- Recover focus in the toilet and towel-rack menus when the HUD drops it.

- Show the interaction button hint only on the selected toilet or towel-rack menu row.

- Ground apartment toilet workspots against the bathroom floor, allow free look during the sit, and recover to V's approach point if the animation moves V out of bounds.

- Use a dedicated **Toilet** menu at apartment fixtures. At H10 and Japantown, its **Flush** row runs the original game action and replaces the standalone prompt.

- Label the apartment outfit rack **Towel Rack**. Offer **Use toilet** as soon as the stock flush trigger is available, then wait for the bench workspot to load. Move the H10 seat anchor from the fixture origin over the bowl.

- Restore Equipment-EX Inventory wardrobe access by default, with a CET setting to hide it. Queued preset edits still open at physical wardrobes.
- Use a dark teal CET theme and save toilet clothing toggles once per click.
- Add direct outfit choices after **Open Wardrobe** and at dedicated towel-rack prompts. Append **Use toilet** to supported vanilla flush actions and use standalone prompts for the other apartment toilets.
- Separate fixture, prompt, and bench-workspot anchors. Include an optional Native Interactions Framework 1.1.5 project for editing bathroom placement without changing save data.
- Enforce preset ownership in the shipped Equipment-EX scripts, cache the CET preset list by catalog revision, and return each native location snapshot in one call.

- Add a tabbed CET window for feature status, bathroom outfit settings, preset management, and uninstall preparation.
- Create and manage save-owned presets from CET. Keep the built-in **Nude** preset empty and allow player-created presets to appear in apartment wardrobes and towel racks.
- Add the apartment location API for wardrobes, showers, toilets, and towel racks. Add standalone seated toilet and towel-rack interactions and use the registry to match supported bathroom scenes.

- Ship the mandatory Equipment-EX replacements and preset migration adapter in a direct-install ZIP for Vortex and manual copying, with the runtime folders, README, changelog, and license.

- Validate pull requests before merge. On a merge into master, commit the next alpha version, build that commit, and draft its GitHub prerelease.
- Optimize Release builds with MSVC link-time optimization and retain matching PDBs separately from the game package.
- Add opt-in C++ formatting, build cleanup, and VS Code debugging configurations.

- Build against the RED4ext SDK update for Cyberpunk 2077 2.51 and adapt the Wardrobe native callbacks to its revised signature.
- Organize redscript features and public modules by namespace. The Equipment-EX installer backs up and removes retired alpha.1 script copies during an upgrade.
- Add a PowerShell build and packaging command, Windows CI, and draft GitHub releases for matching version tags.

## 0.2.0-alpha.1 (2026-12-17)

First public prerelease for Cyberpunk 2077 2.51 and Equipment-EX 1.3.3.

### Wardrobe

- Edit saved presets from the Wardrobe action row with **Edit Outfit** or **Z / Y / Triangle**. While editing, the outfit list stays locked and the clothing panel remains available.
- Save from the split action row or the shortcut. Choose **Close** or press **Esc / controller Back** to discard the draft and stay in Wardrobe. A single **Save Outfit** button is available if the split controls cannot mount.
- Keep ordinary and reserved presets independently selectable even when their labels and clothing match. Yellow labels identify reserved presets.

### Preset catalog

- Migrate eligible saves automatically after verifying a per-catalog binary backup. Retain item and slot IDs, rename legacy ordinary presets that contain periods, and preserve outfits when names collide.
- Derive new reserved preset IDs from the owner Mod ID and display name. Existing consumers can continue using legacy aliases such as `TXEX.NUDE`. Preserve owner credentials for preset updates.
- Use **Prepare for Uninstall** in the CET overlay to preserve ordinary outfits and remove reserved outfits from the prepared save. **Ready to remove** appears after the game confirms a successful manual save.

### Integration and packaging

- Suppress V's built-in underwear when **Nudity Censor** is off. Provide configurable temporary clothing changes for supported showers and seated toilet interactions.
- Include the pinned Equipment-EX 1.3.3 compatibility scripts and an installer that verifies and backs up the originals.
- Bundle redscript sources beside the RED4ext plugin and log migration, backup, restore, and uninstall outcomes in the TransmogEX RED4ext log.
