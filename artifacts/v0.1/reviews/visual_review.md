# Visual review — build v0.1 (art lock candidate)

**Gate status:**
- **Machine-checked:** all 17 captures are non-black and non-uniform, with luma and std in `capture_manifest.json`.
- **Inspected by Claude:** every frame was viewed at full resolution.
- **Awaiting El:** human art approval.
- **Character fidelity: BLOCKED** (ADR-002).

**Evidence:**
- `screenshots/01..17.png`, rendered at 1920×1080 by real Godot 4.7.2 Forward+ through Mesa lavapipe, seed 2207,
  24 settle frames, quality profile;
- `contact_sheet.png`, labelled with ImageMagick, and `contact_sheet_raw.png`, written by Godot;
- `capture_manifest.json`, with the camera pose, preset, wetness and per-image checks for each shot.

These are real renderer frames. They are not concept art, and nothing was painted over.

## Overall verdict
The set is internally consistent with the brief's direction (§03):
- blue industrial vapour with warm sodium/amber practicals;
- wet, varied-roughness asphalt that reads as asphalt, not as a mirror;
- a warm cafe interior;
- restrained teal interface light;
- a calm, civic, teal-fogged Deep Sea;
- no purple neon filter, no excessive bloom, no real brands.

The visual gate is **not passed**, for two reasons:
1. **The characters are mannequin proxies** (06, 07, background figures). BLOCKED until a realistic human base is
   approved.
2. **The architecture reads as a simplified kit.** It is textured and dressed (signs, conduit, cables, AC units,
   shutters, fire stairs), but the blocks are plain and the street is cleaner and emptier than the brief's dense
   "Wastes" layering. This is a technical-preview level, not AAA parity, as the brief itself anticipates.

Recommended next art pass, in this order:
1. human characters;
2. facade breakup (balconies, patched cladding, layered signage, awnings), plus more stall goods and clutter;
3. Deep Sea foyer dressing.

## Per-shot notes
| ID | Verdict | Notes |
| --- | --- | --- |
| 01 street_day | OK (material review) | Honest daylight read: textures hold at a consistent density with no stretching. The blocks are simple and the street is clean |
| 02 street_wet | **Strong**, signature scene | Wet asphalt with sodium pools, haze depth, rain streaks, readable signage. The market is sparse and most shops are shuttered |
| 03 market_eye | Good | Produce stalls under pendant bulbs, warm-on-wet ground. The stall wood grain is over-scaled and the stalls are box-like |
| 04 skyline | OK | Layered towers and the elevated high-city rail. The tower window pattern reads procedural; a mannequin stands in the foreground |
| 05 cafe_entry | **Strong** | Warm interior seen through the glazing, notices, a legible "Bluenight" sign, a passer-by |
| 06 cafe_interior | Good except characters | Pendant-lit room, checker tile, shelves; no rain indoors (occlusion fix verified). Patrons are mannequins. **The plaster crack motif visibly repeats** (2 m tile) |
| 07 character | **BLOCKED** | Faceted wooden proxies. The seated patron's pose reads as kneeling. The menu board is legible |
| 08 augmentation | OK | Scan labels and the augment strip read well. **Labels overlap** when devices sit close together (known issue 11b). The forearm proxy matches the mannequins |
| 09 annex | OK | Fluorescent-lit service room: relay rack LEDs, breaker panel, terminal, lockers, exit strip. Blocky fog-history patches are **fixed**. A faint SSR stepping near the tile edge remains (11c). The foreground shelving is near-black |
| 10 terminal | **Fixed this pass** | The text is crisp and amber (correct state); no glint; the footer fits |
| 11 deep_sea | OK | Brick civic foyer and colonnades. Light shafts are now soft (the fog-mixing fix). The foreground floor is empty (issue 6) |
| 12 return | **Fixed this pass** | The board shows the restored state ("relay VELA-07 restored — thank you"). Glare removed with a matte screen finish |
| 13 route_social | Good | Lit annex door, open maglock, token notifications |
| 14 route_stealth | Good | Walkway over the yard, isolator panel, guard and contractor silhouettes, rain |
| 15 route_digital | OK | Lane states are colour-coded and the lane table is legible. The floating "LANE B" label overlaps the board; the plinth is a plain block |
| 16 debug_perf | OK | The perf overlay is readable (dev only). Street view: about 4.4 k draw calls, 1.02 M primitives, 1.3 GiB video memory under lavapipe |
| 17 material_lab | OK | Calibration spheres in neutral light. Metals, glass and dielectrics separate correctly. The sphere labels are too small, and the plaster wall shows the tiling repetition |

## Defects fixed in this pass (each verified by re-capture)
| Defect | Cause | Fix | Iterations |
| --- | --- | --- | --- |
| Screens and signs washed white | ADD emission operator plus zero-size anchored Controls | Black emission colour; explicit sizes | 1 |
| Rain indoors | Particles had no occlusion | Camera-following heightfield collider | 1 |
| Dark annex and social route | Not enough practicals | Bulkhead lamp, bench pendant, fog carve-out | 2 |
| Blocky floor patches after camera cuts | Volumetric-fog temporal history | `LightingRig.camera_cut()` | 2 (isolation, then fix) |
| Hard-edged Deep Sea shafts | Fog mixed into additive fragments | `fog_disabled` plus silhouette/end fade | 3 (the limit) |
| Terminal glint, clipped footer | Spill light specular; long footer text | `light_specular = 0`; shorter footer | 1 |
| Board glare in the cafe | Glossy screen, roughness 0.15 | Matte anti-glare screen (roughness 0.5, specular 0.25) | 1 |
| Non-deterministic terminal colour | Guard detection raced the slow renderer | Capture harness makes the player unseen | 1 |

## Open items for El
- Characters: choose the pipeline (an MPFB2 base mesh or a commissioned one).
- Is the palette and atmosphere of 02, 03, 05 and 13 the direction you want to lock?
- Is the Deep Sea tone right (civic and calm), or should it be more alien?
- Are the plain-English signage and invented local names acceptable (lore D-06/D-08)?
