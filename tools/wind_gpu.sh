#!/usr/bin/env bash
# wind_gpu.sh — Lesson 27 on the GPU, windowed.
#
# Opens the Lesson 27 scene, waits for the plants and Lesson 24's design,
# stops the wind (time_scale 0) and reads the shader's wind functions back
# from the GPU at 128 x 128 ground points through an 8-bit render target
# (each 32-bit float as four bytes), comparing them with WindMath on the
# CPU. Then it stops the scene and prints the frame time of two views drawn
# offscreen at the given width (16:9), vsync off, for four conditions (no
# plants; Lesson 26's material; the wind material; the wind material in
# calm) (tools/godot/wind_gpu.gd). With an output directory it also saves
# one image per view and condition and the start view in the three wind
# views. A Godot window appears for about
# 10 s + 2 views x 4 conditions x rounds x (frames + 90) frames.
#
# Usage: tools/wind_gpu.sh [frames per measurement] [rounds] [width] [output dir]
#        (defaults 200, 3, 3840, no images)

set -u
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
"$GODOT" --path "$ROOT/game" -s "$ROOT/tools/godot/wind_gpu.gd" -- "${1:-200}" "${2:-3}" "${3:-3840}" ${4:+"$4"} 2>&1 \
  | grep -E "^(driver|READBACK|TIMING)|ERROR"
exit ${PIPESTATUS[0]}
