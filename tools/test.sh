#!/usr/bin/env bash
# Headless logic/integration tests. Exit code = failed test count.
set -uo pipefail
source "$(dirname "$0")/env.sh"
OUT="${1:-$NOEN_ROOT/artifacts/latest/tests}"
mkdir -p "$OUT"
OUT="$(cd "$OUT" && pwd)"  # absolute: Godot runs with its cwd in game/
timeout 1200 "$GODOT" --headless --path "$NOEN_GAME" --script res://tests/run_tests.gd -- --artifact-dir="$OUT" "${@:2}" 2>&1 | tee "$OUT/test_log.txt" | grep -v "^ALSA\|audio_driver\|All audio drivers\|at: init_output\|at: initialize"
exit ${PIPESTATUS[0]}
