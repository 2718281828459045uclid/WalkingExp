#!/usr/bin/env bash
# curvature_convergence.sh — numerical tests of Lesson 22's discrete
# curvature (DDG §5.6), headless.
#
# Meshes a sphere SDF by surface nets at four cell sizes, a subdivided
# icosahedron at five levels, and the climbing face and the boulder pile
# at three cell sizes each, and prints the error of the discrete K and H
# (against the exact sphere, or against Lesson 09's implicit curvature at
# the same vertices on the rocks), with the observed order of convergence
# (tools/godot/curvature_convergence.gd). No window; about 30 s for "all".
#
# Usage: tools/curvature_convergence.sh [sphere|ico|rocks|all]   (default all)

set -u
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
"$GODOT" --headless --path "$ROOT/game" -s "$ROOT/tools/godot/curvature_convergence.gd" -- "${1:-all}" 2>&1 \
  | grep -E "^(#|[0-9a-z_.]+ )|ERROR"
