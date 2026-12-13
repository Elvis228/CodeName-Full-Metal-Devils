#!/usr/bin/env bash
# Internal: run Godot with a quit watchdog. Under Mesa lavapipe, Godot 4.7.2 can stall during Vulkan
# teardown after get_tree().quit(); the harness writes <artifact-dir>/logs/harness_exit.txt before quitting,
# and this wrapper reaps the process if it is still alive 20 s after that file appears.
# Usage: _run_godot.sh <log> <artifact-dir> <godot args...>
set -uo pipefail
source "$(dirname "$0")/env.sh"
LOG="$1"; ART="$2"; shift 2
EXITF="$ART/logs/harness_exit.txt"
# Signal a process and all of its descendants (Godot runs as a grandchild: subshell → xvfb-run → Godot).
kill_tree() { local p="$1" sig="$2" c; for c in $(pgrep -P "$p" 2>/dev/null); do kill_tree "$c" "$sig"; done; kill "-$sig" "$p" 2>/dev/null; }
rm -f "$EXITF"
noen_display "$GODOT" "$@" >"$LOG" 2>&1 &
PID=$!
while kill -0 "$PID" 2>/dev/null; do
  if [ -f "$EXITF" ]; then
    for i in $(seq 1 20); do kill -0 "$PID" 2>/dev/null || break; sleep 1; done
    if kill -0 "$PID" 2>/dev/null; then
      echo "[watchdog] Godot still running 20 s after harness exit; terminating (teardown stall)." >>"$LOG"
      kill_tree "$PID" TERM; sleep 3
      kill_tree "$PID" KILL
    fi
    break
  fi
  sleep 2
done
wait "$PID" 2>/dev/null
if [ -f "$EXITF" ]; then exit "$(cat "$EXITF")"; fi
echo "[watchdog] harness did not report an exit code" >>"$LOG"
exit 3
