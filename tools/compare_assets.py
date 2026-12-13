#!/usr/bin/env python3
"""Compare regenerated runtime assets with the committed ones.

Usage: python3 tools/compare_assets.py <committed_runtime_dir> <regenerated_runtime_dir> [report.json]

Textures and audio must be byte-identical. Blender's glTF export is not byte-stable from run to run (triangle order
and the triangulation of planar faces vary), so a GLB that differs is also checked for geometric equivalence:
- the same vertex count per primitive;
- the same surface area per face direction (within 1e-9 relative);
- position and UV multisets identical;
- normals within 1e-3.
Exit code 0 when every file is identical or (GLB only) equivalent.
"""
import array, hashlib, json, math, os, struct, sys
from collections import Counter

SUBDIRS = ("textures", "audio", "models")


def _glb(path):
    b = open(path, "rb").read()
    off, chunks = 12, {}
    while off < len(b):
        ln, typ = struct.unpack_from("<II", b, off)
        chunks[typ] = b[off + 8:off + 8 + ln]
        off += 8 + ln
    return json.loads(chunks[0x4E4F534A]), chunks.get(0x004E4942, b"")


def _accessor(g, bb, i):
    a = g["accessors"][i]
    bv = g["bufferViews"][a["bufferView"]]
    start = bv.get("byteOffset", 0) + a.get("byteOffset", 0)
    n = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}[a["type"]]
    arr = array.array({5126: "f", 5123: "H", 5125: "I", 5121: "B"}[a["componentType"]])
    arr.frombytes(bb[start:start + a["count"] * n * arr.itemsize])
    return [tuple(arr[k * n:(k + 1) * n]) for k in range(a["count"])] if n > 1 else list(arr)


def _prims(path):
    g, bb = _glb(path)
    out = []
    for m in g["meshes"]:
        for p in m["primitives"]:
            attrs = {k: _accessor(g, bb, v) for k, v in p["attributes"].items()}
            out.append((attrs, _accessor(g, bb, p["indices"])))
    return out


def _area_by_direction(prims):
    d = Counter()
    for attrs, idx in prims:
        pos = attrs["POSITION"]
        for k in range(0, len(idx), 3):
            a, b, c = (pos[i] for i in idx[k:k + 3])
            u = [b[j] - a[j] for j in range(3)]
            v = [c[j] - a[j] for j in range(3)]
            n = (u[1] * v[2] - u[2] * v[1], u[2] * v[0] - u[0] * v[2], u[0] * v[1] - u[1] * v[0])
            ln = math.sqrt(sum(x * x for x in n))
            if ln > 1e-12:
                d[tuple(round(x / ln, 2) for x in n)] += ln / 2
    return d


def glb_equivalent(a_path, b_path):
    a, b = _prims(a_path), _prims(b_path)
    if len(a) != len(b):
        return False, "primitive count %d vs %d" % (len(a), len(b))
    for (aa, _), (ba, _) in zip(a, b):
        if set(aa) != set(ba) or len(aa["POSITION"]) != len(ba["POSITION"]):
            return False, "vertex layout differs"
        for key in ("POSITION", "TEXCOORD_0"):
            if key in aa and Counter(aa[key]) != Counter(ba[key]):
                return False, key + " multiset differs"
        if "NORMAL" in aa:
            # Pair normals per vertex (same position and UV), nearest first, so one moved normal cannot shift others.
            def groups(attrs):
                g = {}
                uv = attrs.get("TEXCOORD_0", [()] * len(attrs["POSITION"]))
                for p, t, n in zip(attrs["POSITION"], uv, attrs["NORMAL"]):
                    g.setdefault((p, t), []).append(n)
                return g
            ga, gb = groups(aa), groups(ba)
            worst = 0.0
            for key, ns in ga.items():
                pool = list(gb.get(key, []))
                if len(pool) != len(ns):
                    return False, "normals per vertex differ"
                for n in ns:
                    j = min(range(len(pool)), key=lambda i: sum((x - y) ** 2 for x, y in zip(n, pool[i])))
                    worst = max(worst, max(abs(x - y) for x, y in zip(n, pool.pop(j))))
            if worst > 1e-3:
                return False, "normals differ by %.2e" % worst
    da, db = _area_by_direction(a), _area_by_direction(b)
    total = sum(da.values()) or 1.0
    rel = sum(abs(da[k] - db.get(k, 0.0)) for k in set(da) | set(db)) / total
    if rel > 1e-9:
        return False, "surface differs (relative %.2e)" % rel
    return True, "same surface (relative %.1e), order/triangulation only" % rel


def main():
    committed, regen = sys.argv[1], sys.argv[2]
    report, ok = {}, True
    for sub in SUBDIRS:
        a_dir, b_dir = os.path.join(committed, sub), os.path.join(regen, sub)
        files = sorted(f for f in os.listdir(a_dir) if not f.endswith((".import", ".uid")))
        res = {"committed": len(files), "identical": 0, "equivalent": 0, "different": [], "missing": []}
        for f in files:
            pa, pb = os.path.join(a_dir, f), os.path.join(b_dir, f)
            if not os.path.exists(pb):
                res["missing"].append(f)
                continue
            if hashlib.sha256(open(pa, "rb").read()).digest() == hashlib.sha256(open(pb, "rb").read()).digest():
                res["identical"] += 1
            elif f.endswith(".glb") and glb_equivalent(pa, pb)[0]:
                res["equivalent"] += 1
            else:
                res["different"].append([f, glb_equivalent(pa, pb)[1] if f.endswith(".glb") else "bytes differ"])
        ok = ok and not res["different"] and not res["missing"]
        report[sub] = res
        print("%-8s %3d committed · byte-identical %3d · geometrically equivalent %3d · different %d · missing %d"
              % (sub, res["committed"], res["identical"], res["equivalent"], len(res["different"]), len(res["missing"])))
        for f, why in res["different"][:10]:
            print("    %s: %s" % (f, why))
    print("compare_assets:", "PASS" if ok else "FAIL")
    if len(sys.argv) > 3:
        with open(sys.argv[3], "w") as fh:
            json.dump({"pass": ok, "subdirs": report}, fh, indent=1)
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
