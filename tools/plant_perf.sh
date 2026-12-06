#!/usr/bin/env bash
# plant_perf.sh — frame time of the Lesson 26 plants against the number of
# instances drawn, windowed.
#
# Opens the Lesson 26 scene with vsync off, waits until the plants are
# placed, stops its scripts and physics, and draws two fixed views (start,
# valley) into an offscreen image of the given width (16:9). For each view
# and each condition (no plants; 25 %, 50 % and all of the instances; each
# layer alone; distance culling off) it prints the 5th percentile, median
# and 95th percentile of the frame time, and the draw calls and triangles
# of the main pass and the shadow pass (tools/godot/plant_perf.gd).
# With an output directory it also saves one image per view and condition.
# A Godot window appears for about
# 10 s + 2 views x 8 conditions x rounds x (frames + 90) frames.
#
# Usage: tools/plant_perf.sh [frames per measurement] [rounds] [width] [output dir]
#        (defaults 200, 3, 3840, no images)

set -u
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
"$GODOT" --path "$ROOT/game" -s "$ROOT/tools/godot/plant_perf.gd" -- "${1:-200}" "${2:-3}" "${3:-3840}" ${4:+"$4"} 2>&1 \
  | grep -E "^(driver|#|start|valley)|ERROR"
exit ${PIPESTATUS[0]}
