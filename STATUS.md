# STATUS — Project NOEN v0.1 (Vela Street / The Quiet Signal)

Resume from here after any interruption. Update after every checkpoint.

| Stage | State | Evidence |
| --- | --- | --- |
| 0 Preflight | DONE | `docs/preflight.md`, `docs/PLAN.md`, `docs/decisions/ADR-00{1,2,3}*`, `third_party/dependencies.lock.json`, `lore/*` |
| 1 Core logic + tests | IN PROGRESS | — |
| 2 Asset factory + visual lab | NOT STARTED | — |
| 3 Physical loop | NOT STARTED | — |
| 4 Digital layer | NOT STARTED | — |
| 5 Hardening + release | NOT STARTED | — |

## Environment facts (see docs/preflight.md)
- No GPU. Forward+ renders on CPU via local Mesa lavapipe under Xvfb → real screenshots, non-representative FPS.
- Toolchain in `.tools/` (git-ignored); restore with `tools/bootstrap.sh`.
- Repo is PUBLIC: local commits only; ask El before any push.
- Original lore drafts not supplied; digest-only canon (lore/decisions.md D-01).

## Next actions
1. Core models + test runner.
