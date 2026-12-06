#!/usr/bin/env bash
# wind.sh — measurements for Lesson 27, headless.
#
# Runs tools/godot/wind.gd, which measures the wind field of
# game/data/wind/valley_wind.tres (waves, statistics, correlations), the
# damped oscillator (integrators, resonance), the stateless response of
# each StemResponse, and the Lesson 27 scene (the designed field, bends,
# foliage and edge, timings). It prints the numbers that the lesson's
# README quotes. Changes no file.
#
# Usage: tools/wind.sh [field|correlation|oscillator|response|scene|tweaks|all]
#   default all (about 35 s)

set -u
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
WHAT="${1:-all}"

"$GODOT" --headless --path "$ROOT/game" -s "$ROOT/tools/godot/wind.gd" -- "$WHAT" 2>&1 \
  | grep -E "^(FIELD|CORR|OSC|RESP|SCENE|TWEAK)|ERROR"
exit ${PIPESTATUS[0]}
