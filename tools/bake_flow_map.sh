#!/usr/bin/env bash
# bake_flow_map.sh — writes Lesson 24's flow map of the terrain to a PNG.
#
# The image is the one SurfaceFlow builds at load (RG = −∇h, B = flow
# accumulation; encoding in game/src/water/flow_map.gd). Save it under
# game/assets/textures/, import it with Compress Mode "Lossless", no
# mipmaps and Detect 3D "Disabled" (other settings change the bytes), and
# assign it to the SurfaceFlow node's Baked Flow Map in the scene; the node
# then skips the generation of the image (tools/godot/bake_flow_map.gd).
# The PNG does not record max_slope or the terrain size: bake with the
# node's Max Slope and the Terrain's Size Meters. No window.
#
# Usage: tools/bake_flow_map.sh <output.png> [size=128] [vertices=129]
#          [field.tres] [max_slope=1] [meters=128]
# An empty field.tres ("") selects the terrain of the lesson scenes. A path
# that does not load a HeightField prints an ERROR line and exits.

set -u
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
if [ $# -lt 1 ]; then
  echo "usage: tools/bake_flow_map.sh <output.png> [size] [vertices] [field.tres] [max_slope] [meters]"
  exit 2
fi
out="$1"; shift
case "$out" in /*) ;; *) out="$PWD/$out" ;; esac
"$GODOT" --headless --path "$ROOT/game" -s "$ROOT/tools/godot/bake_flow_map.gd" -- "$out" "$@" 2>&1 \
  | grep -E "^flow map|ERROR"
