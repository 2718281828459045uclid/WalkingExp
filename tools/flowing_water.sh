#!/usr/bin/env bash
# flowing_water.sh — measurements for Lesson 25, headless.
#
# Runs tools/godot/flowing_water.gd, which rebuilds what the Lesson 25
# scene computes (the valley terrain, the spring's water path, the stream
# channel, the foam grid) without the scene, and prints the numbers that
# the lesson's README quotes. Changes no file.
#
# Usage: tools/flowing_water.sh [valley|advection|phases|channel|foam|tweaks|all]
#   default all (about a minute)

set -u
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
WHAT="${1:-all}"

"$GODOT" --headless --path "$ROOT/game" -s "$ROOT/tools/godot/flowing_water.gd" -- "$WHAT" 2>&1 \
  | grep -E "^(VALLEY|ADVECT|PHASES|CHANNEL|FOAM|TWEAK)|ERROR"
exit ${PIPESTATUS[0]}
