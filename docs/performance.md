# Performance — Project NOEN v0.1

## Gate (brief §11)
On a nominated capable PC at 1080p, quality profile:
- mean ≥ 60 FPS;
- p95 ≤ 20 ms and p99 ≤ 33.3 ms;
- no repeated traversal hitches over 50 ms;
- 1% low and peak memory reported.

**Status: NOT_RUN.** The build host has no GPU (ADR-003). The numbers below come from Mesa lavapipe, a CPU Vulkan
rasteriser. They prove that the tooling works and are **not representative** of any target PC.

## Protocol (implemented by `tools/benchmark.sh` + `core/dev_harness.gd`)
- **Real window.** The 1920×1080 window is a real one, with no `--fixed-fps`, no `--write-movie`, no headless mode
  and no screenshot capture while timing. VSync mode and `max_fps` are recorded.
- **Fixed camera route, 75 s by default,** in three segments:
  1. `street_cafe` (56%): the street with moving civilians, into the Bluenight Cafe and out again, then down the
     market to the annex yard.
  2. `annex` (16%): a loop inside the service annex.
  3. `domain` (28%): the Deep Sea foyer.
- **Transitions are timed separately.** The street → Deep Sea transition and the return are timed in wall-clock
  milliseconds and excluded from traversal frames. These times include the deliberate UI fades: enter 0.6 s + 0.8 s,
  return 0.5 s + 0.8 s.
- **Frame time** is the wall-clock interval between `_process` calls (`Time.get_ticks_usec`), not `delta`. Godot caps
  `delta` at max_physics_steps / tick rate, which hides slow frames.
- **Runs:** `BENCH_RUNS=3`. Run 1 is cold: the project's own Godot `shader_cache/` and `vulkan/` pipeline cache in
  user data are cleared first. Driver and OS caches are never touched. Runs 2 and 3 are warm.
- **Outputs** in `artifacts/<id>/benchmarks/`:
  - `<tag>_runN_frames.csv`: one row per frame with segment, delta_ms, draw_calls, primitives and objects;
  - `<tag>_runN_summary.json`: overall and per-segment statistics, transitions, startup time, peak draw calls and
    primitives, static and video memory, crowd counts, renderer, hardware and settings;
  - `<tag>_runs.json`: one table across runs, with the git commit.

### Metric definitions
- mean FPS = frames / Σ frame time = 1000 / mean_ms
- median, p95 and p99 are nearest-rank percentiles of the frame time in ms
- **1% low** = 1000 / (mean of the slowest 1% of frame intervals)
- max hitch = the longest single frame interval
- startup = engine start → harness route start, which includes the level build, the navmesh bake and the first
  frames

## Results on this host (lavapipe; NOT REPRESENTATIVE)
See `artifacts/v0.1/benchmarks/street_route_runs.json`; the table below is copied from it.

RESULTS_TABLE

## Known cost centres and levers (to verify on a GPU with a profiler)
| Area | Current | Lever, in this order (the brief says to cut scope before key visual traits) |
| --- | --- | --- |
| Screen-space GI and reflections | SSIL radius 4, SSR 48 steps | `--profile=performance`, or the in-game toggle, turns both off |
| Volumetric fog | Froxel fog for 110 m with temporal reprojection | Reduce `volumetric_fog_length`. Keep fog; it carries the look |
| Lights | 47 lights, 6 of which cast shadows | Bake static shadows (LightmapGI) or reduce shadow casters |
| Rain | 9000 GPU particles with a heightfield collider that follows the camera | Lower the particle amount |
| Draw calls | The street build places 382 kit GLB instances and 190 primitive boxes, each its own mesh instance (MultiMesh is used only for the Deep Sea fragments) | Merge static kit per block, or use MultiMesh for repeated props |
| Crowd | 9 civilians, 1 guard, 3 talkers | The brief asks for a 2× crowd and props check; `scale_data` covers data-driven doubling of entities |

## How El runs it on a GPU PC
On Linux:

```bash
NOEN_USE_LAVAPIPE=0 tools/benchmark.sh gpu1
```

On Windows, or anywhere without the wrapper:

```bash
godot --path game --resolution 1920x1080 -- --benchmark --benchmark-seconds=75 --bench-tag=street_route_run1 --bench-run-kind=warm --artifact-dir=<ABSOLUTE path>/artifacts/gpu1
```

Run it at least three times and keep every CSV. Compare against the gate with `street_route_runs.json`. If the gate
fails, follow the brief: profile, change one variable, rerun under matched conditions, and record the delta.
