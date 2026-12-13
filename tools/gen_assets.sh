#!/usr/bin/env bash
# Regenerate every first-party runtime asset from source, then re-import and refresh the asset manifest.
#   textures: assets/source/textures/gen_textures.py   (numpy/Pillow, host Python)
#   models:   assets/source/blender/build_kit.py       (Blender 5.3.1 bpy in .tools/venv, background mode)
#   audio:    assets/source/audio/gen_audio.py         (numpy + stdlib wave)
# Deterministic: same inputs → same files. Usage: tools/gen_assets.sh [textures|models|audio|all]
set -euo pipefail
source "$(dirname "$0")/env.sh"
WHAT="${1:-all}"
cd "$NOEN_ROOT"
if [ "$WHAT" = all ] || [ "$WHAT" = textures ]; then python3 assets/source/textures/gen_textures.py; fi
if [ "$WHAT" = all ] || [ "$WHAT" = models ]; then "$BLENDER_PY" assets/source/blender/build_kit.py; fi
if [ "$WHAT" = all ] || [ "$WHAT" = audio ]; then python3 assets/source/audio/gen_audio.py; fi
"$(dirname "$0")/import.sh"
python3 "$(dirname "$0")/validate_assets.py" --write
