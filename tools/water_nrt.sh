#!/usr/bin/env bash
# water_nrt.sh — renders the Lesson 25 stream sound offline and checks it.
#
# Runs sclang in batch mode with tools/sc/water_nrt.scd, which takes
# block 1 of audio/supercollider/06_spatial_audio.scd (the spatializer)
# and block 1 of audio/supercollider/25_water.scd (the bubbles), renders
# nine probe cases (speed, flow, foam) and the \stream SynthDef at three
# distances with scsynth in non-real-time mode to a WAV file, and prints
# level, bubble density and zero crossings per case. Nothing is played.
# The score seeds the server's random generator, so a second render
# gives the same samples; another seed shows the spread between renders.
#
# Usage: tools/water_nrt.sh [output.wav] [seed]
#   default output: $TMPDIR/water_nrt.wav, overwritten; default seed 25

set -u
SCLANG="${SCLANG:-/Applications/SuperCollider.app/Contents/MacOS/sclang}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SCRATCH="${TMPDIR:-/tmp}"
OUT="${1:-${SCRATCH%/}/water_nrt.wav}"
SEED="${2:-25}"

perl -e 'alarm shift; exec @ARGV' 300 "$SCLANG" "$ROOT/tools/sc/water_nrt.scd" \
  "$ROOT/audio/supercollider/06_spatial_audio.scd" "$ROOT/audio/supercollider/25_water.scd" "$OUT" "$SEED" \
  </dev/null 2>&1 | grep -E "^(PROBE|STREAM|RESULT)|ERROR"
code=${PIPESTATUS[0]}
exit $code
