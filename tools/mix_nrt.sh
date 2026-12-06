#!/usr/bin/env bash
# mix_nrt.sh — renders the Lesson 29 mix offline and measures it.
#
# Runs sclang in batch mode with tools/sc/mix_nrt.scd, which takes the
# sources of Lessons 05-28 and blocks 1-2 of audio/supercollider/29_mix.scd
# and renders five files with scsynth in non-real-time mode (stems.wav,
# zones.wav, duck.wav, master.wav, and voice.wav: the voice dry and its
# return per zone, which tools/mix_godot.sh reads; their layout is in the
# script's header) plus mix_nrt.json. Then Godot reads them
# (tools/godot/mix_measure.gd, mode nrt) and prints, per check, one line:
# stem loudness against the families' targets, reverb latency, RT60 and
# crossfade level per zone, the duck's depth, attack and release, the
# voice's dry and wet loudness, the full mix's peak and loudness.
# Nothing is played. The renders are seeded: a second run gives the same
# samples.
#
# Usage: tools/mix_nrt.sh [output folder] [seed]
#   default folder: $TMPDIR/mix_nrt, overwritten; default seed 29
# Exit code: sclang's on failure, otherwise the number of failed checks.

set -u
SCLANG="${SCLANG:-/Applications/SuperCollider.app/Contents/MacOS/sclang}"
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SCRATCH="${TMPDIR:-/tmp}"
OUT="${1:-${SCRATCH%/}/mix_nrt}"
SEED="${2:-29}"
mkdir -p "$OUT"

perl -e 'alarm shift; exec @ARGV' 300 "$SCLANG" "$ROOT/tools/sc/mix_nrt.scd" "$ROOT" "$OUT" "$SEED" \
  </dev/null 2>&1 | grep -E "^(RENDERED|RESULT)|ERROR"
code=${PIPESTATUS[0]}
if [ "$code" -ne 0 ]; then
  exit "$code"
fi
"$GODOT" --headless --path "$ROOT/game" -s "$ROOT/tools/godot/mix_measure.gd" -- nrt "$OUT" 2>&1 \
  | grep -E "^(STEM|ZONE|FADE|DUCK|VOICE|MASTER|RESULT|FAIL)|ERROR"
exit "${PIPESTATUS[0]}"
