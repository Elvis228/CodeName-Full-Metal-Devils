# Known issues — gameplay pass 2 (edges, DAEMON list, docs)

This pass follows `artifacts/gameplay-pass/`. Issues G1–G10 from that pass still apply unless a row below changes
them.

| # | Area | Issue | State |
| --- | --- | --- | --- |
| G1 | Feel | No human has played ledge grab, shimmy, clamber-over or the DAEMON list. Every number comes from scripted routes | NOT_RUN: El to play |
| G2 | Parkour | Still camera-only: no hands or body for hang, shimmy, climb-over or vault. Scheduled as step 6 (v0.3) in `docs/graphics_uplift.md` | Open |
| G3 | Level | **Partly addressed.** Vela Street's own rails, fences, crates and stairs now work as edges (route `edges`), and boundaries are marked and refused. There are still no rooftop routes. The annex roof is a boundary (razor wire), because rooftops would expand the level | Waiting for El |
| E1 | Balance | Ledge grab reach (2.2 m above the feet in a jump) and the catch window are first guesses | Untuned |
| E2 | Level | The yard crate stack sits half under the walkway landing, so it is not a step up to the landing. Left as built, because moving it would change capture 13 and the stealth routes' cover | By choice; easy to change if El wants that path |
| E3 | Collision | Colliders now match the models for the street clutter and the alley props (crates were 0.8 m boxes around 0.32 m crates). Other dressing was not audited prop by prop | Partly done |
| E4 | Safety net | Falling below y −6 puts the player back on the last ground they stood on. It should never trigger in normal play: a climb-over needs floor beyond within 8 m. The route only checks it with a forced fall | Backstop only |
| E5 | Input | With the deck out, keys 1–4 choose a DAEMON. Dialogue, panels and the hack view take those keys first, so there is no conflict in tests. Not tried by a person | NOT_RUN by a human |
| E6 | Save | Old saves that bought Climb (now innate) get the point back on load. The unit test covers this; no real old save file was loaded | Tested with a synthetic save |
| G9 | Windows | This pass was not exported or launched on Windows. Earlier, El ran pass 1 on Windows 4.8 | NOT_RUN |
| G10 | Performance | lavapipe (CPU) only. FPS from this host is not representative | NOT_RUN on a GPU |
