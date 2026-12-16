# STATUS — Project NOEN v0.1 (Vela Street / The Quiet Signal)

Resume from here after any interruption, and update it after every checkpoint. Build id: **v0.1**. The evidence
is in `artifacts/v0.1/`; `artifacts/v0.1/reviews/release_summary.md` is the one-page result.

| Stage | State | Evidence |
| --- | --- | --- |
| 0 Preflight | DONE | `docs/preflight.md`, `docs/PLAN.md`, ADR-001..005, `third_party/dependencies.lock.json`, `lore/*` |
| 1 Core logic + tests / visual lab | DONE | 28 unit tests (`tools/test.sh`), material lab capture 17 |
| 2 Art lock candidate | DONE, awaiting El | `docs/visual_bible.md`, `artifacts/v0.1/contact_sheet.png`, `reviews/visual_review.md` |
| 3 Physical loop | DONE | Routes social, stealth, alarm_recover, caught_reset, save_load and restart pass headless |
| 4 Digital layer | DONE | Routes digital, late_switch and late_switch_physical pass headless; captures 11, 12, 15 |
| 5 Hardening + release | DONE, with blocked gates | Clean import, stress run, benchmark tooling, Linux/Windows export, exported Linux build route-tested |
| Gameplay pass (El's feedback) | DONE, pushed; El ran its tests on Windows 4.8 | Mouse look, momentum, slide, parkour + mobility tree, scan pulse + optic firmware, cyberdeck hacks, DAEMONs + IC. `docs/PLAN.md` "Gameplay pass"; evidence `artifacts/gameplay-pass/` |
| Gameplay pass 2 (El's feedback) | DONE in source, committed locally, not pushed | Every DAEMON listed on the deck, wheel / 1–4 choice; innate ledge grab, shimmy, clamber-over; real-street edges and razor-wire boundaries; Quick climb; docs `graphics_uplift.md`, `vehicles_and_transit.md`. Evidence `artifacts/gameplay-pass-2/` |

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

## Gameplay pass 2 — where it stands
- `tools/validate.sh gameplay-pass-2`: **PASS** in source, headless, on 4.7.2. Asset check, 39/39 unit tests, all 22
  routes (new: `edges`; `parkour` and `daemons` extended) and the stress run. Results in
  `artifacts/gameplay-pass-2/tests/`.
- **DAEMONs:** the deck panel (bottom right) and the deck in hand list every loaded DAEMON, with cost, upload time and
  IC. The selected one is marked, and unaffordable ones are dimmed. With the deck out, T, the mouse wheel or 1–4
  choose, and each choice is named on screen. The first deck-out hint lists them all.
- **Edges:**
  - Ledge grab and clamber-over are innate. Any edge in reach is caught: walls, slabs, rails and fences.
  - The player can hang, shimmy (stopping with both hands still on the edge), climb up, or climb over.
  - Rails, fences and thin walls can be gone over, including into a drop.
  - Nothing is climbed without a floor beyond.
  - Level boundaries carry razor wire and are never climbed (group `no_climb`).
  - A fall out of the level puts the player back on solid ground.
- **Vela Street:**
  - The walkway, landing and stair rails now have colliders that match the visible rails, so they can be vaulted.
    The stair rails used to be 4.8 m invisible walls.
  - Crate, barrel, chair, table and bottle colliders match their models.
  - The west end, the alley fence, the east passage closure and the annex roof are marked boundaries.
- **Mobility tree:** Climb became innate. Old saves get its point back. New tier-2 skill: Quick climb.
- **Docs:**
  - `docs/graphics_uplift.md`: what each layer of the look needs, with sources, tools, people and order.
  - `docs/vehicles_and_transit.md`: future driving and metro. This is a scope change; it needs El's approval.
- **Captures:** 19 and 22–26 re-rendered on lavapipe (new: 25 and 26, the razor-wire boundaries). FPS is not
  representative.
- **NOT_RUN:**
  - a human playing the new edges and DAEMON choice;
  - Windows for this pass;
  - the 4.8 re-check for this pass;
  - export and benchmark.
- Known issues: `artifacts/gameplay-pass-2/reviews/known_issues.md`.

## Next actions (for El, or the next agent)
1. Run `tools/benchmark.sh <id>` and `tools/capture.sh <id>` on a GPU PC (Windows or Linux), and record the 60 FPS
   gate.
2. Decide the character pipeline (licensed human base mesh) to unblock character fidelity.
3. Review the capture set and the visual bible, then lock or redirect the art. Listen to the audio pass.
4. Decide the v0.2 visual-uplift inputs: the asset source (allow the CC0 hosts, or supply packs) and the character
   source. Then decide the engine at the end of v0.2. See "Roadmap after v0.1" in `docs/PLAN.md`.
