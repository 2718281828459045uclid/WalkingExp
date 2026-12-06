#!/usr/bin/env bash
# dialogue_nrt.sh — renders the Lesson 32 typewriter blips offline through
# the Lesson 29 voice strip and duck, and measures them.
#
# Runs sclang in batch mode with tools/sc/dialogue_nrt.scd, which takes
# blocks 1-2 of audio/supercollider/29_mix.scd and block 1 of
# audio/supercollider/32_dialogue.scd, renders one file with scsynth in
# non-real-time mode (dialogue_nrt.wav: the duck's gain, the key, a raw
# blip) and prints BLIP and DUCK lines. Nothing is played; no real-time
# server is booted.
#
# Usage: tools/dialogue_nrt.sh [output folder] [characters per second] [blip every]
#   default folder: $TMPDIR/dialogue_nrt, overwritten; defaults 30 and 2,
#   the values of DialogueBox and DialogueSound in the Lesson 32 scene
# Exit code: sclang's.

set -u
SCLANG="${SCLANG:-/Applications/SuperCollider.app/Contents/MacOS/sclang}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SCRATCH="${TMPDIR:-/tmp}"
OUT="${1:-${SCRATCH%/}/dialogue_nrt}"
CPS="${2:-30}"
EVERY="${3:-2}"
mkdir -p "$OUT"

perl -e 'alarm shift; exec @ARGV' 120 "$SCLANG" "$ROOT/tools/sc/dialogue_nrt.scd" "$ROOT" "$OUT" "$CPS" "$EVERY" \
  </dev/null 2>&1 | grep -E "^(BLIP|DUCK|RESULT)|ERROR"
exit "${PIPESTATUS[0]}"
