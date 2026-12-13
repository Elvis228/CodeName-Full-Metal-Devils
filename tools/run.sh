#!/usr/bin/env bash
# Launch the game from source (real window; Xvfb + lavapipe automatically on GPU-less Linux hosts).
# Usage: tools/run.sh [godot args] [-- user args e.g. --light=daylight --no-rain --dev]
set -uo pipefail
source "$(dirname "$0")/env.sh"
noen_display "$GODOT" --path "$NOEN_GAME" "$@"
