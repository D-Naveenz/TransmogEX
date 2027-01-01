# Testing

## Verify a direct-install package

Run the fixture check against the release ZIP and a directory containing the untouched Equipment-EX 1.3.3 files. The test verifies the ZIP and checksum, copies the runtime folders into a stock fixture under `out/`, and checks that every Equipment-EX file retains its original checksum.

```powershell
./tests/deployment/DirectInstall.ps1 -Package $newZip -StockEquipmentEx $stockScripts
```

## Compile redscript offline

Use the [redscript 0.5.32 standalone CLI](https://github.com/jac3km4/redscript/releases/tag/v0.5.32) to verify that the dependency is enforced. Copy the vanilla bundle and the installed Codeware scripts into ignored repository output. Run from the repository root.

```powershell
$game = 'C:\Program Files (x86)\Steam\steamapps\common\Cyberpunk 2077'
$check = 'out/redscript-check'
New-Item -ItemType Directory -Force -Path "$check/Codeware" | Out-Null
Copy-Item -LiteralPath "$game/r6/cache/final.redscripts" -Destination "$check/final.redscripts"
Copy-Item -Path "$game/red4ext/plugins/Codeware/Scripts/*.reds" -Destination "$check/Codeware/"
redscript-cli compile -b "$check/final.redscripts" -o "$check/missing-equipment-ex.redscripts" -s "$check/Codeware" -s reds/TransmogEX -s reds/ImmersiveWashroom -s tests/redscript
```

Expect an unresolved `EquipmentEx` import from the dependency check.

For the shipping scripts, copy the installed compiler and its sibling DLL into the repository along with the vanilla bundle and dependencies. Create an empty source folder under the copied game's `r6/` directory. Build a newline-delimited list of absolute `.reds` paths, with each copied dependency, packaged script, and API consumer included once. Use the extracted ZIP or fresh stage for the TransmogEX scripts. The copied compiler takes the empty source directory and base bundle as positional arguments after `-compile`, followed by `-outputCacheFile` and `-compilePathsFile`. Put both output and base cache paths in the copied workspace.

Compile both release layouts alongside all three stock Equipment-EX 1.3.3 scripts. Include the packaged `PresetMigration.reds` and, for the API check, a copy of `EquipmentExCatalogConsumer.reds.in` renamed to `EquipmentExCatalogConsumer.reds`. Keep the game path order and write the output cache inside the copied workspace. [SCC command shape](https://github.com/wopss/RED4ext/issues/165)

## Manual runtime smoke test

### Stock Equipment-EX panel probe

Use untouched Equipment-EX 1.3.3 with its normal dependencies in an isolated test installation. Add `StockWardrobeProbe.reds` from `tests/runtime/stock-equipment-ex/` and `EquipmentExOverrides.reds` and `Diagnostics.reds` from `reds/TransmogEX/` under a separate `r6/scripts/TransmogEXStockWardrobeProbe/` folder. This is the earlier controller-handoff fixture. Use it separately from the current full package, which installs its own preset manager.

Open the physical Wardrobe in a disposable save. Look for **TransmogEX Presets** on the left while the stock clothing grid and character preview remain usable. Apply a complete preset and then one containing an unavailable clothing item. Verify that the remaining parts appear and the partial outfit has no checkmark. The fixture has no save or delete action. Close and reopen the menu to check that the replacement attaches again. Repeat at the Inventory entry point if it spawns the same wardrobe screen.

In CET's game log, check `preset_manager_replaced`, `preset_manager_ready`, and `preset_applied skipped=<count>`. The first two distinguish the widget's controller assignment from Equipment-EX's later setup call.

### Framework-only consumer

Create a disposable stage with `transmogex stage --framework-only`. For the local test, copy `tests/runtime/framework-consumer/FrameworkConsumer.reds` to the stage at `red4ext/plugins/TransmogEX/Scripts/Tests/FrameworkConsumer.reds`. Copy its YAML to `r6/tweaks/TransmogEX/FrameworkConsumer.yaml` in the same stage. Deploy with `deploy-probe --framework-only` and retain the rollback directory. The probe skips Washroom and backs up its previous runtime files. The production package does not contain the fixture.

Load a disposable Glen save. Verify that the RED4ext log loads TransmogEX and the redscript log compiles the test script. The fixture registers a point near the physical wardrobe as presence enters The Glen. Enable **Show prompt trigger markers** if needed and aim at the marker near the wardrobe to select **Check TransmogEX framework**. Check for a matching presence snapshot, registration result 1 or 2, and a positive clothing handle in CET's game log. Keep toilet clothing enabled for this check. The consumer immediately releases its handle and repeats the release to exercise stale-handle behavior.

Open the physical wardrobe, then quickload or switch to a second disposable save. Confirm that the presets reflect the active save. Return to the menu and exit. Restore the probe or deploy the staged combined build with the game closed. The combined check covers Washroom prompts, camera, clothing restore or retention, towel rack behavior, and standby on leaving an apartment.

### Two-plugin Rust probe

Build a probe with `transmogex build --profile release --probe` and stage it with `transmogex stage` from the uv environment. Use an isolated deployment and disposable saves. A replacement must clear the old loose TransmogEX scripts or retire the old mod-manager deployment so only the staged declarations are compiled.

Confirm the game's RED4ext log records both DLLs and the redscript log records successful compilation. In a disposable save with H10 accessible, check that the bathroom interaction icons and camera are available. Quickload or directly switch to another save, and then return to the main menu. Compare the native candidate `wardrobe_detach_candidate` with `session_ending` and the next save-stream attempt in the same launch. The candidate must fire once for the outgoing Wardrobe, and the next restored session must retain the corresponding fingerprint. The probe observes provenance with recovery disabled.

### Native session observer

Use the opt-in [lifecycle build](development.md#native-lifecycle-probe) on the supported Steam executable. Confirm that the TransmogEX RED4ext log reports `session_lifecycle phase=hook installed=1 source=quests_system`. Load a save, quickload, switch to a different save, return to the main menu, then exit. Look for BeforeStart, Start, BeforeEnd, and End once per playable generation. Main-menu and unknown worlds should not acquire a generation.

Compare the native BeforeEnd line with the Codeware-triggered Wardrobe teardown on each route. Capture event order and thread IDs with the game and Codeware versions. The two systems receive their callbacks separately within each engine phase, so the native trace alone does not establish that moving Wardrobe cleanup is safe.

### Game feature coverage

For the CET window and apartment registry, use a disposable save with all five apartments accessible.

At a physical apartment wardrobe, verify that the locked undress outfit appears first when present. Equip another eligible preset, edit its physical wardrobe visibility, and reopen the menu. Confirm that the updated list reflects the edit. Repeat after loading another save to check that the previous session's list is discarded.

In a separate clothing check, open Equipment-EX and select an outfit containing both installed clothing and a piece from a disabled clothing mod. Verify that the installed pieces appear, the incomplete outfit has no checkmark, and the menu remains responsive. Re-enable the clothing mod and verify the same saved outfit still contains the missing piece. Check `preset_load` and `apartment_preset_selection` in the CET game log to distinguish selection rejection, skipped parts, and application completion.

For the presence probe, enter and exit H10, Northside, Japantown, The Glen, and Corpo Plaza. Confirm that toilet and towel prompts pause outside and return on re-entry. Check the rental elevator and hallway before crossing the apartment threshold. Reload a save made inside an apartment, then return to the main menu. In CET's `gamelog.log`, the TransmogEX Locations entries should show the matching apartment key, one transition per crossing, and standby outside. Use the TransmogEX CET wardrobe window from outside to check the global controls.

For towel restore, enable **Keep outfit after shower** or the equivalent toilet setting, finish the interaction, and check for a retained outfit before using the rack. For Northside, Japantown, and Corpo Plaza, verify the toilet approach, outward turn, seated pose, and exit independently. Note which stage failed if the sequence stops.

At Northside, verify foot placement before the turn and check seated clearance from the upright seat. At all five stock apartments, select **Take Shower** from its stock-looking row. Check for one entry fade, the configured outfit, V's held pose, water, and the interaction camera. **Leave Shower** should restore control and grant Refreshed once. Repeat with **Back**, quickload, and return to the main menu to verify cleanup and that cancellation does not grant Refreshed. Repeat with **Keep outfit after shower** enabled, then use the towel rack to restore the prior outfit. The logs distinguish the accepted choice, camera readiness, and completion or cancellation.

For both shower and toilet, check that a clothing change on entry keeps the screen dark longer than the exit cut. With outfit retention disabled, the previous outfit should already be visible when the exit fade clears. With retention enabled, the shorter exit fade should still cover the pose and camera cut, and V should remain in the interaction outfit.

Scroll through the **Toilet** menu and a **Towel Rack** menu with multiple outfits. Verify that the interaction key or controller glyph appears beside the highlighted row and moves with it.

Stay aimed at the H10 toilet while scrolling, flushing, and reopening its choice menu. Confirm that the highlight recovers without looking away. Select **Use toilet** from outside the curtain. V should stop in front of the bowl, visibly turn and sit, then see only **Stand Up**. Check pelvis contact, centered hips, and foot placement with both rigs. Compare the default with a migrated NIF project. Try **Stand Up** and **Back** on separate attempts. Verify the uncrossed rise and two outward steps when the path is clear. Use **Back** during approach to check cancellation, then retry without reloading.

Start in first person with perspective mods disabled. Check H10 first, then Northside, Japantown, The Glen, and Corpo Plaza on both player body types. Check that **Use toilet** appears first and **Flush** follows where supported. Check that each action runs once per press. Approach the toilet from the doorway, check the fade at the end of the walk, and verify that **Get up** returns V to the floor facing away from the bowl. Check the stock shower choice, clothing change behind the fade, and return to gameplay after **Leave shower**.

Interaction Camera should open behind V at the shower and ahead of V at the toilet. Check that tight clearance only pulls the camera closer or makes a small adjustment on the same side. Check for a complete head and body, geometry clipping, and the blocky artifact seen in the December 25 captures. Verify that the standard HUD shows the camera actions with keyboard glyphs. Use WASD to fly horizontally relative to the camera. Hold the left mouse button and drag vertically to change height. Hold the right mouse button and drag to turn the camera in place. Check that V stays in the pose and that dragging never triggers aim or attack. Press Home to restore the initial view. Check that the camera stays still in menus and that releasing a key ends movement. Verify clearance near walls and that game camera takeovers can reclaim control. Repeat from an active third-person view with Immersive Third Person 2.0.2 and API access enabled. Check exit, cancellation, and reload for restored view and removed hints. Look for `applied an Interaction Camera game action`, `camera movement stopped by room geometry`, and `[Toilet]` in the logs.

At the H10 doorway, check for a cyan toilet and towel icon on the fixtures alongside the stock shower and mirror markers. In CET Settings, enable **Show prompt trigger markers** and walk to the toilet. A separate cyan hand should appear near the trigger. Recalibrate the trigger and verify that only the hand moves. Disable the setting and check that the hand clears. Repeat the fixture checks in the other supported apartments and check both kinds of physical wardrobe prompt. Two preset rows should display the same changing-room sprite and apply their own outfits.

1. Open the CET overlay and exercise all three tabs. Switch to **Presets** from **Features**. Add from V's current appearance, edit and cancel from the Equipment-EX screen, then reopen and save. Rename and delete the user preset, verify a deleted shower selection falls back to **Nude**, and confirm **Edit** is available for Nude while Rename and Delete are disabled. Change censorship in both directions and load a save again to verify the pending status clears.
2. Exercise both Inventory wardrobe shortcuts with **Hide wardrobe in the inventory window** off, then reopen Inventory with it on. Queue an edit, open Inventory’s wardrobe, and confirm the edit stays queued until V opens a physical wardrobe. Check that **Open Wardrobe** comes first, Nude appears as **Take off clothes**, and preset titles appear only for opted-in presets. Check that a towel rack shows its indicator with no choices before an interaction. Disable automatic redressing, finish a bathroom interaction, then choose **Wear clothes**. Verify that V's prior appearance returns and the rack prompt closes.
3. Disable optional bathroom mods for the standalone checks. At H10 and Japantown, confirm that a single **Toilet** menu shows **Use toilet** and **Flush**. Select each choice separately and confirm that only the chosen action runs. At the other toilets, check **Use toilet** from a normal approach angle. Wait for the entry fade to clear with the overlay closed, look around, press **Back**, and use the toilet again without reloading. Verify centered seating, cancellation, both clothing restore preferences, and persistence after a manual save and reload. An ordinary **Flush** should leave clothing alone. If playback moves V unexpectedly, inspect the launch's **[Toilet]** lines in CET's `gamelog.log` for the calibrated Z, applied root, V's position, and any recovery.
4. Install the optional NIF project once using the README. Move a freestanding prompt and a seat independently and check the same-session update, an occupied seat, project removal, and save persistence after relaunch. Repeat with the project disabled and with NIF absent. Test optional gameplay compatibility in a separate build once those hooks are enabled.

To verify reserved preset registration, load a disposable save that has already migrated. Through the v1 API, register `TESTMOD` / `RAIN` with the display name `Rain Outfit`, a test credential, and no parts. Confirm that `GetPresetInfo` resolves `TESTMOD.RAIN` to `TESTMOD.Rain Outfit` and that an ordinary outfit named `Rain Outfit` still exists. Repeat with a different credential and with a period in a new display name. Expect `Denied` and `InvalidInput` respectively. Reload a manual save and verify that the alias still resolves.

For the native preset handoff check, open a disposable, healthy migrated 2.51 save with Equipment-EX 1.3.3 and at least one outfit containing clothing. Check the same launch's TransmogEX RED4ext log for `Read-only Equipment-EX handoff` with nonzero outfit and part counts, then exit normally. This verifies that the game-owned Wardrobe system can pass Equipment-EX item and slot data to TransmogEX's native methods. The check reads the loaded outfit list and reports counts.

Install the direct-install package. To test the save-owned catalog, load a disposable migrated save and compare `WardrobeSystem.GetSavedPresetCount()` with the number of named Equipment-EX outfits. Create, edit, copy, and delete an outfit, then make and reload a manual save. Check the TransmogEX RED4ext log for the expected restored record count and `initialized: yes` before Equipment-EX sync.

To test uninstall preparation, use a separate disposable migrated save. Equip a reserved outfit, close Wardrobe, then choose **Prepare for Uninstall** and **Confirm** in the CET overlay. Look for the verified `uninstall-*.txex` backup and committed uninstall transaction in the native log. Reopen Wardrobe and verify that ordinary outfits still equip and the reserved ones are gone. Quick-save and check that the panel still asks for a manual save. Use **Save Game** to create a new manual save in the same session, then check for **Ready to remove** and `uninstall_manual_save_confirmed`. Reload the manual save and look for `uninstall_prepared_catalog_retained` with no migration or reservation recreation. The success notification is session-local, and the preparation state persists in the save.

1. Run the Cargo workspace checks through CTest, then build and stage the Release package. Keep it in the repository until a runtime test is agreed.
2. With the game closed, [deploy the staged build](deployment.md) for the agreed test. For the vanilla apartment baseline, keep Equipment-EX and the required dependencies enabled. Disable optional bathroom and wardrobe integrations in the mod manager. Re-enable hygiene integrations for separate compatibility checks.
3. The user launches and exits the game. Check `red4ext/logs/` for `TransmogEX initialized`, `r6/logs/redscript_rCURRENT.log` for compiler success, and Codeware's TransmogEX log under `r6/logs/mods/` for the `[Underwear]` permission and suppression logs. Use logs from the same launch. [RED4ext logging](https://docs.red4ext.com/mod-developers/logging)
4. Test both V body variants on new and existing saves. Toggle **Off → On → Off** across returns to the main menu in one launch. Compare character creation and gameplay with the game baseline while the censor is on. With it off, check first person, Immersive Third Person, mirrors, inventory and store previews, Photo Mode, and character creation.
5. In a separate build with optional compatibility hooks enabled, reproduce the Immersive Way shower after the clone respawns. Exercise a quest dress and undress transition, change outfits, return from the wardrobe preview, then reload. Confirm custom garments and unrelated characters retain their appearance.
6. Verify the required Equipment-EX import through the offline missing-dependency check. Record the runtime results and the clone's observed path in [compatibility notes](compatibility.md) before marking the feature release-ready.
7. Open a physical apartment wardrobe in a disposable save. Click a regular preset and check that its checkbox fills. Click it again and verify the same row stays checked. Choose **No Outfit** explicitly, then enable an outfit and remove all items outside editing. On a save with the original empty **Nude** outfit, verify its yellow row is checked. Select a different empty outfit and confirm it keeps its own checkmark. Create a preset from your current appearance, check that it appears immediately, and close and reopen Wardrobe. Verify the new preset is checked and **Edit Outfit** replaces **Create Outfit**. Hover the checked row and verify the **Edit** hint. Choose **Edit Outfit**. Before changing clothes, verify that the split buttons appear, **Cancel** works and **Save** is dimmed. Check that the Save hint is absent and the shortcut has no effect. Reopen editing, change one item, then undo that change. Verify Save and its shortcut enable and disable together. Change the item again. Confirm the edited preset stays checked and the other rows are dimmed and locked while scrolling. Check that **Save** and **Cancel** share the action row. Cancel once and verify the previous appearance. Edit and save again, equip a different preset, then re-equip the edited preset to confirm the clothing change. Save the game and reload it in the same launch to check that the created preset and the edit persist. Verify ordinary outfits still offer Delete. Edit an unlocked yellow outfit and confirm Delete is unavailable even via keyboard. Delete a disposable user-managed outfit in CET. Edit the yellow **Nude** outfit, add a piercing or another accessory, save, and reload the game save. Verify **Take off clothes** and the default shower keep the accessory. Confirm Delete is unavailable in both Wardrobe and CET. Cancel another edit and verify the original accessory remains.
8. Exercise the vanilla H10 shower, its scripted Playing for Time shower, and the other apartment showers. In a separate build with optional compatibility hooks enabled, exercise a standard NIF shower, a Flushing Etiquette seated toilet, and The Immersive Way and Lizzie's variants. Check accessory retention, pose switching, immediate exit, save reload, and the censor setting. Verify that standing flushes leave clothing alone and that hygiene and relief still run once through the original integration.
9. Confirm Input Loader merged `TXEX_EditOutfit` into the UI menu context. Check the loader log and generated context and mappings under `red4ext/plugins/input_loader/`. With a writable preset selected, use Z or Y/Triangle to start editing and press it again to save. Back cancels an active edit and restores the entry appearance. Back closes Wardrobe once editing has ended. Repeat with search focused, with a popup open, and with a preset edit requested from CET.
10. For the 2.51 preview deformation comparison, launch the currently deployed build with the full All The Rigs – Fem V package disabled in Vortex. Compare Inventory and Wardrobe on the same save before installing the staged UI build. If deformation persists, repeat with TransmogEX and any dependents disabled and record the results in the compatibility notes.

## Trace save load routes

Use the [isolated 2.51 probe](development.md#save-identity-and-preset-recovery) and disposable saves. The native log for the launch must contain `phase=probe recovery=0` and `phase=hook installed=1 target_rva=0x21228A0`. Keep the run in one game process where possible so that successive attempts can expose stale state.

Before each action, note the local time, route, expected slot directory and its SHA-256. Use distinct saves or distinct hashes where possible. Resolve the slot independently from the game UI and save timestamps. If Windows redirects Saved Games, use its actual folder from Explorer (`shell:SavedGames`).

```powershell
$saveRoot = Join-Path $env:USERPROFILE 'Saved Games\CD Projekt Red\Cyberpunk 2077'
$slot = 'ManualSave-12'  # Replace with the slot identified before the action.
Get-Item -LiteralPath (Join-Path $saveRoot "$slot\sav.dat") |
  Select-Object DirectoryName, LastWriteTime, Length
Get-FileHash -LiteralPath (Join-Path $saveRoot "$slot\sav.dat") -Algorithm SHA256
```

| Route or lifecycle check | Action and evidence to capture |
| --- | --- |
| Explicit **Load Game** | Select an older manual save from the list. Record its slot and hash and capture the matching attempt through `restored=1`. |
| Title-screen **Continue** | Return to the title with a different, uniquely newest eligible save. Record that slot and hash before clicking **Continue** and capture the matching attempt through `restored=1`. |
| **Quickload** in gameplay | Press **F5** in free roam to make the newest eligible save. Record its `QuickSave-*` slot and hash, then use **F9** or the configured **Quickload** key. Capture the matching attempt through `restored=1`. |
| **Last Checkpoint** after death | Choose a disposable encounter with a known recent checkpoint. Record the checkpoint's `AutoSave-*` slot and hash and use **Last Checkpoint** on the death screen. Capture the matching attempt through `restored=1`. If the expected checkpoint is ambiguous, include the death-menu choice and candidate auto-save timestamps and hashes. |
| Return to title → new game | Return to the main menu and select **New Game** there. Capture `phase=session_ending` for leaving the restored session and `phase=session_ready restored=0 ... fingerprint=none` for the new game. Keep the preceding successful attempt in the excerpt. |
| Early rejection → next successful load | Use a disposable slot that the game rejects before the native callback. Record the error and check for the absence of `load_begin` for that slot. Load a different known-good slot in the same process and capture its own attempt and hash through `restored=1`. |

Selecting an autosave or quicksave from **Load Game** exercises explicit load. Use the action in each row to cover its entry point. For each successful route, match `attempt=N` across `phase=load_begin`, `phase=stream ... slot=... fingerprint=...`, `phase=load_return ... local_success=1 pending=1 current=1`, and `phase=session_ready restored=1 ... fingerprint=...`. Both logged fingerprints must match the independent `Get-FileHash` result. Include any `session_ending`, stream errors, missing Ready, or extra attempts in the excerpt. `phase=recovery_gate result=save_identity_unavailable` is expected for restored sessions with recovery off.

```powershell
# Set $gameRoot to the Cyberpunk 2077 installation before running this command.
$log = Get-ChildItem -LiteralPath (Join-Path $gameRoot 'red4ext\logs') -Filter 'transmogex-*.log' |
  Sort-Object LastWriteTime -Descending | Select-Object -First 1
$log.Name
Select-String -LiteralPath $log.FullName -Pattern 'preset_source' | ForEach-Object Line
```

If a route crashes, record its action and time and preserve the TransmogEX and RED4ext logs from that launch plus the crash report identifier. A `load_return` with `local_success=1` followed by a crash before Session/Ready is evidence of a late failure. The [offline retry check](evidence/2.51-save-stream.md#controlled-retry-check) covers replacement of the pending fingerprint after a simulated late failure. If `phase=stream_name` contains a Windows user path, redact the account name when sharing the excerpt.

## Verify save-specific preset recovery

Use disposable saves with the [recovery test build](development.md#save-identity-and-preset-recovery). Check the native log for `phase=probe recovery=1`, `phase=hook installed=1 target_rva=0x21228A0`, and a fingerprint at `phase=session_ready` that matches the loaded file's independently computed SHA-256.

Load the same untouched Equipment-EX save twice. Check for `phase=backup verified=yes` and one record named `<sha256>.txex` under `red4ext/plugins/TransmogEX/cache/originals/`. Compare the save's full-file digest before and after each load. Save through the game and reload the migrated copy. Check that the wardrobe uses the same catalog and creates no new original backup. Repeat with a second save containing different outfits and check that each save has its own record.

Create a divergent disposable save by using stock Equipment-EX to change its mirror while keeping the TransmogEX persistent catalog present and its migration script absent. Reinstall the test build. Exercise an exact verified backup for the divergent file, the recorded source link with no exact backup, and neither backup available. Confirm the selected recovery path in the log and verify that each restores the expected outfits without changing the equipped appearance. With neither backup available, check for the built-in Nude preset. Check that the other save's backup is never picked. Compare the divergent file's digest before and after restore, then save through the game and confirm the recovered state and prepared-uninstall flow survive a reload.
