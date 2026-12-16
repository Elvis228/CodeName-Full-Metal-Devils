#!/usr/bin/env bash
# Regenerate every first-party runtime asset from source, then re-import and refresh the asset manifest.
#   textures: assets/source/textures/gen_textures.py   (numpy/Pillow, host Python)
#   models:   assets/source/blender/build_kit.py       (Blender 5.3.1 bpy in .tools/venv, background mode)
#   audio:    assets/source/audio/gen_audio.py         (numpy + stdlib wave)
# Usage: tools/gen_assets.sh [textures|models|audio|all] [model ...]
# Set BLENDER to a desktop Blender binary to run the same generator without the bpy wheel.
set -euo pipefail
source "$(dirname "$0")/env.sh"
WHAT="${1:-all}"
if [ "$#" -gt 0 ]; then shift; fi
cd "$NOEN_ROOT"
if [ "$WHAT" = all ] || [ "$WHAT" = textures ]; then python3 assets/source/textures/gen_textures.py; fi
if [ "$WHAT" = all ] || [ "$WHAT" = models ]; then
  if [ -n "${BLENDER:-}" ]; then
    "$BLENDER" --background --factory-startup --python-exit-code 1 --python assets/source/blender/build_kit.py -- "$NOEN_ROOT" "$@"
  else
    "$BLENDER_PY" assets/source/blender/build_kit.py "$NOEN_ROOT" "$@"
  fi
fi
if [ "$WHAT" = all ] || [ "$WHAT" = audio ]; then python3 assets/source/audio/gen_audio.py; fi
"$(dirname "$0")/import.sh"
python3 "$(dirname "$0")/validate_assets.py" --write
