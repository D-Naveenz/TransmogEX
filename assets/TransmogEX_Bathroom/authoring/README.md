# Toilet animation source

`toilet.blend` contains the sit, seated loop, and rise actions for both player rigs. The two GLBs are the WolvenKit animation inputs with the clip metadata attached. The project packs the CR2W JSON exported from these animations under `source/raw/transmogex/bathroom/`.

The supplied composition samples these stock resources from the Cyberpunk 2077 depot.

- `generic_female_average__sit_bed_lean0__2h_hold_look_right__01.anims` supplies the seated pose.
- `generic_average_female_transitions.anims` supplies the straight descent and two-hands-on-lap bench rise.
- `player_female__transitions.anims` and `player_male__transitions.anims` supply the player rig layouts.

Export these resources as GLB through WolvenKit into the project's ignored reference directory. Run `compose.py` with that directory to recreate the two animation inputs. It retargets the common joints and matches the seated and standing endpoints. The rise carries 0.60 m of extracted forward motion on both rigs, which is the standing distance used by the interaction.

To cook a changed GLB, deserialize its existing animation JSON into an intermediate `.anims` inside the project. Import the GLB using WolvenKit's **Anims** target or pass the GLB and intermediate animset to `Import-Animation.ps1` with the matching Console and local game root. Serialize the updated animset back into its tracked JSON path. The regular archive build uses the tracked JSON and needs no game extraction.
