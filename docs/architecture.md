# Architecture — Project NOEN v0.1

Godot 4.7.2-stable, typed GDScript, Forward+ (Vulkan), Jolt physics, physics interpolation. There is no addon
dependency; ADR-001 explains why each candidate framework was rejected. The whole game is about 8 k lines of
GDScript under `game/`.

## Layers

```
            data/*.json  (mission, network, dialogue, notes, levels)
                 │ loaded by
   ┌─────────────▼──────────────────────────────────────────────┐
   │  Pure models (RefCounted, no nodes, no rendering)          │  ← unit-tested headless (game/tests)
   │  GameState ─┬─ NetworkGraph   (power/access/alarm, shared) │
   │             ├─ MissionModel   (stages, flags, reward once) │
   │             ├─ AugmentModel   (scan, HEAM burst, stability)│
   │             ├─ DomainPuzzle   (3 lanes, coupled levers)    │
   │             └─ DialogueRunner (conditions/effects)         │
   │  SaveCodec  (versioned JSON, atomic write, rejects bad)    │
   └─────────────▲──────────────────────────────────────────────┘
                 │ owned by autoload WorldState (single instance)
   ┌─────────────┴──────────────────────────────────────────────┐
   │  Scenes reflect state; they never own mission truth        │
   │  GameRoot → LightingRig, VelaStreet, DeepSeaDomain, Player,│
   │             UIRoot, AudioDirector, [DevHarness]            │
   │  EntityFactory: level JSON → door/terminal/relay/breaker/  │
   │    dive_booth/board/evidence/npc/guard/civilian            │
   └────────────────────────────────────────────────────────────┘
```

### Autoloads (`project.godot`)

| Autoload | Role |
| --- | --- |
| `WorldState` | Owns the single `GameState` and re-emits `notify` and `state_changed` |
| `Settings` | Input map, user options (`user://settings.cfg`), and parsing of user args after `--` |
| `SaveService` | Save slots. Uses `--save-dir`, otherwise `<artifact-dir>/saves`, otherwise `user://saves` |
| `SceneRouter` | Registers the game root and handles restarts |

### Key invariants

- **One network, two worlds.** The street's breaker, maglock door, relay and terminals and the Deep Sea's levers,
  gates and commit plinth all read and write the same `NetworkGraph` and `DomainPuzzle` held by `GameState`. Restoring
  the relay physically also syncs the domain lane table (`test_physical_restore_syncs_domain_lane_table`), so a
  late route switch in either direction stays consistent.
- **The reward is granted once.** `MissionModel` grants `credits`/`standing` when a report is filed and refuses a
  second filing. Repeated restore or report attempts are covered by unit tests and the stress run.
- **No death.** If a guard catches the player, `GameRoot.on_player_caught` restores the last checkpoint and lowers
  the alarm. Getting ejected from the Deep Sea at zero stability returns you to the booth, refills stability and resets the puzzle unless it is already solved.
- **Saves are data.** `GameState.to_dict()` / `apply_dict()` cover flags, tokens, notes, network, mission, augments,
  puzzle, current domain and pose. JSON turns ints into floats, so whole-number flags are converted back on load.
  `SaveCodec` rejects any file with the wrong format or version, or that is truncated.

## Physical world

| Module | Notes |
| --- | --- |
| `world/vela_street.gd` | Builds the street, cafe, annex, walkway, signage, lights, reflection probes and interior fog carve-outs from the kit and material library; spawns entities from `data/levels/vela_street.json` |
| `world/kit_builder.gd` | Places generated GLBs and primitive boxes with colliders (layer 1, group `nav_source`). A collider for a parented box is created under that parent. `collider_bound` makes level-boundary colliders (group `no_climb`) and `razor_wire` marks them visibly |
| `world/material_library.gd` | Named materials: a triplanar world-space shader for architecture so texel density stays constant, plus emissive signs and screens (emission colour black, so the texture drives the light) |
| `world/lighting_rig.gd` | WorldEnvironment presets (`blue_hour`, `daylight`, `domain`), sun, AgX tonemap, SSR/SSAO/SSIL, volumetric fog and GPU rain. A camera-following heightfield collision keeps rain out of interiors |
| `world/entities/*` | `Interactable` component (`performed(action_id, result)` signal) plus one script per entity type |
| `player/player.gd` | First-person controller: turns keyboard, autopilot or test input (`sim`) into a `Locomotion.Intent` each physics tick; mouse look in `_input`; interaction ray; camera feel (landing dip, lean, speed FOV); cyberdeck in hand (jack-in prompt, DAEMON aim cone and upload); scan and burst |
| `player/locomotion.gd` | Movement and parkour state machine (GROUND, AIR, SLIDE, MANTLE, VAULT, HANG, CLIMB_UP, CLIMB_OVER, WALL_CLIMB, WALL_RUN, ROLL). Edge probes hit world layer 1 and see-through fences (16), so any edge in reach can be caught and rails or fences gone over. A collider in group `no_climb` (level boundaries) is never an edge, and nothing is gone over unless there is floor beyond within 8 m. `Player` puts the player back on the last solid ground if they ever fall below the level. Skills gate moves through `WorldState.state.mobility` |
| `player/mobility_model.gd` | Mobility tree (`data/mobility_tree.json`): innate moves, skills with costs and prerequisites, points paid once per contract stage |
| `player/deck_model.gd` | Cyberdeck (`data/deck.json`): DAEMONs, IC slotted per DAEMON and their stat modifiers, buffer, ocular firmware tiers |
| `player/optic_scan.gd` | Scan pulse: gathers contacts by firmware tier (line of sight, people, x-ray, details, network links), reveals them as the wavefront passes, rim-highlights their meshes; `scan_pulse.gdshader` reconstructs world position from depth |
| `ui/deck_screen.gd`, `ui/hack_view.gd`, `ui/scan_hud.gd` | Tab screen (journal, deck, mobility, optics), local-domain hack view, screen-space scan brackets and DAEMON reticle |
| `npc/guard.gd` | FSM PATROL → SUSPICIOUS → ALERT → SEARCH → RETURN, plus INVESTIGATE (PA lure, DAEMON trace-back); vision cone + range + line of sight (fences on layer 16 are see-through); crouching and a dark yard shorten view range; DAEMON effects: blind (no sight), stagger (stands, dazed), jam (cannot raise the alarm) |
| `npc/civilian.gd`, `npc/talker_npc.gd` | Ambient walkers on the runtime navmesh, and dialogue NPCs |
| `core/audio_director.gd` | Crossfades the ambient beds (street/interior rain, cafe, annex, domain), plays footsteps by surface and maps UI and interaction sounds. An alarm loop plays at alarm level ≥ 2 |

Navigation uses a NavigationServer3D runtime bake from the `nav_source` colliders (cell 0.25 m / 0.1 m). Collision
layers are: world 1, player 2, npc 4, interact 8, see-through 16.

### Local domains (cyberdeck)
A terminal node in `data/network.json` may carry a `domain`: name, `secured`, and actions with `trace`, `stability`,
an optional `if` condition and `effects` (`set_light`, `override_lock`, `add_note`, `inspect_relay`, `lure`). Sessions
live in `GameState.hack_*`; actions spend stability and add trace; at 100 trace WaveOS drops the session and a
secured domain raises a search at that terminal (`world_event("trace")`). A new hackable device needs only data.

## Deep Sea domain

`deep_sea/deep_sea_domain.gd` builds the "Civic Exchange": a red-brick foyer with a charter plaque, a corridor that
turns impossible, and a relay hall with three levers and a commit plinth. Instanced floating fragments sit around it.
Everything is local geometry and the network is fictional. `domain_*` calls on `GameState` spend construct
stability through `AugmentModel`.

## Dev harness (not part of normal play)

Created only when user args ask for it (`core/dev_harness.gd`):

- `--capture-suite`: renders 17 fixed shots through the real renderer and rejects black or uniform frames.
- `--benchmark`: a fixed camera route that records wall-clock frame intervals into CSV.
- `--autoplay=<route>`: `core/route_runner.gd` drives the real player through the real level with real
  interactions, and writes `tests/routes.json` and `tests/routes.junit.xml`. The `restart` route always runs last.
  It presses the completion screen's real "Restart mission" button, and that reload frees the harness. So before
  pressing, it leaves a probe on the `WorldState` autoload; the harness of the reloaded scene finds the probe, checks
  the game is fresh, and writes the results.
- `--stress`: dive cycles, forced ejections, save/load round trips, door, alarm and interaction spam, and node-count
  baselines.

Each mode writes `logs/harness_exit.txt`. `tools/_run_godot.sh` watches that file, because Godot can stall in Vulkan
teardown after `quit()` under lavapipe.

## Extending

- **New entity instance:** add it to `data/levels/*.json`; no code change. `scale_data` tests this with
  `data/levels/scale_demo.json`.
- **New entity type:** add a script under `world/entities/` that composes an `Interactable`, then register it in
  `EntityFactory.TYPES`.
- **New dialogue:** add `data/dialogue/<id>.json`. Conditions and effects use the same vocabulary as
  `GameState.eval_cond` / `apply_effects`.
- **New asset:** extend a generator in `assets/source/`, run `tools/gen_assets.sh`, then
  `python3 tools/validate_assets.py --write`.
