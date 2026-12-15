# Gameplay pass — known issues and limits

Honest list for El. "NOT_RUN" means nobody has done it; nothing here is inferred from a headless run.

| # | Area | Issue | State |
| --- | --- | --- | --- |
| G1 | Feel | No human has played the new movement, parkour, deck or DAEMONs. Numbers come from scripted routes (`routes.json`), not from play | NOT_RUN — El to play |
| G2 | Parkour | Moves are camera-only: no first-person hands or body animation for vault, climb, hang or wall run | Open |
| G3 | Level | Vela Street has no parkour-specific geometry; the full move set is exercised on a test course 200 m above the street (tests only, never visible in play). Stalls, barrels, crates, facades and the walkway work with the moves | Waiting for El (adding rooftop routes changes the level) |
| G4 | Scan | The scan pulse reads the depth buffer (Forward+ only). The Compatibility renderer would need `depth * 2 - 1`; the project ships Forward+ only | By design |
| G5 | Scan | Labels can still crowd when many contacts are close together on screen (they step down to avoid overlap, up to 6 lines) | Minor |
| G6 | DAEMONs | Only the one annex guard has cyberware to target; civilians are refused by design (lore D-10) | By design for the slice |
| G7 | Balance | Buffer size, DAEMON costs, trace values and firmware prices are first guesses (data in `data/deck.json`, `data/network.json`) | Untuned |
| G8 | Capture | `22_daemon` holds the upload at 62% for the still; everything else in that frame is live state | Noted in the manifest |
| G9 | Windows | This pass was not exported or launched on Windows | NOT_RUN |
| G10 | Performance | lavapipe (CPU) only; FPS from this host is not representative | NOT_RUN on a GPU |
