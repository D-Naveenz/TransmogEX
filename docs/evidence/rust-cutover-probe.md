# Two-plugin Rust cutover probe

This probe packages both project DLLs and scripts for Cyberpunk 2077 2.51. It adds a trace for the game-owned Wardrobe system's detach callback beside the existing Codeware session-ending trace. The trace comparison is the gate for moving the cleanup signal.

## Offline verification

- Rust 1.101.0 built both plugin DLLs in Debug and Release with MSVC 14.52 and libclang 22.1.8. Cargo built the pinned `red4ext-rs` SDK and C++ adapters with static MSVC linkage. The Release stage checked the x64 loader exports and the filename-relative PDB for each DLL.
- The new Cargo workspace passed six engine-independent tests in Debug and Release. The uv tooling passed eight Python tests. The five CET fixtures and both release workflow fixtures passed. The comparison CMake presets passed all 12 tests in Debug and Release before the source moves, and the Release suite passed again after staging was updated.
- The repository-local 2.51 SCC fixture compiled both redscript trees with Equipment-EX, Codeware, other copied dependencies, and the existing API consumers. Test output was written to the repository fixture.
- The Pillow atlas kept the previous CR2W JSON and texture dimensions. All nonempty alpha-mask bounds agreed within two pixels per edge with the former System.Drawing renderer on the shipped icons. WolvenKit 10.0.0-beta.1 indexed the shared icon archive and the Washroom archive separately. The probe ZIP inventory and SHA-256 verified, and the legacy deployment fixture restored byte for byte after rollback.

## Runtime verification

The first probe uses ArchiveXL 1.29.4 registration for one archive beside each plugin. The game should log both mounts before the core and Washroom resources are exercised. It should compile both adjacent script trees in the same launch. The probe records load attempts and keeps save recovery disabled.

Compare `wardrobe_detach_candidate`, `session_ending`, and the save-source records when leaving a session and loading another save. Check that the outgoing detach appears once and the next restored session consumes only its own fingerprint. Existing data shows that a successful stream read can precede a failed world restore. [2.51 save-stream investigation](2.51-save-stream.md)

Live DLL loading, archive mounting, and callback ordering are pending the first game launch with the probe. Apartment area boundaries and the Washroom standby behavior require a separate runtime check after the first cutover.
