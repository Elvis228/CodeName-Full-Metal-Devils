# Gameplay pass on Godot 4.8-stable (2026-12-16)

**Why:** El plays on Godot 4.8-stable; the gameplay pass was built and evidenced on the pinned 4.7.2-stable.

**Engine:** the official Linux build `Godot_v4.8-stable_linux.x86_64.zip` (4.8.stable.official.6b1d9928d), with its
SHA-512 matched against the release's `SHA512-SUMS.txt`. It ran in self-contained mode on a scratch copy of `game/`
(without `.godot/`), so the repository's `.import` files and the 4.7.2 setup were not touched. The renderer was Mesa
lavapipe under Xvfb (no GPU on this host).

| Check | Result | File |
| --- | --- | --- |
| Clean import | PASS, no errors | `logs/import.log` |
| Unit tests | PASS, 39/39 | `tests/test_results.json`, `logs/unit.log` |
| Route suite | PASS, 21/21, including the 10 gameplay-pass routes | `tests/routes.json`, `logs/routes.log` |
| Stress run | PASS, 13 checks (nodes 2212 → 2213) | `tests/stress.json`, `logs/stress.log` |
| Renders 18 (scan Mk III) and 22 (DAEMON upload) | Both pass the capture checks; the scan pulse, rim and x-ray shaders compile and draw the same as on 4.7.2 (18 kept here) | `screenshots/18_scan_mk3.png`, `capture_manifest.json` |

The user arguments in this run were passed after `++` instead of `--` (Godot accepts both). `++` is what the Windows
test commands use, because PowerShell can treat a bare `--` specially.

**Not checked here:** Windows, a GPU frame rate, a person playing it, and an export made with 4.8 templates.
