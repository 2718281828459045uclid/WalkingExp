#!/usr/bin/env bash
# surface_flow.sh — measurements of Lesson 24's vector fields, headless.
#
# Prints the terrain mesh gradient against Lesson 01's analytic gradient at
# 17 to 257 vertices per side; the cotan weights (⋆1) of the terrain and of
# a flat grid; the seed census, accumulation and flow map at 65 and 129
# vertices per side; Hodge decompositions of known fields (torus,
# icosphere, terrain) and of the scene's wind field on three grids;
# single-vertex against disk constraints in the field design; and the rocks
# of the Lesson 24 scene (critical points, where water leaves them)
# (tools/godot/surface_flow.gd). No window. About 40 s for all.
#
# Usage: tools/surface_flow.sh [gradient|weights|census|rocks|hodge|design|all]
#        (default all)

set -u
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
"$GODOT" --headless --path "$ROOT/game" -s "$ROOT/tools/godot/surface_flow.gd" -- "${1:-all}" 2>&1 \
  | grep -E "^(#|[a-z])|ERROR"
