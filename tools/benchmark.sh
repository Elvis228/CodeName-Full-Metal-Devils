#!/usr/bin/env bash
# Fixed-route benchmark with a real window (no --fixed-fps, no --write-movie, not headless).
# Route: street with moving civilians → cafe → annex interior → Deep Sea transition → domain foyer → return.
# Usage: tools/benchmark.sh <build_id> [seconds=75] [tag=street_route] [extra user args]
# Env:   BENCH_RUNS=3 (run 1 cold, the rest warm)   BENCH_COLD=1 (clear only this project's own Godot shader and
#        pipeline caches before run 1; driver/OS caches are never touched)
#        BENCH_PROFILE=quality|performance (default quality; a --profile=… in the extra args wins)
set -uo pipefail
source "$(dirname "$0")/env.sh"
BUILD_ID="${1:-dev}"; SECS="${2:-75}"; TAG="${3:-street_route}"
shift $(( $# > 3 ? 3 : $# ))
RUNS="${BENCH_RUNS:-3}"; COLD="${BENCH_COLD:-1}"
OUT="$NOEN_ROOT/artifacts/$BUILD_ID"
mkdir -p "$OUT/logs" "$OUT/benchmarks"
status=0
for r in $(seq 1 "$RUNS"); do
  KIND=warm
  if [ "$r" = 1 ]; then
    KIND=first
    UDF="$(ls -t "$NOEN_ROOT"/artifacts/*/logs/user_data_dir.txt 2>/dev/null | head -1)"
    if [ "$COLD" = 1 ] && [ -n "$UDF" ]; then
      UD="$(cat "$UDF")"
      case "$UD" in
        */app_userdata/*) rm -rf "$UD/shader_cache" "$UD/vulkan"; KIND=cold; echo "cold run: cleared $UD/{shader_cache,vulkan}";;
        *) echo "cold run skipped: unexpected user data dir '$UD'";;
      esac
    fi
  fi
  RTAG="${TAG}_run${r}"
  "$(dirname "$0")/_run_godot.sh" "$OUT/logs/benchmark_$RTAG.log" "$OUT" --path "$NOEN_GAME" --resolution 1920x1080 \
    -- --benchmark --benchmark-seconds="$SECS" --bench-tag="$RTAG" --bench-run-kind="$KIND" --artifact-dir="$OUT" \
    --build-id="$BUILD_ID" --profile="${BENCH_PROFILE:-quality}" "$@" || status=$?
  grep -E "^benchmark|DevHarness|watchdog" "$OUT/logs/benchmark_$RTAG.log"
done
# Combined table of all runs (raw per-run CSV/JSON stay alongside).
COMMIT="$(git -C "$NOEN_ROOT" rev-parse --short HEAD 2>/dev/null)$(git -C "$NOEN_ROOT" diff --quiet 2>/dev/null || echo "+dirty")"
python3 -I - "$OUT/benchmarks" "$TAG" "$RUNS" "$COMMIT" <<'PY'
import json, os, sys
d, tag, runs, commit = sys.argv[1], sys.argv[2], int(sys.argv[3]), sys.argv[4]
rows = []
for r in range(1, runs + 1):
    p = os.path.join(d, f"{tag}_run{r}_summary.json")
    if os.path.exists(p):
        s = json.load(open(p))
        rows.append({k: s.get(k) for k in ("tag", "run_kind", "frames", "mean_fps", "median_ms", "p95_ms", "p99_ms",
                     "one_percent_low_fps", "max_hitch_ms", "startup_to_route_ms", "transitions", "peak_draw_calls",
                     "peak_primitives", "memory")})
json.dump({"tag": tag, "commit": commit, "runs": rows, "hardware": rows and json.load(open(os.path.join(d, f"{tag}_run1_summary.json"))).get("renderer")},
          open(os.path.join(d, f"{tag}_runs.json"), "w"), indent=2)
print(f"benchmark runs: {len(rows)} → {tag}_runs.json")
PY
exit "$status"
