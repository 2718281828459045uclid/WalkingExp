#!/usr/bin/env bash
# ui_theme.sh — writes game/data/ui/walkingexp_theme.tres (Lesson 33).
#
# Runs Godot headless with tools/godot/ui_theme.gd, which calls
# UiThemeBuilder.build() (game/src/ui/ui_theme_builder.gd) and saves the
# Theme with ResourceSaver. Run it after every change to the builder;
# game/tests/test_33_menu_scene.gd compares the file with the builder.
# Takes about 6 s (two Godot starts).
#
# Usage: tools/ui_theme.sh
# Exit code: Godot's (1 when the save fails).

set -u
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"

# New class_name scripts become visible to -s scripts after an import.
"$GODOT" --headless --path "$ROOT/game" --import >/dev/null 2>&1
"$GODOT" --headless --path "$ROOT/game" -s "$ROOT/tools/godot/ui_theme.gd" 2>&1 \
  | grep -E "^(THEME|RESULT)|ERROR|SCRIPT"
exit "${PIPESTATUS[0]}"
