#!/usr/bin/env bash
# score.sh — measures Lesson 28's mapping layer in the Lesson 28 scene.
#
# Runs Godot headless with tools/godot/score.gd, which plays the scene in
# real time (about 35 s), walks and leans the player with the input
# actions, runs the register's hysteresis offline on a walk around the
# mound, and prints the start, the terrain heights, the tension in pauses
# and leans, the register changes, the cost per tick and the send rate.
# The "Osc" autoload is pointed at a local socket; nothing reaches
# SuperCollider.
#
# Usage: tools/score.sh

set -u
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"

perl -e 'alarm shift; exec @ARGV' 180 "$GODOT" --headless --path "$ROOT/game" \
  -s "$ROOT/tools/godot/score.gd" 2>&1 | grep -E "^(START|HEIGHTS|WALK|PAUSE|LEAN|CONTOUR|TWEAK|COST|RATE)|ERROR"
exit ${PIPESTATUS[0]}
