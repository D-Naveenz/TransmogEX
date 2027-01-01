# Cyberpunk 2077 compatibility

## Supported stack

TransmogEX targets Cyberpunk 2077 2.51, executable version `3.0.88.65183`, and Equipment-EX 1.3.3. The published alpha.1 baseline and manual launch results are recorded in the [2.51 prerelease evidence](evidence/2.51.md). Older source and runtime findings are in the [2.50 baseline](evidence/2.50.md).

| Component | Version or interface | Evidence |
| --- | --- | --- |
| Cyberpunk 2077 | 2.51, executable `3.0.88.65183` | Fixed numeric file version and the December 17 20:54 RED4ext log. |
| RED4ext | 1.32.1 prerelease baseline, 1.32.3 observed locally, loader API v1 | The December 28 16:24 loader log reports 1.32.3 and game 2.51. The plugin registers its adjacent `Scripts/` directory through the loader script API. |
| RED4ext SDK | 1.1.0, `f9b8e142ef2c151025190fa0ab8210f3d94429bc` | Includes the 2.51 runtime constant. Native callbacks receive `const rtti::IType*` for the return type. |
| Equipment-EX | 1.3.3 | Installed scripts and the two pinned stock hashes in the development backup command. The companion controller replaces the preset manager at widget spawn using Codeware. |
| redscript | 0.5.32 | Copied installed compiler. Stock and patched 2.51 stacks compiled offline with the public API consumers. |
| Codeware | 1.22.1 prerelease baseline, 1.22.2 observed locally | The December 17 20:54 loader log records 1.22.2. Session events, player previews, Ink widgets, reflection, and mod logging use Codeware's script interfaces. |
| Cyber Engine Tweaks | 1.39.2 | Installed 2.51 prerelease stack. CET provides the Lua adapter and uninstall UI. |
| Input Loader | Use a 2.51-compatible build | `TXEX_EditOutfit` is merged into the menu context. Inspect the input loader logs for the active launch. |

The rebuild passed the native, offline script, and direct-install fixture checks. The updated SDK bridge still needs a user-launched runtime check. [Cleanup verification](evidence/cleanup.md) · [SDK 2.51 change](https://github.com/wopss/RED4ext.SDK/pull/241) · [RED4ext 1.32.1](https://github.com/WopsS/RED4ext/releases/tag/v1.32.1) · [Input Loader files](https://www.nexusmods.com/cyberpunk2077/mods/4575?tab=files)

## Equipment-EX and session lifecycle

Resolve `OutfitSystem.GetInstance(game)` after `Session/Ready`. `GetOutfits()`, `HasOutfit(name)`, and `GetOutfitParts(name)` read the stock outfit list. `EquipItem`, `LoadOutfit`, and `SaveOutfit` apply or save clothing and can decline a request. The package uses all three stock 1.3.3 scripts. TransmogEX stores its own catalog. The compatibility adapter uses typed redscript reads of the stock 1.3.3 appearance and migration timestamp fields. This preserves the original ItemIDs and slots for saving and cancelling edits. The adapter compiled offline with stock 1.3.3. Its current UI integration awaits a live check. [Wardrobe verification](evidence/rust-cutover-probe.md#preset-toggle-create-and-edit) · [Equipment-EX source](https://github.com/psiberx/cp2077-equipment-ex)

## Rust cutover

The workspace pins the `red4ext-rs` fork at `b2b6de67576b` and its nested SDK at `f9b8e142`. The fork supplies the 2.51 VM callback signature, named `out` argument decoding, fallible CName lookup, and length-aware engine string access. The December 27 probe verified earlier DLLs and live script compilation. With Codeware 1.23.0, Wardrobe detach arrived about a second after `Session/BeforeEnd` on both tested exit routes. The first combined release keeps the earlier Codeware trigger. [SDK 2.51 verification](evidence/rust-cutover-probe.md#sdk-110-for-game-251) · [Probe launch evidence](evidence/rust-cutover-probe.md#runtime-verification)

Codeware 1.23.1 was observed locally on December 29. Its callback implementation maps the four core session phases to `IGameSystem` virtual methods. Those slots, their quest-system receivers, and the pregame handler lookup were checked against the installed Steam 2.51 executable for the internal Rust probe. [Native lifecycle evidence](evidence/rust-cutover-probe.md#rust-session-lifecycle-observer)

The December 30 Glen launch confirmed the four phases through the first save and quickload. Native BeforeEnd arrived 10 ms after Codeware's Wardrobe cleanup and before the engine's scriptable-system detach. This route supports continued timing investigation while Wardrobe cleanup stays on Codeware. A preset with missing clothing mods should apply only the available parts and leave the saved item IDs available for a later load. [Glen launch and wardrobe follow-up](evidence/rust-cutover-probe.md#december-30-glen-quickload-and-wardrobe)

Installed ArchiveXL 1.29.4 logged the successful mount of `red4ext/plugins/mod_settings/ModSettings.archive` on December 26, 2026. TransmogEX's own attempt to register adjacent archives on December 27 hit a missing engine string-constructor address in the pinned Rust SDK. The current stage uses `archive/pc/mod/` for both archives. [Probe launch evidence](evidence/rust-cutover-probe.md#runtime-verification) · [ArchiveXL registration support](https://github.com/psiberx/cp2077-archive-xl/blob/v1.29.4/support/red4ext/ArchiveXL.hpp)

## Default underwear removal

The feature reads `IsNudityAllowed()` at readiness and main-menu character creation. It suppresses V's known built-in underwear through the equipment and preview hooks. The historical checks and open camera and preview cases are recorded in the [underwear evidence](evidence/2.50.md#default-underwear-removal). Recheck the game setting and appearance on the current build using the [runtime procedure](testing.md#manual-runtime-smoke-test).

## Apartment fixture evidence

The December 29 21:15 probe confirmed Wardrobe migration on 2.51. The Glen standalone shower accepted both choices and entered the fade, then rejected the camera because the active view was far from the fixture. The revised camera handoff needs a live retest. [Glen shower camera](evidence/rust-cutover-probe.md#december-29-glen-shower-camera)

The December 29 21:07 probe confirmed the corrected save-path lookup on 2.51. The wardrobe still deferred migration because the verified fingerprint was withheld when recovery was disabled. That gate now applies only to mixed-catalog recovery. The same launch recorded a CET argument error during shower entry and a native population-pooling crash. Causation for the native crash is unresolved. [December 29 follow-up](evidence/rust-cutover-probe.md#december-29-glen-follow-up)

The December 29 SDK 1.1.0 probe loaded both DLLs and compiled redscript on game 2.51. The Glen toilet and its camera completed, and presence recovered on quickload. Both loads deferred Wardrobe initialization after the native Saved Games lookup failed. The same run showed the stock shower taking the camera back. The follow-up routes the five free-roam apartment choices to the Washroom and uses the corrected Windows SDK known-folder ID. Runtime verification of the follow-up is pending. [December 29 test and follow-up](evidence/rust-cutover-probe.md#december-29-glen-follow-up)

On 2.51, the H10 doorway test confirmed that `Districts.VApartment` activates the Washroom and that leaving restores the stock flush prompt. The four rental apartments have distinct stock player-channel notifiers in their quest sectors. Their district IDs were verified offline. Live doorway and restore behavior remain pending. [H10 launch evidence](evidence/rust-cutover-probe.md#h10-presence-probe) · [Rental trigger evidence](evidence/rust-cutover-probe.md#rental-apartment-presence-probe)

Interaction Camera uses the game’s stock `MouseX`, `MouseY`, `PhotoMode_MouseMove`, and `PhotoMode_MouseRotation` mappings from the local 2.51 input configuration. TransmogEX registers its actions in Exploration and InteractionActions and only handles them while it owns the bathroom shot. The live workspot still needs verification for mouse delivery, movement isolation, and callback cleanup.

### Apartment device icons

The local 2.51 `mappin_icons.inkatlas` export uses separate 2160p, 1080p, and 720p textures. The decoded shower and mirror tiles are 64, 32, and 22 pixels across, respectively. TransmogEX now uses those tile sizes, UV-based bounds, and the same slot order for its custom glyphs. The native textures serve as local references. The player confirmed in game that the wardrobe preset icon now matches the other prompt icons in size. Some fine detail is lost at the tested rendering resolution. Icon detail refinement is deferred, and the other resolution tiers still need visual checks.

The bathroom archive supplies a single atlas with toilet, towel rack, and preset sprites. TweakXL loads namespaced UI icon and caption records. TransmogEX uses the existing cyan world marker controller for its own pins. The December 26 H10 captures showed oversized glyphs and a toilet pin inside the tank. The revised atlas halves the glyph size inside each tile. Device pins now use 11 m on approach and 12.5 m on departure, with through-wall visibility bounded by the registered fixture footprint and floor. The toilet pin sits forward of the fixture origin, and pins stay visible when the prompt opens and hide after an action is selected. The optional trigger hand retains the 5.5 m and 6 m thresholds. The marker code registers only TransmogEX toilet and towel rack device pins. Doorway and exterior threshold visibility, toilet placement, interaction hiding, and both wardrobe HUD paths still need an in-game check.

### December 25 H10 toilet camera handoff

The 12:56 H10 capture confirmed all seven standard camera hints. The trace confirms the camera held its original position through workspot entry and accepted its first game action at 12:55:27. The capture shows the resulting out-of-room view while the seated prompt remains active. The camera now steps scalar controls through RED4ext, builds the world position from the original aim point, and rejects collapsed or discontinuous positions. The original shot remains available on Home. Live movement and reset still need a retest.

The 12:21 launch confirmed that the front view survives the toilet workspot handoff. The capture still showed blocky rendering around V's head, and the player reported that camera keys still had no effect. The new module uses Input Loader actions in the stock Exploration and InteractionActions contexts and sends the same action names to the standard HUD input-hint manager. The independent camera uses the default world render layer and reasserts the engine's third-person representation at workspot entry. Immersive Third Person 2.0.2 uses the same engine render-layer API when entering its own camera. The artifact's cause, HUD rendering, and live action delivery are unverified. [Input Loader 2.51 release](https://github.com/jackhumbert/cyberpunk2077-input-loader/releases/tag/v0.2.7)

The 11:49 launch on 2.51 confirmed the external camera before each of three toilet workspots. After each owned workspot started, the active camera moved about one meter toward the seated player and TransmogEX released the external view. The shower retained its external view. Earlier builds used Immersive Third Person's workspot exemption to preserve perspective through this transition. TransmogEX now reasserts its own front-facing camera during the first second of toilet entry if the workspot takes over, and checks the active transform again before marking the shot ready. Live camera ownership and controls still need a check.

### December 24 H10 runtime check

The 16:48 launch confirmed that both toilet choices display and that the towel rack restored the earlier outfit. At 16:51:18, V was still at the H10 seat root when the workspot camera moved roughly 23 km. The entry guard ended the workspot before the camera mode could activate. The new sequence acquires the independent camera under the fade and enters a single held pose. The old turn now happens while the screen is dark.

Manual H10 shower attempts were recorded as StoryShower. The adapter now checks the nearby regular shower and recognizes the shared H10 animation separately from automatic story playback. The missing markers used the generic static profile. TransmogEX now gives its markers a dedicated HUD profile and icon. These changes require a follow-up game check.

The 17:10 launch confirmed the new hand markers render, but they inherited a yellow quest tint and their H10 anchors were too close to the fixture models. The toilet recording shows a competing **Chair / Sit** prompt at about 5 seconds. At 17:14:13, camera setup released its view after a position mismatch and canceled before the seated workspot was requested. The revised build uses the actual camera component transform to verify the view, falls back to the gameplay camera if the view is in bounds, and keeps the yellow **Get up** row focused while the owned workspot is active. The H10 trigger anchors and cyan tint still need a visual check.

The 18:11 screenshots and logs confirmed that Interaction Camera opened for both H10 fixtures. V stayed at the toilet seat root, **Get up** initiated the exit, and V walked clear of the fixture. The toilet screenshot showed severe mesh stretching during the custom seated animation. The shower screenshot showed a complete player silhouette in the stock workspot. The toilet workspot now holds the original Q103 player bench clip `sit_bench_lean180__2h_on_lap__01` using the animation set referenced by both player rig entries in the stock 2.51 workspot. The new pose and closer framing still need a game check.

The December 25 launch initialized TransmogEX with the stock-pose archive. The previous redscript availability check still required the two retired custom animation sets, so the toilet menu yielded to stock Flush. The check now uses the stock workspot's animation dependency. The restored menu needs a runtime check.

The December 25 captures showed a headless first-person silhouette in the seated view and blocky artifacts in both bathroom scenes. Input Loader registered the camera mappings, but camera controls did not respond in either scene. Interaction Camera now uses Codeware 1.22.1's raw input callback, enables the third-person animation feature, and supplies a stock third-person head when the head slot is empty or uses the first-person head. The shot tries clear front and side angles before rear positions. Body restoration, control movement, and whether the blocky artifacts persist require a runtime check.

The 11:29 check confirmed the third-person head and front framing. The blocky artifact persisted around V and Codeware input still did not produce movement. The next build samples seven keys through RED4ext only in the foreground game and hides enabled stock first-person meshes during the external shot. The log distinguishes received keys from moves blocked by room geometry and counts any first-person meshes it hides. The render artifact and live keyboard behavior remain open for verification.

The 11:39 check confirmed that the native-input build opened its camera and disabled one stock first-person mesh in each scene. The keys still did not move the view and the blocky artifact remained. The revised build uses the native out-parameter convention already used by the location registry and logs key detection on both sides of that binding. It opens centered behind V for showers and ahead for toilets. The ineffective first-person mesh suppression was removed. The artifact source remains unconfirmed.

### Interaction overhaul reference inspection

Local WolvenKit Console 10.0.0-beta.1 indexing of The Immersive Way 1.7 identified `anims\elm_sit.ent` and `anims\elm_shower.ent`. The toilet wrapper references the stock SQ026 seated workspot. The shower workspot in that archive is a mod resource. Stock Q203 contains a player shower workspot candidate, but its pose and suitability for these rooms are unverified. The reference mod uses native choice-list structures for the HUD and Native Interactions registers the marker separately. FreeFly 2.4 moves the playable actor. TransmogEX uses a separate camera component.

The staged and deployed Immersive Third Person 2.0.2 files matched. Its saved API setting is enabled and its Lua API reports level 3. TransmogEX can request and release its own `perspective.keepThirdPerson` lease. Live handoff, marker visibility, and the fade sequence still require a game check.

Inspected the installed Cyberpunk 2077 2.51 depot. All five wardrobe devices and the bath towel props below were identified in vanilla streaming nodes. Adjacent hanging towels in The Glen and Corpo Plaza use one interaction per rack. The listed rack positions come from the prop transforms. The interaction helper sits below the prop and slightly toward the bathroom interior.

| Apartment | Wardrobe sector hash | Towel prop sector hash |
| --- | --- | --- |
| H10 | `4364295380227177562` | `4364295380227177562` |
| Northside | `15611859563811490150` | `16039832519782679612` |
| Japantown | `4623261021754050569` | `6449918657572513029` |
| The Glen | `14304010987067150620` | `7012542743460425258` |
| Corpo Plaza | `15276080032458234822` | `7835390005026704594` |

The seated candidates use vanilla 2.51 streaming geometry. H10 and Japantown fixtures are toilet entities. Northside, The Glen, and Corpo Plaza use nearby cooked bathroom mesh transforms and need in-game alignment checks. The standalone interaction checks the depot for the vanilla `q103__player__sit_bench_lean_back__sit_around__01.workspot`, indexed in the installed `ep1_2_gamedata.archive`. Bench entry, seating, and exit are pending runtime verification.

Showerpunk 2077 1.5.0 supplies source evidence for the H10, Northside, and Glen shower approach positions. The Japantown and Corpo Plaza registry entries use the vanilla shower device nodes. Native Interactions' shared shower fact, Flushing Etiquette's seated check, Immersive Way's clone workspots, and Showerpunk's Showcase Outfit bridge are optional compatibility signals. The physical wardrobe baseline keeps those optional signals inactive. The standalone prompts and fixture alignment need a new 2.51 smoke test.

The CET censorship button uses the installed `/gameplay/misc` setting `CensorNudity`. The installed game configuration marks it pre-game and immediately applied. CET attempts the runtime write and reads the value back, then reports the effective underwear change separately using the session snapshot. Confirm the in-game write and persistence during the smoke test.

On December 18, 2026, redscript compiled against a repository-local copy of the 2.51 vanilla cache with the required dependencies and with the installed bathroom providers and ThreadSwap. Debug and Release each passed the five CTest checks. These checks cover compilation and engine-independent behavior. The staged build still needs an in-game run.

The December 18 smoke test confirmed the physical wardrobe editor and the **Nude** shower switch. The old invisible wardrobe helper displayed a wardrobe prompt at the H10 rack and toilet. The follow-up uses the stock `ToiletControllerPS` and `Flush` action for the H10 and Japantown toilet entities. The installed TweakDB contains `ChoiceCaptionParts.ClothesIcon` and `ChoiceCaptionParts.UseIcon`. Independent prompt placement, menu ordering, and bench playback need an in-game check.

The optional calibration project targets the installed NIF 1.1.5 project format and editor lifecycle. Its class uses `worldIconPosition`, `workspotPosition`, and `workspotRotation`, and publishes completed edits through the TransmogEX CET module. NIF stores edits in its own project JSON. Editor save and relaunch behavior await runtime verification.

The December 18 17:53 launch confirmed the CET changes, wardrobe order and shirt icon, and H10 towel-rack placement, including the NIF editor preview. The toilet presented only **Flush**. The follow-up publishes **Use toilet** independently of marker loading and logs the seat request, playback request, and active workspot in the TransmogEX Codeware log. The H10 seat root uses the kitsch mesh's positive local Y direction. The base-game generic bench resource includes front-turn entry and exit clips. The corrected geometry and seated playback still need a runtime check.

The December 18 18:28 launch still displayed only the native H10 **Flush** prompt. The new menu uses the registry prompt anchor and suspends the supported toilet entity's interaction component. Its **Flush** row queues the stock `ToiletControllerPS` action. The NIF prompt position is editable at both H10 and Japantown. Menu replacement, stock flushing, and seated playback await an in-game check.

The December 18 20:43 H10 trace showed V reach the standing point and turn. The old floor-level placement shifted V about 37 cm upward and workspot activation never registered. The stock look-at marker used by that build includes an `entColliderComponent`. The replacement TransmogEX marker contains only the bench entry and seated fallback workspot components. The toilet fixture’s own collision remains enabled. Seating and stand-up placement still need in-game verification.

The December 18 23:26 H10 recording and CET log confirm the bench workspot bound and held V at the calibrated root. **Stand Up** appeared while seated, but the selection check still required a focused bathroom fixture. The fix uses seated state for prompt ownership and registers Back in the shared interaction context. Animated exit and final standing placement await a new in-game check.

The same recording shows first person before selecting **Use toilet** and limited look travel while seated. The installed NIF 1.1.5 editor uses positive left and negative right yaw bounds on `FPPCameraComponent`. TransmogEX now widens those bounds on the playable puppet while seated and restores the saved values if it still owns them at stand-up or cleanup. It requests the optional third-person lease before triggering the toilet workspot. Camera travel and lease timing await an in-game check.

The installed Immersive Third Person 2.0.1 settings saved during the recording show **API Access** off and no per-add-on blocks. Its workspot governor checks for a keep-third-person lease when the workspot starts, while third person is active. TransmogEX waits up to 0.4 seconds for the provider’s acknowledgement and then proceeds with the available camera. Enable **API Access** in Immersive Third Person’s API tab for the override. TransmogEX Settings shows when it is off.

Both December 18 23:47 H10 attempts confirmed the third-person lease and completed a seated cycle. The normal entry reached the bowl in about 0.3 seconds. The Q103 stock entry runs for 3.9 seconds, and the exit's motion extraction contains about 0.43 m of lateral movement. The new workspot schedules the entry as a normal clip and prefers the centered stock exit with the same name. Immersive Third Person's API exposes camera distance and offset with a read-only orbit, so TransmogEX uses its own camera entity for the front view. The revised clip selection, H10 contact points, and camera blend need another in-game pass.

The December 19 H10 run showed the normal entry request never bound in the engine's unanchored mode. The idle fallback bound immediately. The same-name exit still produced the exact Q103 end transform. This revision binds the animated sequence at a separate standing marker and uses the distinct player bench exit with about 0.74 m forward and 0.02 m sideways motion on both player rigs. The H10 seated root adds 8 cm forward and 5 cm left to the existing calibration. Both playback changes await a runtime check.

The December 19 06:07 H10 trace confirmed the animated workspot started at the standing marker, but V's heading and position stayed at that marker through the sit. The new entry uses a 0.6-second locomotion turn and checks the outward heading before binding a straight seated transition to the calibrated root. The original turn embedded in the Q103 clip no longer supplies V's world heading. The new sequence awaits a runtime check.

The installed Immersive Third Person 2.0.1 publishes CET API level 3 through `GetMod("immersive_third_person")`. Its `perspective.keepThirdPerson` lease preserves an existing third-person view at workspot entry. The provider’s governor respects the player’s perspective choice. The API exposes an explicit switch to first person, and an explicit switch to third person is unavailable. TransmogEX uses `camera.requestFraming` for temporary distance and releases both leases at interaction end. The Immersive Way 1.7 uses a FreeFly bridge for its camera. The TransmogEX adapter passed mocked lease tests and awaits testing in game.

The December 18 18:47 launch confirmed the replacement H10 menu and stock flush. CET logged one bench playback request and active workspot at 18:50:49. The player reported falling through the map and seeing loading screens. The session subsequently reloaded, and the log records no second seating request. The current implementation binds the workspot at its placed resource position and constrains its root Z to the detected floor plus up to 0.10 m. The game recovery trigger and the corrected playback still need runtime verification.

The December 18 19:22 trace records the H10 workspot becoming active while V remained about 1.6 m from the bench, followed by recovery. The approach and turn now use the player locomotion state's timed transform adjustment. The bench animation waits for the measured position and facing to match. Verify this sequence in game, including with the installed third-person camera mod.

The December 18 20:04 trace records repeated H10 approach requests that timed out before the turn request. The arrival check now measures horizontal distance separately from floor height and allows for capsule clearance. Timeouts report the remaining approach offset or identify the turn phase. In-game verification is pending.

The December 18 20:31 trace confirms that the approach and turn completed. The workspot became active with V still 0.70 m from the bench root, then floor-bound recovery ended the attempt. Seating now aligns V to the bowl before binding a player bench workspot and selecting its seated pose. The exit uses a separate standing point at the approach floor height. Position and exit behavior await an in-game check.

### December 21 workspot and archive

The installed Immersive Way 1.7 archive maps `anims\elm_sit.ent` component `elm_toilet1` to the stock `sq026__female__sit_bed_lean_front__sad__01.workspot` with an identity local transform. Its idle is `sit_bed_lean0__2h_hold_look_right__01`. Its H10 and Glen rows supply the new seat origins. The other apartment defaults use the locally inspected fixture transforms and await alignment checks. The source pose, generic bench descent and hands-on-lap rise were adapted into dedicated player-rig animation sets. The packed exit clips have 0.60 m of forward root motion. Sit Like a Lady 1.0 supplies stock-path animation replacements, so the new sets use unique TransmogEX paths. In-game contact, walking and coexistence still need verification.

WolvenKit Console 10.0.0-beta.1 rebuilt the four original project resources byte for byte before the workspot was changed. Console 9.1.1 reported success after omitting two entity resources, so the builder checks the converted output and the packed index. A deliberately invalid entity conversion failed without replacing the existing archive.

The standalone camera prototype uses TransmogEX's camera entity and the installed game's third-person representation API. It removes the Immersive Third Person framing and perspective leases. The prototype compiles against the local 2.51 script bundle. Full-body rendering from first person and return to the prior view require the live smoke test before adding camera movement input.

The December 21 11:14 launch compiled redscript successfully, then crashed with DirectX error `0x887A0001`. Report `Cyberpunk2077-20261221-111438-18836-32348` contains no recorded game session, and the launch logs contain no toilet or bathroom camera activity. The December 17 10:19 report recorded the same error on NVIDIA driver 621.47. These reports do not identify the failing graphics call. The bathroom smoke test remains pending.

The December 21 13:01 launch failed with an access violation in `world::RuntimeSystemWeather::GetWeatherState` while loading a saved session. Advanced Crash Reporter 1.7.0 named Immersive Third Person because the replacement `ep1\characters\entities\player\player_wa_fpp_ep1.ent` was on the stack. The deployed 2.0.1 archive and ArchiveXL sidecar matched the Vortex package byte for byte. WolvenKit indexed that entity replacement to Immersive Third Person alone among deployed mod archives. The two weather resources on the stack resolved to `basegame_3_nightcity.archive`. The launch logs contained no TransmogEX toilet or camera activity. The first report establishes the save-load fault and the loaded replacement.

The December 21 13:11 comparison used a byte-identical save with Immersive Third Person absent from the archive inventory. It faulted in `res::ResourceReference::EnsureLoaded`, called by `world::RuntimeSystemWeather::GetWeatherState` during `quest::WorldStateSystem::OnGameRestored`. Both reports named the same base-game weather resources. The pre-test TransmogEX deployment was restored for comparison.

The December 21 21:27 report lists the restored 12,288-byte TransmogEX bathroom archive and no Immersive Third Person archive. It faults at the same `GetWeatherState+0xCA` instruction as the 13:01 report and names the same two weather resources. The attached December 5 save matches the 13:18 crash attachment and differs from the December 20 save used in the first comparisons. The save-restore crash reproduces across two save files and with both the redesigned bathroom assets and Immersive Third Person absent. Its underlying cause remains unverified.

### December 22 preset restore

The player reproduced the save-load failure after removing mods and verifying the game files in Steam. A new game started successfully. Preset recovery runs after Codeware's Session/Ready and therefore cannot repair saves that fail during world restore. [Codeware lifecycle](https://github.com/psiberx/cp2077-codeware/wiki)

### December 26 save-stream probe

Static inspection of the installed Windows 2.51 executable (`3.0.88.65183`) confirmed the container load slot `+0x148` and load-stream name slot `+0x58`. The name getter constructs a `CString` result in caller-provided storage and returns the same pointer. The opt-in probe checks the mapped container vtable entry before attaching during RED4ext plugin loading and validates the concrete stream vtable before calling the getter. Save-specific original backup creation and automatic mixed-catalog recovery stay off in the diagnostic build. [Binary evidence](evidence/2.51-save-stream.md)

The 19:21 launch with RED4ext 1.32.3 and Codeware 1.23.0 matched all four explicit loads to their independent save-file hashes at Session/Ready. The title-screen new game reached Session/Ready with no fingerprint after the last restored session ended. The 19:43 launch also matched title-screen Continue with `AutoSave-12`, two Last Checkpoint reloads of `AutoSave-13`, and Quickload with `QuickSave-5`. `ManualSave-5` restored in the 19:43 and 19:51 launches with NovaCity 2.6.1 loaded. [Runtime evidence](evidence/2.51-save-stream.md#runtime-verification)

The 20:01 launch confirmed NovaCity's DLL, scripts and archive were absent. The container load callback succeeded on the same `ManualSave-5` bytes, then the game hit the weather restore access violation before Session/Ready. Recovery was disabled. In the 20:32 launch, `ManualSave-7` returned to **Load Game** with an error after its `sav.dat` was temporarily renamed. The rejection preceded the native callback, and `AutoSave-9` restored in the same process with the expected fingerprint. The offline retry test verifies replacement of the provisional fingerprint after a simulated late failure. Live failure coverage comprises the early rejection and the crash during world restore. [Failed world restore evidence](evidence/2.51-save-stream.md#failed-world-restore-with-novacity-removed) · [Early rejection evidence](evidence/2.51-save-stream.md#early-rejection-with-a-missing-save-file) · [Controlled retry check](evidence/2.51-save-stream.md#controlled-retry-check)

The 21:00 recovery-enabled test launch on RED4ext 1.32.3 created and verified a fingerprint-keyed original backup for `ManualSave-5`, then committed migration of its ten Equipment-EX outfits. `QuickSave-1` had an empty source catalog and skipped the backup. [Recovery-enabled runtime evidence](evidence/2.51-save-stream.md#recovery-enabled-original-backup-check)

### December 23 bathroom camera

During the 01:36 H10 toilet attempt, CET logged repeated standalone camera activations and releases during the approach and turn. The camera adapter compared the CET wrapper returned by each lookup to the previously held wrapper. It now retains one owner through the interaction and releases it on exit or session reset. The regression test supplies fresh wrappers for the same game system.

Advanced Crash Reporter 1.8.0 recorded an access violation in `red::old::RWSpinLock::AcquireShared` on `redDispatcher2`, with `gamePopulationSystem` in its object list. The report covers Cyberpunk 2077 2.51, process 32948, thread 15752. The stack does not establish a causal link to the camera loop. H10 entry, exit, and camera restoration still need a live retest.

The 01:42 retest kept the first-person view through the approach. The player reported rapid rotation, an under-floor view, and reloads near seat entry. The surviving CET trace ends just after selection. At 01:44, process 10028 faulted in `CRenderMesh::CRenderMesh` with all 32,768 graphics buffer slots occupied. The report records the later graphics failure. The toilet diagnostic build leaves camera control to gameplay, removes the first-person yaw override, and records V and camera positions in the RED4ext log to distinguish camera movement from workspot displacement.

The 01:54 H10 recording shows the view roll and black out. The RED4ext trace shows that the workspot bound and V remained at the seat root while the active camera moved about 28 km within one sample. The previous GLBs omitted every first-person camera joint and player float-track default because the generic source rig lacked those tracks. The new clips use the corresponding stock player bench tracks from the local 2.51 game, with matching camera endpoints across sit, idle, and rise. Live H10 playback remains to be checked.

The Blender review used the local HYST Angel refit and the stock H10 bowl at the registered seat transform. The spheres in the animation-only scene are glTF armature control shapes. The clips join at their authored endpoints, but the female rise does not hold both hands on the thighs before standing. At 0.6 seconds, the authored wrist joints measure about 39–44 cm from their corresponding thigh bone segments. The Angel preview uses approximate deformation for secondary joints. Skin and foot contact still need confirmation on the in-game rig.

The revised clips use the 2.51 player bench motion from the push-off, with the thighs and wrists positioned on each native rig. The hands-on-lap chair take exported zeroed pelvis and limb translations in this local WolvenKit pass. Offline checks cover the thigh brace, planted foot placement during push-off, limb lengths, and both clip joins. The Angel preview shows one of the supplied VTK foot meshes. Verify barefoot or flat footwear and heels separately in game, where VTK selects the mesh.

The player confirmed the hand distortion in earlier in-game builds. The updated brace points the palm normals toward the thighs and applies most of the roll around the forearm axis. The offline checks cover palm direction, continuous wrist and forearm rotation, and the position of both hands. Live review of the updated clips remains pending.

The reusable Blender character uses the installed Hyst Angel 3.0.0 torso, arms, and foot meshes with the stock female V head. The Vortex and deployed Angel archives have matching SHA-256 hashes. The character carries the 2.51 player, body deformation, and head bones with the original skin weights. The local reference models do not evaluate the REDengine corrective deformation graph or VTK's automatic footwear switching.

### December 31 Wardrobe follow-up

The last live build accepted preset clicks but lost selection and rejected appearance capture on creation. The revised companion scripts compile with stock Equipment-EX 1.3.3. The December 31 00:45 MAID test confirmed selection and a successful edit. The split controls appeared after the first clothing change. Immediate display and Save availability in the revised panel await live verification. [Wardrobe log and deployment evidence](evidence/rust-cutover-probe.md#december-31-wardrobe-selection-and-editing)
