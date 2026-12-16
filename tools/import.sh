#!/usr/bin/env bash
# Headless import of all project resources (creates game/.godot). Required once after checkout / asset changes.
set -uo pipefail
source "$(dirname "$0")/env.sh"
LOG="${1:-$NOEN_ROOT/artifacts/logs/import.log}"
mkdir -p "$(dirname "$LOG")"
code=0
timeout 900 "$GODOT" --headless --editor --path "$NOEN_GAME" --import > "$LOG" 2>&1 || code=$?
grep -E "ERROR|SCRIPT ERROR|Parse Error" "$LOG" | grep -v "audio_driver_alsa\|All audio drivers" | head -40 || true
echo "import exit=$code log=$LOG"
exit $code
