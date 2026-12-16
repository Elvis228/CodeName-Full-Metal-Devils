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

## Gameplay pass (El's feedback after playing v0.1)
El asked for these in session; they change mechanics inside the same slice, not its scope (no new spaces).

| Item | Result |
| --- | --- |
| Mouse look on a real PC | Fixed: look reads raw motion in `_input`; HUD never takes the mouse. Route `mouse_look` |
| Momentum movement, run-jump carry | `player/locomotion.gd`: accel/bleed, coyote time, jump buffer, sprint-jump boost. Route `movement` |
| Slide | Sprint + crouch; slide-jump; Power slide skill. Route `slide` |
| Parkour + mobility tree | Mantle, clamber, vault, climb/hang, running wall grab, wall run, wall jump/kick, roll, dash; `data/mobility_tree.json`, points from contract stages, spent on the Tab screen. Routes `parkour`, `wallrun`, `deck_ui` |
| Scan as an implant effect | Depth-reading pulse + rim highlights + HUD brackets, no arm raise; firmware tiers Mk I–III. Route `scan_tiers` |
| Cyberdeck + local-domain hacks | Deck in hand (X), jack in at WaveOS ports: Y-03 yard controller (floodlight, PA lure, CCTV note), A-01 (spoofed session → hacked front entry), R-07; trace → security search. Routes `deck_hack`, `hack_trace` |
| DAEMONs + IC | BLINDSPOT / VERTIGO / HUSH vs guard cyberware, IC PERSIST / OVERCLOCK / GHOST / LONGSHOT, buffer, trace-back unless GHOST, civilians off-limits. Route `daemons`; lore D-10..D-13 |

Not done in this pass: parkour affordances placed in Vela Street itself (the course is a test course above the
street), animation for the parkour moves (camera-only feel), and any balance pass with a human player.

## Gameplay pass 2 (El's feedback after playing the first pass)
El asked for these in session. Like the first pass, they change mechanics in the same slice, not its scope.

| Item | Result |
| --- | --- |
| DAEMONs easy to miss | The deck panel and the deck in hand list every loaded DAEMON with cost, time and IC. Choose with T, the mouse wheel or 1–4 while the deck is out; each choice names the DAEMON. Route `daemons` |
| Grab any reachable edge | Ledge grab is innate: catch any edge in reach, hang, shimmy (stops with both hands on the edge), climb up. Works on walls, slabs, rails and fences. Route `parkour` |
| Jump over ledges, rails and edges | Clamber-over is innate: rails, fences and thin walls are gone over, including into a drop; Speed vault keeps the run. Nothing is climbed with no floor beyond. Routes `parkour`, `edges` |
| Edges in Vela Street itself | Walkway and stair rails, the yard fence and crates work as the player sees them (rail colliders match the 1.05 m rails; prop colliders match the models). Level boundaries carry razor wire and are never climbed; a fall out of the level puts you back. Route `edges` |
| Mobility tree | Climb is now innate (old saves get the point back). New tier-2 skill Quick climb: about half-time climb-ups and a kick-off from a hang |
| Future driving and metro | Design note only: `docs/vehicles_and_transit.md`. Outside the v0.1 brief; needs El's scope approval, after the engine gate |
| Graphics breakdown | `docs/graphics_uplift.md`: what each layer of the look needs (characters, animation, materials, architecture, lighting, effects, post), sources, tools, people and order |

## Roadmap after v0.1

### v0.2 — Visual uplift (Godot, same slice)
**Status:** on the roadmap at El's request. Work starts once El gives the go-ahead and the inputs below exist.

**Goal:** move the existing street, cafe, annex and Deep Sea from "clean prototype" to a convincing high-end indie
look. The goal is better art on the same slice, not more content. Full AAA fidelity is out of reach for this team
size on any engine. Aim for strong AA quality and judge it against the visual bible.

**Inputs needed first:**
1. **GPU numbers:** El's benchmark and capture results from a GPU PC. They set the frame budget for everything below.
2. **Asset source:** either allow the CC0 libraries (Poly Haven and ambientCG download hosts) in the cloud
   environment, or El supplies asset packs. Anything paid is El's purchase. Each asset's licence is recorded in
   `assets_manifest.json`.
3. **Character source:** either MPFB2 with MakeHuman assets (CC0 assets; the GPL add-on is used only as a tool), or a
   paid or commissioned realistic base. An animation source is needed too (idle, walk, talk). Any account-based
   service has to be El's account.

**Work, in order of visual impact:**
1. **Materials:** replace the generated PBR sets with scanned ones (asphalt, brick, concrete, painted metal, grime
   decals), and add an HDRI sky for reflections. Keep the generators as the offline fallback.
2. **Architecture and dressing:** a Blender pass that adds irregular facades, depth, trims and denser clutter. Merge
   static meshes per block, which also cuts the roughly 4.6k draw calls.
3. **Characters:** realistic civilians, guard and talkers, with skin, hair and cloth materials and the basic
   animation set. This replaces the mannequin proxies (ADR-002) and unblocks the character gate.
4. **Lighting:** a LightmapGI bake for static lights, reflection probes per space, and exposure and fog tuned
   against GPU captures, not lavapipe.
5. **Evidence:** recapture shots 01–17 on a GPU, run the benchmark before and after, and update the visual review.

**Done when:**
- El approves the GPU capture set;
- the 60 FPS gate is measured on the target PC;
- the character gate is passed, or explicitly deferred by El.

**Detailed breakdown:** `docs/graphics_uplift.md` explains each step in plain terms, with sources, tools, people
and "done when" checks. It also schedules player-body and parkour animation as v0.3, after characters.

### Engine decision gate (end of v0.2, El decides)
Decide whether to stay on Godot or move to Unreal Engine. The brief requires owner approval to change engines.

**What carries over to any engine:** meshes, PBR textures, audio, mission, network and dialogue data (JSON), and
the Blender pipeline. **What would be rewritten:** the gameplay code (GDScript to C++), the UI, the test harness and
the capture tooling.

- **Blender:** already in the pipeline as Blender 5.3.1 `bpy`, scripted and headless. Its v0.2 role is to import,
  clean up, UV and LOD scanned assets, bake textures (Cycles on the CPU is slow but works here) and build collision
  proxies. It needs nothing new beyond the asset-source decision. Limit: Claude works through scripts, so there is
  no hand sculpting or hand painting; that needs scanned sources or an artist.
- **Unreal:** prefer Unreal Engine 5 over UE4. UE 4.27 is the final UE4 release and lacks the features that matter
  for this goal: Lumen dynamic GI, Nanite geometry and MetaHuman characters. Requirements:
  - El creates the Epic Games account and accepts the Unreal EULA, including its royalty terms. Claude cannot
    create accounts.
  - It runs on El's GPU PC, not the cloud container. The container has no GPU, and an Unreal install takes tens of
    GB (well over 100 GB built from source), far beyond the 15 GB workspace budget.
  - Visual Studio 2022 with the C++ workload, on Windows.
  - El's project folder connected to the session through the Claude desktop app's Remote Control, so Claude can
    run builds, Python editor scripts, automation tests and screenshot captures there.
  - Code-first working style: C++, editor Python scripting and data, with minimal Blueprints. Blueprints are binary
    assets that cannot be reviewed in a diff.

### Future: vehicles and metro (needs El's scope approval)
El wants driving and, if needed, metro riding with the feel of a big first-person open-city RPG. The v0.1 brief rules
out vehicle driving, and driving needs a far larger world, so this is a scope change for El to approve. Order: after
v0.2 and after the engine decision gate, because vehicle physics, world streaming and traffic are where the engines
differ most. The design, phases (D0–D3 driving, M0–M1 metro), "done when" checks and open canon questions are in
`docs/vehicles_and_transit.md`.
