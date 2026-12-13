# Project NOEN v0.1 — Executable plan

Scope: *Vela Street / The Quiet Signal*. One street segment (~90 m), Bluenight Cafe interior (12 × 9 m),
service annex (12 × 12 m), one small Deep Sea public domain. Stop at this slice; no expansion without El.

## Checkpoints

| # | Checkpoint | Output | Done when |
| --- | --- | --- | --- |
| 0 | Preflight | `docs/preflight.md`, this plan, `STATUS.md`, ADR-001..003, `third_party/dependencies.lock.json`, `lore/*` | Tools pinned + hashes recorded |
| 1 | Core logic + tests | `game/{network,mission,player,deep_sea,core}` pure models, `game/tests/run_tests.gd` | Headless tests exit 0 |
| 2 | Asset factory + visual lab | `assets/source/**` generators → `game/assets/runtime/**`; street, cafe, annex dressing; lighting presets; capture harness | Real Forward+ screenshots inspected, issues logged |
| 3 | Physical loop | player, interactables, dialogue, HUD/journal/pause, guards/civilians, save/load, report + complete screen | Social and stealth routes complete from new game in automated run |
| 4 | Digital layer | Deep Sea scene, construct, access puzzle, stability, return | Digital route + late switch + save in domain pass |
| 5 | Hardening | capture suite (17 IDs), contact sheet, benchmark CSV/summary, export, final report | Evidence directory complete; PASS/FAIL/BLOCKED/NOT_RUN matrix |

## Key decisions (details in `docs/decisions/`)

- Godot 4.7.2 stable, GDScript, Forward+, Jolt physics, NavigationServer3D runtime bake from proxy colliders.
- Native compact FPS controller (no COGITO): the brief prefers native when a framework would import excessive systems.
- Native JSON dialogue, native FSM NPCs, native test runner (no GUT/LimboAI/Dialogue Manager download needed).
- Asset pipeline: seeded Python generators (textures and audio byte-reproducible, models geometrically reproducible). Textures via numpy (original, seeded); hard-surface kit via
  Blender 5.3.1 `bpy` in background mode → GLB; materials resolved by name in Godot (shared library, triplanar
  world mapping for architecture → consistent texel density, no stretching).
- All mission logic lives in RefCounted models owned by the `WorldState` autoload; scenes only reflect state.
- Physical and digital worlds share one `NetworkGraph` instance (no parallel systems).

## Host limitation plan

No GPU here. Forward+ runs on CPU lavapipe under Xvfb, so: screenshots are real renderer output; performance runs
are recorded honestly but labelled *non-representative*; the 60 FPS gate is **NOT_RUN on reference hardware**.
Benchmark tooling is delivered so El can run it on a GPU PC with one command.

## Bounded autonomy

Two integration attempts per dependency, three focused iterations per visual defect per pass, downloads capped
well below 3 GB, workspace < 15 GB. Local commits only; push only with El's approval (repo is public).

## Progress (v0.1)

| # | Result |
| --- | --- |
| 0 | Done. ADR-001..005, lock file with hashes, digest-only lore index |
| 1 | Done. 28 unit tests: network, mission, augments/puzzle, dialogue/save |
| 2 | Art lock **candidate**. 17-shot capture set inspected by Claude and awaiting El. Characters BLOCKED (ADR-002) |
| 3 | Done. Social, stealth, alarm → search → recover, caught → checkpoint, save/load, and completion → Restart are route-tested headless |
| 4 | Done. Digital route, late switches in both directions, and ejection are tested; shared NetworkGraph |
| 5 | Done, with blocked gates. Clean import, stress run, benchmark tooling (lavapipe numbers only), Linux and Windows export, exported Linux build route-tested and launched. Windows NOT_RUN; 60 FPS gate NOT_RUN |

Next scope decisions belong to El: the character pipeline, a GPU benchmark run, and the art-lock verdict. Do not add
content before those.
