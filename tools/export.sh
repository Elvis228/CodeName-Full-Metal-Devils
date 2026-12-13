#!/usr/bin/env bash
# Export NOEN v0.1 (Linux x86_64 + Windows x86_64) with the pinned official Godot 4.7.2 export templates.
# The templates archive is fetched once into .tools/dl/godot/ and SHA-512-verified against
# third_party/dependencies.lock.json. Only the two release templates are extracted, into Godot's
# self-contained editor data next to the binary (.tools/godot/editor_data/), so nothing is installed
# outside the project. An export is NOT proof of launch: tools/export.sh then smoke-launches the Linux
# build here; the Windows build is exported only (it has not been run on Windows by this tool).
# Usage: tools/export.sh [build_id]
set -euo pipefail
source "$(dirname "$0")/env.sh"
BUILD_ID="${1:-v0.1}"
VER="4.7.2.stable"
URL="https://github.com/godotengine/godot/releases/download/4.7.2-stable/Godot_v4.7.2-stable_export_templates.tpz"
TPZ="$NOEN_TOOLS/dl/godot/Godot_v4.7.2-stable_export_templates.tpz"
SHA="$(python3 -c "import json,sys;print(json.load(open(sys.argv[1]))['tools']['godot_export_templates']['sha512'])" "$NOEN_ROOT/third_party/dependencies.lock.json")"
GD_DIR="$(dirname "$GODOT")"
TDIR="$GD_DIR/editor_data/export_templates/$VER"
ART="$NOEN_ROOT/artifacts/$BUILD_ID"
mkdir -p "$ART/logs" "$(dirname "$TPZ")"
touch "$GD_DIR/._sc_"   # self-contained mode: editor data (templates) lives beside the binary
if [ ! -f "$TDIR/linux_release.x86_64" ] || [ ! -f "$TDIR/windows_release_x86_64.exe" ]; then
  if [ ! -f "$TPZ" ]; then
    echo "[export] downloading templates (1.28 GB) …"
    curl -fL --retry 3 --connect-timeout 30 -o "$TPZ.part" "$URL"
    mv "$TPZ.part" "$TPZ"
  fi
  echo "$SHA  $TPZ" | sha512sum -c - || { echo "[export] SHA-512 mismatch: refusing to use templates"; exit 2; }
  mkdir -p "$TDIR"
  unzip -j -o "$TPZ" templates/linux_release.x86_64 templates/windows_release_x86_64.exe templates/version.txt -d "$TDIR" >/dev/null
fi
cat "$TDIR/version.txt"; echo
status=0
for spec in "Linux|$NOEN_ROOT/builds/NOEN_v0.1_linux_x86_64/NOEN_v0.1.x86_64" "Windows Desktop|$NOEN_ROOT/builds/NOEN_v0.1_windows_x86_64/NOEN_v0.1.exe"; do
  preset="${spec%%|*}"; out="${spec#*|}"
  mkdir -p "$(dirname "$out")"
  log="$ART/logs/export_$(echo "$preset" | tr ' ' '_').log"
  if timeout 900 "$GODOT" --headless --path "$NOEN_GAME" --export-release "$preset" "$out" >"$log" 2>&1 && [ -f "$out" ]; then
    echo "[export] $preset → $out"
  else
    echo "[export] $preset FAILED (see $log)"; status=1
  fi
done
( cd "$NOEN_ROOT/builds" && find . -type f \( -name '*.x86_64' -o -name '*.exe' -o -name '*.pck' -o -name '*.console.exe' \) -print0 | sort -z | xargs -0 sha256sum ) | tee "$ART/build_hashes.sha256"
exit $status
