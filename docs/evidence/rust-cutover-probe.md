# Two-plugin Rust cutover probe

This probe packages both project DLLs and scripts for Cyberpunk 2077 2.51. It adds a trace for the game-owned Wardrobe system's detach callback beside the existing Codeware session-ending trace. The trace comparison is the gate for moving the cleanup signal.

## Offline verification

- Rust 1.101.0 built both plugin DLLs in Debug and Release with MSVC 14.52 and libclang 22.1.8. Cargo built the pinned `red4ext-rs` SDK and C++ adapters with static MSVC linkage. The Release stage checked the x64 loader exports and the filename-relative PDB for each DLL.
- The new Cargo workspace passed six engine-independent tests in Debug and Release. The uv tooling passed eight Python tests. The five CET fixtures and both release workflow fixtures passed. The comparison CMake presets passed all 12 tests in Debug and Release before the source moves, and the Release suite passed again after staging was updated.
- The repository-local 2.51 SCC fixture compiled both redscript trees with Equipment-EX, Codeware, other copied dependencies, and the existing API consumers. Test output was written to the repository fixture.
- The Pillow atlas kept the previous CR2W JSON and texture dimensions. All nonempty alpha-mask bounds agreed within two pixels per edge with the former System.Drawing renderer on the shipped icons. WolvenKit 10.0.0-beta.1 indexed the shared icon archive and the Washroom archive separately. The probe ZIP inventory and SHA-256 verified, and the legacy deployment fixture restored byte for byte after rollback.

## Runtime verification

On December 27, 2026, the 01:50:41 RED4ext log for Cyberpunk 2077 2.51 reported both DLLs loaded and ArchiveXL 1.29.4 available. The first probe then stopped at startup when Immersive Washroom's adjacent archive registration called `RedString::from(&str)`. The resolver dialog reported `2065762423` (`0x7B210877`). The nested SDK at `a34f0ad0a9e4` identifies it as `CString_ctor_span`, and the installed 2.51 address map does not contain it. [Upstream 2.51 address-map findings](https://github.com/wopss/RED4ext/issues/171)

The revised probe places both archives in `archive/pc/mod/` and removes the RTTI archive registration from both DLLs. Each DLL still registers its adjacent script tree. The probe records load attempts with save recovery disabled.

Compare `wardrobe_detach_candidate`, `session_ending`, and the save-source records when leaving a session and loading another save. Check that the outgoing detach appears once and the next restored session consumes only its own fingerprint. Existing data shows that a successful stream read can precede a failed world restore. [2.51 save-stream investigation](2.51-save-stream.md)

The December 27, 2026 02:01:57 launch loaded both plugins, compiled their installed redscript trees at 02:02:11, and unloaded both cleanly at exit. Both restored sessions consumed the distinct fingerprint from their own load attempt. The probe logged a detach with session zero before the first load.

| Exit route | Codeware `session_ending` | Wardrobe `wardrobe_detach_candidate` | Delay |
| --- | --- | --- | --- |
| Quickload | 02:04:01.145 | 02:04:02.212 | 1.067 s |
| Main menu | 02:04:55.629 | 02:04:56.748 | 1.119 s |

Detach fired once per outgoing playable session, after Codeware had already cleared the Wardrobe state. Keep the earlier callback for cleanup that belongs before teardown. A replacement needs equivalent timing on both routes. The launch did not exercise Washroom icons or camera, apartment transitions, or provider standby.

The December 27 22:06:20 TransmogEX log recorded two distinct save catalogs and restored fingerprints, with clean cleanup between sessions. Redscript compilation completed at 22:06:26. The player confirmed equipping a preset at a physical apartment wardrobe and seeing the list refresh after switching saves. The log confirms session and catalog turnover. Preset application and the visible list were confirmed by the player.

## H10 presence probe

WolvenKit 10.0.0-beta.1 decoded stock 2.51 streamingsector hash `4364295380227177562` from `basegame_3_nightcity.archive`. Its `worldInteriorAreaNode` named `interiorArea_004` carries a `worldLocationAreaNotifier` for `TC_Player` with district ID `Districts.VApartment`. The probe samples the current district exposed by the player's PreventionSystem. It publishes position-independent transitions after session readiness and clears the snapshot before session teardown. The stock notifier-to-district handoff, entry and exit threshold, and load-inside behavior still need live verification. [NativeDB](https://nativedb.red4ext.com/)

The December 27 22:27 launch compiled redscript. The CET `gamelog.log` recorded H10 entry at 22:28:47, hallway exit and standby at 22:28:57, and re-entry at 22:29:17. Quickload cleared H10 at 22:29:27. The second restored session entered standby and did not report H10 before returning to the menu. The player confirmed the washroom prompts paused in the hallway and returned on re-entry. H10 load-inside reconciliation still warrants a save taken inside the apartment.

The log also showed delayed entry samples on different worker threads. The expanded probe uses the delay callback only to queue a generation-tagged scriptable-system request. A request from an ended session is discarded before reading the player or dispatching an event.

## Rental apartment presence probe

The December 27 WolvenKit inspection used the installed 2.51 `basegame_3_nightcity.archive`. The default streaming block identifies the quest sectors by apartment prefab NodeRef. Each sector contains a `worldTriggerAreaNode` named `dlc6_apart_*_tr_apartment` with an enabled `worldLocationAreaNotifier` on `TC_Player`. The probes use the district IDs from those notifiers. The nearby generic interior, lobby, and no-combat triggers serve other roles. [Streaming block and sector reference](https://wiki.redmodding.org/cyberpunk-2077-modding/for-mod-creators-theory/files-and-what-they-do/file-formats/the-whole-world-.streamingsector)

| Apartment | Quest streaming sector basename | Notifier district |
| --- | --- | --- |
| Northside | `quest_e989f01e17834aea` | `Districts.NID_apart` |
| Japantown | `quest_b0ee5744da29cf3b` | `Districts.JPN_apart` |
| The Glen | `quest_ca115e9713d725d7` | `Districts.Glen_apart` |
| Corpo Plaza | `quest_af967b8e1824f186` | `Districts.Corpo_apart` |

The expanded scripts compiled offline against the copied 2.51 bundle and installed mod stack. The five native comparison CTests passed. Live doorway crossings, elevator and hallway boundaries, and load-inside reconciliation remain pending for the rental apartments.

## Save restore and fixture retest

The December 27 23:09–23:28 test reported missing prompts after loading inside all five apartments. The CET log shows standby after a restored session and a transition when the player crosses the doorway. All five stock apartment keys appeared during gameplay. Restores can report a surrounding district until the entry notifier fires. The revised probe projects the five cooked trigger outlines into world space using each instance's position, rotation, and scale. It checks the footprint and vertical span while reconciling a restore, then defers to stock district changes after the notifier takes over. Recorded player positions at the toilet approaches fell within all five corresponding volumes. The same samples shifted down 20 m and points shifted 25 m east were rejected.

| Apartment | Toilet test in CET `gamelog.log` |
| --- | --- |
| H10 | Seated workspot at 23:10:15. Stand-up ended short of the authored endpoint. |
| Northside | Selection at 23:23:37 was rejected by the floor or path check. |
| Japantown | Selection at 23:20:22 timed out before the standing approach or turn completed. |
| The Glen | Seated at 23:26:59 and walked clear after stand-up. |
| Corpo Plaza | Two selections at 23:16 timed out before the standing approach or turn completed. |

The Northside, Japantown, and Corpo Plaza fixture-origin roots used a half-turn away from the prompt-side standing area. The probe corrects that specific default rotation and logs floor and path failures separately. The revised alignment requires live testing. The shower entry still uses the stock interaction label. No custom shower camera entry or successful towel restore was recorded during this test. Towel restore requires retained clothing and the corresponding pending outfit. Wardrobe devices resolve their location directly after load, and selections record the selected ID and whether Equipment-EX accepted it.

## Northside toilet and stock showers

The December 28 CET log shows that a save loaded inside The Glen recovered apartment presence before the player crossed a doorway. The Glen's toilet seated V and completed the walk-out. The player observed a closed lid there and an upright seat in Northside. Northside's selections at 16:08 and 16:11 stopped before playback because the shared approach point at `(-1507.2025, 2225.3770, 22.2000)` failed the floor check. The new Northside approach uses `(-1506.4128, 2226.7417, 22.2000)`, where the earlier selection passed its initial standing-floor check. The stock-root override retains floor and path validation. Verify pose contact and lid or seat clearance separately from approach. A fixture-specific entity and workspot are appropriate when the fixture needs a different clip, animation root, or moving prop. [WolvenKit workspot guide](https://wiki.redmodding.org/cyberpunk-2077-modding/modding-guides/animations/animations/abusing-workspots)

The 2.51 streaming data places the Northside shower using `mq000_shower.ent` and The Glen using `q203_shower.ent`. The stock NodeRefs for The Glen and Corpo Plaza use the `_dvc_shower` suffix. The adapter now checks the actual shower device on workspot start. An accepted shower choice near a registered fixture also qualifies once the player's workspot starts. The stock action continues to drive the shower scene, and a matched apartment shower enters the Washroom camera and clothing flow. Live handoff needs verification.

## First-party Rust cutover

The December 28 offline check used Rust 1.101.0, MSVC 14.52, libclang 22.1.8, and the copied 2.51 redscript bundle and dependencies. Both plugins now register their native methods through the Rust bindings. The fork patch provides VM output destinations, a fallible CName lookup, and length-aware engine string access. The nested SDK still supplies engine FFI. The 2.51 save-stream observer remains opt-in, and save recovery is a separate opt-in.

The Debug and Release suites each passed 12 Rust tests. The Rust backup writer matched the bytes emitted by the former C++ writer for the same catalog, read backup formats 1 through 3, and preserved the verified backup when replacement was blocked. CTest, Python and Lua checks, offline redscript compilation, and local release workflow fixtures passed. Live verification still needs to exercise registration, VM output values, camera input, and the restored-session observer.

The Windows x64 probe ZIP passed its checksum and archive integrity checks. The DLLs contained the names of all 32 declared native methods. The local deployment replaced only the two DLLs, verified both against the stage, and recorded the previous versions in `out/rollback/rust-native/`.

## SDK 1.1.0 for game 2.51

The fork's published SDK pin was `a34f0ad0a9e4`. The updated build selects `f9b8e142ef2c151025190fa0ab8210f3d94429bc`, which includes the 2.51 change at `a8387fdd`. The callback receives a nullable RTTI return-type pointer in the fourth argument. The fork's global and static registration now calls the SDK's function-map constructors. Pool release uses the SDK's allocator-specific dispatch, weak-count release follows the SDK's refcount allocator path, and localized strings read the SDK's length accessor for the new length/storage bitfield.

The installed `bin/x64/cyberpunk2077_addresses.json` contains the updated function-map and allocator relocations and `CString_Assign` (`3540716276`). The SDK's length-aware string constructor now uses this assignment entry. The older span-constructor hash `2065762423` was missing from the 2.51 map during the original probe. Live registration, argument handling, and cleanup on the updated SDK still need a game launch.

The Windows x64 release build and CTest passed with Rust 1.101.0. Calling `Query` and `Supports` on both DLLs outside the game reported SDK 1.1.0, loader API v1, and executable version `3.0.88.65183`. The DLL checks also verified the exports, static CRT linkage, and filename-relative PDBs.

The workspace pins the published fork commit `b2b6de67576b`, which carries the SDK pin and binding changes. A recursive submodule checkout supplies both revisions. The fork suite reported 75 passes and the same five failures on the original `6f3141eae55d` with SDK `a34f0ad0a9e4` and on `b2b6de67576b` with SDK `f9b8e142`. Those failures cover static method-name parsing, two hook detach fixtures, and array and hash-map capacity tests.

On December 29, a clean checkout from the two remotes built both standard Windows x64 release DLLs from the pinned revisions. The export and metadata checks passed, and all 32 redscript native declarations matched the Rust argument names, types, output flags, and return types. CTest passed. Calling `Query` on the existing game-installed DLLs still reported SDK 1.0.0. The existing game logs therefore do not exercise the SDK 1.1.0 build.

## December 29 Glen follow-up

The 20:21 SDK 1.1.0 probe loaded both DLLs and compiled redscript on 2.51. The Glen toilet log records a stable seated pose, camera input, and a completed walk-out. Quickload restored Glen presence at 20:28:58. The attempted showers acquired and released the camera within about a second. The player saw a first-person cough from the stock sequence.

Manual load and quickload both reported `saved_games_unavailable`, then `fingerprint=none` and `original_catalog_deferred` for ten Equipment-EX outfits. The Wardrobe editor attached to the split panel with zero TransmogEX presets. `FOLDERID_SavedGames` in Windows SDK 10.0.26100.0 ends in `b5b4-2d72e54eaaa4`. An offline shell lookup succeeded with that ID. The Rust test checks that Windows resolves it without requiring the game or creating a folder. The existing backup and save identity checks still govern catalog initialization.

WolvenKit 10.0.0-beta.1 decoded the five apartment interaction scenes. Each has **Take Shower** at node 47, the normal rearm hub at node 179, and a Refreshed reward on the stock leave branch. The follow-up keeps the stock choice and routes its accepted output through an Immersive Washroom fact to the rearm hub. Its standalone workspot references the installed standing shower pose by asset path and uses the registered fixture's pose anchor and a checked standing floor. The archive and redscript were verified offline. Fixture placement, clothing, effects, and exit behavior need a game test.

The follow-up probe passed CTest, the CET Lua fixtures, and the offline compile against the copied 2.51 script bundle and installed dependency set. The local deployment verified the eight changed runtime paths against the stage and saved rollback data in `out/rollback/standalone-showers/`. The save-stream observer is enabled and automatic save recovery is disabled for this test.

The 21:07 launch resolved `QuickSave-8` and carried its fingerprint to session readiness, but Wardrobe still deferred the ten stock outfits. The probe had been using the recovery feature flag to discard the fingerprint before ordinary migration. The fix preserves the verified identity for normal backup and migration and keeps mixed-catalog recovery behind its own gate. CET also logged `NeedsClothing requires 0 parameter(s)` on shower entry. The adapter now calls the parameterless query. The crash reporter's faulting stack was in population pooling and listed Johnny's hair rig and a CrT archive override. It does not establish why the native fault occurred.

## December 29 Glen shower camera

The 21:15 Cyberpunk 2077 2.51 probe migrated 10 Equipment-EX outfits after verifying the backup and mounted the Wardrobe panel at 21:17:20. The toilet confirmed its camera before the workspot started, reclaimed the view after the workspot took over, and completed the exit.

Both shower choices at 21:18 reached the standalone entry and workspot acknowledgment. After activation, both the camera component and the active view reported approximately `(-0.059, -1.249, 0.338)`, far from The Glen. The camera rejected the transform and the entry cancelled, which explains the fade back to first person. The logs do not establish why the component reported an offset near the world origin.

The follow-up establishes the camera relative to the authored shower pose before requesting the workspot. It checks the camera again during the workspot handoff and reveals the view once the owned pose is active and settled. Rejection logs include the camera origin and intended target. The revised handoff needs a live retest.

CTest, the CET fixtures, and offline compilation against the copied 2.51 script bundle passed. The local deployment verified the three changed scripts and saved their previous copies in `out/rollback/shower-camera-handoff/`.

The 21:30 retest reproduced the failure before the shower workspot was requested. The camera entity origin matched the intended shower world anchor at `(-1529.087, -969.429, 92.376)`. The component and active view both reported the local offset `(-0.059, -1.249, 0.338)`. The toilet camera set up and recovered from its workspot handoff in the same session. The next build corrects the shower component only when its reported position matches the local offset and misses the intended world position. It still requires the active view to reach the intended world position before starting the pose.

At 21:38 the Glen shower applied the coordinate correction, confirmed the view, entered the held pose, accepted camera movement, and completed **Leave Shower**. The screenshot showed the held pose, camera controls, and exit choice. The follow-up adds a covered exit cut, with clothing-dependent blackout timing shared with the toilet. That timing needs a live test with outfit retention both enabled and disabled.

In the 21:50–21:55 retest, the player reported that the interaction changes worked across the apartments tested. CET recorded completed showers in The Glen, Northside, and H10. The Northside toilet passed the floor check, started its workspot, held the configured pose, and completed the exit. The player reported incorrect seated placement. The logged player root coincided with the registered fixture origin at `(-1506.8584, 2224.8855, 22.2000)`. That trace verifies playback and its transform. Visual clearance at the bowl requires separate verification.

The screenshot shows the upright seat in front of V. WolvenKit 10.0.0-beta.1 identifies the stock fixture as `poor_bathroom_furniture_f.mesh`, node 175, instance 244 of `interior_-48_69_0_0.streamingsector`. The instance transform matches the logged root. In the exported mesh, the upward-facing bowl rim sits 0.42 m above the mesh origin and extends from 0.29 to 0.79 m along the fixture's forward axis. The stock workspot now moves 0.54 m along that axis while retaining the measured floor height and approach. This centers the root near the rim midpoint. The seated mesh contact needs a visual retest.

## Framework-only release probe

The framework builds its own prompt host and physical Wardrobe choices. Washroom supplies scene-specific rows and calls the framework's CET clothing bridge. In the copied 2.51 SCC fixture, the framework and independent consumer compiled without Washroom, both with the installed dependency set and with only ArchiveXL, Codeware, Equipment-EX, and TweakXL scripts. The combined layout also compiled with the installed dependency set. Live prompt selection, session turnover, and the new combined runtime handoff still need verification.

The standard release build now includes the same checked save-source observer used in the 21:15 proof of ordinary Wardrobe migration. Mixed-catalog recovery remains gated by its separate Cargo feature. The release keeps Codeware's `Session/BeforeEnd` contract while the earlier native teardown signal is tracked separately.

The 0.3.0-alpha.1 release candidate passed CTest, the CET fixtures, ZIP inventory and checksum checks, and the direct-install fixture using the original Equipment-EX 1.3.3 download. A fixture also suspended Washroom, upgraded back to the combined layout, and restored its original file inventory byte for byte. The local framework-only deployment verified 20 changed or suspended paths and recorded rollback data under `out/rollback/migration-framework-consumer/`. The live game test remains pending.

## Rust session lifecycle observer

Codeware 1.23.1 implements callback delivery as an `IGameSystem` registered with the game instance. Its session controller uses `OnWorldAttached` for BeforeStart, `OnGamePrepared` for Start, `OnBeforeWorldDetach` for BeforeEnd, and `OnWorldDetached` for End. At world attach it checks the stock Ink system requests handler's `IsPreGame` method. Ready uses the separate restore and new-game player-spawn paths. The installed DLL exports `Main`, `Query`, and `Supports`. The public subscriptions are available through scripting RTTI. [Callback implementation](https://github.com/psiberx/cp2077-codeware/blob/v1.23.1/src/App/Callback/CallbackSystem.cpp) · [Session controller](https://github.com/psiberx/cp2077-codeware/blob/v1.23.1/src/App/Callback/Controllers/GameSessionController.hpp) · [Game-system registration](https://github.com/psiberx/cp2077-codeware/blob/v1.23.1/lib/Red/TypeInfo/Definition.hpp) · [New-game Ready hook](https://github.com/psiberx/cp2077-codeware/blob/v1.23.1/src/App/Callback/Controllers/PlayerSpawnedHook.hpp)

The probe observes the stock `quest::QuestsSystem` through RED4ext. Codeware identifies its restored callback as hash `2048921710`, which the game's 2.51 address map resolves to RVA `0x2C42180`. That function appears once in the executable's read-only data, at slot `0x150` of the quest system table at RVA `0x48DC458`. The following neighboring entries each point to a unique implementation in that table. The stock scriptable-systems container has a shared no-op in the BeforeEnd and Start slots. [Codeware's address references](https://github.com/psiberx/cp2077-codeware/blob/v1.23.1/src/Red/Shared/AddressLib.hpp) · [Pinned SDK virtual methods](https://github.com/wopss/RED4ext.SDK/blob/f9b8e142ef2c151025190fa0ab8210f3d94429bc/include/RED4ext/Scripting/Natives/gameIGameSystem.hpp) · [Executable identity](2.51-save-stream.md)

| Session phase | SDK virtual method | Table byte offset | Target RVA |
| --- | --- | --- | --- |
| BeforeStart | `OnWorldAttached(RuntimeScene*)` | `0x110` | `0x2C3FEC0` |
| Start | `OnGamePrepared()` | `0x158` | `0x2C421C0` |
| BeforeEnd | `OnBeforeWorldDetach(RuntimeScene*)` | `0x118` | `0x2C40130` |
| End | `OnWorldDetached(RuntimeScene*)` | `0x120` | `0x2C40170` |

Disassembly confirms iteration over the game instance's system handle array at offset `0x38`. The world-attach dispatch calls slot `0x110` at RVA `0x1C2C799`. The preparation call at RVA `0x1C2F166` uses slot `0x158`. Detach walks the array in reverse, calling slot `0x118` at RVA `0x1C2E00E` before the slot `0x120` loop at RVA `0x1C2E190`. Distinct system positions within those loops can give the Rust and Codeware observations different timestamps.

The native probe checks the PE32+ build identity, vtable pointers, and entry bytes before attaching any hooks. It publishes the observer only after all four hooks succeed. The world-attach hook acquires the stock requests handler from the Ink singleton at RVA `0x55A4648`, using the weak-handle field at offset `0x370`. A missing or invalid classification skips the world. Generations are process-local. A detaching world can only update its own generation, and no engine object is kept alive between observations. Ready, pause, and resume stay on Codeware's scripting interfaces. [Ink layout reference](https://github.com/psiberx/cp2077-codeware/blob/v1.23.1/src/Red/Shared/InkSystem.hpp)

The probe logs phase, generation, and thread ID to compare delivery against Codeware. Wardrobe teardown still uses Codeware's `Session/BeforeEnd`. Live callback delivery and the timing required to replace that teardown remain open.

The standard and probe Release builds passed, along with CTest, both lifecycle state tests, and offline compilation of the framework-only and combined redscript sets. The local framework-only deployment on December 30 removed the temporary relay and verified the native probe DLL against the staged SHA-256. It retained the previously installed framework archive. The rollback is `out/rollback/session-lifecycle-native/`.

## December 30 Glen quickload and Wardrobe

The Steam 2.51 run with Codeware 1.23.1 installed the Rust observer. Native BeforeStart ran on one worker thread and Start ran on another for both the manual-save load and the quickload. Pregame was filtered. On quickload, the Codeware-triggered Wardrobe cleanup logged at 09:49:40.627, native BeforeEnd at 09:49:40.637, native End at 09:49:42.138, and Wardrobe's scriptable-system detach at 09:49:42.141. The subsequent save was associated with the new generation and reached `Session/Ready`. Direct save switching and return-to-menu timing remain untested for this probe.

The initial save restored The Glen from its trigger footprint. The framework-only installation suspended the Washroom runtime. The quickload logs end before another apartment-presence notification, so they do not establish whether the combined build restores Washroom interactions on that route.

Three accepted physical Wardrobe choices reached the old application path and returned false for `TXEX.Nude`. The old log did not identify the rejection gate. Physical choices now queue an engine request with the player identity and session generation, then check the live catalog, menu ownership and equipment eligibility at execution. The new trace records the rejection reason if one of those gates declines the request.

The player reported a hang after selecting an Equipment-EX outfit with clothing mods missing locally. The logs stop after the Wardrobe panel mounts and provide no stack for the hang. The original 1.3.3 loader tries each clothing part and uses the live outfit hash for selection. The TransmogEX overlay now checks live records before requesting item previews and applies only the eligible parts with current slot mappings. A partial load clears its selection and keeps all part IDs in the saved preset. The item-label and custom slot-mapping lookups also handle unresolved clothing records. The combined game test still needs to verify both fixes. [Equipment-EX upstream](https://github.com/psiberx/cp2077-equipment-ex)

## Stock Equipment-EX integration check

The player restored Equipment-EX 1.3.3. Both installed script hashes match the stock pair in the deployment tool. TransmogEX's full script set currently requires the patched catalog classes and `TXEX_*` methods. The copied redscript 0.5.32 compiler reported unresolved imports and methods against the stock pair. The installed Equipment-EX scripts were left intact during the comparison.

Direct `@wrapMethod` on `EquipmentEx.OutfitSystem` failed offline. An imported short name and a short name in the same module were unresolved. A dotted path and a quoted path were invalid annotation arguments. In 0.5.32, method annotations take an identifier from global scope. Classes declared in a module are entered in the module's symbol table, which body-level imports can access. [Compiler symbol registration and annotation resolution](https://github.com/jac3km4/redscript/blob/v0.5.32/compiler/src/unit.rs)

The same compiler accepted a wrapper on the game's `WardrobeUIGameController.OnInitialize` alongside stock Equipment-EX, a subclass of its public `WardrobeScreenController`, and an external Ink widget spawn using the subclass name. The probe only compiled those integration points. Runtime controller attachment and the independent preset panel remain to be tested.

The extracted `TransmogEX.EquipmentExOverrides` appearance adapter also compiled with the stock pair using only public calls. The framework-only and combined script suites passed with the current overlay and that adapter. The probe did not deploy, and the restored stock hashes were checked again after the build.

### Stock preset panel substitution

Codeware 1.23.1 exposes the spawned widget instance after resolving the controller specified in its library item name. Its synchronous callback runs before the widget attaches. The stock OutfitManager's controller fields are initialized through its layout callback and its screen's `Setup` call. The probe uses that spawn event to assign a replacement manager subclass. It matches `equipment_ex\\gui\\wardrobe.inkwidget`, the `OutfitManager` item, and the original controller type. Its catalog is read-only and outfit selection only changes the live appearance through the public Equipment-EX methods. [Codeware widget spawning source](https://github.com/psiberx/cp2077-codeware/blob/v1.23.1/src/App/UI/WidgetSpawningService.cpp) · [Codeware callback and controller APIs](https://github.com/psiberx/cp2077-codeware/wiki)

The fixture and its two TransmogEX dependencies compiled against all three untouched Equipment-EX 1.3.3 scripts, first with the minimum dependency stack and then with the copied broader mod stack. The game installation was left intact. The [runtime check](../testing.md#stock-equipment-ex-panel-probe) is pending.

The December 30 10:30 launch still loaded the legacy TransmogEX scripts and omitted the standalone fixture. RedRequire 0.2.2 grouped the unresolved `TXEX_StockCatalog` and `TXEX_*` bridge symbols under its “requires a newer Equipment-EX” message. The accompanying crash report places the main thread in that modal dialog until the watchdog stopped the game.

For the retry, the two legacy TransmogEX entry points were backed up under `out/rollback/stock-equipment-ex-panel-runtime/` and the three standalone scripts were installed under `r6/scripts/TransmogEXStockWardrobeProbe/`. All three Equipment-EX scripts still matched their stock hashes. An offline compile passed with 1,590 copied scripts, using the failed launch's input list with the legacy TransmogEX scripts removed and the installed probe added.

The December 30 retry compiled redscript at 19:50. Opening the wardrobe at 19:52 logged `preset_manager_replaced` and `preset_manager_ready outfits=11`. The screenshot shows the TransmogEX preset list, the Equipment-EX clothing grid and preview, and the selected `TXEX.Nude` row. Two application entries at 19:52:53 reported `skipped=0`. The log does not identify the number of input presses. This verifies the live panel handoff and preset application. Missing-clothing behavior and ownership of the saved catalog remain separate checks.

### Production catalog cutover

The release source now imports stock presets once or adopts a validated TransmogEX catalog from an earlier migrated save. The companion panel edits that catalog and delegates equipment and previews to Equipment-EX. Both release layouts compiled offline with stock Equipment-EX. CTest, the CET fixtures, and the direct-install ZIP fixture passed. The local combined deployment retired the standalone probe, verified both DLLs and the companion panel against the stage, and checked all three installed Equipment-EX hashes against stock. The rollback is `out/rollback/stock-equipment-ex-cutover/`. Live verification of a new import, existing migrated saves, preset edits, and Washroom clothing restoration is pending.

The December 30 21:01 Glen test showed the owned preset catalog and clothing grid. The player reported that row clicks had no effect and the active outfit lacked a selection. CET recorded the manager substitution with no later preset application. The follow-up checks each click against the revision carried by its row and restores the initial selection for older saves from the active Equipment-EX outfit. It prefers a matching stock preset identity, then the locked empty preset, then a unique appearance match. New selections and intentional deselections persist in the save.

### Preset toggle, create, and edit

The December 30 21:11–21:13 CET log records five completed preset applications, including `MAID` and `TXEX.Nude`. The player reported that checkboxes did not toggle and that confirming Create Preset left no new row, even after reopening Wardrobe. The previous popup closed regardless of the catalog result, so the log did not identify its failing write condition.

The follow-up derives checked rows from the current appearance, deactivates the outfit when its checked preset is clicked again, and refreshes the visible Ink rows. The popup closes after a successful catalog write and refreshes the list immediately. During editing, the selected preset remains checked and the clothing grid remains available. Cancelling restores the appearance captured before entering the draft. Active snapshots use typed reads of the Equipment-EX 1.3.3 outfit state and preserve the original item IDs and assigned slots.

Both redscript layouts compiled offline with stock Equipment-EX 1.3.3 and the copied dependency stack. CTest and the direct-install ZIP fixture passed. The combined local deployment changed three TransmogEX scripts and rechecked byte-for-byte equality of all three installed Equipment-EX scripts against stock. Rollback is under `out/rollback/wardrobe-edit-batch/`. Checkbox behavior, popup submission, and save/reload persistence await the [single-launch wardrobe check](../testing.md#game-feature-coverage).

### December 31 wardrobe selection and editing

The 00:05–00:06 Steam 2.51 run with Equipment-EX 1.3.3 logged complete applications followed by `selected=None active=true`, including the empty built-in preset. Two create attempts logged `appearance_unavailable`. The popup reached the write path. The previous checks compared the saved or captured item count with `ArraySize(system.GetUsedSlots())`. The trace did not record the individual counts.

The new adapter counts a local copy of the logical parts array used for capture. Selection still requires matching item IDs. The panel reuses the previous split action controls and updates them from the current stock row controllers on refresh. The top action switches between Create Preset and Edit Preset. The live result is pending. Both offline layouts, CTest and the direct-install fixture passed. The deployment verified four changed scripts and the three original Equipment-EX files. Rollback is in `out/rollback/wardrobe-split/`.
