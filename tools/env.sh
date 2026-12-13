#!/usr/bin/env bash
# Shared paths for all NOEN tool wrappers. Source this file; do not execute it.
NOEN_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export NOEN_ROOT
export NOEN_TOOLS="$NOEN_ROOT/.tools"
export NOEN_GAME="$NOEN_ROOT/game"
# Godot binary: override with GODOT=/path/to/godot if you already have 4.7.2-stable installed.
export GODOT="${GODOT:-$NOEN_TOOLS/godot/Godot_v4.7.2-stable_linux.x86_64}"
export BLENDER_PY="${BLENDER_PY:-$NOEN_TOOLS/venv/bin/python}"
# On GPU-less Linux hosts use the locally extracted Mesa lavapipe ICD (see ADR-003). Set NOEN_USE_LAVAPIPE=0 on a GPU PC.
if [ "${NOEN_USE_LAVAPIPE:-auto}" = "auto" ]; then
  if [ -e /dev/dri ]; then NOEN_USE_LAVAPIPE=0; else NOEN_USE_LAVAPIPE=1; fi
fi
if [ "$NOEN_USE_LAVAPIPE" = "1" ] && [ -f "$NOEN_TOOLS/lvp_icd_local.json" ]; then
  export VK_ICD_FILENAMES="$NOEN_TOOLS/lvp_icd_local.json"
fi
export NOEN_USE_LAVAPIPE
# Run a command under a virtual X display when no display is present.
noen_display() {
  if [ -n "${DISPLAY:-}" ]; then "$@"; else xvfb-run -a -s "-screen 0 1920x1080x24" "$@"; fi
}
