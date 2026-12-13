# Visual bible — Project NOEN v0.1 (art lock **candidate**, awaiting El)

Everything here is a **proposal**. The brief's §03 direction is the target. Vela Street's layout, the cafe interior,
the annex, the palette and all values below are PROVISIONAL until El reviews the capture set
(`artifacts/v0.1/contact_sheet.png`).

## Signature scene

The default scene is an overcast blue hour after rain:
- wet pavement with puddles and varied roughness;
- warm sodium and amber light from shops and the cafe window;
- local haze and a layered skyline.

A neutral **daylight** preset exists for honest material review (F7, or `--light=daylight`), and rain can be toggled
(F6, or `--no-rain`).

## Palette

| Role | Colour family | Where |
| --- | --- | --- |
| Ambient / sky | Blue industrial vapour: slate and desaturated blue (`#57677f`-ish fog, `#2a3346` shadow) | Street fill, fog, sky |
| Warm practicals | Sodium/amber `#ff9440`, tungsten `#ffb366` | Street lamps, cafe pendants, shop windows, annex bulkhead |
| Interface | Restrained teal `#40f2d9` and amber `#ffb040` text on near-black screens | WaveOS terminals, HUD, scan labels |
| Accent | Muted violet only in skyline windows and distant signage; never a global filter | Skyline |
| Materials | Slate, rust, ochre, teal-painted concrete; corrugated grey/blue; enamel red/green | Wastes architecture |
| Deep Sea | Cold teal-green fog, red-brick civic architecture, bronze and stone | Civic Exchange |
| Status | Green = online/permitted, red = fault/locked, amber = service/warning | LEDs, terminals, signage |

Avoid a uniform purple neon cast, excessive bloom, chrome everywhere, Asian-lettering set dressing, and real logos or
brands (lore D-06 and D-08).

## Light and exposure

- **Tonemapper:** AgX, white 12. Exposure is set per preset: blue hour 1.75, daylight 0.92, domain 1.25. Auto
  exposure is off so that values stay stable between shots.
- **Glow:** soft-light blend, HDR threshold 1.1, bloom 0.04. Only real emitters (bulbs, LEDs, screens, signs) bloom.
- **Screens and signs:** a SubViewport or texture drives emission, and the emission colour is black. The
  ADD operator would otherwise wash them out to white.
- **Interiors:**
  - a box-projected ReflectionProbe with a fixed ambient colour;
  - a negative-density FogVolume carves the street haze out of the room;
  - a camera-following heightfield collider stops rain particles at roofs.
- **Practicals carry the image.** Each interior has a motivated key light: the cafe pendants, the annex fluorescents
  plus a warm bench pendant, and the annex front-door bulkhead.

## Materials and texel density

- All textures are original and procedural (`assets/source/textures/gen_textures.py`, fixed seeds). Each set has an
  sRGB albedo, an OpenGL normal and a linear ORM map.
- Architecture uses a **world-space triplanar** shader (`world/shaders/`), so there are no UV seams or stretching.
  Densities:

  | Surfaces | Tile size | Density |
  | --- | --- | --- |
  | Walls, floors, brick, plaster | 1024 px per 2 m | 512 px/m |
  | Metal and wood trims | 1024 px per 1 m | 1024 px/m |
  | Asphalt | 2048 px per 4 m | 512 px/m |
  | Pavement | 2048 px per 2 m | 1024 px/m |

- **Wetness** is a global shader uniform (`wetness`, `rain_amount`). It lowers roughness, darkens albedo and adds
  puddles and ripples. It never raises metalness. The street must read as asphalt and concrete, not as a mirror.
- Props use named material slots (`M_*`) that resolve through `world/material_library.gd`.
  `tools/capture.sh <id> 17` renders a material lab sphere row in daylight for review.

## Scale and camera

- 1 unit = 1 m.
- Doors are 2.1 m.
- Standing eye height is 1.62 m.
- Curbs are 0.12 m; the player and guards step up to 0.35 m.
- The default vertical FOV is 65°, adjustable from 55° to 85°.
- Head bob is restrained (0.35) and can be turned off.
- There is no motion blur and no forced camera shake.

## Geometry

The modular kit and hero props are built by `assets/source/blender/build_kit.py`:
- 49 GLBs on a 1/2/4 m grid;
- bevelled edges with weighted normals;
- one material slot per surface role.

Colliders are explicit proxies and never come from render meshes.

## Characters: **BLOCKED**

There is no licensed realistic human base mesh, so characters are segmented mannequin proxies with clothing colours
(ADR-002). They read as placeholders in 06/07 and fail the brief's "no stylized characters in final visual gate".
Character fidelity stays **BLOCKED** until El supplies or approves a human base (for example MPFB2 or a
commissioned mesh).

## Deep Sea: "Civic Exchange" (INVENTED_TEST layout)

- **Space:** a red-brick civic foyer with colonnades, a charter plaque, a corridor whose exit is impossible (the
  hall sits below the foyer in space), and a relay hall with three lane levers.
- **Light and atmosphere:** teal fog with soft additive light shafts that fade at the silhouette and at both ends.
- **Fragments:** sparse floating slabs with thin teal seams.
- **Tone:** quiet, legible and civic. Not a neon tunnel.

## Capture set (evidence IDs)

| ID | Content |
| --- | --- |
| 01 | Street, daylight |
| 02 | Street, wet blue hour |
| 03 | Market, eye level |
| 04 | Skyline |
| 05 | Cafe entry |
| 06 | Cafe interior |
| 07 | Character |
| 08 | Augmentation / scan |
| 09 | Annex |
| 10 | Terminal |
| 11 | Deep Sea |
| 12 | Return |
| 13 | Social route |
| 14 | Stealth route |
| 15 | Digital route |
| 16 | Debug/perf overlay |
| 17 | Material lab |

Fixed cameras and seed 2207 are defined in `core/dev_harness.gd`. The harness rejects black or uniform frames, and
every shot is also inspected by eye. Findings are in `artifacts/<id>/reviews/visual_review.md`.
