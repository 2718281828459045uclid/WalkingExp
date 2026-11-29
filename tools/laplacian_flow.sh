#!/usr/bin/env bash
# laplacian_flow.sh — measurements of Lesson 23's cotan Laplacian, conjugate
# gradient solver and mean curvature flow, headless.
#
# Prints, for the icosphere: λ_max and the explicit step bound h* per
# subdivision, the Poisson error, and the flow's r² against r0² − 4t; for
# the boulder pile and the climbing face of the Lesson 22 scene: matrix
# sizes, assembly and product times, λ_max, CG iterations against h with
# and without Jacobi preconditioning, ten implicit steps of the pile; and
# forward Euler on the pile around h* (tools/godot/laplacian_flow.gd).
# No window. About 25 s for sphere and rocks, 15 s for explicit.
#
# Usage: tools/laplacian_flow.sh [sphere|rocks|explicit|all]   (default all)

set -u
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
"$GODOT" --headless --path "$ROOT/game" -s "$ROOT/tools/godot/laplacian_flow.gd" -- "${1:-all}" 2>&1 \
  | grep -E "^(#|[a-z])|ERROR"
