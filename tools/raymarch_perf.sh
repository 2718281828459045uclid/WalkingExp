#!/usr/bin/env bash
# raymarch_perf.sh — frame time of the Lesson 10 scene, windowed.
#
# Opens the Lesson 10 scene with vsync off, stops its scripts and physics,
# and draws two fixed views (overview, close) into an offscreen image of
# the given width (16:9), with the raymarched formations hidden and with
# max_steps = 16, 32, 64, 96, 192. epsilon_pixels is scaled with the image
# height so that each ray stops at the tolerance of a 1280 x 720 window
# with the same camera. For each view and setting it prints the 5th percentile, median
# and 95th percentile of the frame time over all rounds, and the median
# minus the median with the formations hidden (tools/godot/raymarch_perf.gd).
# A Godot window appears for about five minutes with the defaults
# (12 measurements x rounds x (frames + 60) frames).
#
# Usage: tools/raymarch_perf.sh [frames per measurement] [rounds] [width]
#        (defaults 240, 3, 3840)

set -u
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
"$GODOT" --path "$ROOT/game" -s "$ROOT/tools/godot/raymarch_perf.gd" -- "${1:-240}" "${2:-3}" "${3:-3840}" 2>&1 \
  | grep -E "^(driver|GPU|frame|view|overview|close)|ERROR"
