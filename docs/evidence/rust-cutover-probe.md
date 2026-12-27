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
