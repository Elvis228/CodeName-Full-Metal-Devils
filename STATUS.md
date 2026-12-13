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

## Next actions (for El, or the next agent)
1. Run `tools/benchmark.sh <id>` and `tools/capture.sh <id>` on a GPU PC (Windows or Linux), and record the 60 FPS
   gate.
2. Decide the character pipeline (licensed human base mesh) to unblock character fidelity.
3. Review the capture set and the visual bible, then lock or redirect the art. Listen to the audio pass.
4. Decide the v0.2 visual-uplift inputs: the asset source (allow the CC0 hosts, or supply packs) and the character
   source. Then decide the engine at the end of v0.2. See "Roadmap after v0.1" in `docs/PLAN.md`.
