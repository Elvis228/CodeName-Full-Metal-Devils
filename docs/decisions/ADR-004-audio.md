# ADR-004 — Offline synthesised audio and AudioDirector

Status: Accepted (provisional sound design; awaiting a listening review by El)
Date: 2026-12-13

## Context
The brief requires original audio, no paid or AI services, and nothing fetched at runtime. CC0 sound libraries are
unreachable from this host, and the host has no audio output device, so nothing can be listened to here.

## Decision
- `assets/source/audio/gen_audio.py` (numpy + the stdlib `wave` module, fixed seeds) synthesises 37 original 16-bit
  WAVs into `game/assets/runtime/audio/`:
  - ambience beds: street rain, interior rain, cafe murmur, annex hum, domain drone;
  - a distant rail pass;
  - footsteps, four variants each for concrete, wet, metal and tile;
  - UI ticks and confirms;
  - door, breaker, lever, scan, alarm and jack in/out effects.
- Loops are made from FFT-shaped periodic noise, so the seams are sample-continuous. Looping is set at runtime
  (`AudioStreamWAV.LOOP_FORWARD`), so no import settings are needed.
- `core/audio_director.gd` owns all playback:
  - beds crossfade from the player's zone, the rain amount and the current domain;
  - footsteps come from the player's `footstep` signal, using the surface under the player;
  - UI sounds map from notification kinds;
  - interaction sounds come from every `Interactable.performed` signal, via the group plus `node_added`;
  - the alarm loops while the alarm level is ≥ 2.

## Verification
The `audio` route checks that the director exists and all 37 streams load, then checks the bed crossfades: open
rain on the street, muffled rain inside the cafe, the drone in the Deep Sea, and the drone fading after jack-out.
Interaction and footstep sounds are wired but have no automated check. **Nobody has listened to the result**, so
mix levels and timbre are unverified.

## Consequences
Sound design is placeholder-grade but complete and fully reproducible. Replacing any file keeps its name and its
manifest entry (`python3 tools/validate_assets.py --write`).
