#!/usr/bin/env bash
# Smoke-test the exported Linux build (run after tools/export.sh):
#   1. the full headless route suite inside the exported binary (proves logic + data packed in the .pck);
#   2. a plain windowed launch with no arguments, screenshotted after it settles (proves it boots and renders).
# Usage: tools/smoke_export.sh <build_id> [settle_seconds=60]
# The Windows build cannot be launched here; it stays NOT_RUN until someone runs it on Windows.
set -uo pipefail
source "$(dirname "$0")/env.sh"
BUILD_ID="${1:-dev}"; SETTLE="${2:-60}"
OUT="$NOEN_ROOT/artifacts/$BUILD_ID"
BIN="$NOEN_ROOT/builds/NOEN_v0.1_linux_x86_64/NOEN_v0.1.x86_64"
[ -x "$BIN" ] || { echo "no exported Linux build at $BIN (run tools/export.sh first)"; exit 2; }
mkdir -p "$OUT/logs" "$OUT/launch" "$OUT/export_routes"
timeout 1500 "$BIN" --headless --fixed-fps 60 -- --autoplay=all --artifact-dir="$OUT/export_routes" --build-id="$BUILD_ID-export" \
  >"$OUT/logs/export_linux_routes.log" 2>&1
routes=$?
grep -E "^ROUTE" "$OUT/logs/export_linux_routes.log"
echo "exported build route suite exit: $routes"
# Plain launch (no user args) on a private virtual display; screenshot the whole screen after SETTLE seconds.
cat >"$OUT/launch/.launch.sh" <<'SH'
#!/usr/bin/env bash
"$1" --resolution 1920x1080 >"$2/launch_plain.log" 2>&1 &
P=$!
sleep "$3"
if kill -0 "$P" 2>/dev/null; then alive=1; else alive=0; fi
import -window root "$2/launch_plain_t$3.png"
kill -TERM "$P" 2>/dev/null; sleep 3; kill -KILL "$P" 2>/dev/null
echo "alive_after_settle=$alive"
SH
chmod +x "$OUT/launch/.launch.sh"
if [ -n "${DISPLAY:-}" ]; then "$OUT/launch/.launch.sh" "$BIN" "$OUT/launch" "$SETTLE"
else xvfb-run -a -s "-screen 0 1920x1080x24" "$OUT/launch/.launch.sh" "$BIN" "$OUT/launch" "$SETTLE"; fi
rm -f "$OUT/launch/.launch.sh"
exit "$routes"
