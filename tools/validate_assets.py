#!/usr/bin/env python3
"""Asset provenance + reference validation for NOEN v0.1.

  --write   rebuild assets_manifest.json from the runtime asset tree (hash, size, source, licence)
  (default) check: every runtime asset is in the manifest with matching SHA-256 and a licence; every
            manifest entry exists; third-party licence notices exist; every asset referenced by code or
            data (kit models, sign textures, triplanar sets, audio, fonts, res:// paths) exists.
Exit 0 = PASS, 1 = FAIL. Writes a JSON report with --report <path>.
"""
import hashlib
import json
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
GAME = os.path.join(ROOT, "game")
RUNTIME = os.path.join(GAME, "assets", "runtime")
MANIFEST = os.path.join(ROOT, "assets_manifest.json")
with open(os.path.join(ROOT, "assets/source/blender/kit_report.json"), encoding="utf-8") as kit_report:
    KIT_REPORT = json.load(kit_report)

ORIGINAL = "Original work generated for NOEN v0.1 (project-owned; no third-party content)"
OVERHAUL_MODELS = frozenset({
    "cable_tray.glb", "cafe_apron.glb", "cafe_headwrap.glb", "facade_shop.glb", "facade_window.glb",
    "service_louver.glb", "stall.glb", "storm_grate.glb", "terminal_wall.glb",
})
SOURCES = {
    "textures": ("assets/source/textures/gen_textures.py", "procedural (numpy/Pillow), deterministic seeds"),
    "models": ("assets/source/blender/build_kit.py (+ kit_lib.py)", "procedural Blender 5.3.1 bpy, background mode"),
    "audio": ("assets/source/audio/gen_audio.py", "offline synthesis (numpy + stdlib wave), deterministic seeds"),
}
FONTS = {
    "Inter-Regular.otf": ("Inter 4.0 (Ubuntu fonts-inter 4.0+ds-1)", "OFL-1.1", "third_party/licenses/Inter-OFL-1.1.txt"),
    "Inter-SemiBold.otf": ("Inter 4.0 (Ubuntu fonts-inter 4.0+ds-1)", "OFL-1.1", "third_party/licenses/Inter-OFL-1.1.txt"),
    "JetBrainsMono-Regular.ttf": ("JetBrains Mono 2.304 (Ubuntu fonts-jetbrains-mono)", "OFL-1.1", "third_party/licenses/JetBrainsMono-OFL-1.1.txt"),
    "JetBrainsMono-Bold.ttf": ("JetBrains Mono 2.304 (Ubuntu fonts-jetbrains-mono)", "OFL-1.1", "third_party/licenses/JetBrainsMono-OFL-1.1.txt"),
}


def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def runtime_files():
    out = []
    for d, _, files in os.walk(RUNTIME):
        for fn in files:
            if fn.endswith(".import") or fn.endswith(".uid"):
                continue
            out.append(os.path.relpath(os.path.join(d, fn), ROOT).replace(os.sep, "/"))
    return sorted(out)


def entry_for(rel):
    kind = rel.split("/")[3]  # game/assets/runtime/<kind>/...
    fn = os.path.basename(rel)
    e = {"path": rel, "kind": kind, "bytes": os.path.getsize(os.path.join(ROOT, rel)), "sha256": sha256(os.path.join(ROOT, rel))}
    if kind == "fonts":
        name, lic, notice = FONTS.get(fn, ("unknown font", "", ""))
        e.update({"source": name, "licence": lic, "licence_notice": notice, "origin": "system font package copied into the project"})
    elif kind in SOURCES:
        src, how = SOURCES[kind]
        e.update({"source": src, "method": how, "licence": ORIGINAL, "origin": "generated in this workspace"})
        if fn in OVERHAUL_MODELS or fn == "sign_runoff.png":
            e["licence"] = "Original work generated for NOEN visual overhaul v1 (project-owned)"
        if kind == "models":
            build = KIT_REPORT.get(os.path.splitext(fn)[0], {})
            if build.get("blender") and build.get("sha256") == e["sha256"]:
                e["method"] = f"procedural Blender {build['blender']}, background mode"
    else:
        e.update({"source": "", "licence": ""})
    return e


def code_text():
    chunks = []
    for d, _, files in os.walk(GAME):
        if os.sep + ".godot" in d:
            continue
        for fn in files:
            if fn.endswith((".gd", ".json", ".tscn", ".tres", ".gdshader")):
                with open(os.path.join(d, fn), encoding="utf-8", errors="replace") as f:
                    chunks.append((os.path.relpath(os.path.join(d, fn), ROOT), f.read()))
    return chunks


def reference_checks():
    problems, refs = [], set()
    texts = code_text()
    allcode = "\n".join(t for _, t in texts)
    for _, t in texts:
        for m in re.finditer(r'res://assets/runtime/[A-Za-z0-9_./-]+\.[a-z0-9]+', t):
            refs.add(m.group(0).replace("res://", "game/"))
        for m in re.finditer(r'\.place\("([a-z0-9_]+)"|\["([a-z0-9_]+)", Vector3', t):
            refs.add("game/assets/runtime/models/%s.glb" % (m.group(1) or m.group(2)))
        for m in re.finditer(r'KitBuilder\.scene\("([a-z0-9_]+)"\)', t):
            refs.add("game/assets/runtime/models/%s.glb" % m.group(1))
        for m in re.finditer(r'\.sign\("([a-z0-9_]+)"', t):
            refs.add("game/assets/runtime/textures/sign_%s.png" % m.group(1))
        if _.endswith("audio_director.gd"):  # sound names; elsewhere "ui_*" are input actions
            for m in re.finditer(r'"((?:amb|sfx|ui)_[a-z0-9_]+)"', t):
                refs.add("game/assets/runtime/audio/%s.wav" % m.group(1))
    # Triplanar sets in MaterialLibrary.TRI → <set>_{albedo.jpg,normal.png,orm.jpg}
    ml = open(os.path.join(GAME, "world", "material_library.gd"), encoding="utf-8").read()
    tri = ml[ml.index("const TRI := {"):ml.index("const STD := {")]
    for m in re.finditer(r'"[a-z_]+": \["([a-z_]+)"', tri):
        for suf in ("_albedo.jpg", "_normal.png", "_orm.jpg"):
            refs.add("game/assets/runtime/textures/" + m.group(1) + suf)
    for kind in ("asphalt", "pavement"):
        if '"%s"' % kind in allcode or "'%s'" % kind in allcode:
            for suf in ("_albedo.jpg", "_normal.png", "_orm.jpg"):
                refs.add("game/assets/runtime/textures/" + kind + suf)
    # Footsteps are loaded by pattern step_<surface>_<i>.
    for surf in ("concrete", "wet", "metal", "tile"):
        for i in range(4):
            refs.add("game/assets/runtime/audio/step_%s_%d.wav" % (surf, i))
    refs = {r for r in refs if "%" not in r}
    for r in sorted(refs):
        if not os.path.exists(os.path.join(ROOT, r)):
            problems.append("referenced asset missing: " + r)
    return problems, sorted(refs)


def main():
    args = sys.argv[1:]
    files = runtime_files()
    if "--write" in args:
        man = {"schema": 1, "project": "NOEN v0.1", "note": "Every shipped runtime asset with provenance and licence. "
               "Regenerate with tools/validate_assets.py --write after running the generators.",
               "assets": [entry_for(r) for r in files]}
        with open(MANIFEST, "w", encoding="utf-8") as f:
            json.dump(man, f, indent=1)
            f.write("\n")
        print("wrote %s (%d assets)" % (MANIFEST, len(files)))
    problems = []
    man = json.load(open(MANIFEST, encoding="utf-8"))
    by_path = {e["path"]: e for e in man["assets"]}
    for r in files:
        e = by_path.get(r)
        if e is None:
            problems.append("not in manifest: " + r)
            continue
        if not e.get("licence"):
            problems.append("no licence: " + r)
        if e.get("sha256") != sha256(os.path.join(ROOT, r)):
            problems.append("hash mismatch (regenerated without --write?): " + r)
        notice = e.get("licence_notice")
        if notice and not os.path.exists(os.path.join(ROOT, notice)):
            problems.append("licence notice missing: " + notice)
    for p in by_path:
        if p not in files:
            problems.append("manifest entry without file: " + p)
    ref_problems, refs = reference_checks()
    problems += ref_problems
    unused = sorted(set(files) - set(refs) - {r for r in files if "/fonts/" in r})
    report = {"assets": len(files), "references_checked": len(refs), "problems": problems,
              "unreferenced_runtime_assets": unused, "result": "PASS" if not problems else "FAIL"}
    if "--report" in args:
        out = args[args.index("--report") + 1]
        os.makedirs(os.path.dirname(out), exist_ok=True)
        json.dump(report, open(out, "w"), indent=1)
    print("assets %d · references %d · problems %d · unreferenced %d → %s" % (len(files), len(refs), len(problems), len(unused), report["result"]))
    for p in problems[:40]:
        print("  " + p)
    sys.exit(0 if not problems else 1)


if __name__ == "__main__":
    main()
