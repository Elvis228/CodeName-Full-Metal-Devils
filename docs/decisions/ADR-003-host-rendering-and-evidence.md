# ADR-003 — Rendering on a GPU-less host and what evidence means

Status: Accepted
Date: 2026-12-13

## Decision
- Use Mesa **lavapipe** (Vulkan on CPU) extracted locally from the Ubuntu deb matching the installed Mesa 25.2.8,
  selected with `VK_ICD_FILENAMES`; run Godot inside `xvfb-run`. No system packages installed.
- Screenshots captured this way are genuine Forward+ output (same shaders, same post-processing) and count as
  rendered evidence. They are inspected with image-reading tools. El's human art review remains pending.
- Frame timing on lavapipe is CPU-bound and **not representative**. Benchmarks are executed to prove the tooling and
  are labelled `host=cpu-lavapipe`. The runtime gate (≥60 FPS @1080p) is reported **NOT_RUN** on reference hardware.
- Audio cannot be heard (no sound device). Audio wiring is tested for presence/bus routing only.

## How El reproduces on a GPU PC
`tools/run.sh`, `tools/capture.sh`, `tools/benchmark.sh` skip the lavapipe override when `NOEN_USE_LAVAPIPE=0`
(Linux) and the same Godot arguments work on Windows (see README).
