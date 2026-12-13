#!/usr/bin/env bash
# Restore the pinned, project-local toolchain into .tools/ (git-ignored). Idempotent. No system-wide installs.
set -euo pipefail
source "$(dirname "$0")/env.sh"
mkdir -p "$NOEN_TOOLS/dl/godot" "$NOEN_TOOLS/dl/mesa" "$NOEN_TOOLS/dl/pip"
LOCK="$NOEN_ROOT/third_party/dependencies.lock.json"
jq_get() { python3 -I -c "import json,sys; d=json.load(open(sys.argv[1])); print(d['tools'][sys.argv[2]][sys.argv[3]])" "$LOCK" "$1" "$2"; }
fetch() { # url dest
  [ -f "$2" ] || curl -fsSL --retry 3 --max-time 900 -o "$2" "$1"
}
# 1. Godot 4.7.2-stable (SHA-512 from official SHA512-SUMS.txt)
GZ="$NOEN_TOOLS/dl/godot/Godot_v4.7.2-stable_linux.x86_64.zip"
fetch "$(jq_get godot url)" "$GZ"
echo "$(jq_get godot sha512)  $GZ" | sha512sum -c -
if [ ! -x "$GODOT" ]; then mkdir -p "$NOEN_TOOLS/godot"; unzip -oq "$GZ" -d "$NOEN_TOOLS/godot"; fi
# 2. Blender 5.3.1 as Python module (SHA-256 from PyPI)
WHL="$NOEN_TOOLS/dl/pip/bpy-5.3.1-cp313-cp313-manylinux_2_28_x86_64.whl"
fetch "$(jq_get bpy url)" "$WHL"
echo "$(jq_get bpy sha256)  $WHL" | sha256sum -c -
if [ ! -x "$BLENDER_PY" ]; then python3 -m venv "$NOEN_TOOLS/venv"; "$NOEN_TOOLS/venv/bin/pip" install --quiet "$WHL"; fi
# 3. Mesa lavapipe (only for GPU-less Linux hosts; SHA-256 from Ubuntu noble-updates Packages index)
if [ ! -e /dev/dri ]; then
  DEB="$NOEN_TOOLS/dl/mesa/mesa-vulkan-drivers.deb"
  fetch "$(jq_get mesa_lavapipe url)" "$DEB"
  echo "$(jq_get mesa_lavapipe sha256)  $DEB" | sha256sum -c -
  [ -d "$NOEN_TOOLS/mesa" ] || dpkg-deb -x "$DEB" "$NOEN_TOOLS/mesa"
  python3 -I - "$NOEN_TOOLS" <<'PY'
import json, sys
t = sys.argv[1]
d = json.load(open(t + "/mesa/usr/share/vulkan/icd.d/lvp_icd.json"))
d["ICD"]["library_path"] = t + "/mesa/usr/lib/x86_64-linux-gnu/libvulkan_lvp.so"
json.dump(d, open(t + "/lvp_icd_local.json", "w"), indent=1)
PY
fi
"$GODOT" --version
echo "bootstrap OK"
