#!/usr/bin/env bash
# hot_reload.sh — the measurements of Lesson 30 (asset registry, hot reload).
#
# Runs tools/godot/hot_reload.gd. Every mode starts with a headless
# --import of game/ (5-6 s), so that the import results exist; the times
# below follow it. Modes:
#   modes     headless, about 1 s: what ResourceLoader's cache modes do to an
#             object in use; modification-time resolution; signature costs.
#             Writes only user://lesson30_tool/ and removes it.
#   threaded  headless, about 22 s: blocking load against threaded load of
#             the Lesson 29 scene, a PNG and a .tres, three fresh processes
#             each (the cache would make a second load in one process free)
#   poll      headless, about 9 s: the registry's poll cost in the Lesson 30
#             scene, Terrain.rebuild(), reload_all()
#   latency   windowed, about 60 s: on a copy of game/ in $TMPDIR (the mode
#             rewrites project files): terrain material write to changed
#             pixels, override .wav to the binding, PNG reimport to reload.
#             Removes the copy and the copy's user data folder afterward
#             (macOS path, as in asset_overrides.sh).
#   all       the four in order
#
# Usage: tools/hot_reload.sh [modes|threaded|poll|latency|all]

set -u
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SCRATCH="${TMPDIR:-/tmp}"
MODE="${1:-all}"
SCRIPT="$ROOT/tools/godot/hot_reload.gd"

"$GODOT" --headless --path "$ROOT/game" --import >/dev/null 2>&1

run_modes() {
  "$GODOT" --headless --path "$ROOT/game" -s "$SCRIPT" -- modes 2>&1 | grep -E "^RESULT|ERROR"
}

run_threaded() {
  for path in res://scenes/lessons/29_mix_and_space.tscn res://assets/textures/tex_granite_detail_normal.png res://data/terrain/painted_terrain_material.tres; do
    echo "RESULT --- $path"
    for mode in blocking threaded threaded_sub; do
      for k in 1 2 3; do
        "$GODOT" --headless --path "$ROOT/game" -s "$SCRIPT" -- threaded "$path" "$mode" 2>&1 | grep -E "^RESULT|ERROR"
      done
    done
  done
}

run_poll() {
  "$GODOT" --headless --path "$ROOT/game" -s "$SCRIPT" -- poll 2>&1 | grep -E "^RESULT|ERROR"
}

run_latency() {
  # Q: Why a copy?
  # A: The mode rewrites a material and a PNG of the project. The copy gets
  #    its own project name, so its user:// folder is not the game's.
  # Q: What does the copy leave behind?
  # A: Godot creates a user data folder for the copy's project name (logs,
  #    shader cache, about 1 MB). It is removed with the copy.
  local copy="${SCRATCH%/}/hot_reload_copy"
  local copy_user="$HOME/Library/Application Support/Godot/app_userdata/WalkingExpHotReloadCopy"
  rm -rf "$copy"
  cp -R "$ROOT/game" "$copy"
  sed -i '' 's/^config\/name=.*/config\/name="WalkingExpHotReloadCopy"/' "$copy/project.godot"
  "$GODOT" --headless --path "$copy" --import >/dev/null 2>&1
  "$GODOT" --path "$copy" -s "$SCRIPT" -- latency 2>&1 | grep -E "^RESULT|ERROR"
  rm -rf "$copy" "$copy_user"
}

case "$MODE" in
  modes) run_modes ;;
  threaded) run_threaded ;;
  poll) run_poll ;;
  latency) run_latency ;;
  all) run_modes; run_threaded; run_poll; run_latency ;;
  *) echo "usage: $0 [modes|threaded|poll|latency|all]"; exit 1 ;;
esac
