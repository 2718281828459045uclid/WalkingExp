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
#             (the folder Godot reports, tools/godot/user_dir.gd). Stops
#             before the run if the copy's project name did not change.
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

# Prints the user data folder (user://) of the project in the folder $1.
user_dir() {
  "$GODOT" --headless --path "$1" -s "$ROOT/tools/godot/user_dir.gd" 2>/dev/null | sed -n 's/^USERDIR //p'
}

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
  #    shader cache, about 1 MB). It is removed with the copy. Its path
  #    depends on the system, so Godot reports it (user_dir above).
  local copy="${SCRATCH%/}/hot_reload_copy"
  local name="WalkingExpHotReloadCopy"
  local copy_user game_user
  rm -rf "$copy"
  cp -R "$ROOT/game" "$copy"
  # -i.bak, with the suffix attached, is the form both BSD sed (macOS) and
  # GNU sed (Linux) read as "edit in place".
  sed -i.bak "s/^config\/name=.*/config\/name=\"$name\"/" "$copy/project.godot" && rm -f "$copy/project.godot.bak"
  copy_user="$(user_dir "$copy")"
  game_user="$(user_dir "$ROOT/game")"
  # Q: Why stop when the name did not change?
  # A: The copy would share the game's user:// folder, and the removal at
  #    the end would delete the game's own user data (settings, overrides).
  #    The same holds if Godot reports no folder or the game's folder.
  if ! grep -q "^config/name=\"$name\"\$" "$copy/project.godot" || [ -z "$copy_user" ] || [ "$copy_user" = "$game_user" ]; then
    echo "ERROR latency: the copy has no user data folder of its own (project name $(grep '^config/name=' "$copy/project.godot")); stopped before the run"
    rm -rf "$copy"
    return 1
  fi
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
