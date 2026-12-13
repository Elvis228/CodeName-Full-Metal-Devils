# ADR-001 — Engine, renderer and runtime libraries

Status: Accepted (provisional; engine choice still subject to El's visual review)
Date: 2026-12-13

## Context
The brief nominates Godot 4.7.2 stable (Forward+, GDScript, native Jolt, NavigationServer3D) as the hypothesis,
with 4.8 to be compared only if a material issue appears. The host has no GPU.

## Decision
- Pin **Godot 4.7.2-stable official** (`ed1daf0bf`), verified against the official SHA512-SUMS.txt.
- Renderer **Forward+** (Vulkan). On this host it runs on Mesa lavapipe; on El's PC it uses the real GPU.
- Physics: built-in **Jolt Physics** (`physics/3d/physics_engine="Jolt Physics"`), physics interpolation on.
- Navigation: NavigationServer3D, navmesh baked at level build time from static proxy colliders only.
- GI: no SDFGI/VoxelGI/LightmapGI in v0.1. Lighting = sky + directional + practical OmniLight/SpotLight,
  ReflectionProbes, SSAO, SSIL, selective SSR. Rationale: lightmap baking needs the editor GUI/GPU path and would
  slow iteration; stacking GI techniques is explicitly discouraged. Revisit LightmapGI for the cafe on GPU hardware.
- Tonemapper **AgX**, fixed exposure per preset, controlled glow.
- Godot 4.8 not evaluated: no material issue found with 4.7.2.

## Rejected / deferred
- COGITO: not downloaded. A ~400-line native controller covers walk/run/crouch/look/interact; COGITO would import
  inventory, wieldables, quest and save systems that duplicate ours.
- GUT, LimboAI, Dialogue Manager: native substitutes are small and testable; avoids version-matching risk.
- Effekseer, Terrain3D, Voxel Tools, FuncGodot/TrenchBroom: not needed for this footprint.

## Consequences
No third-party code in the game. All runtime code is first-party GDScript.
