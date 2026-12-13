# Known issues — build v0.1

Severity: **B** = blocks a gate · **M** = visible or functional limitation · **L** = minor / cosmetic / tooling.

## Gate blockers and not-run items
| # | Sev | Issue | Status / next step |
| --- | --- | --- | --- |
| 1 | B | **Character fidelity.** NPCs are segmented mannequin proxies (ADR-002). This fails the brief's "no stylized characters in final visual gate". | BLOCKED. Needs a licensed realistic human base (e.g. MPFB2) or a commissioned mesh; El to decide |
| 2 | B | **Runtime gate** (≥60 FPS at 1080p on a capable PC). The host has no GPU; lavapipe median frame times are 1.33–1.41 s (3 runs) and mean nothing for the target. | NOT_RUN. Run `tools/benchmark.sh <id>` on a GPU PC |
| 3 | B | **Windows build** was exported (hashes recorded) but never launched. | NOT_RUN. Launch `NOEN_v0.1.exe` on Windows and run the route suite with `-- --autoplay=all` |
| 4 | M | **Audio has not been listened to.** The host has no audio device. Streams load and crossfades are machine-checked only. | NOT_RUN for mix and timbre |
| 5 | M | **No human playtest.** Every route was driven by the autopilot (`core/route_runner.gd`) through the real level, physics and interactions, but no person has played with mouse and keyboard. | Needs El, or a tester |

## Visual (from the inspected capture set; see `visual_review.md`)
| # | Sev | Issue | Status |
| --- | --- | --- | --- |
| 6 | M | Deep Sea foyer: the large tiled floor in the foreground is empty, and the brick facade is flat geometry. It is legible and calm but sparse. | Open. Candidate for a dressing pass after the art-lock verdict |
| 7 | L | Annex: a foreground shelving unit uses a near-black material and reads as a silhouette. | Open |
| 8 | L | A small rain-splash sparkle at the annex door threshold in shot 13. | Open, cosmetic |
| 9 | L | Without a camera cut reset, volumetric-fog temporal history left blocky screen-aligned patches after a jump-cut (seen in captures). | **Fixed**: `LightingRig.camera_cut()` runs on teleports, loads, world swaps and harness cuts. Verified in shots 08→09 |
| 10 | L | Additive light shafts in the Deep Sea showed hard edges, because fog was mixed into the additive fragments. | **Fixed**: `fog_disabled` and a silhouette/end fade |
| 11 | L | The terminal screen spill light put a specular glint over the text, and the footer text clipped. | **Fixed** |
| 11a | L | The cafe pendant bulbs put blown highlights on the glossy public board, over the text (shot 12). | **Fixed**: screens are now a matte anti-glare finish (roughness 0.5, specular 0.25) |
| 11b | L | Optic-scan labels overlap when several devices sit close together, such as the annex front door and terminal in shot 08. | Open. Needs vertical label de-confliction |
| 11c | L | A faint SSR stepping or diamond pattern shows on the annex floor near the tiled edge (shot 09). It is different from the fixed fog-history blocks. | Open. Re-check on a GPU before tuning: SSR precision under lavapipe is unverified |
| 11d | L | The plaster texture's crack motif visibly repeats every 2 m on the cafe walls (06, 07, 12, 17). | Open. Break the repetition with a second detail layer or randomised triplanar offsets |

## Functional and design limitations
| # | Sev | Issue | Notes |
| --- | --- | --- | --- |
| 12 | M | A save made while diving resumes at the dive booth in the physical world, not inside the domain. | By design: saves are physical snapshots; documented in `GameRoot.restore_from_state` |
| 13 | L | Ambient civilians can briefly stand in doorways. The autopilot sidesteps them; a player walks around or waits. | Civilians re-path continuously |
| 14 | L | The camera shake and motion blur settings are stubs: off and not implemented. | The brief requires neither to be on |
| 15 | L | The performance profile only turns off SSR and SSIL. There is no render-scale or shadow-quality ladder yet. | Tune after a GPU benchmark identifies the bottleneck |
| 16 | L | Ability values (scan cooldown, HEAM burst, stability costs) are invented and untuned. | PROVISIONAL (lore D-04) |

## Tooling and host quirks
| # | Sev | Issue | Notes |
| --- | --- | --- | --- |
| 17 | L | Under lavapipe, Godot 4.7.2 can stall in Vulkan teardown after `quit()`. | `tools/_run_godot.sh` watchdog reaps the whole process tree (orphan bug fixed this pass). Not expected on GPU drivers; unverified |
| 18 | L | Headless runs log ALSA `ERR_CANT_OPEN` and fall back to the dummy audio driver. | Benign on hosts without audio |
| 19 | L | Headless tests report leaked ObjectDB instances and resources at exit (static material and texture caches, still-open tweens). | Exit codes are unaffected; cleanup candidate |
| 20 | L | `validate_assets.py` lists 10 "unreferenced" assets. Several are referenced only through computed names. | Informational; the check passes |
| 20a | L | Blender 5.3.1's glTF export is not byte-stable from run to run. Regenerated models match the committed ones geometrically (same vertices and surface, area per direction within 1e-9; one smooth normal moves by about 1e-4), but 30–33 of 49 GLBs differ in triangle order or in how planar faces are triangulated. Textures and audio are byte-identical. | `tools/regen_check.sh` checks it (PASS). Running `tools/gen_assets.sh models` therefore rewrites many GLB hashes in `assets_manifest.json`. A fixed `PYTHONHASHSEED` did not help; a single core improved it (41/49 run to run) but not fully |

## Canon and lore
| # | Sev | Issue | Notes |
| --- | --- | --- | --- |
| 21 | M | The four original drafts were not supplied, so canon comes from the brief's digest only. All NPCs, the incident, the annex, relay, terminals, token and domain layout are INVENTED_TEST. | `lore/canon_index.md`, `lore/decisions.md`. El to confirm or replace |
| 22 | L | Naming the scan "Kiku-pattern optic scan (licensed civilian variant)" is PROVISIONAL. | D-04 |
