#!/usr/bin/env bash
# editor_check.sh — loads the project in the headless editor and checks
# that the WalkingExp editor plugin (game/addons/walkingexp_tools/) starts
# without script errors.
#
# The editor writes into the project it opens (editor layout, the import
# cache, thumbnails), so the check runs on a copy of game/ in a temporary
# folder, removed at the end. The copy includes game/.godot/, so the editor
# does not reimport.
#
# The plugin prints one line beginning "walkingexp_tools:" when it is
# given the argument --walkingexp-editor-check after "--" (see
# walkingexp_tools.gd, _report()): the edited scene, how many nodes carry
# each gizmo, and the asset dock's rows. The check fails if that line is
# missing, if the editor prints a script or parse error, or if Godot exits
# with a nonzero code.
#
# tools/check.sh calls this script after the lesson scenes and tests.
#
# The report appears at editor frame 42-55 on this machine; the default of
# 300 frames leaves room for a slower start. One run takes 12-18 s.
#
# Usage: tools/editor_check.sh [frames]   (default 300 editor frames)

set -u
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
FRAMES="${1:-300}"
SCENE="res://scenes/lessons/31_editor_plugins.tscn"

copy="$(mktemp -d "${TMPDIR:-/tmp/}walkingexp_editor.XXXXXX")"
trap 'rm -rf "$copy"' EXIT
cp -R "$ROOT/game/." "$copy/"
# Without the saved layout the editor opens the scene named below instead
# of the scenes that were open when the developer last closed it.
rm -f "$copy/.godot/editor/editor_layout.cfg"

out="$("$GODOT" --headless --editor --path "$copy" --quit-after "$FRAMES" "$SCENE" -- --walkingexp-editor-check 2>&1)"
code=$?

# Lines that count as failures. Godot's own warnings about the headless
# display (no thumbnails, no audio device) are not errors and do not match.
errors="$(grep -E "SCRIPT ERROR|Parse Error|^ERROR:|Failed to load script" <<<"$out")"
report="$(grep -A 20 "^walkingexp_tools:" <<<"$out")"

if [ $code -ne 0 ] || [ -n "$errors" ] || [ -z "$report" ]; then
  echo "FAIL  editor load with walkingexp_tools (exit $code)"
  [ -n "$errors" ] && grep -E -A 2 "SCRIPT ERROR|Parse Error|^ERROR:|Failed to load script" <<<"$out" | head -20 | sed 's/^/      /'
  [ -z "$report" ] && echo "      no \"walkingexp_tools:\" line within $FRAMES frames"
  exit 1
fi
echo "ok    editor load with walkingexp_tools"
sed -n '1,9p' <<<"$report" | sed 's/^/      /'
exit 0
