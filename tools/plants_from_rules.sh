#!/usr/bin/env bash
# plants_from_rules.sh — measurements for Lesson 26, headless.
#
# Runs tools/godot/plants_from_rules.gd, which rewrites the L-systems,
# samples Poisson disks, grows the space-colonized tree, and opens the
# Lesson 26 scene to count what the placement rules keep and remove. It
# prints the numbers that the lesson's README quotes. Changes no file.
#
# Usage: tools/plants_from_rules.sh [lsystem|poisson|colonize|placement|tweaks|all]
#   default all (about 100 s)

set -u
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
WHAT="${1:-all}"

"$GODOT" --headless --path "$ROOT/game" -s "$ROOT/tools/godot/plants_from_rules.gd" -- "$WHAT" 2>&1 \
  | grep -E "^(LSYSTEM|POISSON|COLONIZE|PLACE|TWEAK)|ERROR"
exit ${PIPESTATUS[0]}
