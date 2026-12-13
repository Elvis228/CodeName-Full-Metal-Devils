#!/usr/bin/env bash
# Reproducibility check: run every asset generator into a scratch root and compare the output with the committed
# runtime assets (tools/compare_assets.py). Nothing in the repository is modified.
# Usage: tools/regen_check.sh [build_id] [scratch_dir]   → artifacts/<build_id>/tests/asset_regen_check.{json,txt}
set -uo pipefail
source "$(dirname "$0")/env.sh"
BUILD_ID="${1:-latest}"
R="${2:-$(mktemp -d)}"
OUT="$NOEN_ROOT/artifacts/$BUILD_ID/tests"
mkdir -p "$OUT"
rm -rf "$R/game" "$R/assets"
mkdir -p "$R/game/assets/runtime" "$R/assets/source/textures" "$R/assets/source/blender"
cp -r "$NOEN_GAME/assets/runtime/fonts" "$R/game/assets/runtime/fonts"   # signage text needs the shipped fonts
fail=0
python3 "$NOEN_ROOT/assets/source/textures/gen_textures.py" "$R" > "$R/textures.log" 2>&1 || fail=1
python3 "$NOEN_ROOT/assets/source/audio/gen_audio.py" "$R/game/assets/runtime/audio" > "$R/audio.log" 2>&1 || fail=1
"$BLENDER_PY" "$NOEN_ROOT/assets/source/blender/build_kit.py" "$R" > "$R/models.log" 2>&1 || fail=1
[ $fail -eq 0 ] || echo "regen_check: a generator failed; logs in $R"
{
  echo "Asset regeneration check · $(date -u +%Y-%m-%dT%H:%M:%SZ) · scratch root $R"
  python3 "$(dirname "$0")/compare_assets.py" "$NOEN_GAME/assets/runtime" "$R/game/assets/runtime" "$OUT/asset_regen_check.json"
} | tee "$OUT/asset_regen_check.txt"
exit $(( fail + ${PIPESTATUS[0]} ))
