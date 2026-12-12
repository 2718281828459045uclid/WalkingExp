#!/usr/bin/env bash
# asset_overrides.sh — the override folder of the Lesson 30 asset registry.
#
# The game reads user://asset_overrides/ (AssetRegistry.override_folder).
# The script asks Godot where user:// is (tools/godot/user_dir.gd prints
# OS.get_user_data_dir() for game/, in about 0.3 s): the folder depends on
# the system, the project's name and use_custom_user_dir. On macOS it is
# ~/Library/Application Support/Godot/app_userdata/WalkingExp/, on Linux
# ~/.local/share/godot/app_userdata/WalkingExp/. A file there named like a
# manifest entry (file name without extension, for example
# vo_murmur_01.wav) shadows that entry while the game runs; removing it
# restores the project's asset.
#
# Usage:
#   tools/asset_overrides.sh path              print the folder (creates it)
#   tools/asset_overrides.sh list              list its files
#   tools/asset_overrides.sh put <file> <name> copy <file> in as <name>.<ext>
#   tools/asset_overrides.sh remove <name>     remove <name>.* from it
#   tools/asset_overrides.sh clear             remove every file in it

set -u
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"

user_dir="$("$GODOT" --headless --path "$ROOT/game" -s "$ROOT/tools/godot/user_dir.gd" 2>/dev/null | sed -n 's/^USERDIR //p')"
if [ -z "$user_dir" ]; then
  echo "cannot read the user data folder from Godot at $GODOT (set GODOT)"
  exit 1
fi
DIR="$user_dir/asset_overrides"
case "${1:-path}" in
  path) mkdir -p "$DIR"; echo "$DIR" ;;
  list) mkdir -p "$DIR"; ls -l "$DIR" ;;
  put)
    [ $# -eq 3 ] || { echo "usage: $0 put <file> <name>"; exit 1; }
    mkdir -p "$DIR"
    ext="${2##*.}"
    # Q: Why copy to a temporary name first?
    # A: The registry waits for a file to stop changing, but a rename is
    #    atomic: the file appears complete.
    cp "$2" "$DIR/.incoming.$ext" && mv "$DIR/.incoming.$ext" "$DIR/$3.$ext" && echo "$DIR/$3.$ext" ;;
  remove)
    [ $# -eq 2 ] || { echo "usage: $0 remove <name>"; exit 1; }
    rm -f "$DIR/$2".* ;;
  clear) rm -f "$DIR"/* ;;
  *) echo "usage: $0 [path|list|put <file> <name>|remove <name>|clear]"; exit 1 ;;
esac
