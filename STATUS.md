# STATUS — Project NOEN v0.1 (Vela Street / The Quiet Signal)

Resume from here after any interruption, and update it after every checkpoint. Build id: **v0.1**. The evidence
is in `artifacts/v0.1/`; `artifacts/v0.1/reviews/release_summary.md` is the one-page result.

## Visual overhaul v1 · Windows GPU pass

- Branch `codex/visual-overhaul-v1` starts from `144a811`, the current playable Claude branch tip. The remote `main` remains at the initial commit.
- The pass adds recessed shop displays, deeper facade modules, street drainage, market stall and cafe details, annex service infrastructure, WaveOS housing details and a clothing pass for the liaison proxy.
- The local evidence index at `artifacts/visual_overhaul_v1/README.md` covers the 27-camera baseline and improved sets rendered by Godot 4.7.2 Forward+ on a GTX 1660 SUPER, 13 matched-camera comparisons, Windows benchmarks and the dependency and licence manifest.
- `tools/validate.sh visual_overhaul_v1` **PASS** with 179 assets, 39 unit tests, 21 routes and the 13-check stress run. A scratch regeneration matched all nine revised GLBs by hash or geometry.
- The 1080p quality benchmark averaged 65.70–69.23 FPS after the overhaul, up from 63.20–63.37 FPS. The overall frame-delivery gate **failed** because p95 was 21.52–22.17 ms against the 20 ms limit. The fog grid changed from 96 × 96 to a width of 80 and 64 depth slices after matched GPU captures. Peak draw calls increased, with street render-pass profiling the next performance task. Results are in `artifacts/visual_overhaul_v1/performance.md`.
- The character render is still a rigid proxy. The production character and owner art approval gates are open. This pass uses the existing canon digest.

## Vela Street render-pass optimization · Windows GPU pass

- Static opaque facade surfaces are batched per building, with separate glazing and a shadow mesh per building. Blue hour uses a 12 m near directional split, a second split out to 72 m, and filtered sun shadows without contact-hardening. Daylight, the Civic Exchange, and local practical light settings retain their original shadow modes.
- Mean street/cafe shadow draws fell by **51%** and peak total draws fell by **36%**. Mean visible draws in the street/cafe segment moved from 429 to 439. All 27 optimized 1080p captures passed framebuffer checks, and 13 matched camera pairs were reviewed. Local evidence is in `artifacts/vela_render_pass/`.
- `tools/validate.sh vela_render_pass` **PASS** with 179 assets, 39 unit tests, 21 routes and 13 stress checks.
- The two matched 1080p quality runs recorded p95 of 19.87 and 20.64 ms after optimization, compared with 22.13 and 22.07 ms before. A separate 75-second confirmation reached 19.61 ms overall and 21.14 ms in the street/cafe segment. The whole route reached 20 ms in two of three final runs, and the profiled street/cafe segment remained above 20 ms in all three.

## Street and cafe follow-up · Windows GPU pass

- The cafe threshold accounted for the slowest profiled frames. Screen-space reflections, indirect lighting and shadow evaluation on opaque surfaces contributed to the cost. At blue hour, the static cafe interior skips blocked direct sun, the pendants use filtered atlas shadows, and sun filtering and screen-space effects use lower sample counts. The matched 1080p captures retain the facade modules, wet surfaces and practical lighting.
- On the GTX 1660 SUPER, isolated street/cafe p95 went from 21.28 and 21.48 ms to **19.38 and 19.09 ms**. The matching 75-second whole route reached **19.87 ms** for street/cafe and **19.59 ms** overall. One isolated run had a 217.44 ms late hitch.
- All 27 final framebuffer checks passed and 15 before/after camera pairs were reviewed. `tools/validate.sh street_cafe_pass` **PASS** with 179 assets, 39 unit tests, 21 routes and 13 stress checks. Local captures, benchmarks and validation results are in `artifacts/street_cafe_pass/`.

| Stage | State | Evidence |
| --- | --- | --- |
| 0 Preflight | DONE | `docs/preflight.md`, `docs/PLAN.md`, ADR-001..005, `third_party/dependencies.lock.json`, `lore/*` |
| 1 Core logic + tests / visual lab | DONE | 28 unit tests (`tools/test.sh`), material lab capture 17 |
| 2 Art lock candidate | DONE, awaiting El | `docs/visual_bible.md`, `artifacts/v0.1/contact_sheet.png`, `reviews/visual_review.md` |
| 3 Physical loop | DONE | Routes social, stealth, alarm_recover, caught_reset, save_load and restart pass headless |
| 4 Digital layer | DONE | Routes digital, late_switch and late_switch_physical pass headless; captures 11, 12, 15 |
| 5 Hardening + release | DONE, with blocked gates | Clean import, stress run, benchmark tooling, Linux/Windows export, exported Linux build route-tested |
| Gameplay pass (El's feedback) | DONE in source, not yet played by El | Mouse look, momentum, slide, parkour + mobility tree, scan pulse + optic firmware, cyberdeck hacks, DAEMONs + IC. `docs/PLAN.md` "Gameplay pass"; evidence `artifacts/gameplay-pass/` |

## Gates at a glance
- **Functional:** PASS. All 11 headless route playthroughs (including Restart from the completion screen) and the stress run pass, in source and in the exported
  Linux build.
- **Visual:** inspected by Claude; El's approval is pending. Character fidelity is **BLOCKED** (mannequin proxies,
  ADR-002).
- **Runtime (≥60 FPS, 1080p, target PC):** NOT_RUN. There is no GPU on this host; lavapipe numbers are recorded
  but are not representative.
- **Reproducibility:** PASS on this host.
  - Bootstrap is hash-pinned, and the game runs offline.
  - `tools/regen_check.sh` passes: textures and audio regenerate byte-identically, and models are geometrically
    equivalent (Blender's GLB bytes vary from run to run, known issue 20a).
  - A clean import (cache deleted) has no errors.
- **Windows build:** exported only, **not launched**.
- **Audio:** generated and wired, and its loading and crossfades are machine-checked. It has **not been listened
  to**, because the host has no audio device.

## Environment facts (see docs/preflight.md)
- No GPU. Forward+ renders on the CPU via a local Mesa lavapipe under Xvfb. Screenshots are real; FPS is not
  representative.
- The toolchain lives in `.tools/` (git-ignored); restore it with `tools/bootstrap.sh`.
- The repository is PUBLIC: commit locally only, and ask El before any push.
- The original lore drafts were not supplied, so canon comes from the digest only (lore/decisions.md D-01).

## Gameplay pass — where it stands
- `tools/validate.sh gameplay-pass`: **PASS** in source, headless. Asset check, 39/39 unit tests (11 new for deck,
  hacks, overrides/lights, mobility), all 21 routes and the stress run. New routes: `mouse_look`, `movement`, `slide`,
  `parkour`, `wallrun`, `scan_tiers`, `deck_hack`, `hack_trace`, `daemons`, `deck_ui`. Results in
  `artifacts/gameplay-pass/tests/`.
- Every route also passes on its own in a fresh process (`hack_trace` used to rely on where an earlier route left
  the guard; it now places the guard out of sight and checks that first).
- Godot 4.8-stable (El's version): import, 39/39 unit tests, 21/21 routes, stress and renders 18 and 22 all pass on
  the official Linux build in a scratch copy. See `artifacts/gameplay-pass/compat_godot_4.8/README.md`.
- Not re-run for this pass: the export, the exported-build route run and the benchmark (the v0.1 results stand for
  v0.1 only).
- Captures 08 and 18–24 (scan pulse Mk I/Mk III, yard lit/dark, hack view, DAEMON upload, deck screen, mobility)
  are real Forward+ renders on lavapipe; FPS from this host is not representative.
- The 22_daemon still holds the upload at 62% so the ring shows; everything else in it is live state.
- NOT_RUN: a human playing the new movement and parkour (feel and balance are untested by a person), and the
  Windows build of this pass.
- Parkour is fully exercised on a test course above the street; Vela Street itself has no parkour-specific
  geometry yet (stalls, barrels, crates, facades and the walkway work with the moves). Adding routes over
  rooftops would expand the level, so it waits for El.

## Next actions (for El, or the next agent)
1. Run `tools/benchmark.sh <id>` and `tools/capture.sh <id>` on a GPU PC (Windows or Linux), and record the 60 FPS
   gate.
2. Decide the character pipeline (licensed human base mesh) to unblock character fidelity.
3. Review the capture set and the visual bible, then lock or redirect the art. Listen to the audio pass.
4. Decide the v0.2 visual-uplift inputs: the asset source (allow the CC0 hosts, or supply packs) and the character
   source. Then decide the engine at the end of v0.2. See "Roadmap after v0.1" in `docs/PLAN.md`.
