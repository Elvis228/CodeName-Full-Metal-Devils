"""Small deterministic bmesh builder used by build_kit.py (Blender 5.3 `bpy`, background mode).

Conventions: metres, Blender Z-up, asset front faces -Y (exports to +Z in Godot), origin at the asset's
floor/back pivot as documented per asset. Material slot names are the contract with Godot's MaterialLibrary.
"""
import math
import bpy
import bmesh
from mathutils import Matrix, Vector, Euler


def reset_scene():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    for m in list(bpy.data.meshes):
        bpy.data.meshes.remove(m)
    for m in list(bpy.data.materials):
        bpy.data.materials.remove(m)


def _mat(name):
    m = bpy.data.materials.get(name)
    if m is None:
        m = bpy.data.materials.new(name)
    return m


class Part:
    """Accumulates primitives into one bmesh with per-face material indices."""

    def __init__(self, name):
        self.name = name
        self.bm = bmesh.new()
        self.mats = []

    def _mi(self, mat):
        if mat not in self.mats:
            self.mats.append(mat)
        return self.mats.index(mat)

    def _tag(self, verts, mat, bevel=0.0, segs=2):
        verts = list(verts)
        faces = {f for v in verts for f in v.link_faces}
        mi = self._mi(mat)
        for f in faces:
            f.material_index = mi
        if bevel > 0.0:
            edges = list({e for v in verts for e in v.link_edges})
            bmesh.ops.bevel(self.bm, geom=edges, offset=bevel, segments=segs, profile=0.5,
                            affect='EDGES', clamp_overlap=True)
        return faces

    @staticmethod
    def _m(loc, rot=(0, 0, 0), scale=(1, 1, 1)):
        return (Matrix.Translation(Vector(loc)) @ Euler([math.radians(a) for a in rot]).to_matrix().to_4x4()
                @ Matrix.Diagonal((scale[0], scale[1], scale[2], 1.0)))

    def box(self, size, loc, mat, bevel=0.0, segs=2, rot=(0, 0, 0)):
        """size=(x,y,z) full extents; loc = centre."""
        r = bmesh.ops.create_cube(self.bm, size=1.0, matrix=self._m(loc, rot, size))
        self._tag(r['verts'], mat, bevel, segs)
        return self

    def boxmm(self, mn, mx, mat, bevel=0.0, segs=2):
        """Axis-aligned box from min/max corners."""
        size = [mx[i] - mn[i] for i in range(3)]
        loc = [(mx[i] + mn[i]) / 2 for i in range(3)]
        return self.box(size, loc, mat, bevel, segs)

    def cyl(self, r, h, loc, mat, segs=16, rot=(0, 0, 0), r2=None, bevel=0.0):
        """Cylinder along local Z centred at loc."""
        res = bmesh.ops.create_cone(self.bm, cap_ends=True, cap_tris=False, segments=segs, radius1=r,
                                    radius2=r if r2 is None else r2, depth=h, matrix=self._m(loc, rot))
        self._tag(res['verts'], mat, bevel, 1)
        return self

    def sphere(self, r, loc, mat, segs=16, rings=10, scale=(1, 1, 1)):
        res = bmesh.ops.create_uvsphere(self.bm, u_segments=segs, v_segments=rings, radius=r,
                                        matrix=self._m(loc, (0, 0, 0), scale))
        self._tag(res['verts'], mat)
        return self

    def pipe(self, points, r, mat, segs=10):
        """Tube through a polyline (no caps at joints; caps at ends)."""
        pts = [Vector(p) for p in points]
        rings = []
        for i, p in enumerate(pts):
            if i == 0:
                d = (pts[1] - p).normalized()
            elif i == len(pts) - 1:
                d = (p - pts[i - 1]).normalized()
            else:
                d = ((pts[i + 1] - p).normalized() + (p - pts[i - 1]).normalized()).normalized()
            up = Vector((0, 0, 1)) if abs(d.z) < 0.9 else Vector((1, 0, 0))
            a = d.cross(up).normalized()
            b = d.cross(a).normalized()
            ring = [self.bm.verts.new(p + (a * math.cos(t) + b * math.sin(t)) * r)
                    for t in [2 * math.pi * k / segs for k in range(segs)]]
            rings.append(ring)
        mi = self._mi(mat)
        for i in range(len(rings) - 1):
            for k in range(segs):
                f = self.bm.faces.new((rings[i][k], rings[i][(k + 1) % segs], rings[i + 1][(k + 1) % segs], rings[i + 1][k]))
                f.material_index = mi
                f.smooth = True
        for ring in (rings[0], rings[-1][::-1]):
            f = self.bm.faces.new(ring[::-1])
            f.material_index = mi
        return self

    def cable(self, p0, p1, sag, r, mat, steps=12, segs=6):
        p0, p1 = Vector(p0), Vector(p1)
        pts = []
        for i in range(steps + 1):
            t = i / steps
            p = p0.lerp(p1, t)
            p.z -= sag * 4 * t * (1 - t)
            pts.append(tuple(p))
        return self.pipe(pts, r, mat, segs)

    def sheet(self, w, h, loc, mat, nx=10, ny=10, rot=(0, 0, 0), sag=0.0, thickness=0.0, wave=None):
        """Grid in local XY (w along X, h along Y) with optional sag (along -Z) and corrugation wave=(amp, period)."""
        M = self._m(loc, rot)
        grid = []
        for j in range(ny + 1):
            row = []
            for i in range(nx + 1):
                u, v = i / nx, j / ny
                x, y = (u - 0.5) * w, (v - 0.5) * h
                z = -sag * 4 * v * (1 - v) * (0.85 + 0.15 * math.sin(u * math.pi))
                if wave:
                    z += wave[0] * math.sin(x / wave[1] * 2 * math.pi)
                row.append(self.bm.verts.new(M @ Vector((x, y, z))))
            grid.append(row)
        mi = self._mi(mat)
        top = []
        for j in range(ny):
            for i in range(nx):
                f = self.bm.faces.new((grid[j][i], grid[j][i + 1], grid[j + 1][i + 1], grid[j + 1][i]))
                f.material_index = mi
                f.smooth = True
                top.append(f)
        if thickness > 0:
            res = bmesh.ops.solidify(self.bm, geom=top, thickness=thickness)
            for f in [g for g in res['geom'] if isinstance(g, bmesh.types.BMFace)]:
                f.material_index = mi
                f.smooth = True
        return self

    def finish(self, smooth_angle=38.0, parent=None, origin=(0, 0, 0)):
        bm = self.bm
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0002)
        bm.normal_update()
        thr = math.radians(smooth_angle)
        for f in bm.faces:
            f.smooth = True
        for e in bm.edges:
            if len(e.link_faces) == 2:
                e.smooth = e.calc_face_angle(0.0) < thr
            else:
                e.smooth = False
        me = bpy.data.meshes.new(self.name)
        bm.to_mesh(me)
        bm.free()
        for m in self.mats:
            me.materials.append(_mat(m))
        ob = bpy.data.objects.new(self.name, me)
        bpy.context.scene.collection.objects.link(ob)
        ob.location = origin
        if parent is not None:
            ob.parent = parent
            ob.matrix_parent_inverse = Matrix.Identity(4)
        return ob


def empty(name, loc=(0, 0, 0), parent=None):
    e = bpy.data.objects.new(name, None)
    bpy.context.scene.collection.objects.link(e)
    e.location = loc
    if parent is not None:
        e.parent = parent
        e.matrix_parent_inverse = Matrix.Identity(4)
    return e


def tri_count():
    n = 0
    for o in bpy.data.objects:
        if o.type == 'MESH':
            for p in o.data.polygons:
                n += len(p.vertices) - 2
    return n


def export(path):
    bpy.ops.export_scene.gltf(filepath=path, export_format='GLB', use_selection=False, export_apply=True,
                              export_yup=True, export_normals=True, export_texcoords=True,
                              export_materials='EXPORT', export_animations=False, export_extras=True)
