# Godot 4.8-stable compatibility check (2026-12-15)

**Why:** El's PC has Godot 4.8-stable, but v0.1 is pinned to and was evidenced on 4.7.2-stable.

**Engine:** the official Linux build `Godot_v4.8-stable_linux.x86_64.zip` (4.8.stable.official.6b1d9928d), with
its SHA-512 matched against the release's `SHA512-SUMS.txt`. It ran in self-contained mode on a scratch copy of
`game/` (without `.godot/`), so the repository and the 4.7.2 setup were not touched. The renderer was Mesa lavapipe
under Xvfb, as for v0.1 (no GPU).

| Check | Result | File |
| --- | --- | --- |
| Clean import | PASS, no errors or warnings | `logs/import.log` |
| Unit tests | PASS, 28/28 | `tests/test_results.json`, `logs/unit.log` |
| Route suite | PASS, 11/11, restart included | `tests/routes.json`, `logs/routes.log` |
| Stress run | PASS, 13 checks (nodes 2152 → 2153) | `tests/stress.json`, `logs/stress.log` |
| Renders 02, 06, 11 against 4.7.2 | Same look. Brightness is within ±0.003 of 4.7.2; the mean pixel difference is 1.1–2.6 out of 255 (PSNR 29.7–34.5 dB), and it comes from pedestrian positions and rain streaks, which vary between runs | `screenshots/`, `screenshots/compare_*.png` (4.7.2 left, 4.8 right) |

**What 4.8 changes on disk:** its import adds new option lines to every `.import` file: 49 models, 41 PNGs and 42
JPGs. One example is `mesh_library/create_categories_from_hierarchy=false`. `project.godot` was not changed by the
headless import. The editor may still offer to upgrade the project's version when opened interactively; that was
not tested here. Do not commit these changes unless the project is deliberately moved to 4.8.

**Not checked here:**
- a GPU frame rate;
- the Windows build;
- an export made with 4.8 templates.

An editor and its export templates must be the same version, so a 4.8 editor needs the 4.8 templates.
