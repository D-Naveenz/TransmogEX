# Testing

## Verify a direct-install package

Run the fixture check against the release ZIP and a directory containing the untouched Equipment-EX 1.3.3 files. The test verifies the ZIP and checksum, copies the runtime folders into a stock fixture under `out/`, and exercises the stock backup command.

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
redscript-cli compile -b "$check/final.redscripts" -o "$check/missing-equipment-ex.redscripts" -s "$check/Codeware" -s scripts/redscript -s tests/redscript
```

Expect an unresolved `EquipmentEx` import from the dependency check.

For the shipping scripts, copy the installed compiler and its sibling DLL into the repository along with the vanilla bundle and dependencies. Create an empty source folder under the copied game's `r6/` directory. Build a newline-delimited list of absolute `.reds` paths, with each copied dependency, packaged script, and API consumer included once. Use the extracted ZIP or fresh stage for the TransmogEX scripts. The copied compiler takes the empty source directory and base bundle as positional arguments after `-compile`, followed by `-outputCacheFile` and `-compilePathsFile`. Put both output and base cache paths in the copied workspace.

Run the stock diagnostic with Equipment-EX 1.3.3 and omit `PresetMigration.reds` and the catalog consumer from that input list. For the shipping pass, substitute the two packaged replacements at the same positions in the list as their stock Equipment-EX counterparts. Keep stock localization. Include the packaged `PresetMigration.reds` plus a copy of `EquipmentExCatalogConsumer.reds.in` renamed to `EquipmentExCatalogConsumer.reds`. Keeping the game path order lets SCC resolve wrappers from mods such as StreetSense and VFocus after it sees the Equipment-EX methods they wrap. [SCC command shape](https://github.com/wopss/RED4ext/issues/165)

## Manual runtime smoke test

For the CET window and apartment registry, use a disposable save with all five apartments accessible.

1. Open the CET overlay and exercise all three tabs. Switch to **Presets** from **Features**. Add from V's current appearance, edit and cancel from the Equipment-EX screen, then reopen and save. Rename and delete the user preset, verify a deleted shower selection falls back to **Nude**, and confirm the Nude controls are locked. Change censorship in both directions and load a save again to verify the pending status clears.
2. Check Inventory and each physical wardrobe before and after changing **Display in physical wardrobes**. Visit the towel rack in each of the five apartments and verify the picker lists opted-in presets, including when loading a save beside the rack. With ThreadSwap installed, verify both Glen prompts can be selected.
3. Disable optional bathroom mods for the standalone checks. At each apartment toilet, verify that the prompt aligns with the bowl, V sits, **Back** gets V up, and an ordinary flush leaves clothing alone. Test both restore preferences, including a manual save and reload with a retained look.
4. Repeat with Immersive Way, Native Interactions, Flushing Etiquette, and Showerpunk enabled individually and together. Verify that overlapping signals produce one clothing change and one restore or commit. Check that scene-clone previews are cleaned up, a blocked or cancelled scene leaves V's outfit consistent, and Showerpunk's optional clothing controller can take ownership while its effects continue.

To verify reserved preset registration, load a disposable save that has already migrated. Through the v1 API, register `TESTMOD` / `RAIN` with the display name `Rain Outfit`, a test credential, and no parts. Confirm that `GetPresetInfo` resolves `TESTMOD.RAIN` to `TESTMOD.Rain Outfit` and that an ordinary outfit named `Rain Outfit` still exists. Repeat with a different credential and with a period in a new display name. Expect `Denied` and `InvalidInput` respectively. Reload a manual save and verify that the alias still resolves.

For the native preset handoff check, open a disposable 2.51 save with Equipment-EX 1.3.3 and at least one outfit containing clothing. Check the same launch's TransmogEX RED4ext log for `Read-only Equipment-EX handoff` with nonzero outfit and part counts, then exit normally. This verifies that the game-owned Wardrobe system can pass Equipment-EX item and slot data to TransmogEX's native methods. The check reads the loaded outfit list and reports counts.

Install the direct-install package. To test the save-owned catalog, load a disposable migrated save and compare `WardrobeSystem.GetSavedPresetCount()` with the number of named Equipment-EX outfits. Create, edit, copy, and delete an outfit, then make and reload a manual save. Check the TransmogEX RED4ext log for the expected restored record count and `initialized: yes` before Equipment-EX sync.

For a separate stock handoff diagnostic, make a copy of a save with an initialized catalog. With the game closed, restore both stock Equipment-EX scripts and move `PresetMigration.reds` out of the game's script directories. Keep the TransmogEX Release build installed. Load the copy, create an outfit, and make a manual save. Close the game and reinstall the full package. Load that manual save and check for a verified catalog backup and for the TransmogEX-saved list to return. The equipped appearance should stay in place.

To test uninstall preparation, use a separate disposable migrated save. Equip a reserved outfit, close Wardrobe, then choose **Prepare for Uninstall** and **Confirm** in the CET overlay. Look for the verified `uninstall-*.txex` backup and committed uninstall transaction in the native log. Reopen Wardrobe and verify that ordinary outfits still equip and the reserved ones are gone. Quick-save and check that the panel still asks for a manual save. Use **Save Game** to create a new manual save in the same session, then check for **Ready to remove** and `uninstall_manual_save_confirmed`. Reload the manual save and look for `uninstall_prepared_catalog_retained` with no migration or reservation recreation. The success notification is session-local, and the preparation state persists in the save.

Migration starts automatically on eligible loads. Use two disposable saves with different Equipment-EX outfit lists. For each, check the native log for a verified backup and a committed replacement, then make a manual save and reload it. Expect different catalog IDs and backup directories for the two saves. Each reload should report the corresponding restored ID and schema. Backups under the plugin's `cache/<catalog-id>/` directory record the engine's save-format and game version numbers from the source restore. Backups of any later catalog differences are stored alongside the original.

1. Build, run CTest, and stage the Release artifact. Keep it in the repository until a runtime test is agreed.
2. With the game closed, [deploy the staged build](deployment.md) for the agreed test. The tester disables the reference underwear remover and overlapping shower and toilet clothing features in their mod manager. Keep Make Immersive Showers Hygienic (Again) enabled when testing hygiene.
3. The user launches and exits the game. Check `red4ext/logs/` for `TransmogEX initialized`, `r6/logs/redscript_rCURRENT.log` for compiler success, and Codeware's TransmogEX log under `r6/logs/mods/` for the `[Underwear]` permission and suppression logs. Use logs from the same launch. [RED4ext logging](https://docs.red4ext.com/mod-developers/logging)
4. Test both V body variants on new and existing saves. Toggle **Off → On → Off** across returns to the main menu in one launch. Compare character creation and gameplay with the game baseline while the censor is on. With it off, check first person, Immersive Third Person, mirrors, inventory and store previews, Photo Mode, and character creation.
5. Reproduce the Immersive Way shower after the clone respawns. Exercise a quest dress and undress transition, change outfits, return from the wardrobe preview, then reload. Confirm custom garments and unrelated characters retain their appearance.
6. Verify the required Equipment-EX import through the offline missing-dependency check. Record the runtime results and the clone's observed path in [compatibility notes](compatibility.md) before marking the feature release-ready.
7. Open Wardrobe from Inventory and an apartment wardrobe. With **No Outfit** selected, confirm **Save Outfit** opens the original dialog. Select a regular preset, hover a different row, and start editing with **Edit Outfit**. Change clothing and check that the chosen preset stays checked, other rows offer no hover or actions, and the list still scrolls. Save and verify persistence. Repeat with a CET-created preset that appears in Wardrobe and verify **Close** restores the prior appearance. Check that the yellow reserved labels survive scrolling and reopening, and that **Nude** offers no edit or delete action. Outside editing, change clothing and confirm **Save Outfit** returns. Use a disposable save for bulk deletion and mod-removal tests. With two consumer mods, verify owner updates and rejected writes from the other mod.
8. Exercise the vanilla H10 shower, its scripted Playing for Time shower, apartment showers recognized by their enter action, a standard NIF shower, a Flushing Etiquette seated toilet, and The Immersive Way and Lizzie's variants. Check accessory retention, pose switching, immediate exit, save reload, and the censor setting. Verify that standing flushes leave clothing alone and that hygiene and relief still run once through the original integration.
9. Confirm the input loader merged `TXEX_EditOutfit` into the UI menu context. Use the loader log under `red4ext/plugins/input_loader/` and inspect its generated context and mapping files from the same launch. With Z or Y/Triangle, check that **Edit** changes to **Save**, that **Cancel Editing** appears, and that both hints stay visible over the clothing grid. Check that only the split controls are visible in the action row. Use **Close** and repeat the shortcut on the same preset. Repeat with **Z → Esc → Z** without changing clothing. Confirm the draft reopens with the saved appearance. Test saving by shortcut. Test Back with a popup open, with search focused, and during a draft on both Wardrobe entry points. After a successful cancellation, the next Back should close Wardrobe. If the installed loader fails on 2.51, use Input Loader 0.2.7 through the mod manager. [Input Loader 0.2.7](https://www.nexusmods.com/cyberpunk2077/mods/4575?tab=files)
10. For the 2.51 preview deformation comparison, launch the currently deployed build with the full All The Rigs – Fem V package disabled in Vortex. Compare Inventory and Wardrobe on the same save before installing the staged UI build. If deformation persists, repeat with TransmogEX and any dependents disabled and record the results in the compatibility notes.
