#!/usr/bin/env bash
# menu_nrt.sh — renders the Lesson 33 level stage and a Lesson 29 strip
# offline and measures the pause fade, the return, the mute and a level
# offset.
#
# Runs sclang in batch mode with tools/sc/menu_nrt.scd, which takes
# blocks 1-2 of audio/supercollider/29_mix.scd and block 1 of
# audio/supercollider/33_menu.scd, renders one file with scsynth in
# non-real-time mode (menu_nrt.wav) and prints PAUSE, RETURN, MUTE, LEVEL
# and STRIP lines. Nothing is played; no real-time server is booted.
#
# Usage: tools/menu_nrt.sh [output folder]
#   default folder: $TMPDIR/menu_nrt, overwritten
# Exit code: sclang's.

set -u
SCLANG="${SCLANG:-/Applications/SuperCollider.app/Contents/MacOS/sclang}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SCRATCH="${TMPDIR:-/tmp}"
OUT="${1:-${SCRATCH%/}/menu_nrt}"
mkdir -p "$OUT"

perl -e 'alarm shift; exec @ARGV' 120 "$SCLANG" "$ROOT/tools/sc/menu_nrt.scd" "$ROOT" "$OUT" \
  </dev/null 2>&1 | grep -E "^(PAUSE|RETURN|MUTE|LEVEL|STRIP|RESULT)|ERROR"
exit "${PIPESTATUS[0]}"
