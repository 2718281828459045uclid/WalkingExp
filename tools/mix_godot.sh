#!/usr/bin/env bash
# mix_godot.sh — fits and checks Godot's side of the Lesson 29 mix.
#
# Runs Godot headless with tools/godot/mix_godot.gd. Godot mixes audio in
# real time even without a sound card (the Dummy driver), so each mode
# takes as long as the sounds it plays. Both modes read the SuperCollider
# renders of tools/mix_nrt.sh (run it first; same output folder):
#   fit     about 2.5 min: fits an AudioEffectReverb per zone to the RT60
#           of game/assets/audio/ir/ir_manifest.json, scales each bus so
#           that the voice line's return has SuperCollider's loudness,
#           writes game/data/audio/mix_bus_layout.tres
#   check   about 50 s: measures that layout (RT60 per bus) and the voice
#           line's Godot path, dry and wet, against the renders
# Nothing reaches the loudspeakers: the Dummy driver discards the mix.
#
# Usage: tools/mix_godot.sh fit|check [mix_nrt output folder]
#   default folder: $TMPDIR/mix_nrt (the default of tools/mix_nrt.sh)
# Exit code: the number of failed checks.

set -u
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SCRATCH="${TMPDIR:-/tmp}"
MODE="${1:-fit}"
DIR="${2:-${SCRATCH%/}/mix_nrt}"

# New class_name scripts become visible to -s scripts after an import.
"$GODOT" --headless --path "$ROOT/game" --import >/dev/null 2>&1
"$GODOT" --headless --path "$ROOT/game" -s "$ROOT/tools/godot/mix_godot.gd" -- "$MODE" "$DIR" 2>&1 \
  | grep -E "^(FIT|LAYOUT|GODOT|VOICE|RESULT|FAIL)|ERROR|SCRIPT"
exit "${PIPESTATUS[0]}"
