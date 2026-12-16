"""NOEN v0.1 modular kit + hero props. Run with the project-local Blender module:

    .tools/venv/bin/python assets/source/blender/build_kit.py <repo_root> [asset ...]

Each asset function builds into an empty scene and is exported to game/assets/runtime/models/<name>.glb.
Front faces -Y in Blender (= +Z in Godot). Generic material slots (M_wall, M_trim, ...) are remapped per
instance in Godot (game/world/material_library.gd), so one module serves several colour variants.
"""
import os
import sys
import json
import math
import hashlib

import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from kit_lib import Part, reset_scene, export, tri_count, empty  # noqa: E402

ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
ROOT = ARGS[0] if ARGS else os.path.abspath(os.path.join(os.path.dirname(__file__), "../../.."))
OUT = os.path.join(ROOT, "game/assets/runtime/models")
ASSETS = {}


def asset(fn):
    ASSETS[fn.__name__] = fn
    return fn


# ============================================================== facade modules (4 m grid)
@asset
def facade_shop():
    """Ground-floor shopfront, 4 x 3.6 m. Origin bottom-centre of street face."""
    p, D = Part("facade_shop"), 0.3
    p.boxmm((-2.0, 0, 0), (-1.62, D, 3.6), "M_wall", 0.012)
    p.boxmm((1.62, 0, 0), (2.0, D, 3.6), "M_wall", 0.012)
    p.boxmm((-1.62, 0, 3.05), (1.62, D, 3.6), "M_wall", 0.012)
    p.boxmm((-2.02, -0.09, 3.42), (2.02, 0.05, 3.58), "M_trim", 0.01)
    p.boxmm((-1.62, -0.07, 2.74), (1.62, 0.22, 3.05), "M_trim", 0.01)
    for i in range(9):  # roller shutter, half lowered
        z = 2.74 - 0.07 - i * 0.075
        p.box((3.22, 0.025, 0.07), (0, -0.01, z), "M_shutter", 0.006, 1)
    p.boxmm((-1.64, -0.04, 2.0), (-1.6, 0.02, 2.74), "M_metal")
    p.boxmm((1.6, -0.04, 2.0), (1.64, 0.02, 2.74), "M_metal")
    p.boxmm((-1.62, 0, 0), (1.62, 1.6, 0.12), "M_trim", 0.008)
    p.boxmm((-1.62, 1.55, 0.12), (1.62, 1.7, 2.74), "M_inner")
    p.boxmm((-1.7, D, 0.12), (-1.62, 1.6, 2.74), "M_inner")
    p.boxmm((1.62, D, 0.12), (1.7, 1.6, 2.74), "M_inner")
    p.boxmm((-1.62, 0.0, 2.7), (1.62, 1.6, 2.76), "M_inner")
    p.boxmm((-1.48, 0.025, 0.12), (1.48, 0.56, 1.02), "M_trim", 0.012)
    p.boxmm((-1.55, -0.015, 1.02), (1.55, 0.60, 1.065), "M_wood", 0.009)
    for x in (-1.04, 0.0, 1.04):
        p.box((0.96, 0.025, 0.68), (x, 0.019, 0.57), "M_clad", 0.007)
    p.boxmm((-1.5, 1.3, 1.3), (1.5, 1.55, 1.34), "M_wood", 0.004)
    p.boxmm((-1.5, 1.3, 1.85), (1.5, 1.55, 1.89), "M_wood", 0.004)
    p.finish()


@asset
def facade_window():
    """Upper floor wall with barred window, 4 x 3.2 m."""
    p, D = Part("facade_window"), 0.28
    p.boxmm((-2.0, 0, 0), (-0.78, D, 3.2), "M_wall", 0.01)
    p.boxmm((0.78, 0, 0), (2.0, D, 3.2), "M_wall", 0.01)
    p.boxmm((-0.78, 0, 0), (0.78, D, 0.95), "M_wall", 0.01)
    p.boxmm((-0.78, 0, 2.38), (0.78, D, 3.2), "M_wall", 0.01)
    p.boxmm((-2.02, -0.05, 0.0), (2.02, 0.02, 0.14), "M_trim", 0.008)
    # Precast reveal, projecting sill and thermal break around a recessed frame.
    p.boxmm((-1.00, -0.18, 0.83), (1.00, 0.12, 0.95), "M_trim", 0.012)
    p.boxmm((-0.99, -0.13, 2.38), (0.99, 0.06, 2.52), "M_trim", 0.012)
    for side in (-1, 1):
        p.box((0.16, 0.22, 1.43), (side * 0.86, -0.03, 1.665), "M_trim", 0.012)
        p.box((0.055, 0.06, 1.33), (side * 0.72, -0.06, 1.665), "M_frame", 0.004)
    p.box((1.84, 0.024, 0.028), (0, -0.15, 0.827), "M_frame", 0.004)
    for x0, x1 in ((-0.78, -0.72), (0.72, 0.78), (-0.03, 0.03)):
        p.boxmm((x0, 0.1, 0.95), (x1, 0.2, 2.38), "M_frame")
    p.boxmm((-0.78, 0.1, 0.95), (0.78, 0.2, 1.01), "M_frame")
    p.boxmm((-0.78, 0.1, 2.32), (0.78, 0.2, 2.38), "M_frame")
    p.boxmm((-0.72, 0.145, 1.01), (0.72, 0.155, 2.32), "M_glass")
    p.boxmm((-0.72, 0.4, 1.01), (0.72, 0.42, 2.32), "M_curtain")
    p.boxmm((-0.78, 1.4, 0.95), (0.78, 1.45, 2.38), "M_inner")
    for k in range(10):
        x = -0.68 + k * (1.36 / 9)
        p.cyl(0.009, 1.38, (x, -0.03, 1.66), "M_metal", 6)
    for z in (1.0, 1.66, 2.32):
        p.boxmm((-0.74, -0.05, z - 0.015), (0.74, -0.01, z + 0.015), "M_metal")
    p.finish()


@asset
def facade_cladding():
    """Corrugated cladding over block wall, 4 x 3.2 m, with patch sheet and conduit."""
    p, D = Part("facade_cladding"), 0.28
    p.boxmm((-2.0, 0.06, 0), (2.0, D, 3.2), "M_wall")
    for z in (0.4, 1.6, 2.8):
        p.boxmm((-2.0, 0.02, z - 0.04), (2.0, 0.06, z + 0.04), "M_metal")
    p.sheet(2.05, 3.1, (-0.98, 0.0, 1.58), "M_clad", nx=110, ny=1, rot=(90, 0, 0), wave=(0.011, 0.076), thickness=0.002)
    p.sheet(2.0, 2.2, (1.0, -0.012, 1.15), "M_clad2", nx=108, ny=1, rot=(90, 0, 1.2), wave=(0.011, 0.076), thickness=0.002)
    p.sheet(2.0, 0.95, (1.0, -0.004, 2.72), "M_clad", nx=108, ny=1, rot=(90, 0, -0.6), wave=(0.011, 0.076), thickness=0.002)
    p.pipe([(1.85, -0.06, 0.2), (1.85, -0.06, 3.2)], 0.022, "M_metal", 8)
    p.box((0.22, 0.1, 0.28), (1.85, -0.07, 1.5), "M_trim", 0.01)
    p.boxmm((-2.02, -0.04, 3.1), (2.02, 0.06, 3.2), "M_trim", 0.008)
    p.finish()


@asset
def facade_plain():
    """Rendered block wall with downpipe, vent and meter box, 4 x 3.2 m."""
    p, D = Part("facade_plain"), 0.28
    p.boxmm((-2.0, 0, 0), (2.0, D, 3.2), "M_wall", 0.01)
    p.boxmm((-2.02, -0.05, 0.0), (2.02, 0.02, 0.14), "M_trim", 0.008)
    p.pipe([(-1.7, -0.08, 3.2), (-1.7, -0.08, 0.35), (-1.7, -0.25, 0.1)], 0.045, "M_metal", 10)
    for z in (0.8, 1.8, 2.8):
        p.box((0.12, 0.08, 0.03), (-1.7, -0.04, z), "M_metal")
    p.box((0.5, 0.06, 0.32), (0.6, -0.03, 2.4), "M_trim", 0.008)
    for k in range(6):
        p.box((0.44, 0.03, 0.012), (0.6, -0.065, 2.29 + k * 0.045), "M_metal")
    p.box((0.42, 0.18, 0.55), (1.3, -0.09, 1.3), "M_metal", 0.015)
    p.pipe([(1.3, -0.09, 1.57), (1.3, -0.09, 3.2)], 0.018, "M_cable", 6)
    p.finish()


@asset
def service_louver():
    """Recessed mechanical bay, 4 x 3.2 m, with baffled ventilation and access panels."""
    p = Part("service_louver")
    p.box((4.0, 0.28, 3.2), (0, 0.14, 1.6), "M_wall", 0.012)
    p.box((4.0, 0.21, 0.16), (0, -0.04, 0.08), "M_trim", 0.012)
    p.box((2.65, 0.20, 1.72), (-0.31, -0.06, 1.74), "M_frame", 0.018)
    for x in (-0.95, 0.33):
        p.box((1.20, 0.026, 1.50), (x, -0.168, 1.74), "M_bezel", 0.006)
        for row in range(10):
            p.box((1.14, 0.105, 0.055), (x, -0.21, 1.10 + row * 0.14), "M_housing", 0.004, 1,
                  rot=(24, 0, 0))
    p.box((0.48, 0.13, 1.30), (1.48, -0.065, 1.48), "M_clad", 0.013)
    for z in (1.04, 1.92):
        p.box((0.12, 0.035, 0.06), (1.62, -0.14, z), "M_frame", 0.005)
    p.box((3.48, 0.25, 0.11), (0.1, -0.09, 2.67), "M_trim", 0.01)
    p.finish()


@asset
def storm_grate():
    """Flush 0.92 x 0.30 m gutter inlet, with a shallow dark recess and cast ribs."""
    p = Part("storm_grate")
    p.box((0.96, 0.32, 0.012), (0, 0, 0), "M_bezel")
    for y in (-0.145, 0.145):
        p.box((0.96, 0.031, 0.022), (0, y, 0.012), "M_metal", 0.003)
    for x in (-0.465, 0.465):
        p.box((0.030, 0.26, 0.022), (x, 0, 0.012), "M_metal", 0.003)
    for i in range(14):
        p.box((0.026, 0.266, 0.016), ((i - 6.5) * 0.063, 0, 0.011), "M_metal", 0.003, 1)
    p.finish()


@asset
def cable_tray():
    """Three-metre suspended ladder tray with continuous cables and ceiling brackets."""
    p = Part("cable_tray")
    for y in (-0.245, 0.245):
        p.box((3.0, 0.032, 0.094), (0, y, 0), "M_housing", 0.004)
        for x in (-1.05, 1.05):
            p.box((0.023, 0.027, 0.54), (x, y, 0.26), "M_steel")
            p.box((0.13, 0.09, 0.028), (x, y, 0.526), "M_metal", 0.005)
    for i in range(10):
        p.box((0.038, 0.47, 0.034), ((i - 4.5) * 0.30, 0, -0.025), "M_housing", 0.003)
    for i in range(7):
        y = (i - 3) * 0.054
        p.pipe([(-1.5, y, 0.03), (1.5, y, 0.03)], 0.014, "M_door" if i == 2 else "M_cable", 8)
    p.finish()


@asset
def parapet():
    p = Part("parapet")
    p.boxmm((-2.0, 0, 0), (2.0, 0.28, 0.8), "M_wall", 0.01)
    p.boxmm((-2.03, -0.06, 0.8), (2.03, 0.34, 0.88), "M_trim", 0.012)
    p.finish()


# ============================================================== openings / doors
@asset
def window_frame_wide():
    """Shop/cafe window: 4.1 x 2.0 m opening insert, 3 panes. Origin bottom-centre, outer face y=0."""
    p, W, H = Part("window_frame_wide"), 4.1, 2.0
    fw = 0.07
    p.boxmm((-W / 2, 0.02, 0), (W / 2, 0.16, fw), "M_frame", 0.006)
    p.boxmm((-W / 2, 0.02, H - fw), (W / 2, 0.16, H), "M_frame", 0.006)
    for x in (-W / 2, -W / 6 - fw / 2, W / 6 - fw / 2, W / 2 - fw):
        p.boxmm((x, 0.02, 0), (x + fw, 0.16, H), "M_frame", 0.006)
    p.boxmm((-W / 2, 0.02, 1.52), (W / 2, 0.16, 1.56), "M_frame", 0.004)
    p.boxmm((-W / 2 + fw, 0.085, fw), (W / 2 - fw, 0.095, H - fw), "M_glass")
    p.boxmm((-W / 2 - 0.05, -0.12, -0.06), (W / 2 + 0.05, 0.18, 0.0), "M_trim", 0.01)
    p.finish()


@asset
def door_frame():
    """Frame for a 1.2 x 2.2 m opening in a 0.3 m wall. Origin bottom-centre, outer face y=0."""
    p = Part("door_frame")
    p.boxmm((-0.68, -0.04, 0), (-0.6, 0.32, 2.28), "M_frame", 0.008)
    p.boxmm((0.6, -0.04, 0), (0.68, 0.32, 2.28), "M_frame", 0.008)
    p.boxmm((-0.68, -0.04, 2.2), (0.68, 0.32, 2.28), "M_frame", 0.008)
    p.boxmm((-0.62, -0.02, 0), (0.62, 0.32, 0.03), "M_metal", 0.004)
    p.finish()


@asset
def door_leaf_steel():
    """1.18 x 2.18 m steel service door. Origin at hinge edge (x=0), bottom, outer face y=0."""
    p, W, H = Part("door_leaf_steel"), 1.18, 2.18
    p.boxmm((0, 0, 0), (W, 0.05, H), "M_door", 0.008)
    for z0, z1 in ((0.15, 0.95), (1.15, 2.0)):
        p.boxmm((0.12, -0.008, z0), (W - 0.12, 0.0, z1), "M_door", 0.004)
    p.boxmm((0.2, -0.07, 1.0), (W - 0.12, -0.04, 1.06), "M_metal", 0.008)
    p.box((0.04, 0.05, 0.06), (0.24, -0.03, 1.03), "M_metal")
    p.box((0.04, 0.05, 0.06), (W - 0.16, -0.03, 1.03), "M_metal")
    p.box((0.08, 0.02, 0.14), (W - 0.18, -0.01, 1.3), "M_metal", 0.004)
    p.boxmm((0.3, -0.004, 1.55), (0.9, 0.0, 1.85), "M_signplate")
    p.finish()


@asset
def roller_door():
    """5 x 3.4 m closed roller door with guides and drum box. Origin bottom-centre, face y=0."""
    p = Part("roller_door")
    for i in range(44):
        p.box((4.9, 0.03, 0.074), (0, 0.04, 0.04 + i * 0.076), "M_shutter", 0.006, 1)
    p.boxmm((-2.58, -0.02, 0), (-2.45, 0.12, 3.45), "M_metal", 0.006)
    p.boxmm((2.45, -0.02, 0), (2.58, 0.12, 3.45), "M_metal", 0.006)
    p.boxmm((-2.62, -0.18, 3.38), (2.62, 0.14, 3.85), "M_trim", 0.012)
    p.boxmm((-0.3, -0.02, 0.3), (0.3, 0.02, 0.42), "M_metal", 0.004)
    p.finish()


# ============================================================== street dressing
@asset
def awning():
    """4 m awning, 1.7 m projection. Origin at wall mount line (top, y=0), projects to -Y."""
    p = Part("awning")
    p.sheet(4.0, 1.75, (0, -0.86, -0.32), "M_fabric", nx=16, ny=10, rot=(-18, 0, 0), sag=0.07, thickness=0.006)
    for x in (-1.95, 0.0, 1.95):
        p.pipe([(x, 0.02, 0.0), (x, -1.7, -0.6)], 0.018, "M_metal", 8)
        p.pipe([(x, 0.02, -0.75), (x, -1.0, -0.36)], 0.014, "M_metal", 8)
    p.pipe([(-2.0, -1.7, -0.6), (2.0, -1.7, -0.6)], 0.02, "M_metal", 8)
    p.boxmm((-2.0, -0.02, -0.05), (2.0, 0.04, 0.06), "M_metal", 0.006)
    p.sheet(4.0, 0.22, (0, -1.72, -0.72), "M_fabric", nx=16, ny=2, rot=(90, 0, 0), thickness=0.004)
    p.finish()


@asset
def stall():
    """Market stall 2.4 x 1.8 m. Origin floor centre; customer side faces -Y."""
    p = Part("stall")
    for x in (-1.15, 1.15):
        for y in (-0.85, 0.85):
            p.cyl(0.03, 2.4, (x, y, 1.2), "M_metal", 10)
    p.sheet(2.6, 2.1, (0, 0, 2.48), "M_fabric", nx=12, ny=10, rot=(6, 0, 0), sag=0.08, thickness=0.006)
    p.boxmm((-1.2, -0.89, 0.16), (1.2, -0.45, 0.92), "M_crate", 0.012)
    for x in (-1.13, -0.38, 0.38, 1.13):
        p.box((0.06, 0.085, 0.83), (x, -0.89, 0.48), "M_metal", 0.006)
    for z in (0.21, 0.43, 0.65, 0.87):
        p.box((2.26, 0.034, 0.186), (0, -0.909, z), "M_wood", 0.006)
    p.boxmm((-1.25, -1.0, 0.92), (1.25, -0.4, 0.97), "M_wood", 0.008)
    for i, x in enumerate((-0.8, -0.25, 0.3, 0.85)):
        p.box((0.48, 0.40, 0.026), (x, -0.72, 0.994), "M_crate", 0.005)
        for y in (-0.91, -0.53):
            p.box((0.48, 0.02, 0.093), (x, y, 1.042), "M_crate", 0.005)
        for side in (-1, 1):
            p.box((0.02, 0.38, 0.093), (x + side * 0.23, -0.72, 1.042), "M_crate", 0.005)
        for k in range(6):
            p.sphere(0.059, (x - 0.14 + (k % 3) * 0.14, -0.8 + (k // 3) * 0.15, 1.068 + 0.01 * (k % 2)),
                     "M_produce_a" if i % 2 else "M_produce_b", 10, 7, (1, 0.9, 1.1 if i % 2 else 0.78))
    p.boxmm((-1.15, 0.81, 0.12), (1.15, 0.85, 1.7), "M_crate", 0.01)
    for x in (-1.12, 0.0, 1.12):
        p.box((0.052, 0.34, 1.66), (x, 0.67, 0.88), "M_metal", 0.006)
    for z in (0.6, 1.15):
        p.boxmm((-1.12, 0.5, z), (1.12, 0.85, z + 0.03), "M_wood")
    p.pipe([(0, -0.3, 2.42), (0, -0.3, 2.05)], 0.004, "M_cable", 4)
    p.cyl(0.07, 0.08, (0, -0.3, 2.02), "M_metal", 12, r2=0.11)
    p.sphere(0.035, (0, -0.3, 1.96), "M_lamp", 10, 6)
    p.cable((-1.15, -0.85, 2.3), (1.15, -0.85, 2.3), 0.12, 0.006, "M_cable", 10, 4)
    p.finish()


@asset
def crate():
    p = Part("crate")
    p.boxmm((-0.3, -0.2, 0), (0.3, 0.2, 0.32), "M_crate", 0.012)
    for x in (-0.31, 0.31):
        p.boxmm((x - 0.008, -0.12, 0.2), (x + 0.008, 0.12, 0.26), "M_crate")
    p.finish()


@asset
def barrel():
    p = Part("barrel")
    p.cyl(0.29, 0.88, (0, 0, 0.44), "M_barrel", 20, bevel=0.01)
    for z in (0.22, 0.66):
        p.cyl(0.298, 0.03, (0, 0, z), "M_barrel", 20)
    p.finish()


@asset
def gas_bottle():
    p = Part("gas_bottle")
    p.cyl(0.15, 0.72, (0, 0, 0.42), "M_gas", 16)
    p.sphere(0.15, (0, 0, 0.78), "M_gas", 16, 8, (1, 1, 0.5))
    p.cyl(0.155, 0.06, (0, 0, 0.03), "M_metal", 16)
    p.cyl(0.03, 0.08, (0, 0, 0.88), "M_metal", 10)
    p.finish()


@asset
def plastic_chair():
    p = Part("plastic_chair")
    p.boxmm((-0.22, -0.22, 0.42), (0.22, 0.22, 0.46), "M_plastic", 0.015)
    p.boxmm((-0.22, 0.18, 0.46), (0.22, 0.23, 0.86), "M_plastic", 0.015)
    for x in (-0.19, 0.19):
        for y in (-0.19, 0.19):
            p.cyl(0.018, 0.42, (x, y, 0.21), "M_plastic", 8)
    p.finish()


@asset
def plastic_table():
    p = Part("plastic_table")
    p.cyl(0.4, 0.03, (0, 0, 0.72), "M_plastic", 24, bevel=0.008)
    p.cyl(0.03, 0.7, (0, 0, 0.36), "M_metal", 10)
    p.cyl(0.22, 0.03, (0, 0, 0.015), "M_metal", 16)
    p.finish()


@asset
def ac_unit():
    p = Part("ac_unit")
    p.boxmm((-0.42, -0.32, 0), (0.42, 0.0, 0.58), "M_appliance", 0.02)
    p.cyl(0.21, 0.02, (-0.1, -0.33, 0.29), "M_metal", 20, rot=(90, 0, 0))
    for k in range(5):
        p.boxmm((-0.31, -0.345, 0.12 + k * 0.08), (0.11, -0.335, 0.13 + k * 0.08), "M_metal")
    for x in (-0.36, 0.36):
        p.boxmm((x - 0.02, -0.36, -0.04), (x + 0.02, 0.0, 0.0), "M_metal")
    p.pipe([(0.35, -0.1, 0.1), (0.35, -0.1, -0.25), (0.35, 0.0, -0.4)], 0.01, "M_cable", 6)
    p.finish()


@asset
def water_tank():
    p = Part("water_tank")
    p.cyl(0.65, 1.5, (0, 0, 1.05), "M_tank", 24, bevel=0.02)
    for z in (0.6, 1.05, 1.5):
        p.cyl(0.66, 0.04, (0, 0, z), "M_tank", 24)
    for a in range(4):
        x, y = math.cos(a * math.pi / 2) * 0.45, math.sin(a * math.pi / 2) * 0.45
        p.box((0.06, 0.06, 0.3), (x, y, 0.15), "M_metal")
    p.pipe([(0.6, 0, 0.5), (0.9, 0, 0.5), (0.9, 0, 0.0)], 0.03, "M_metal", 8)
    p.finish()


@asset
def roof_vent():
    p = Part("roof_vent")
    p.boxmm((-0.35, -0.35, 0), (0.35, 0.35, 0.5), "M_metal", 0.012)
    p.cyl(0.25, 0.4, (0, 0, 0.7), "M_metal", 16)
    p.cyl(0.36, 0.06, (0, 0, 0.95), "M_metal", 16, r2=0.1)
    p.finish()


@asset
def sat_dish():
    p = Part("sat_dish")
    p.cyl(0.03, 1.1, (0, 0, 0.55), "M_metal", 8)
    p.sphere(0.45, (0, -0.15, 1.2), "M_appliance", 20, 8, (1, 0.25, 1))
    p.pipe([(0, -0.25, 1.2), (0, -0.55, 1.3)], 0.01, "M_metal", 6)
    p.finish()


@asset
def cables_span():
    """Five sagging cables across a 12 m street; origin at centre, ends at x=+-6, z=0."""
    p = Part("cables_span")
    for k, (dz, dy, sag) in enumerate(((0.0, 0.0, 0.9), (0.12, 0.08, 1.1), (-0.15, -0.1, 0.7), (0.3, 0.2, 1.3), (-0.05, 0.3, 0.95))):
        p.cable((-6, dy, dz), (6, dy + 0.1 * k, dz + 0.05 * k), sag, 0.012 + 0.003 * (k % 2), "M_cable", 18, 5)
    p.finish()


@asset
def pipe_bundle():
    """4 m horizontal pipe/conduit run with brackets; origin at wall (y=0), z=0 at pipe centre line."""
    p = Part("pipe_bundle")
    for k, (r, dy, dz, m) in enumerate(((0.06, -0.1, 0.0, "M_pipe"), (0.035, -0.08, 0.15, "M_metal"), (0.02, -0.06, 0.25, "M_cable"), (0.02, -0.06, 0.3, "M_cable"))):
        p.pipe([(-2.0, dy, dz), (2.0, dy, dz)], r, m, 10)
    for x in (-1.5, 0.0, 1.5):
        p.boxmm((x - 0.02, -0.18, -0.08), (x + 0.02, 0.0, 0.34), "M_metal", 0.004)
    p.finish()


@asset
def streetlamp():
    p = Part("streetlamp")
    p.cyl(0.08, 0.5, (0, 0, 0.25), "M_metal", 12, r2=0.06)
    p.cyl(0.055, 5.6, (0, 0, 3.0), "M_metal", 12, r2=0.045)
    p.pipe([(0, 0, 5.7), (0, -0.4, 5.95), (0, -1.3, 6.0)], 0.04, "M_metal", 10)
    p.boxmm((-0.16, -1.6, 5.88), (0.16, -1.0, 6.04), "M_metal", 0.02)
    p.boxmm((-0.12, -1.55, 5.86), (0.12, -1.05, 5.88), "M_lamp_sodium")
    p.box((0.2, 0.08, 0.3), (0, 0.08, 2.5), "M_metal", 0.01)
    p.finish()


@asset
def jersey_barrier():
    p = Part("jersey_barrier")
    p.boxmm((-1.5, -0.3, 0), (1.5, 0.3, 0.3), "M_concrete", 0.02)
    p.boxmm((-1.5, -0.17, 0.3), (1.5, 0.17, 0.85), "M_concrete", 0.03)
    p.finish()


@asset
def fence_panel():
    """2.5 m welded mesh panel, 2.2 m high, on two posts. Origin bottom-left-centre line."""
    p = Part("fence_panel")
    for x in (0.0, 2.5):
        p.box((0.06, 0.06, 2.3), (x, 0, 1.15), "M_metal", 0.006)
    for k in range(1, 25):
        p.box((0.008, 0.008, 2.1), (k * 0.1, 0, 1.1), "M_metal")
    for z in (0.1, 0.6, 1.1, 1.6, 2.15):
        p.box((2.5, 0.012, 0.012), (1.25, 0, z), "M_metal")
    p.finish()


# ============================================================== hero / interactive props
@asset
def terminal_wall():
    """WaveOS wall terminal (hero). 0.56 x 0.84 x 0.14 m. Origin at wall contact, bottom (z=0) = 1.0 m mount.
    Preserve the existing screen mount, interaction volume and wall pivot."""
    p = Part("terminal_wall")
    p.boxmm((-0.28, -0.12, 0.0), (0.28, 0.0, 0.84), "M_housing", 0.018, 3)
    p.boxmm((-0.23, -0.128, 0.355), (0.23, -0.11, 0.685), "M_bezel", 0.008)
    for x in (-0.247, 0.247):
        p.box((0.031, 0.045, 0.57), (x, -0.119, 0.40), "M_metal", 0.006)
        for z in (0.18, 0.63):
            p.cyl(0.007, 0.007, (x, -0.145, z), "M_steel", 6, rot=(90, 0, 0))
    p.boxmm((-0.27, -0.22, 0.70), (0.27, -0.1, 0.73), "M_housing", 0.01)
    for s in (-1, 1):
        p.boxmm((s * 0.27 - 0.01, -0.22, 0.6), (s * 0.27 + 0.01, -0.1, 0.73), "M_housing", 0.004)
    for r in range(4):
        for c in range(3):
            p.box((0.042, 0.016, 0.032), (-0.06 + c * 0.05, -0.128, 0.27 - r * 0.042), "M_rubber", 0.004, 1)
    p.boxmm((0.12, -0.135, 0.13), (0.22, -0.115, 0.3), "M_bezel", 0.006)
    p.boxmm((0.135, -0.14, 0.24), (0.205, -0.134, 0.248), "M_rubber")
    p.box((0.083, 0.010, 0.038), (0.17, -0.141, 0.27), "M_card", 0.004)
    p.box((0.075, 0.011, 0.013), (0.17, -0.146, 0.24), "M_steel", 0.002)
    p.box((0.14, 0.006, 0.025), (0.15, -0.125, 0.765), "M_signplate", 0.002)
    p.box((0.02, 0.008, 0.012), (-0.2, -0.123, 0.31), "M_led_teal")
    p.box((0.02, 0.008, 0.012), (-0.2, -0.123, 0.28), "M_led_amber")
    p.boxmm((-0.29, -0.02, -0.04), (0.29, 0.0, 0.0), "M_metal")
    p.boxmm((-0.29, -0.02, 0.84), (0.29, 0.0, 0.88), "M_metal")
    p.pipe([(0.18, -0.06, 0.84), (0.18, -0.06, 1.35), (0.18, -0.02, 1.6)], 0.022, "M_conduit", 10)
    p.pipe([(-0.18, -0.05, 0.84), (-0.18, -0.05, 1.6)], 0.012, "M_cable", 6)
    for k in range(6):
        p.box((0.4, 0.004, 0.008), (0, -0.124, 0.06 + k * 0.016), "M_bezel")
    p.finish()


@asset
def relay_cabinet():
    """Community relay rack VELA-07. 0.9 x 0.8 x 2.1 m. Origin floor centre; front faces -Y."""
    p = Part("relay_cabinet")
    p.boxmm((-0.45, -0.4, 0.0), (0.45, 0.4, 2.1), "M_housing", 0.015, 2)
    p.boxmm((-0.43, -0.415, 0.08), (0.43, -0.39, 2.02), "M_door", 0.006)
    for k in range(14):
        p.boxmm((-0.35, -0.42, 0.18 + k * 0.035), (0.35, -0.414, 0.19 + k * 0.035), "M_metal")
    for row in range(3):
        z = 1.05 + row * 0.22
        p.boxmm((-0.38, -0.425, z), (0.38, -0.41, z + 0.16), "M_bezel", 0.004)
        p.boxmm((-0.34, -0.435, z + 0.03), (-0.08, -0.42, z + 0.13), "M_card", 0.004)
        for i in range(8):
            p.box((0.016, 0.006, 0.016), (0.0 + i * 0.04, -0.43, z + 0.11), ("M_led_green", "M_led_red", "M_led_amber")[row] if i < 5 else "M_led_green", 0.0)
        for i in range(8):
            p.box((0.016, 0.006, 0.016), (0.0 + i * 0.04, -0.43, z + 0.05), "M_led_teal")
    p.boxmm((-0.38, -0.425, 1.78), (0.38, -0.41, 1.95), "M_bezel", 0.004)
    p.boxmm((-0.2, -0.43, 1.82), (0.2, -0.42, 1.91), "M_signplate")
    p.boxmm((0.34, -0.47, 0.9), (0.37, -0.42, 1.3), "M_metal", 0.006)
    p.boxmm((-0.47, -0.42, 2.1), (0.47, 0.42, 2.18), "M_metal")
    for k in range(7):
        x = -0.3 + k * 0.1
        p.pipe([(x, 0.0, 2.15), (x, 0.0 + 0.05 * (k % 2), 2.6), (x, 0.3, 3.2)], 0.014 + 0.004 * (k % 3), "M_cable", 6)
    p.cyl(0.05, 0.08, (0.32, -0.25, 2.22), "M_led_amber", 12)
    p.finish()


@asset
def utility_box():
    """Walkway maintenance box housing the maglock isolator. Origin at wall, bottom. Lever pivot (Godot):
    (0.08, -0.17, 0.38)."""
    p = Part("utility_box")
    p.boxmm((-0.3, -0.16, 0.0), (0.3, 0.0, 0.8), "M_housing", 0.012)
    p.boxmm((-0.27, -0.17, 0.48), (0.27, -0.16, 0.74), "M_signplate")
    p.boxmm((0.0, -0.18, 0.28), (0.16, -0.16, 0.48), "M_bezel", 0.006)
    p.boxmm((-0.24, -0.175, 0.08), (-0.05, -0.16, 0.38), "M_bezel", 0.004)
    p.box((0.016, 0.006, 0.016), (-0.2, -0.178, 0.34), "M_led_green")
    p.pipe([(-0.15, -0.08, 0.8), (-0.15, -0.08, 1.8)], 0.02, "M_conduit", 8)
    p.finish()


@asset
def breaker_lever():
    """Lever handle; origin at pivot. Rotates about X: up (0 deg) = ON, down (+120 deg) = ISOLATED."""
    p = Part("breaker_lever")
    p.cyl(0.018, 0.06, (0, 0, 0), "M_metal", 10, rot=(0, 90, 0))
    p.box((0.024, 0.024, 0.14), (0, -0.02, 0.07), "M_metal", 0.004)
    p.box((0.05, 0.04, 0.035), (0, -0.025, 0.15), "M_handle", 0.008)
    p.finish()


# ============================================================== Bluenight cafe
@asset
def cafe_counter():
    """L-shaped counter: 4.0 m run along X + 1.6 m return along +Y at x=+2. Origin floor, front (customer) face y=0."""
    p = Part("cafe_counter")
    p.boxmm((-2.0, 0.05, 0.0), (2.0, 0.65, 1.0), "M_counter_front", 0.012)
    p.boxmm((1.4, 0.65, 0.0), (2.0, 2.2, 1.0), "M_counter_front", 0.012)
    p.boxmm((-2.06, -0.06, 1.0), (2.06, 0.7, 1.05), "M_wood", 0.01)
    p.boxmm((1.34, 0.7, 1.0), (2.06, 2.25, 1.05), "M_wood", 0.01)
    for k in range(9):
        x = -1.85 + k * 0.45
        p.boxmm((x, 0.03, 0.12), (x + 0.02, 0.05, 0.92), "M_trim")
    p.pipe([(-2.0, -0.12, 0.22), (2.0, -0.12, 0.22)], 0.022, "M_chrome", 12)
    for x in (-1.6, 0.0, 1.6):
        p.pipe([(x, -0.12, 0.22), (x, 0.05, 0.22)], 0.012, "M_chrome", 8)
    p.boxmm((-2.0, 0.65, 0.0), (1.4, 0.7, 0.1), "M_trim")
    p.finish()


@asset
def brewing_station():
    """Back-bar brewing station: 2.4 x 0.6 m, urns + espresso machine + kettle. Origin floor, front y=0."""
    p = Part("brewing_station")
    p.boxmm((-1.2, 0.0, 0.0), (1.2, 0.6, 0.9), "M_counter_front", 0.01)
    p.boxmm((-1.22, -0.02, 0.9), (1.22, 0.62, 0.94), "M_steel", 0.006)
    for x in (-0.85, -0.45):
        p.cyl(0.16, 0.5, (x, 0.3, 1.19), "M_chrome", 24, bevel=0.01)
        p.cyl(0.165, 0.03, (x, 0.3, 1.45), "M_rubber", 24)
        p.box((0.03, 0.08, 0.03), (x, 0.1, 1.04), "M_rubber")
    p.boxmm((0.0, 0.1, 0.94), (0.7, 0.55, 1.4), "M_appliance_red", 0.03, 3)
    p.boxmm((0.02, 0.08, 1.24), (0.68, 0.12, 1.3), "M_chrome", 0.006)
    for x in (0.18, 0.52):
        p.cyl(0.035, 0.08, (x, 0.07, 1.18), "M_chrome", 12)
        p.box((0.02, 0.14, 0.02), (x, -0.02, 1.14), "M_rubber")
    p.cyl(0.03, 0.04, (0.35, 0.05, 1.33), "M_chrome", 12, rot=(90, 0, 0))
    p.cyl(0.08, 0.22, (0.95, 0.3, 1.05), "M_chrome", 16, r2=0.06)
    p.pipe([(1.02, 0.3, 1.12), (1.06, 0.3, 1.12), (1.06, 0.3, 1.04)], 0.012, "M_rubber", 6)
    for k in range(6):
        p.cyl(0.04, 0.08, (-1.05 + k * 0.1, 0.48, 0.98), "M_ceramic", 12, r2=0.035)
    p.finish()


@asset
def shelf_jars():
    """Wall shelving 2.4 x 0.3 x 1.2 m with jars, tins and a repaired radio. Origin at wall bottom (z=1.2 mount)."""
    p = Part("shelf_jars")
    for z in (0.0, 0.42, 0.84):
        p.boxmm((-1.2, -0.3, z), (1.2, 0.0, z + 0.03), "M_wood", 0.006)
    for x in (-1.15, 1.15):
        p.boxmm((x - 0.015, -0.28, -0.1), (x + 0.015, -0.02, 0.9), "M_metal")
    import random
    rnd = random.Random(7)
    for z in (0.03, 0.45):
        x = -1.1
        while x < 1.05:
            kind = rnd.random()
            if kind < 0.5:
                r = rnd.uniform(0.04, 0.06)
                h = rnd.uniform(0.14, 0.24)
                p.cyl(r, h, (x + r, -0.15, z + h / 2), "M_jar_glass", 12)
                p.cyl(r * 1.02, 0.02, (x + r, -0.15, z + h + 0.01), "M_metal", 12)
                x += 2 * r + 0.03
            elif kind < 0.8:
                r = 0.04
                p.cyl(r, 0.12, (x + r, -0.15, z + 0.06), rnd.choice(["M_tin_a", "M_tin_b"]), 12)
                x += 2 * r + 0.02
            else:
                p.boxmm((x, -0.25, z), (x + 0.12, -0.08, z + 0.2), "M_crate", 0.006)
                x += 0.15
    p.boxmm((-0.5, -0.24, 0.87), (0.05, -0.04, 1.15), "M_appliance", 0.015)
    p.cyl(0.07, 0.01, (-0.35, -0.245, 1.0), "M_metal", 16, rot=(90, 0, 0))
    p.box((0.18, 0.01, 0.05), (-0.1, -0.245, 1.07), "M_led_amber")
    p.pipe([(0.0, -0.06, 1.15), (0.1, -0.06, 1.35)], 0.003, "M_metal", 4)
    p.finish()


@asset
def stool():
    p = Part("stool")
    p.cyl(0.19, 0.06, (0, 0, 0.74), "M_fabric_dark", 20, bevel=0.015)
    p.cyl(0.025, 0.7, (0, 0, 0.38), "M_chrome", 10)
    p.cyl(0.2, 0.025, (0, 0, 0.015), "M_chrome", 20)
    p.cyl(0.16, 0.015, (0, 0, 0.3), "M_chrome", 20)
    p.finish()


@asset
def cafe_table():
    p = Part("cafe_table")
    p.cyl(0.36, 0.035, (0, 0, 0.74), "M_wood", 28, bevel=0.01)
    p.cyl(0.035, 0.72, (0, 0, 0.37), "M_metal", 12)
    p.cyl(0.24, 0.03, (0, 0, 0.015), "M_metal", 20)
    p.cyl(0.04, 0.08, (0.12, 0.05, 0.8), "M_ceramic", 12, r2=0.035)
    p.finish()


@asset
def cafe_chair():
    p = Part("cafe_chair")
    p.boxmm((-0.21, -0.21, 0.44), (0.21, 0.21, 0.48), "M_wood", 0.01)
    for x in (-0.18, 0.18):
        for y in (-0.18, 0.18):
            p.box((0.035, 0.035, 0.44), (x, y, 0.22), "M_wood", 0.006)
        p.box((0.035, 0.035, 0.42), (x, 0.18, 0.69), "M_wood", 0.006)
    for z in (0.66, 0.84):
        p.boxmm((-0.2, 0.165, z), (0.2, 0.195, z + 0.06), "M_wood", 0.006)
    p.finish()


@asset
def booth_bench():
    """Upholstered wall booth, 1.8 m long. Origin floor, front y=0, back against +Y."""
    p = Part("booth_bench")
    p.boxmm((-0.9, 0.0, 0.0), (0.9, 0.55, 0.38), "M_wood", 0.01)
    p.boxmm((-0.88, 0.02, 0.38), (0.88, 0.53, 0.47), "M_fabric_dark", 0.03, 3)
    p.boxmm((-0.9, 0.5, 0.0), (0.9, 0.62, 1.15), "M_wood", 0.01)
    p.boxmm((-0.88, 0.42, 0.5), (0.88, 0.52, 1.08), "M_fabric_dark", 0.03, 3)
    p.finish()


@asset
def dive_booth():
    """Public dive booth: partitioned seat, cyberdeck, headset on hook. 1.4 x 1.2 x 2.2 m. Origin floor, open side -Y."""
    p = Part("dive_booth")
    for x in (-0.7, 0.7):
        p.boxmm((x - 0.03, 0.0, 0.0), (x + 0.03, 1.2, 2.0), "M_panel", 0.01)
    p.boxmm((-0.73, 1.15, 0.0), (0.73, 1.21, 2.0), "M_panel", 0.01)
    p.boxmm((-0.73, -0.02, 1.95), (0.73, 1.21, 2.05), "M_panel", 0.01)
    p.boxmm((-0.5, 0.55, 0.0), (0.5, 1.1, 0.42), "M_wood", 0.01)
    p.boxmm((-0.48, 0.57, 0.42), (0.48, 1.08, 0.5), "M_fabric_dark", 0.025, 3)
    p.boxmm((-0.48, 0.95, 0.5), (0.48, 1.08, 1.05), "M_fabric_dark", 0.025, 3)
    p.boxmm((-0.6, 0.0, 0.72), (0.6, 0.45, 0.76), "M_wood", 0.008)
    p.boxmm((-0.25, 0.08, 0.76), (0.25, 0.36, 0.83), "M_housing", 0.012, 2)
    p.boxmm((-0.22, 0.1, 0.83), (0.22, 0.34, 0.835), "M_bezel")
    p.box((0.3, 0.012, 0.01), (0, 0.09, 0.8), "M_led_teal")
    p.boxmm((-0.24, 0.3, 0.83), (0.24, 0.32, 1.05), "M_bezel", 0.005)
    p.boxmm((-0.22, 0.298, 0.85), (0.22, 0.3, 1.03), "M_screen_glow")
    p.cyl(0.11, 0.04, (0.45, 0.4, 1.35), "M_housing", 16, rot=(90, 0, 0))
    p.pipe([(0.35, 0.4, 1.35), (0.45, 0.4, 1.46), (0.55, 0.4, 1.35)], 0.012, "M_rubber", 6)
    p.pipe([(0.45, 0.42, 1.3), (0.3, 0.3, 0.9), (0.15, 0.25, 0.83)], 0.005, "M_cable", 5)
    p.finish()


@asset
def pendant_lamp():
    """Origin at ceiling; hangs 0.9 m. Bulb centre at z=-0.86."""
    p = Part("pendant_lamp")
    p.pipe([(0, 0, 0), (0, 0, -0.74)], 0.004, "M_cable", 4)
    p.cyl(0.2, 0.16, (0, 0, -0.82), "M_shade", 20, r2=0.05)
    p.sphere(0.045, (0, 0, -0.88), "M_lamp", 10, 6)
    p.cyl(0.08, 0.01, (0, 0, 0.0), "M_metal", 12)
    p.finish()


@asset
def repair_bench():
    """Electronics repair bench 1.6 m. Origin floor, front y=0."""
    p = Part("repair_bench")
    p.boxmm((-0.8, 0.0, 0.76), (0.8, 0.6, 0.8), "M_wood", 0.006)
    for x in (-0.75, 0.75):
        p.boxmm((x - 0.025, 0.05, 0), (x + 0.025, 0.55, 0.76), "M_metal")
    p.boxmm((-0.5, 0.15, 0.8), (-0.15, 0.45, 0.98), "M_appliance", 0.012)
    p.boxmm((-0.48, 0.145, 0.84), (-0.2, 0.15, 0.94), "M_bezel")
    p.boxmm((0.0, 0.2, 0.8), (0.32, 0.42, 0.86), "M_card", 0.004)
    p.cyl(0.012, 0.18, (0.45, 0.3, 0.89), "M_metal", 8, rot=(0, 60, 0))
    p.box((0.12, 0.08, 0.05), (0.55, 0.4, 0.825), "M_housing", 0.008)
    p.pipe([(0.55, 0.45, 0.83), (0.6, 0.58, 0.9), (0.6, 0.6, 1.3)], 0.005, "M_cable", 4)
    p.cyl(0.08, 0.4, (-0.6, 0.45, 1.0), "M_metal", 8)
    p.cyl(0.07, 0.06, (-0.45, 0.4, 1.22), "M_shade", 12, r2=0.03, rot=(0, -35, 0))
    p.finish()


# ============================================================== access structures
@asset
def stairs_steel():
    """Straight steel stair, 1.2 m wide, rise 3.6 m over run 5.4 m along +Y. Origin bottom-centre of first tread."""
    p = Part("stairs_steel")
    n, rise, run = 20, 3.6, 5.4
    for i in range(n):
        y, z = i * run / n, (i + 1) * rise / n
        p.boxmm((-0.58, y, z - 0.035), (0.58, y + run / n + 0.02, z), "M_grate", 0.004, 1)
    for x in (-0.62, 0.62):
        p.pipe([(x, -0.1, 0.0), (x, run + 0.1, rise)], 0.03, "M_metal", 4)
        posts = [(x, run * k / 4, rise * k / 4) for k in range(5)]
        for (px, py, pz) in posts:
            p.cyl(0.022, 1.0, (px, py, pz + 0.5), "M_metal", 8)
        p.pipe([(x, -0.05, 1.0), (x, run + 0.05, rise + 1.0)], 0.024, "M_rail", 8)
    p.finish()


@asset
def walkway_4m():
    """Walkway segment 4 m long (X) x 1.4 m deep (+Y from wall face at y=1.4 ... front edge y=0). Deck top z=0."""
    p = Part("walkway_4m")
    p.boxmm((-2.0, 0.0, -0.05), (2.0, 1.4, 0.0), "M_grate", 0.004, 1)
    for x in (-1.95, 1.95):
        p.boxmm((x - 0.05, 0.0, -0.25), (x + 0.05, 1.4, -0.05), "M_metal")
        p.pipe([(x, 0.05, -0.25), (x, 1.35, -1.1)], 0.03, "M_metal", 6)
    p.boxmm((-2.0, -0.03, -0.25), (2.0, 0.05, -0.05), "M_metal")
    for x in (-1.95, 0.0):
        p.cyl(0.022, 1.05, (x, 0.04, 0.52), "M_metal", 8)
    p.pipe([(-2.0, 0.04, 1.05), (2.0, 0.04, 1.05)], 0.024, "M_rail", 8)
    p.pipe([(-2.0, 0.04, 0.55), (2.0, 0.04, 0.55)], 0.016, "M_metal", 6)
    p.boxmm((-2.0, 0.02, 0.0), (2.0, 0.06, 0.12), "M_metal")
    p.finish()


# ============================================================== Deep Sea (Civic Exchange)
@asset
def civic_arch():
    """Red-brick arcade bay, 4 m wide x 6 m tall, 0.8 m deep. Origin bottom-centre, front y=0."""
    p = Part("civic_arch")
    p.boxmm((-2.0, 0, 0), (-1.45, 0.8, 4.4), "M_brick", 0.01)
    p.boxmm((1.45, 0, 0), (2.0, 0.8, 4.4), "M_brick", 0.01)
    p.boxmm((-2.0, 0, 4.4), (2.0, 0.8, 6.0), "M_brick", 0.01)
    segs = 14
    for i in range(segs):
        a0, a1 = math.pi * i / segs, math.pi * (i + 1) / segs
        x0, z0 = math.cos(a0) * 1.45, 3.0 + math.sin(a0) * 1.4
        x1, z1 = math.cos(a1) * 1.45, 3.0 + math.sin(a1) * 1.4
        top = 4.42
        p.boxmm((min(x0, x1), 0, max(z0, z1)), (max(x0, x1), 0.8, top), "M_brick")
        p.boxmm((min(x0, x1) - 0.01, -0.06, min(z0, z1) - 0.02), (max(x0, x1) + 0.01, 0.0, max(z0, z1) + 0.12), "M_stone")
    for s in (-1, 1):
        xc = s * 1.725
        p.boxmm((xc - 0.34, -0.1, 0), (xc + 0.34, 0.9, 0.5), "M_stone", 0.015)
        p.boxmm((xc - 0.32, -0.1, 2.9), (xc + 0.32, 0.9, 3.05), "M_stone", 0.015)
    p.boxmm((-2.05, -0.12, 5.6), (2.05, 0.9, 5.8), "M_stone", 0.02)
    p.boxmm((-2.05, -0.06, 4.6), (2.05, 0.82, 4.7), "M_stone", 0.01)
    p.finish()


@asset
def civic_column():
    p = Part("civic_column")
    p.boxmm((-0.4, -0.4, 0), (0.4, 0.4, 0.35), "M_stone", 0.02)
    p.cyl(0.28, 4.2, (0, 0, 2.45), "M_stone", 24, r2=0.25)
    p.boxmm((-0.42, -0.42, 4.55), (0.42, 0.42, 4.8), "M_stone", 0.02)
    p.finish()


@asset
def domain_console():
    """Lever console for one relay lane. Origin floor; lever pivot (Godot) at (0, -0.12, 1.12)."""
    p = Part("domain_console")
    p.boxmm((-0.35, -0.3, 0), (0.35, 0.3, 0.2), "M_stone", 0.02)
    p.boxmm((-0.25, -0.2, 0.2), (0.25, 0.2, 1.0), "M_brick", 0.01)
    p.boxmm((-0.32, -0.27, 1.0), (0.32, 0.27, 1.08), "M_stone", 0.015)
    p.boxmm((-0.12, -0.16, 1.08), (0.12, -0.08, 1.16), "M_bronze", 0.01)
    p.boxmm((-0.26, -0.21, 0.6), (0.26, -0.2, 0.9), "M_glow_panel")
    p.finish()


@asset
def domain_lever():
    """Origin at pivot; rotates about X."""
    p = Part("domain_lever")
    p.cyl(0.025, 0.26, (0, 0, 0), "M_bronze", 12, rot=(0, 90, 0))
    p.cyl(0.018, 0.42, (0, 0, 0.21), "M_bronze", 10)
    p.sphere(0.045, (0, 0, 0.44), "M_glow_knob", 12, 8)
    p.finish()


@asset
def civic_bench():
    p = Part("civic_bench")
    p.boxmm((-0.9, -0.22, 0.0), (-0.7, 0.22, 0.42), "M_stone", 0.02)
    p.boxmm((0.7, -0.22, 0.0), (0.9, 0.22, 0.42), "M_stone", 0.02)
    p.boxmm((-1.0, -0.25, 0.42), (1.0, 0.25, 0.5), "M_wood", 0.012)
    p.finish()


@asset
def plaque_frame():
    """Bronze frame for the charter plaque (sign texture quad in Godot: 1.6 x 1.0 centred at z=1.5)."""
    p = Part("plaque_frame")
    p.boxmm((-0.88, 0.0, 0.92), (0.88, 0.06, 0.98), "M_bronze", 0.008)
    p.boxmm((-0.88, 0.0, 2.02), (0.88, 0.06, 2.08), "M_bronze", 0.008)
    p.boxmm((-0.88, 0.0, 0.92), (-0.82, 0.06, 2.08), "M_bronze", 0.008)
    p.boxmm((0.82, 0.0, 0.92), (0.88, 0.06, 2.08), "M_bronze", 0.008)
    p.finish()


# ============================================================== first-person forearm (augmented)
@asset
def arm_fp():
    """Right forearm + hand for the first-person view. Origin at elbow; forearm extends along +Y (forward),
    palm faces -Z (down). Skin and augmentation plating are separate slots."""
    p = Part("arm_fp")
    rings = []
    # forearm: elliptical loft from elbow (y=0) to wrist (y=0.27)
    import bmesh
    from mathutils import Vector
    bm = p.bm
    secs = 16
    prof = [(0.0, 0.048, 0.042), (0.06, 0.05, 0.043), (0.14, 0.044, 0.036), (0.22, 0.034, 0.024), (0.27, 0.031, 0.02)]
    mi = p._mi("M_skin")
    for (y, rx, rz) in prof:
        rings.append([bm.verts.new(Vector((math.cos(t) * rx, y, math.sin(t) * rz))) for t in [2 * math.pi * k / secs for k in range(secs)]])
    for i in range(len(rings) - 1):
        for k in range(secs):
            f = bm.faces.new((rings[i][k], rings[i][(k + 1) % secs], rings[i + 1][(k + 1) % secs], rings[i + 1][k]))
            f.material_index = mi
    f = bm.faces.new(rings[0][::-1])
    f.material_index = mi
    # augmentation: dorsal plating, wrist ring, light channel (Kiku/HEAM interface — original design)
    for k, (y0, y1) in enumerate(((0.03, 0.09), (0.095, 0.15), (0.155, 0.205))):
        w = 0.046 - k * 0.006
        p.boxmm((-w, y0, 0.02), (w, y1, 0.05 - k * 0.004), "M_aug", 0.006)
    p.box((0.008, 0.16, 0.004), (0.0, 0.12, 0.052 - 0.004), "M_led_teal")
    p.cyl(0.036, 0.03, (0, 0.255, 0.0), "M_aug", 20, rot=(90, 0, 0), bevel=0.004)
    p.box((0.02, 0.012, 0.006), (0.02, 0.255, 0.034), "M_led_teal")
    # hand: palm + thumb + four fingers (two segments each), relaxed curl
    p.box((0.075, 0.085, 0.026), (0.0, 0.32, -0.004), "M_skin", 0.01, 2)
    for i in range(4):
        x = -0.027 + i * 0.018
        L = (0.042, 0.048, 0.045, 0.036)[i]
        p.pipe([(x, 0.36, -0.002), (x, 0.36 + L, -0.012), (x, 0.36 + L * 1.65, -0.035)], 0.0085, "M_skin", 8)
    p.pipe([(0.04, 0.29, -0.008), (0.058, 0.33, -0.015), (0.06, 0.365, -0.03)], 0.011, "M_skin", 8)
    p.finish(smooth_angle=60)


# ============================================================== segmented character proxy
@asset
def cafe_apron():
    """Work apron anchored at the proxy's hips, with curved canvas, bindings and a front pocket."""
    p = Part("cafe_apron")
    p.sheet(0.34, 0.62, (0, -0.14, 0.05), "M_apron", nx=10, ny=8, rot=(90, 0, 0),
            wave=(0.010, 0.19), sag=0.018, thickness=0.006)
    p.box((0.35, 0.022, 0.043), (0, -0.149, 0.11), "M_binding", 0.009)
    p.box((0.19, 0.019, 0.13), (0.035, -0.163, -0.006), "M_apron", 0.009, 3)
    p.box((0.19, 0.017, 0.018), (0.035, -0.177, 0.058), "M_binding", 0.006)
    p.box((0.33, 0.011, 0.016), (0, -0.143, -0.253), "M_binding", 0.005)
    for side in (-1, 1):
        p.pipe([(side * 0.145, -0.146, 0.11), (side * 0.16, -0.08, 0.11),
                (side * 0.16, 0.045, 0.11), (0, 0.113, 0.105)], 0.009, "M_binding", 8)
    p.finish()


@asset
def cafe_headwrap():
    """Folded cloth headwrap on the existing head pivot."""
    p = Part("cafe_headwrap")
    p.sphere(0.111, (0, 0.008, 0.17), "M_fabric", 24, 16, (0.97, 1.02, 0.99))
    for i in range(3):
        points = []
        for step in range(13):
            angle = math.pi * (step / 12)
            points.append((math.cos(angle) * 0.101, -math.sin(angle) * (0.103 - i * 0.009),
                           0.154 + i * 0.024 + math.cos(angle) * 0.018))
        p.pipe(points, 0.009, "M_binding" if i == 0 else "M_fabric", 8)
    p.sphere(0.041, (0.063, 0.095, 0.193), "M_fabric", 16, 10, (1.0, 0.65, 0.89))
    p.finish()


@asset
def mannequin():
    """Honest segmented character proxy (no skinning). Parts are separate objects with pivots at joints so
    Godot can animate rigid rotations. Height ~1.74 m. Slots: M_skin, M_top, M_bottom, M_shoes, M_hair."""
    root = empty("Mannequin")
    hips = empty("Hips", (0, 0, 0.98), root)
    pelvis = Part("Pelvis")
    pelvis.box((0.34, 0.2, 0.16), (0, 0, -0.02), "M_bottom", 0.05, 3)
    pelvis.finish(parent=hips)
    torso = empty("Torso", (0, 0, 0.06), hips)
    t = Part("TorsoMesh")
    t.box((0.36, 0.21, 0.3), (0, 0, 0.16), "M_top", 0.07, 3)
    t.box((0.42, 0.23, 0.22), (0, 0, 0.4), "M_top", 0.08, 3)
    t.box((0.2, 0.17, 0.07), (0, 0.0, 0.53), "M_top", 0.03, 2)
    t.box((0.4, 0.025, 0.36), (0, -0.112, 0.3), "M_top", 0.01, 1)
    t.finish(parent=torso)
    neck = empty("Neck", (0, 0, 0.56), torso)
    nk = Part("NeckMesh")
    nk.cyl(0.055, 0.12, (0, 0, 0.04), "M_skin", 12)
    nk.finish(parent=neck)
    head = empty("Head", (0, 0, 0.1), neck)
    h = Part("HeadMesh")
    h.sphere(0.1, (0, -0.005, 0.11), "M_skin", 20, 14, (0.92, 1.05, 1.18))
    h.sphere(0.06, (0, -0.045, 0.045), "M_skin", 14, 8, (1.1, 1.0, 0.9))
    h.box((0.03, 0.03, 0.05), (0, -0.1, 0.1), "M_skin", 0.012, 2)
    h.sphere(0.103, (0, 0.012, 0.15), "M_hair", 20, 12, (0.95, 1.04, 1.0))
    for s in (-1, 1):
        h.sphere(0.012, (s * 0.035, -0.088, 0.125), "M_eye", 8, 6)
        h.box((0.035, 0.012, 0.008), (s * 0.036, -0.09, 0.148), "M_hair", 0.003, 1)
    h.finish(parent=head)
    for side, s in (("L", 1), ("R", -1)):
        sh = empty("UpperArm_" + side, (s * 0.23, 0, 0.47), torso)
        ua = Part("UpperArmMesh_" + side)
        ua.cyl(0.055, 0.3, (0, 0, -0.14), "M_top", 12, r2=0.048, bevel=0.01)
        ua.sphere(0.06, (0, 0, 0.0), "M_top", 12, 8)
        ua.finish(parent=sh)
        el = empty("LowerArm_" + side, (0, 0, -0.29), sh)
        la = Part("LowerArmMesh_" + side)
        la.cyl(0.044, 0.26, (0, 0, -0.12), "M_top", 12, r2=0.036)
        la.cyl(0.034, 0.06, (0, 0, -0.27), "M_skin", 10)
        la.finish(parent=el)
        hand = Part("HandMesh_" + side)
        hand.box((0.04, 0.085, 0.1), (0, 0, -0.35), "M_skin", 0.018, 2)
        hand.box((0.022, 0.025, 0.05), (0, -0.04, -0.33), "M_skin", 0.01, 2)
        hand.finish(parent=el)
        hip = empty("Thigh_" + side, (s * 0.1, 0, -0.04), hips)
        th = Part("ThighMesh_" + side)
        th.cyl(0.08, 0.44, (0, 0, -0.21), "M_bottom", 14, r2=0.062, bevel=0.01)
        th.finish(parent=hip)
        kn = empty("Shin_" + side, (0, 0, -0.43), hip)
        sn = Part("ShinMesh_" + side)
        sn.cyl(0.06, 0.42, (0, 0, -0.2), "M_bottom", 14, r2=0.048)
        sn.finish(parent=kn)
        ft = Part("FootMesh_" + side)
        ft.box((0.1, 0.26, 0.08), (0, -0.05, -0.45), "M_shoes", 0.03, 2)
        ft.finish(parent=kn)


def main():
    os.makedirs(OUT, exist_ok=True)
    names = ARGS[1:] or list(ASSETS)
    report = {}
    for name in names:
        reset_scene()
        ASSETS[name]()
        path = os.path.join(OUT, name + ".glb")
        export(path)
        with open(path, "rb") as f:
            digest = hashlib.sha256(f.read()).hexdigest()
        report[name] = {"tris": tri_count(), "sha256": digest, "bytes": os.path.getsize(path), "blender": bpy.app.version_string}
        print(f"ASSET {name:22s} tris={report[name]['tris']:6d}")
    man = os.path.join(ROOT, "assets/source/blender/kit_report.json")
    old = json.load(open(man)) if os.path.exists(man) else {}
    old.update(report)
    json.dump(dict(sorted(old.items())), open(man, "w"), indent=1)


if __name__ == "__main__":
    main()
