#!/usr/bin/env bash
# Fast validation gate: asset provenance/reference check + headless unit tests + headless route tests.
# Usage: tools/validate.sh [build_id]   → artifacts/<build_id>/tests/
set -uo pipefail
source "$(dirname "$0")/env.sh"
BUILD_ID="${1:-latest}"
OUT="$NOEN_ROOT/artifacts/$BUILD_ID"
mkdir -p "$OUT/tests" "$OUT/logs"
fail=0
python3 "$(dirname "$0")/validate_assets.py" --report "$OUT/tests/asset_validation.json" || fail=$((fail + 1))
"$(dirname "$0")/test.sh" "$OUT/tests" >/dev/null || fail=$((fail + 1))
grep -E "^TESTS" "$OUT/tests/test_log.txt"
timeout 1500 "$GODOT" --headless --fixed-fps 60 --path "$NOEN_GAME" -- --autoplay=all --artifact-dir="$OUT" --build-id="$BUILD_ID" \
  >"$OUT/logs/routes.log" 2>&1 || fail=$((fail + 1))
grep -E "^ROUTE|  FAIL" "$OUT/logs/routes.log"
timeout 900 "$GODOT" --headless --fixed-fps 60 --path "$NOEN_GAME" -- --stress --artifact-dir="$OUT" --build-id="$BUILD_ID" \
  >"$OUT/logs/stress.log" 2>&1 || fail=$((fail + 1))
grep -E "^STRESS|  FAIL" "$OUT/logs/stress.log"
echo "validate: $([ $fail -eq 0 ] && echo PASS || echo "FAIL ($fail stage(s))")"
exit $fail
