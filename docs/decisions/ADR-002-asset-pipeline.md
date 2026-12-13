# ADR-002 — Asset pipeline

Status: Accepted
Date: 2026-12-13

## Context
Poly Haven, ambientCG, Quaternius and MakeHuman/MPFB2 asset servers are unreachable from this host. The brief
prefers Blender + CC0 resources and forbids generation-service dependencies.

## Decision
1. **Textures**: `assets/source/textures/gen_textures.py` (numpy + Pillow, fixed seeds) writes original PBR sets
   (albedo sRGB; normal OpenGL/+Y as Godot expects; roughness/metal/AO as linear data) into
   `game/assets/runtime/textures/`. Deterministic: same script → same bytes (hashes in `assets_manifest.json`).
2. **Signage / decals**: generated in the same script with Pillow using Inter / JetBrains Mono (OFL-1.1, from the
   Ubuntu font packages; licence copied into `third_party/licenses/`). Plain English and original symbols only.
3. **Geometry**: `assets/source/blender/build_kit.py` runs in Blender 5.3.1 (`bpy`) background mode, builds the
   modular kit and hero props with bevels and weighted normals on a 1/2/4 m grid, applies transforms, and exports one
   GLB per asset to `game/assets/runtime/models/`. Material slots carry names (`M_*`) only. The geometry is
   reproducible, but the bytes are not: Blender's export varies triangle order and planar-face triangulation from
   run to run. `tools/regen_check.sh` checks geometric equivalence (known issue 20a).
4. **Materials**: `game/world/material_library.gd` maps `M_*` names to shared Godot materials. Architecture uses
   world-space triplanar mapping (consistent texel density, no UV stretching). Wetness is a shared shader parameter
   that changes roughness, darkens albedo and adds puddle masks/ripples — never global metalness.
5. **Collision**: never from render meshes. Builders add box/convex proxy colliders explicitly.
6. **Audio**: `assets/source/audio/gen_audio.py` synthesises original ambience/SFX as 16-bit WAV.
7. **Characters**: no licensed realistic human base mesh is reachable. Characters are built from an honest
   segmented proxy (clothed mannequin construction). **Character fidelity = BLOCKED** for the visual gate.

## Consequences
Every runtime asset is first-party and recreatable with `tools/gen_assets.sh`. No downloaded art ships.
