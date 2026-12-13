# ADR-005 — Export with official templates in a self-contained toolchain

Status: Accepted
Date: 2026-12-13

## Decision
- `tools/export.sh` downloads the official `Godot_v4.7.2-stable_export_templates.tpz` (1.28 GB) once into
  `.tools/dl/`. It verifies the archive's SHA-512 against `third_party/dependencies.lock.json`, then extracts only
  three files: `linux_release.x86_64`, `windows_release_x86_64.exe` and `version.txt`.
- An empty `._sc_` file next to the editor binary puts Godot in self-contained mode. Templates and editor data then
  live in `.tools/godot/editor_data/`, and nothing is written to the user's global Godot folders.
- Presets are in `game/export_presets.cfg`. Both are x86_64 release builds with a separate `.pck` and no code
  signing:
  - Linux writes to `builds/NOEN_v0.1_linux_x86_64/`;
  - Windows writes to `builds/NOEN_v0.1_windows_x86_64/`.
  The JSON data folders are explicitly included and `tests/` is excluded.
- SHA-256 hashes of every build file go to `artifacts/<id>/build_hashes.sha256`.

## Verification policy
The exported **Linux** build is launched: the headless route suite runs, and a plain windowed start under Xvfb is
screenshotted. The **Windows** build is exported only. It is reported as NOT_RUN until someone launches it on
Windows.
