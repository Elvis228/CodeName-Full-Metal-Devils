#!/usr/bin/env bash
# Render the evidence capture suite through the real Forward+ renderer.
# Usage: tools/capture.sh <build_id> [capture ids e.g. 01,02 | all] [extra user args...]
set -uo pipefail
source "$(dirname "$0")/env.sh"
BUILD_ID="${1:-dev}"; SEL="${2:-all}"
shift $(( $# > 2 ? 2 : $# ))
OUT="$NOEN_ROOT/artifacts/$BUILD_ID"
mkdir -p "$OUT/logs"
LOG="$OUT/logs/capture_$(date -u +%Y%m%dT%H%M%SZ).log"
CS="--capture-suite"; [ "$SEL" != "all" ] && CS="--capture-suite=$SEL"
"$(dirname "$0")/_run_godot.sh" "$LOG" "$OUT" --path "$NOEN_GAME" --resolution 1920x1080 --rendering-method forward_plus \
  -- "$CS" --artifact-dir="$OUT" --build-id="$BUILD_ID" --seed=2207 --profile=quality "$@"
status=$?
grep -E "^capture |DevHarness|watchdog" "$LOG"
# Labelled contact sheet (ImageMagick, host tool) from the real PNGs; Godot also writes contact_sheet_raw.png.
if command -v montage >/dev/null 2>&1 && ls "$OUT"/screenshots/*.png >/dev/null 2>&1; then
  montage -label '%t' -font DejaVu-Sans -pointsize 18 -fill '#e0e6ea' -background '#101214' \
    -geometry 480x270+6+6 -tile 4x "$OUT"/screenshots/*.png "$OUT/contact_sheet.png" 2>/dev/null || true
fi
exit "$status"
