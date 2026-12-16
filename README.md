# Project NOEN v0.1 — *Vela Street / The Quiet Signal*

A small first-person immersive-sim prototype set in the Noen webnovel setting (Tyria, the Wastes). The scope is
deliberately small and should not be expanded without El:

- one rainy street segment, about 90 m (Vela Street Market);
- the Bluenight Cafe interior;
- a service annex;
- one small Deep Sea public domain (the "Civic Exchange").

Community relay **VELA-07** has gone quiet. You are a newly contracted Noen candidate. Three routes reach the relay:

| Route | How | Flag recorded |
| --- | --- | --- |
| Social | Talk to the relay contractor at the annex gate and get a scoped service token | `authorized` |
| Stealth | Take the upper walkway to the annex yard, trip the breaker to drop the maglock, and avoid the guard | `unnoticed` (if never seen) |
| Digital | Jack in at the cafe dive booth, solve the relay-lane puzzle in the Civic Exchange, and watch your stability | `digital` |

You can switch routes at any time; the physical and digital layers share one network model. If you are seen, the
annex escalates through alarm, search and recovery. Getting caught resets you to a checkpoint; there is no death.
The reward is granted exactly once, after one of two report choices. A mission-complete screen lets you restart.

All prototype NPCs, the incident and the annex are **original and noncanonical**. See `lore/canon_index.md`.

## Requirements

- **Godot 4.7.2-stable**, the official build. `tools/bootstrap.sh` fetches it into `.tools/` and verifies its hash.
  Godot 4.8-stable also works: import, unit tests, all routes, the stress run and three renders were checked on it
  (`artifacts/v0.1/compat/godot_4.8/`). Opening the project in 4.8 rewrites the `.import` files; do not commit that
  unless the project moves to 4.8.
- A Vulkan-capable GPU, for real play and for performance numbers. A GPU-less Linux host can still render through
  Mesa lavapipe; screenshots are correct but frame rates are not representative (ADR-003).
- Python 3.10+ with numpy and Pillow, only to regenerate textures and audio.
- Blender 5.3.1 as the `bpy` wheel, only to regenerate models. Bootstrap installs it into `.tools/venv`.
- On headless Linux, `xvfb-run` for the tool wrappers.

Nothing is installed system-wide. The game needs no network access and no AI or online service at runtime.

## Install

```bash
tools/bootstrap.sh
```

```bash
tools/import.sh
```

`tools/bootstrap.sh` restores the pinned toolchain into `.tools/` (git-ignored) and checks every download against
`third_party/dependencies.lock.json`. `tools/import.sh` runs a headless import of `game/`, which creates `.godot/`.

If you already have Godot 4.7.2-stable, skip bootstrap and run `export GODOT=/path/to/godot` first.

The runtime assets in `game/assets/runtime/` are generated. Rebuild them with:

```bash
tools/gen_assets.sh all
```

## Launch

From source, on Linux or macOS:

```bash
tools/run.sh
```

The same thing without the wrapper, which also works on Windows:

```bash
godot --path game
```

To launch the exported Linux build:

```bash
builds/NOEN_v0.1_linux_x86_64/NOEN_v0.1.x86_64
```

On Windows, run `builds\NOEN_v0.1_windows_x86_64\NOEN_v0.1.exe`. Keep the `.pck` next to the executable.

Optional user arguments go after `--`:

| Argument | Effect |
| --- | --- |
| `--light=daylight` / `--light=blue_hour` | Lighting preset (default: blue hour) |
| `--no-rain` | Start with dry weather |
| `--dev` | Turn on the F3 performance overlay and F12 screenshot in a release build |
| `--save-dir=<dir>` | Write saves somewhere other than `user://saves` |
| `--profile=performance` | Turn off SSR and SSIL for this run (also available as a settings toggle) |

On a GPU PC, set `NOEN_USE_LAVAPIPE=0` so the wrappers never select the CPU renderer. They pick it only when
`/dev/dri` is missing.

## Controls

| Key | Action |
| --- | --- |
| W A S D / arrows | Move (momentum: speed builds and bleeds off, it does not snap) |
| Mouse | Look |
| Shift | Sprint (forward). Sprint speed carries into jumps |
| Ctrl or C | Crouch (quieter, lower profile). While sprinting: **slide** (keeps momentum, fits under low gaps; jump out of it to carry the speed) |
| Space | Jump. At any edge you can reach: **mantle** onto it, or **catch and hang**. At a rail, fence or thin wall: **go over** it, even into a drop. With mobility skills: speed vault, running wall grab, quick climb, wall run, wall jump. Level boundaries (razor wire) are never climbed |
| While hanging | A / D shimmy along the edge · W or Space climb up or over · S or Ctrl drop · with Quick climb, Space while pulling away kicks off the wall |
| E | Interact / talk / use. With the deck in hand at a WaveOS port: **jack in** to its local domain |
| F | Optic scan: a pulse sweeps out and highlights points of interest. What it shows depends on the ocular firmware (Mk I devices in sight; Mk II people and through walls; Mk III details and network links) |
| Q | Kinetic burst (costs HEAM stress). In mid-air with Kinetic dash: a dash |
| X | Cyberdeck in hand / stowed |
| R | Upload the selected DAEMON into the cyberware of the guard under the reticle (deck in hand) |
| T / mouse wheel / 1–4 | With the deck in hand: choose a DAEMON. Every loaded DAEMON is listed on the deck panel (bottom right) and on the deck itself, with cost, upload time and IC |
| 1–4 | Dialogue, panel and hack-view choices (they take priority over DAEMON choice) |
| Tab | Cyberdeck screen: JOURNAL, DECK (DAEMONs, IC slots, buffer), MOBILITY (spend skill points), OPTICS (firmware) |
| Esc | Pause: resume, save, load, settings, controls, restart, quit |
| F6 / F7 | Toggle rain / toggle lighting preset |
| F3 / F12 | Performance overlay / screenshot (dev builds or `--dev` only) |

The pause menu has options for mouse sensitivity, field of view, master volume, head bob (on, restrained by default),
speed FOV (a slight widening at speed, on by default), invert Y, subtitles/notifications, performance profile (SSR/SSIL off), rain and lighting preset. They are saved
to `user://settings.cfg`; evidence runs ignore that file. The game has
no camera shake or motion blur.

## Test, capture, benchmark, export

Every wrapper writes into `artifacts/<build_id>/`.

| Command | What it does | Output |
| --- | --- | --- |
| `tools/test.sh artifacts/<id>/tests` | Runs the headless unit tests for the pure models | `test_results.json`, `test_results.junit.xml`, `test_log.txt` |
| `tools/validate.sh <id>` | Checks asset provenance, then runs the unit tests, the 22 headless route playthroughs and the stress run | `tests/*.json`, `logs/routes.log`, `logs/stress.log` |
| `python3 tools/validate_assets.py [--write]` | Checks the asset manifest, hashes, licences and references; `--write` rebuilds `assets_manifest.json` | console, `--report <json>` |
| `tools/capture.sh <id> [all\|01,02,…]` | Renders the 26 evidence screenshots through the real Forward+ renderer | `screenshots/`, `capture_manifest.json`, `contact_sheet.png` |
| `tools/benchmark.sh <id> [seconds] [tag]` | Fixed route (street → cafe → annex → Deep Sea) in a real window, timed by wall clock. Three runs: one cold, two warm (`BENCH_RUNS`, `BENCH_COLD`, `BENCH_PROFILE`); see `docs/performance.md` | `benchmarks/<tag>_runN_frames.csv`, `<tag>_runN_summary.json`, `<tag>_runs.json` |
| `tools/export.sh <id>` | Fetches and verifies the export templates, then exports Linux and Windows | `builds/NOEN_v0.1_*`, `artifacts/<id>/build_hashes.sha256` |
| `tools/smoke_export.sh <id>` | Runs the route suite inside the exported Linux binary, then launches it plainly and takes a screenshot | `logs/export_linux_routes.log`, `launch/launch_plain_t60.png` |
| `tools/regen_check.sh <id>` | Runs every asset generator into a scratch folder and compares the output with the committed assets. Textures and audio must be byte-identical; models must be geometrically equivalent | `tests/asset_regen_check.{txt,json}` |
| `tools/run.sh` / `tools/gen_assets.sh` | Play from source / regenerate all assets | — |

The route tests can also be run on their own:

```bash
godot --headless --fixed-fps 60 --path game -- --autoplay=all --artifact-dir="$PWD/artifacts/dev"
```

`--autoplay` takes `all`, one route, or a comma-separated list. Every route also passes on its own:

- Mission and systems: `social`, `stealth`, `digital`, `late_switch`, `late_switch_physical`, `alarm_recover`,
  `caught_reset`, `save_load`, `scale_data`, `audio`, `restart`.
- Gameplay pass: `mouse_look`, `movement`, `slide`, `parkour`, `wallrun`, `scan_tiers`, `deck_hack`, `hack_trace`,
  `daemons`, `deck_ui`.
- Gameplay pass 2: `edges` (rails, fences, crates and boundaries on Vela Street itself, plus the fall safety net);
  `parkour` and `daemons` were extended.

`++` works in place of `--` before the user arguments; use it from PowerShell, which treats a bare `--` as its own
token.

### Testing on Windows (PowerShell)

From the repository root, with `$godot` set to the full path of `Godot_v4.x-stable_win64_console.exe`:

```powershell
& $godot --headless --path game --import
& $godot --headless --path game --script res://tests/run_tests.gd ++ --artifact-dir="$PWD\artifacts\win\tests"
& $godot --headless --fixed-fps 60 --path game ++ --autoplay=all --artifact-dir="$PWD\artifacts\win"
& $godot --headless --fixed-fps 60 --path game ++ --stress --artifact-dir="$PWD\artifacts\win"
& $godot --path game --resolution 1920x1080 ++ --capture-suite=08,18,19,20,21,22,23,24,25,26 --artifact-dir="$PWD\artifacts\win" --seed=2207
& $godot --path game
```

The lines are: import, unit tests, routes, stress run, the gameplay-pass screenshots in a real window, then play.
`artifacts/win/` is your local output; it is not committed (only the listed evidence folders are).

Godot runs with its working directory in `game/`, so give it absolute paths. A headless pass proves logic, not visuals. Only `capture.sh` and `benchmark.sh` count as rendered evidence, and only a
benchmark on target hardware says anything about frame rate.

## Repository map

| Path | Contents |
| --- | --- |
| `game/` | Godot project: `core/`, `network/`, `mission/`, `player/`, `npc/`, `deep_sea/`, `world/`, `ui/`, `data/`, `tests/` |
| `assets/source/` | Seeded generators for textures (numpy), models (Blender `bpy`) and audio (numpy). Textures and audio are byte-reproducible; models are geometrically reproducible |
| `game/assets/runtime/` | Generated runtime assets, listed with hashes in `assets_manifest.json` |
| `docs/` | `PLAN.md`, `architecture.md`, `visual_bible.md`, `performance.md`, `preflight.md`, `decisions/` (ADRs), `graphics_uplift.md` (what the look needs next), `vehicles_and_transit.md` (future driving and metro, needs El's approval) |
| `lore/` | Canon index with status flags, the entity list, and lore decisions |
| `third_party/` | `dependencies.lock.json` (URLs and hashes) and `licenses/` |
| `tools/` | Bootstrap, asset generation, validation, test, capture, benchmark and export wrappers |
| `artifacts/<id>/` | Evidence per build: screenshots, logs, tests, benchmarks, reviews |
| `STATUS.md` | Current state; resume from here |

## Licences

The code, textures, models and audio are original to this project and generated by the scripts in
`assets/source/`; `assets_manifest.json` lists the source and method of each file. The bundled fonts are under the
SIL Open Font License 1.1, with notices in `third_party/licenses/`. Godot Engine is MIT-licensed. No third-party art,
music, logos or text from reference works are included.
