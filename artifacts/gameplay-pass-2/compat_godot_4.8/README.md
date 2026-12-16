# Gameplay pass 2 on Godot 4.8-stable (2026-12-16)

**Why:** El plays on Godot 4.8-stable. This pass was built and evidenced on the pinned 4.7.2-stable.

**Engine and setup:**
- The same official Linux build as pass 1's check: 4.8.stable.official.6b1d9928d (`logs/version.txt`). Its
  SHA-512 was matched against the release's `SHA512-SUMS.txt` in pass 1.
- It ran in self-contained mode on a scratch copy of the final `game/`, without `.godot/`, so the repository's
  4.7.2 setup was not touched.
- The renderer was Mesa lavapipe under Xvfb (no GPU on this host).

| Check | Result | File |
| --- | --- | --- |
| Clean import | PASS, no script or parse errors | `logs/import.log` |
| Unit tests | PASS, 39/39 | `tests/test_results.json`, `logs/unit.log` |
| Route suite | PASS, 22/22, including the new `edges` route and the extended `parkour` and `daemons` | `tests/routes.json`, `logs/routes.log` |
| Stress run | PASS, 13 checks (nodes 2236 → 2237) | `tests/stress.json`, `logs/stress.log` |

User arguments were passed after `++`, as in the Windows commands. The "resources still in use at exit" lines in the
logs are Godot's shutdown report: the same in 4.7.2 and in pass 1, and they do not affect results.

**Not checked here:**
- screenshots on 4.8 (the pass-2 captures were rendered on 4.7.2);
- Windows;
- a GPU frame rate;
- a person playing it;
- an export made with 4.8 templates.
