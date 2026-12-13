# Release summary — NOEN v0.1 "Vela Street / The Quiet Signal"

Build id **v0.1** · Godot 4.7.2-stable (Forward+, Jolt) · branch `claude/pensive-sagan-uvt5vi`, committed locally and
**not pushed** · produced on a GPU-less Linux container (Mesa lavapipe under Xvfb).

**Verdict.** The slice is functionally complete:
- all three routes, late switching, alarm → search → recovery, checkpoint reset, reward-once with two report
  choices, and the completion screen with Restart all pass;
- they pass headless from source and inside the exported Linux build.

It is **not release-approved**:
- **character fidelity is BLOCKED**;
- the **60 FPS gate and the Windows launch are NOT_RUN**, because this host has no GPU and no Windows;
- the **art gate awaits El**.

## Feature matrix

| Area | Feature | Status | Evidence |
| --- | --- | --- | --- |
| World | Vela Street (about 90 m), Bluenight Cafe, Service Annex 7, Deep Sea "Civic Exchange" | PASS | `screenshots/01–15` |
| Mission | Social route (liaison → contractor → scoped token → WaveOS A-01) | PASS | `tests/routes.json` `social`, 24 checks |
| Mission | Stealth route (walkway → maglock isolator → side door, unseen) | PASS | `stealth`, 18 checks |
| Mission | Digital route (dive → Diver lane puzzle → stability cost → remote restore) | PASS | `digital`, 22 checks (stability cost 54 applied) |
| Mission | Route flags recorded per route | PASS | `_flags` checks in every route |
| Mission | Reward granted once; public or discreet report; a second report is refused | PASS | `social`, `stealth`, `digital`, `late_switch` |
| Mission | Late switching (physical → digital, digital → physical) | PASS | `late_switch` (16), `late_switch_physical` (9) |
| Mission | Alarm → search → stand-down and recovery; the alarm stays on the record | PASS | `alarm_recover` |
| Mission | Caught → checkpoint reset (no death) | PASS | `caught_reset` |
| Mission | Completion screen → "Restart mission" reloads the scene into a fresh game | PASS | `restart` (pressed through the real button; the reloaded scene is checked) |
| Systems | Save/load round trip (pose, lanes, stability) | PASS | `save_load` |
| Systems | Data-driven 2× entity scaling via `EntityFactory` | PASS | `scale_data` |
| Systems | Audio: 37 streams load; bed crossfades street → cafe → Deep Sea → jack-out | PASS (machine) | `audio` |
| Systems | Audio mix listened to by a person | NOT_RUN | No audio device on this host |
| Robustness | Stress: 10 dive cycles, ejections, save/load, door, alarm and scan spam; no leaks | PASS | `tests/stress.json`, `logs/stress.log` |
| Quality | Unit tests for the pure models | PASS 28/28 | `tests/test_results.json`, `.junit.xml` |
| Quality | Asset provenance: 173 assets, hashes, licences, references | PASS | `tests/asset_validation.json` |
| Quality | Clean import (cache deleted, full re-import) | PASS (no errors) | `logs/import_clean.log` |
| Quality | Assets regenerate from the generators | PASS (textures 83/83 and audio 37/37 byte-identical; models 49/49 geometrically equivalent, 16 byte-identical) | `tests/asset_regen_check.txt`, `.json`; known issue 20a |
| Visual | 17 captures non-black and non-uniform | PASS (machine-checked) | `capture_manifest.json` (luma, std, sha256) |
| Visual | Capture set inspected at full resolution | DONE by Claude | `reviews/visual_review.md` |
| Visual | Art-lock approval | AWAITING EL | `contact_sheet.png`, `docs/visual_bible.md` |
| Visual | Realistic characters | **BLOCKED** | Mannequin proxies (ADR-002, known issue 1) |
| Performance | Benchmark tooling: 3 runs, cold and warm, raw CSV, segments, counters | PASS (ran) | `benchmarks/street_route_run{1,2,3}_*`, `street_route_runs.json` |
| Performance | ≥60 FPS at 1080p on a target PC | **NOT_RUN** | Lavapipe gives about 0.8 FPS, which says nothing about a GPU (`docs/performance.md`) |
| Release | Linux export | PASS | `builds/NOEN_v0.1_linux_x86_64/` (local, git-ignored), `build_hashes.sha256` |
| Release | Exported Linux build plays every route | PASS (11/11 routes, restart included) | `logs/export_linux_routes.log`, `export_routes/tests/` |
| Release | Exported Linux build launches and renders (plain launch, 60 s) | PASS | `launch/launch_plain_t60.png`, `launch/launch_plain.log` |
| Release | Windows export | PASS (exported only) | `builds/NOEN_v0.1_windows_x86_64/` |
| Release | Windows build launches | **NOT_RUN** | No Windows host. Not claimed |
| Play | Human playtest with mouse and keyboard | NOT_RUN | Every route was driven by the autopilot through the real controller and collisions |
| Repro | Offline at runtime, pinned toolchain, no AI or network dependency | PASS on this host | `third_party/dependencies.lock.json`, `reviews/dependency_audit.md` |

## Build hashes (SHA-256)

```
cf3fd6dcd31d7de44ee440d3371a4ea7b6b032466efa77fd7a409be634a82ec0  ./NOEN_v0.1_linux_x86_64/NOEN_v0.1.pck
d9f79ab89b5ae369aeed11c6052d402e8218cd503bf85b4a235f9c30c46a7c63  ./NOEN_v0.1_linux_x86_64/NOEN_v0.1.x86_64
d34d36f3be1a6c49c56525ae86469b92e4f417ddf0b43cf00dd80c385c4b0562  ./NOEN_v0.1_windows_x86_64/NOEN_v0.1.exe
cf3fd6dcd31d7de44ee440d3371a4ea7b6b032466efa77fd7a409be634a82ec0  ./NOEN_v0.1_windows_x86_64/NOEN_v0.1.pck
```

The Linux and Windows `.pck` files are the same data, so their hashes match. The executables are the unmodified
official 4.7.2 templates. `builds/` is git-ignored; `tools/export.sh v0.1` recreates it.

## Measurements (lavapipe, NOT REPRESENTATIVE)
- Three runs at 1920×1080 with the quality profile (1 cold, 2 warm) give a median frame time of 1333–1409 ms and a
  mean of 0.80–0.84 FPS.
- The street and cafe segment costs about 1.8× the Deep Sea on the same device.
- Peak draw calls are about 4.6 k.
- Full tables and the protocol are in `docs/performance.md`.

## Provenance of each result
**Run on the final tree (the commit that contains this file):**
- the clean import;
- `validate` (28 unit tests, 11 routes, stress);
- `regen_check`;
- the Linux and Windows export;
- the exported-build route suite and the plain launch.

**Run at `a32277c` plus the matte-screen material change:**
- the 17 captures (06:31 UTC);
- the 3 benchmark runs (06:42–06:50 UTC).

Since then, only test-harness code, tools and docs changed:
- the restart route and probe;
- the effective-profile field;
- `BENCH_PROFILE`, `regen_check` and `compare_assets`.

No rendering, content or gameplay code changed, so the captures and benchmark were not re-run.

## Where everything is
| What | Path (under `artifacts/v0.1/` unless stated) |
| --- | --- |
| Screenshots, contact sheet, manifest | `screenshots/01–17`, `contact_sheet.png`, `contact_sheet_raw.png`, `capture_manifest.json` |
| Logs | `logs/` holds the import, capture, benchmark, export, route, stress and exported-build logs. Older runs are in `logs/superseded/` |
| Tests | `tests/` (unit, routes, stress, assets) and `export_routes/tests/` (the same route suite inside the exported binary) |
| Benchmarks | `benchmarks/`; the hardware block is in each `*_summary.json` |
| Reviews | `reviews/visual_review.md`, `dependency_audit.md`, `known_issues.md`, this file |
| Builds | `builds/NOEN_v0.1_{linux,windows}_x86_64/` at the repository root (local only) |

## Launch commands
```bash
tools/bootstrap.sh && tools/import.sh                 # restore the pinned toolchain, import
tools/run.sh                                          # play from source (or: godot --path game)
builds/NOEN_v0.1_linux_x86_64/NOEN_v0.1.x86_64        # exported Linux build
tools/validate.sh v0.1                                # assets + unit + routes + stress
tools/capture.sh v0.1                                 # 17 evidence screenshots
tools/benchmark.sh v0.1                               # 3 benchmark runs; needs a real GPU to mean anything
tools/export.sh v0.1 && tools/smoke_export.sh v0.1    # export, then route-test and launch the export
```
On Windows, run `builds\NOEN_v0.1_windows_x86_64\NOEN_v0.1.exe` next to its `.pck`. This is untested.

## Open items, in order
1. **GPU pass.** Run `tools/benchmark.sh` and `tools/capture.sh` on a GPU PC, Windows and Linux, and launch the
   Windows build. This settles the 60 FPS gate and the Windows launch.
2. **Characters.** Choose a licensed realistic human base (MPFB2 or commissioned) to unblock fidelity.
3. **Art lock.** El reviews the 17 shots and the visual bible, and someone listens to the audio pass. Then comes
   the dressing pass for known issues 6, 11b, 11c and 11d.

Not verified: no person has played it, no one has listened to it, there were no GPU frame times, and the Windows
build was never launched. Every licence is first-party or OFL/MIT (see `dependency_audit.md`).
