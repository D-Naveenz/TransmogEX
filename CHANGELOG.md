# Changelog

This file tracks changes that affect players, mod integrators, and people building TransmogEX.

## Unreleased

- Customize the built-in Nude outfit in Wardrobe or queue an edit from CET. Preserve its saved items on startup and protect its name and reservation.

- Show Save and Cancel immediately when editing an outfit. Dim Save and hide its shortcut until the outfit changes.

- Keep a checked outfit selected on repeat clicks. Use No Outfit to turn off overrides and Nude for the saved default appearance.
- Allow editing unlocked reserved outfits in Wardrobe. Delete player-managed presets through CET.
- Use outfit labels throughout the Wardrobe panel. Save and select new outfits from the current appearance. Restore the contextual Edit Outfit action, shortcut hint, and split Save and Cancel buttons.

- Run beside stock Equipment-EX 1.3.3. TransmogEX owns the saved preset catalog and wardrobe preset panel through companion scripts.
- Import the stock catalog once, preserve previously migrated presets, and export user outfits additively during uninstall preparation.

- Build both RED4ext plugins from Rust, including the native camera, location registry, wardrobe catalog and save-stream bindings.
- Build and package both plugins through Cargo and the uv CLI in CI.
- Pin RED4ext SDK 1.1.0 for Cyberpunk 2077 2.51 and update the Rust bindings for its native callback, string, and memory APIs.

- Add presence events for all five stock apartments and pause Washroom fixture work outside the active apartment.
- Restore apartment presence from stock trigger footprints when loading inside. Correct the default Northside, Japantown, and Corpo Plaza toilet approach direction and show towel icons when an outfit can be restored.
- Give Northside's stock toilet a separate standing approach and recognize apartment showers by their streamed device identity or an accepted nearby shower choice.
- Route the five stock apartments' free-roam shower choices to Immersive Washroom. Use one entry fade, a held shower pose, the interaction camera, and Refreshed on completion. Retain the selected outfit for the towel rack when requested.
- Resolve the Windows Saved Games folder with the correct known-folder ID so the 2.51 probe can identify restored saves and prepare the Wardrobe catalog.
- Pass verified save identity to ordinary Wardrobe migration while keeping mixed-catalog recovery opt-in. Fix the CET clothing readiness call during standalone shower entry.
- Set up the standalone shower camera before starting the pose, correct a component that reports its local offset as a world position, and keep the fade opaque until the pose and camera are ready.
- Hide shower and toilet pose cuts behind a fade. Hold the blackout longer for changing into the interaction outfit, and use a shorter hold when restoring clothes on exit.
- Align the default Northside toilet pose with the bowl in front of its upright seat.
- Split Washroom fixture and camera coordination from the TransmogEX prompt host. Add an internal framework-only staging and deployment check.
- Include the checked save-source observer in standard builds so ordinary Wardrobe migration can verify the original catalog backup. Keep the proven Codeware session-ending trigger.
- Add an opt-in Rust lifecycle trace for playable world start and teardown on Steam 2.51.
- Apply physical wardrobe choices through the Wardrobe system queue and validate the selected outfit against the live catalog.
- Apply the available clothes from a partial Equipment-EX preset, clear its selection, and preserve its saved parts for when the clothing mod returns.

- Expose apartment wardrobe preset listing and selection through the TransmogEX Wardrobe API.

- Add a two-plugin Cargo workspace for TransmogEX and Immersive Washroom, with separate redscript sources and game-mirrored runtime assets.
- Stage both archives in `archive/pc/mod/` to avoid the Rust probe startup crash on Cyberpunk 2077 2.51.
- Cook the shared icon atlas and the Washroom archive through the uv CLI. Pillow preserves the atlas layout and tintable alpha masks.
- Correct the 2.51 save-stream name getter ABI in the opt-in probe and trace each load attempt through Session/Ready. Save-specific recovery remains gated.

## 0.3.0-alpha.1 (2026-12-26)

- Draft prereleases from a merged version PR so release automation works with pull-request-only protection on `master`.

- Fly Interaction Camera with WASD for horizontal movement, left mouse drag for height, and right mouse drag to turn the camera in place.

- Give the custom bathroom icons separate 2160p, 1080p, and 720p textures with the same tile sizes as the stock shower and mirror icons.

- Scale down custom glyphs, place the toilet pin over the seat, and let device pins show through nearby apartment walls. Keep a device pin visible while browsing its prompt and hide it when an action starts.

- Add longer-range toilet and towel rack icons at their fixtures. Show the short-range hand at the prompt trigger only when **Show prompt trigger markers** is enabled in CET.
- Use the changing-room icon for physical wardrobe preset rows, including **Take off clothes**. Build all three icons into the bathroom archive from the source PNGs.

- Keep Interaction Camera movement anchored to the original bathroom shot and reject invalid camera positions on input.

- Route Interaction Camera through game input actions and show their keyboard glyphs in the standard HUD. Move orbit, height, and zoom into a RED4ext camera module and reassert V's third-person representation after the workspot handoff.

- Reclaim the front-facing Interaction Camera when the toilet workspot switches to its first-person view during entry.

- Start Interaction Camera behind V in the shower and ahead of V at the toilet. Keep fallback shots on the same side and confirm camera input across the RED4ext binding.

- Read Interaction Camera keys through RED4ext while Cyberpunk is in the foreground. Hide overlapping stock first-person meshes during the external view and restore them on exit.

- Route Interaction Camera keys through raw input during toilet and shower workspots. Prefer a front or side view and request V's third-person body and head during camera ownership.

- Restore **Use toilet** with the stock bench pose by checking its current animation dependency at startup.

- Use the stock player bench pose for seated toilets after the custom animation deformed V in the live camera. Frame the initial toilet shot from inside the stall when space permits.

- Match the cyan hand markers to the H10 interaction triggers and keep the yellow **Get up** choice focused while seated. Continue toilet entry with a safe gameplay view when Interaction Camera cannot take over.

- Put **Use toilet** before **Flush**, use a dedicated HUD profile for bathroom markers, and prepare Interaction Camera before entering the held toilet pose. Recognize manually used H10 showers for the cinematic transition.

- Give presets an opt-in physical wardrobe prompt and a separate HUD title. The built-in Nude preset appears as **Take off clothes**.
- Add world use indicators to apartment toilets and towel racks. Put stock **Flush** first where TransmogEX replaces it. Show **Wear clothes** at a towel rack when the current bathroom outfit has an earlier appearance to restore.
- Fade at apartment bathroom transitions and open Interaction Camera for the seated or bathing view. Add camera orbit, height, zoom, and reset controls, with optional Immersive Third Person perspective coordination.
- Let third-party mods define world prompt choices in TweakXL YAML and link choices to a registered location or a world node.

- Rebuild toilet sit and stand on both player rigs with palms facing down during the thigh brace. Share wrist roll with the forearms and keep the seated and standing transitions aligned.

- Include the stock player camera rig tracks in the custom toilet animations for both body rigs.

- Keep the gameplay camera during toilet interactions while the standalone toilet view is being validated. Remove the seated first-person yaw override and log player and camera positions separately.

- Keep one bathroom camera owner per interaction so repeated CET lookups no longer release and recreate the camera during toilet entry or a shower.

- Validate restored preset catalogs and recognize matching Equipment-EX mirrors. Vanilla sessions and healthy migrated saves skip original backup creation. Save-specific backups and automatic mixed-catalog recovery remain gated pending validation of the 2.51 load routes.

- Build the bathroom archive from the editable WolvenKit project during staging and packaging.

- Use one toilet workspot for sitting, the forward-leaning seated pose, and an uncrossed rise. Derive the standing point from the animation and seed H10 and The Glen from the Immersive Way placements.

- Open a standalone external camera during toilet use and confirmed apartment showers. The camera restores control on exit and leaves story views to the game.

- Route the seated **Stand Up** choice to the toilet workspot even after fixture focus clears. Keep Back available and retry an exit that stalls.

- Start toilet seating from a grounded approach point and offer **Stand Up** once V is seated.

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
