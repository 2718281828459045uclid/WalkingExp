#!/usr/bin/env bash
# sky_perf.sh — cost of the skies and the fog of the Lesson 19 scene,
# windowed.
#
# Opens the Lesson 19 scene with vsync off, stops its scripts and physics,
# and draws three fixed views (sky, hollow, start) into an offscreen image
# of the given width (16:9). For each view and each configuration (three
# skies, three sample counts of the atmosphere shader, its full-resolution
# pass, a moving sun, four fog setups) it prints the 5th percentile, median and 95th percentile of
# the frame time and the difference of the median to the first
# configuration (tools/godot/sky_perf.gd). With an output directory it
# also saves one image per view and configuration.
# A Godot window appears for several minutes
# (3 views x 12 configurations x rounds x (frames + 60) frames).
#
# Usage: tools/sky_perf.sh [frames per measurement] [rounds] [width] [output dir]
#        (defaults 300, 3, 3840, no images)

set -u
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
"$GODOT" --path "$ROOT/game" -s "$ROOT/tools/godot/sky_perf.gd" -- "${1:-300}" "${2:-3}" "${3:-3840}" ${4:+"$4"} 2>&1 \
  | grep -E "^(driver|DayCycle|view|#|[0-9]+ )|ERROR|^$"
