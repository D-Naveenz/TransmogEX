# Toilet animation source

`toilet.blend` contains the sit, seated loop, and rise actions for both player rigs. The two GLBs are the WolvenKit animation inputs with the clip metadata attached. The cooked CR2W JSON exports are kept in `authoring/cooked/` for analysis. The runtime seat holds the stock Q103 player bench pose through a TransmogEX workspot. It references the original animation set from the game depot.

The supplied composition samples these stock resources from the Cyberpunk 2077 depot.

- `generic_female_average__sit_bed_lean0__2h_hold_look_right__01.anims` supplies the forward lean and head motion.
- `player_female__transitions.anims` and `player_male__transitions.anims` supply the player rigs and the body and camera tracks from the untwisted bench rise.

Export these resources as GLB through WolvenKit into the project's ignored reference directory. Run `uv run --project tooling --locked transmogex assets compose <exports>` from the repository root to recreate the two animation inputs. The composer uses the bench motion from the push-off onward, keeps native limb lengths, and positions the hands over the thighs before moving the hips. The descent reverses the authored body motion so both transitions share their seated and standing endpoints. The rise carries 0.60 m of extracted forward motion on both rigs, which is the standing distance used by the interaction.

Use Angel and the H10 bowl from the local game for fit review. Display one Angel foot mesh at a time. VTK Auto Feet continues to choose the foot shape in game. The archive contains the player animations and fixture resources.

The player bench rise supplies the first-person camera joints and player float-track defaults. The descent samples those camera tracks in reverse. The idle holds the seated camera sample so the camera transitions have matching endpoints.

To cook a changed GLB, deserialize its existing animation JSON into an intermediate `.anims` inside the project. Import the GLB using WolvenKit's **Anims** target or pass the GLB and intermediate animset to `Import-Animation.ps1` with the matching Console and local game root. Serialize the updated animset back into its tracked JSON path. The regular archive build uses the tracked JSON and needs no game extraction.
