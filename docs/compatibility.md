# Cyberpunk 2077 compatibility notes

## Cyberpunk 2077 2.51

The December 17 20:45 screenshot showed both ordinary and reserved **Nude** checked after selecting the reserved preset. Equipment-EX 1.3.3 compares outfit-part hashes for its stock checkboxes, so identical outfits can both match. The TransmogEX panel now checks the selected preset ID and uses the same ID for editing. The user verified the fix in the 20:54 launch. That session also migrated an eight-outfit legacy save with a verified backup, distinct from the earlier nine-outfit catalog.

The December 17 18:45 session confirmed that the direct panel and split buttons mount. The user reported that Esc closed Wardrobe during a draft. In Equipment-EX 1.3.3 the Inventory and apartment hosts close the menu from their own `OnBack` callbacks. The tracked Global script now routes both callbacks through draft cancellation first. The copied 2.51 stack compiled with both stock and patched sources. In the 19:33 retest, the user confirmed that Esc cancelled the draft, kept Wardrobe open, and allowed editing the same preset again. The TransmogEX log `transmogex-2026-12-17-19-33-45.log` records repeated `wardrobe_host_back_cancel` events. These events record the cancellation request and do not identify the input device or Wardrobe entry point.

The pinned Equipment-EX 1.3.3 replacement hands left-panel selection, drafts, and input to the TransmogEX redscript panel. The December 17 18:45 and 19:33 sessions verified the handoff and split-button visibility. The stock Equipment-EX reload of a prepared uninstall save was verified separately in the 13:35 session.

The native tests exercise distinct catalogs, backup failures and retries, and uninstall conversion. The CET regression verifies that a disconnected catalog blocks new reservations and owner updates, and that ordinary outfits survive registration under the same display label. The logs show successful automatic migrations of legacy saves with eight and nine ordinary outfits under separate catalog IDs. One migrated catalog was manually saved and reloaded. Fresh-game migration and a full controller pass through both Wardrobe entry points remain outside the recorded prerelease coverage.

The December 17 14:00 Wardrobe retest logged `wardrobe_split_mount_failed` with no input-validation failure. The stock Save Outfit fallback continued to save drafts. The follow-up mounts the retained button widgets from the game update, then checks their parentage on the next update. Split controls still need a runtime check.

The December 17 13:42 launch verified typed preset rows in Wardrobe. The player showed a selected ordinary preset, a yellow reserved label, and the locked list with Save and Cancel Editing hints. The draft used the stock Save Outfit row. The lock sprite was absent, so the current build uses the yellow label as its reserved marker. Split controls still need a fresh runtime check.

The December 17 13:35 removal test loaded the confirmed manual save with stock Equipment-EX 1.3.3 and RED4ext 1.32.1. The loader compiled successfully without loading TransmogEX. The player reported that the TransmogEX presets were gone and Wardrobe selected **No Outfit**, matching the earlier deactivation of the reserved outfit.

The December 17 13:24 launch recorded `uninstall_manual_save_confirmed` at 13:27:08 in the prepared session. The uninstall transaction retained nine ordinary outfits and verified its backup before removing the active reserved outfit. The game was then configured for a separate stock Equipment-EX reload of that manual save.

The December 17 13:09 launch verified uninstall preparation and reload. The native log recorded a verified uninstall backup, a reduction from ten outfits to nine, and deactivation of the active reserved outfit. Reloading the manual save retained nine ordinary outfits and skipped migration. The new confirmation hook uses the 2.51 Save Game menu's `OnSavingComplete` callback and captures the menu's manual save state before its completion handler clears it. The callback signature and state were checked against the repository-local 2.51 script bundle. In-game confirmation still needs verification.

The December 17 12:34 launch verified automatic migration for one disposable save. TransmogEX verified its original backup and committed the nine-outfit catalog. After a new manual save, the same catalog ID and schema 1 restored ten outfits, including the newly registered reservation. The restored parts matched Equipment-EX. The native log contained one migration and one restore, so a separate saves comparison remains open.

The December 17 12:10 launch verified the structured TransmogEX RED4ext log. It recorded two save restores with save format 277 and engine game versions 2500 and 2510. Both reported zero saved TransmogEX outfits, `migrated=no`, bridge revision 2, and `migration_disabled`. Equipment-EX loaded nine outfits with no invalid parts. These runs exercised the stock catalog path.

In the December 17 11:53 launch, the player edited an outfit and successfully reloaded a manual save. The native log recorded two Equipment-EX reads with no invalid parts. Neither read reached the migrated catalog branch. The updated bridge logs both the migration flag and the restored record count before it chooses a path.

In the December 17 11:44 launch, the player reported a successful wardrobe and reload test. The native log recorded two Equipment-EX reads with no invalid parts. That launch did not emit the saved catalog count. The updated bridge reports the count and initialization status in the native log before syncing.

The player reported a successful follow-up test of reserved preset registration and reload. Bridge revision 2 adds a persistent outfit catalog to the TransmogEX save system and attaches it only to the live Equipment-EX state after migration. Equipment-EX remains the source for initializing and applying outfits in this revision. The bridge's persistence and write coverage still need a game test.

The package uses the RED4ext 1.32 script API to register `Scripts/` relative to `TransmogEX.dll`, following the directory layout inspected in the installed Codeware 1.22.1 package. RED4ext resolves relative registrations from the plugin DLL's directory. [RED4ext script path resolution](https://github.com/WopsS/RED4ext/blob/master/src/dll/Systems/ScriptCompilationSystem.cpp)

The December 17 10:25 launch verified the new layout on Cyberpunk 2077 2.51 with RED4ext 1.32.1. The logs `red4ext-2026-12-17-10-25-10.log` and `redscript_r2026-12-17_10-25-19.log` confirm successful compilation from the plugin's `Scripts/` directory and a clean TransmogEX unload. The player confirmed Wardrobe worked in game. [RED4ext 1.32.1 release notes](https://github.com/WopsS/RED4ext/releases/tag/v1.32.1)

At 17:44 on December 16, RED4ext loaded TransmogEX but aborted startup because the deployed DLL predated the six migration declarations in `NativePresetService.reds`. The launch stopped during script validation, before save loading. The rebuilt DLL passed RED4ext validation in the 17:48 launch.

The optional Equipment-EX catalog adapter is pinned to the installed 1.3.3 source hashes. The migration module copies the catalog with timestamps and active parts, submits legacy reservation metadata to the native bridge, and requires a verified binary backup before asking the adapter to replace the list. Replacement checks the current catalog and active outfit before swapping the list. The compatibility build now starts migration automatically and records the catalog ID and schema in the save. The updated automatic path awaits a two-save runtime test. [Offline adapter procedure](development.md#compile-the-equipment-ex-catalog-adapter-offline)

The 17:48 launch verified the opt-in migration on a disposable autosave. The TransmogEX log `transmogex-2026-12-16-17-48-41.log` records 9 source outfits and 39 valid parts, a verified binary backup, and a successful catalog replacement. The user confirmed Wardrobe worked after making and reloading a manual save. The reload reported 10 outfits and 39 valid parts without a second migration, and RED4ext logged a clean plugin unload. The test marker was removed after the run.

The native preset bridge uses RED4ext member-function registration. On the December 16 15:00 launch, the native log recorded 9 outfits, 39 parts, and 0 invalid parts from Equipment-EX 1.3.3. The game then stopped on missing SDK hash `859968306` (`Memory_Vault_Free`). The 15:08 launch read the same data with the game allocator, then stopped on missing hash `1884624092` (`ISerializable_Unregister`). The installed address table lacks both entries. The probe now calls namespaced native methods on the existing game-owned Wardrobe system through its `ScriptableSystem` base, avoiding the temporary native object. In the 16:50 launch the autosave loaded, the probe again read all 39 parts from 9 outfits with 0 invalid parts, the user switched outfits in Wardrobe, and RED4ext shut down normally. This verifies the read-only handoff. Equipment-EX still owns the persistent outfit list, and the migration write path requires separate verification. [RED4ext native member registration](https://docs.red4ext.com/mod-developers/adding-a-native-function)

Inspected on 2026-12-15. The installed executable reports product version 2.51 and numeric file version `3.0.88.65183`. Installed components include RED4ext 1.32.0, redscript 0.5.32, Codeware 1.22.1, Equipment-EX 1.3.3, ArchiveXL 1.29.1, TweakXL 1.13.0, and CET 1.39.2. The executable and updated mod versions come from the file resources and local script declarations. [RED4ext 1.32.0 release](https://github.com/wopss/RED4ext/releases/tag/v1.32.0)

The DLL declares `3.0.88.65183` in `Query` through loader API v1 and keeps the existing SDK pin. The installed 2.51 address map lacks the SDK hash for `CGlobalFunction_ctor`. Script diagnostics now use the installed Codeware API's `ModLog` and write to the TransmogEX channel under `r6/logs/mods/`. The DLL startup message still goes to RED4ext. [RED4ext address compatibility findings](https://github.com/wopss/RED4ext/issues/171)

Both CTest presets passed. The patched scripts and public API consumers compiled offline with the copied 2.51 script bundle and 1,584 installed and local sources. The available re INPUT Mod Loader 1.1.0 startup log and merged input files predate the update. Verify input merging, RED4ext startup, and the new script diagnostics log on the next 2.51 launch. [Input Loader 0.2.7 for 2.51](https://www.nexusmods.com/cyberpunk2077/mods/4575?tab=files)

The December 16 screenshot session shows the same Fem V deformation in Inventory and Wardrobe. In `red4ext/logs/red4ext-2026-12-16-10-25-58.log`, RED4ext rejected All The Rigs – Fem V `0.22.0-alpha.1` because its DLL requested the 2.50 runtime `3.0.88.46235`. Vortex identified the package as `ALL THE RIGS 2.50 Fem V` `0.21.0alpha1`. Its `archive/pc/mod/atr_player_rig_fem.archive.xl` patches `player_wa.ent` and redirects the female deformation rig and animation graph. The user reproduced the deformation with the full package disabled and also ruled out V Focus in their testing. The cause remains unresolved and investigation is deferred.

Equipment-EX 1.3.3 exposes the action row through `OutfitListEntryData.Action` and the preset ID through `Name`. Its outfit and part update callbacks refresh the virtual list, and both the Inventory and apartment hosts have an `OnBack` callback. The wardrobe update uses these interfaces, Codeware 1.22.1 widget APIs, and the existing merged `TXEX_EditOutfit` action. The copied 2.51 stack compiled offline and Lua tests exercised the draft transitions. Pointer and controller behavior, lock-icon layout, and rendering after row recycling await an in-game check.

In the December 16 11:48 launch, REDscript compiled and CET loaded TransmogEX. The wardrobe still showed **Save Outfit** and the raw `TXEX.NUDE` ID when that preset was equipped. The follow-up reads the native virtual row's data directly and uses the stock checkbox and label as fallbacks. It applies changes after Equipment-EX's row-data and refresh callbacks. Offline compile and Lua tests passed. The visual result needs a fresh launch.

In the 11:58 launch, the reserved label and Edit hint appeared, but the action row displayed **Save / Close** outside a draft and the Edit shortcut had no visible effect. The merged input files include `TXEX_EditOutfit`. The follow-up passes draft mode as an explicit boolean, mounts the split buttons only during a draft, and queues input without using empty CET names as state or command sentinels. The updated behavior needs a fresh launch.

In the 12:19 launch, the user confirmed the action row and shortcut worked. They reported that the stock frame showed through the draft buttons and that Z could stop responding after clicking **Close** on the same preset. The refinement hides the stock row widgets during a draft, clears focus before removing the draft controls, and uses Ink's `OnPreOnRelease` callback for the existing shortcut. The in-game result is pending.

The 12:40 crash report for **Z → Esc → Z** records an access violation in the game's slab allocator on `redDispatcher8`, with `gamePuppetUpdaterSystem` on the stack. Equipment-EX 1.3.3's `EquipItem` cycles the visual attachment even when the item is already equipped. The follow-up opens the draft without saving a temporary outfit or loading the selected preset again. Cancelling updates only the clothing that differs from the captured preset. The crash recurred after this change.

The crash recurred in `20261216-125517-crash-tid22628-01.txt` with the same faulting allocator instruction. This time the stack includes `ink::ControllerProcessor::PassiveTick`. The wardrobe now keeps each draft button panel under the virtual row that owns it and changes its visibility across drafts. Its callback target has a screen lifetime and stays separate from the panel.

The 13:02 report records a fault in the same allocator during text layout for Equipment-EX's `FilterName` row label. The launch also produced a redscript warning about the split panel's parent comparison. The follow-up compares widget references of the same type and defers mounting the split controls until a draft begins. In the 13:09 launch, CET logged that TransmogEX's wardrobe UI hooks were disabled. The user opened Wardrobe on the same save and rapidly switched presets without a crash. [Diagnostic procedure](development.md#isolate-wardrobe-ui-crashes)

In the 13:14 launch with the corrected UI enabled, the user rapidly repeated **Z → Esc → Z** on the same preset without a crash. Both comparison launches ended with normal RED4ext shutdowns and generated no new crash reports. The results point to the earlier draft button bar lifecycle. The exact origin of the allocator fault remains unconfirmed.

If the split action row fails widget validation, TransmogEX keeps Equipment-EX's stock row visible until Wardrobe closes. The draft's **Save Outfit** click uses the same save operation as the shortcut. The Lua regression test simulates a failed mount. A native crash still requires the stock Equipment-EX comparison. [Diagnostic procedure](development.md#isolate-wardrobe-ui-crashes)

## Cyberpunk 2077 2.50 baseline

Inspected on 2026-12-14. All game paths below are relative to `C:\Program Files (x86)\Steam\steamapps\common\Cyberpunk 2077`. The existing logs establish the local baseline and the [first TransmogEX smoke-test result](#default-underwear-removal).

| Component | Observed version | Local evidence |
| --- | --- | --- |
| Cyberpunk 2077 | 2.50, executable version `3.0.88.46235` | `bin/x64/Cyberpunk2077.exe` fixed numeric version fields and the RED4ext loader log. |
| RED4ext | 1.31.1 | `red4ext/logs/red4ext-2026-12-14-01-54-25.log`. |
| redscript | 0.5.32 | Vortex's `vortex.deployment.json`. `r6/logs/redscript_rCURRENT.log` recorded successful compilation to `r6/cache/final.redscripts.modded` in the inspected run. |
| Equipment-EX | 1.3.3 | `EquipmentEx.Version()` in the installed `r6/scripts/EquipmentEx/EquipmentEx.Global.reds`. |
| Codeware | 1.21.6 | `red4ext/plugins/Codeware/Codeware.log`. Scripting declarations ship as `.reds` sources under `red4ext/plugins/Codeware/Scripts/`. |
| ArchiveXL and TweakXL | 1.28.13 and 1.12.2 | The same RED4ext loader log records both successful loads. |
| Cyber Engine Tweaks | 1.38.1 | `bin/x64/plugins/cyber_engine_tweaks/cyber_engine_tweaks.log` recorded it against executable version `3.0.88.46235`. |

The 2.50 build used `RED4EXT_V1_RUNTIME_VERSION_2_50` from the pinned SDK commit `73092eaace95f65a5859eaadef1da5bc4682f23e`. RED4ext 1.31.1 accepted that declaration through loader API v1. [Pinned runtime header](https://github.com/D-Naveenz/RED4ext.SDK/blob/73092eaace95f65a5859eaadef1da5bc4682f23e/include/RED4ext/Api/v1/Runtime.hpp) · [RED4ext 1.31.1 loader source](https://github.com/wopss/RED4ext/blob/v1.31.1/src/dll/Systems/PluginSystem.cpp)

## Native C++ standard

The pinned SDK sets C++20 as its minimum. MSVC 14.52 provides a production `/std:c++23` mode, which is the project baseline. The local compiler reports `_MSVC_LANG` as `202302L` in that mode and `202400L` under `/std:c++latest`. The latter tracks draft features, including partial C++26 support. CMake 4.2 and 4.3 map their C++23 setting for MSVC to `/std:c++latest` by default, so the project selects `/std:c++23` when that mapping is detected. [Pinned SDK build requirements](https://github.com/D-Naveenz/RED4ext.SDK/blob/73092eaace95f65a5859eaadef1da5bc4682f23e/CMakeLists.txt#L14-L18) · [MSVC 14.52 C++23 support](https://devblogs.microsoft.com/cppblog/msvc-build-tools-version-14-52-now-generally-available/) · [MSVC language modes](https://learn.microsoft.com/en-us/cpp/build/reference/std-specify-language-standard-version) · [CMake 4.3 MSVC mode selection](https://github.com/Kitware/CMake/blob/v4.3.1/Modules/Compiler/MSVC-CXX.cmake#L40-L44)

With compiler 19.52.37029, Debug and Release both built the pinned static SDK and plugin in C++23 mode and passed CTest. The original bootstrap also passed a local loader mock. The December 14 game run verified the DLL load, the REDscript compile, and the native diagnostics bridge.

## Loader and script lifecycle

| Layer | Readiness rule |
| --- | --- |
| RED4ext | The loader calls `Query` for metadata and `Main(Load)` during early initialization. Use the provided logger at load. For future calls into RTTI or other game services, choose a game state where the relevant service is ready. A player or loaded save may require an additional session event. |
| redscript | Compilation resolves modules, classes, and native declarations. In the installed setup, RED4ext recorded plugin loads before invoking `scc`. A compiled module can still need a live session and initialized systems when its functions are called. Resolve `GameInstance` and scriptable systems within that lifecycle and check that references exist before using them. |
| CET | Access `Game`, reflected game types, and `GetMod()` from `onInit` or later. Use session events for operations that require an attached player. Release retained player references when the session ends. |

These are readiness checks for each layer. Cross-mod calls should depend on the interface and lifecycle they actually need. [RED4ext custom game states](https://docs.red4ext.com/mod-developers/custom-game-states) · [redscript tooling](https://github.com/jac3km4/redscript) · [CET lifecycle guidance](https://wiki.redmodding.org/cyber-engine-tweaks/upgrade-guide) · [NativeDB](https://nativedb.red4ext.com/)

## Equipment-EX integration

The installed `r6/scripts/EquipmentEx/EquipmentEx.reds` declares `module EquipmentEx`. Companion files `EquipmentEx.Global.reds` and `EquipmentEx.Localization.reds` contain global wrappers and localization. The bundle checks for Codeware 1.21.4, ArchiveXL 1.28.12, and TweakXL 1.12.2 through their `Require` methods. [Equipment-EX on Nexus Mods](https://www.nexusmods.com/cyberpunk2077/mods/6945) · [Equipment-EX upstream](https://github.com/psiberx/cp2077-equipment-ex)

| Need | Entry points observed in the installed bundle |
| --- | --- |
| Inventory and wardrobe | `InventoryHelper.GetInstance(game)` resolves the scriptable helper. `GetAvailableItems()` returns inventory UI data. The helper also exposes `GetPlayerItems`, `GetStashItems`, and `GetWardrobeItems`. |
| Find a saved outfit | `OutfitSystem.GetInstance(game)` resolves the scriptable outfit system. Use `GetOutfits()` for names, `HasOutfit(name)` to check existence, and `GetOutfitParts(name)` for saved parts. `OutfitState.GetOutfit(name)` is used internally by the system. |
| Equip an item | `OutfitSystem.EquipItem` accepts a `TweakDBID` or `ItemID` and an optional slot, and returns `Bool`. |
| Apply an outfit | `OutfitSystem.LoadOutfit(name)` applies a saved outfit and returns `false` when blocked or when the outfit is missing. |
| Save an outfit | `OutfitSystem.SaveOutfit(name, overwrite)` saves the active outfit. The overwrite argument is optional and the result is a `Bool`. |

Treat the installed bundle as the local source of truth and check signatures against the version a feature will support. Outfit persistence, player-session timing, and coexistence with other inventory wrappers still need feature-specific runtime verification. [Upstream OutfitSystem](https://github.com/psiberx/cp2077-equipment-ex/blob/master/scripts/OutfitSystem.reds)

`TransmogEX.Wardrobe` imports Equipment-EX's outfit types at compile time. The public `TransmogEX.Compatibility.IsEquipmentExAvailable(game)` query remains available as an uncached session-readiness check and calls Equipment-EX 1.3.3's `OutfitSystem.GetInstance`. The offline check with vanilla and Codeware reports the expected unresolved Equipment-EX import.

Before Equipment-EX became required, two user-launched December 14 tests verified the old optional detector at `Session/Ready`. The logs recorded an `Allowed` nudity permission and four controllable-V failsafe blocks with Equipment-EX enabled, and thirteen with it disabled.

## Codeware integration

The installed `red4ext/plugins/Codeware/Codeware.dll` exposes `Main`, `Query`, and `Supports` in its PE export table. TransmogEX uses Codeware 1.21.6 through its REDscript declarations for session events, preview puppet resolution, and bounded stack capture. [Codeware on Nexus Mods](https://www.nexusmods.com/cyberpunk2077/mods/7780) · [Codeware API wiki](https://github.com/psiberx/cp2077-codeware/wiki)

## Default underwear removal

Inspected on 2026-12-14 using a repository-local decompilation of the installed 2.50 vanilla bundle. The installed `r6/config/settings/options.json` declares `CensorNudity` as a pre-game setting. The module samples the effective permission from `IsNudityAllowed()` at the Codeware session start and separately on main-menu character creator initialization.

Offline verification passed with the 0.5.32 standalone CLI against vanilla plus Codeware, including the public API consumer. The installed 0.5.32 compiler DLL also compiled TransmogEX with a repository-local copy of all 1,565 source files in the last successful game compile.

In the user-launched December 14 test, `red4ext/logs/red4ext-2026-12-14-19-11-33.log` confirms plugin load and compiler success. `red4ext/logs/transmogex-2026-12-14-19-11-40.log` records `Allowed` at gameplay start and four controllable-V bottom failsafe blocks. Its first trace runs through Equipment-EX's outfit restore. The user confirmed the Immersive Way shower and supplied screenshots of the shower, Photo Mode, and a custom outfit in the wardrobe.

| Path | Evidence and status |
| --- | --- |
| Gameplay and save restore | Both equipment failsafes give the known default item and queue `OnUnderwearEquipFailsafe`. Vanilla restore and equipment requests can attach or project the same records via `AddItemToSlot` and `EquipVisuals`. TransmogEX wraps these paths and clears exact default attachments on restore and session readiness. Static and offline compile checks cover the hook signatures. |
| Menus and Photo Mode | The 2.50 wardrobe preview uses `SyncUnderwearToEquipmentSystem` and `RestorePuppetEquipment`. Photo Mode copies V's visible items through `PutOnFakeItem`. The first run visually passed Photo Mode and showed the custom wardrobe outfit. Character creation, store previews, and returning from the wardrobe preview are pending. |
| Immersive Way 1.7 | Its installed CET `init.lua` spawns `Character.TPP_Player_Cutscene_Female` through the dynamic entity system. The shower passed visually. The runtime log contains only controllable-V blocks, so the clone's exact appearance path and behavior after respawn are pending. [Immersive Way](https://www.nexusmods.com/cyberpunk2077/mods/30352) |
| Camera and outfit compatibility | Immersive Third Person 2.0.1 and Equipment-EX 1.3.3 are installed. Mirrors, camera variants, and the censor-on comparison are pending. Disable the reference Player Underwear Removal Extended CET 2.3.4 for smoke tests. [Immersive Third Person](https://www.nexusmods.com/cyberpunk2077/mods/32203) · [CET underwear remover](https://www.nexusmods.com/cyberpunk2077/mods/4605) |

The user reproduced a camera interaction on December 14 by forcing third person during an Immersive Way scene. Their screenshot shows the clone performing the shower animation and the original V, used as the free-moving first-person camera, clipping into the floor. The user also observed the camera passing through walls. This is tracked as a camera-mod interaction outside the underwear feature's scope. The suppression logs still contain only controllable-V blocks.

The older REDscript remover v2.2.2 provides regression cases for quest dress and undress, wardrobe changes, and paperdoll updates. The current feature keeps its exact-item guards. Reproduce a failure and trace its source before changing their scope. [REDscript reference remover](https://www.nexusmods.com/cyberpunk2077/mods/9264)

## Wardrobe and bathroom interactions

Source inspections for Cyberpunk 2077 2.50 cover the following entry points. Offline REDscript checks passed with the vanilla bundle and Codeware and with a repository-local copy of the installed stack (1,576 sources including API consumers). Both CTest presets passed the clothing, preset authorization, and plugin binary checks. The new CET behavior still needs a user-launched game test.

| Component | Source evidence |
| --- | --- |
| Equipment-EX 1.3.3 with CET 1.38.1 | `OutfitSystem` persists `OutfitState`, which stores a list of named outfits. TransmogEX stores reservation metadata in its separate save system. The local 0.5.32 annotation probe rejected direct wrapping of a class supplied by another mod. The CET adapter resolves the installed methods by reflected signatures. [Equipment-EX](https://github.com/psiberx/cp2077-equipment-ex) · [CET Override](https://wiki.redmodding.org/cyber-engine-tweaks/cet-functions/observers/override) |
| Vanilla 2.50 showers | H10 uses the `v_using_apartment_shower` fact. Playing for Time has a distinct workspot animation and quest flags. The apartment fallback pairs an accepted shower choice or shower-device start with an active workspot. The installed Showerpunk 2077 detectors and local vanilla declarations were used as references. [Showerpunk 2077](https://www.nexusmods.com/cyberpunk2077/mods/37432) |
| Native Interactions Framework 1.1.5 and Flushing Etiquette 3.3.2 | NIF reports `nif_scene_active` with value 5 for its shower and 15 for its chair. Installed Flushing Etiquette toilet projects use the chair interaction. The contextual toilet check uses `FEPlaces.IsAtToilet`. [Native Interactions Framework](https://www.nexusmods.com/cyberpunk2077/mods/21422) · [Flushing Etiquette](https://www.nexusmods.com/cyberpunk2077/mods/27902) |
| The Immersive Way 1.7 and Lizzie's variants | The installed scene data identifies pose components and entries passed to `PlayInDeviceSimple`. Lizzie's scenes use the same clone workspot path. The hygiene add-on observes the original shower and toilet bridge callbacks. [The Immersive Way](https://www.nexusmods.com/cyberpunk2077/mods/30352) · [Hygiene add-on](https://www.nexusmods.com/cyberpunk2077/mods/39263) |

The owner credential protects TransmogEX's update API, and CET guards Equipment-EX's standard outfit writes. Gameplay mods with unrestricted RTTI or native access share the game process. Removal of TransmogEX leaves normal Equipment-EX outfit data available. Removal and reinstallation still need verification with a copy of a game save.

The December 14–15 game logs show the first deployed build falling back to Manual after the outfit guard probe failed. They also record a missing wardrobe hint controller and a listener cleanup error from CET's handling of the blackboard method's output parameter. The repair compares outfit identities directly, captures the wardrobe controls after setup, and uses a typed redscript call for listener cleanup. The user reported interaction clothing working during the run. Preset activation and editing still need a fresh game check.

The December 15 follow-up run confirmed preset activation and the Edit hint. CET logged an inaccessible `m_outfitListDataSource` field during both reserved row rendering and Edit. The follow-up repair resolves the list and row fields through Codeware reflection and uses the game's `ico_locked` sprite. Editing, reserved row styling, and same-label replacement await in-game verification.

The next wardrobe run showed empty rows. The CET log reports `ToVariant: Invalid instance` before the built-in row renderer ran. The repair passes the live controller into redscript as a typed reference and boxes it there. Row decoration is guarded separately so Equipment-EX still draws its labels if reflection or icon work fails. The corrected behavior awaits in-game verification.

The next December 15 run showed the original labels again and one managed `TXEX.NUDE` entry where there had been two separately named Nude outfits. The same launch loaded re INPUT Mod Loader 1.1.0 as InputLoaderReborn. TransmogEX now ships its own `TXEX_EditOutfit` action through that loader and runs row decoration after the built-in renderer. The typed wardrobe accessors compile with and without Equipment-EX 1.3.3. Input delivery, hints, and decoration still need a fresh game check. [re INPUT Mod Loader](https://www.nexusmods.com/cyberpunk2077/mods/32486)

The 01:06 December 15 run showed a yellow **Nude** label and the **Z Edit** hint. The CET log confirmed delivery of the merged action and recorded that Equipment-EX's private outfit list controls were unavailable. In the repair, the TransmogEX-owned header buttons use Codeware 1.21.6's `SimpleButton` and `OnBtnClick`, using the local WEAVE extension as a UI reference. Edit snapshots the active parts via Equipment-EX 1.3.3's public outfit API and starts only after validating the header. The offline installed-stack compile and Lua regression checks cover the updated flow. A fresh launch is needed to verify the buttons, lock sprite, and restoration in game.

The user reported a native crash in the next launch on December 15. The call stack in the supplied diagnosis for `20261215-014201-crash-tid37668-01.txt` runs from Codeware's `CustomButton.OnRelease` through `CallCustomCallback` into the game executable. The wardrobe header now uses the stock `OnRelease` pointer event, with outfit and UI changes deferred to the CET update. Pending clicks are discarded when the screen closes or a different outfit is selected. The crash repair needs a fresh in-game test.

The 01:48 December 15 test confirmed that the header buttons open and save a draft and that the Edit shortcut opens the same draft. The shortcut now also saves during a draft. The hint uses the same draft state as the buttons and updates in place through the game's `ButtonHints.AddButtonHint` method. The Save hint still needs an in-game check.
