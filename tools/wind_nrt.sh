#!/usr/bin/env bash
# wind_nrt.sh — renders the Lesson 27 wind detail offline and checks it.
#
# Runs sclang in batch mode with tools/sc/wind_nrt.scd, which takes block 1
# of audio/supercollider/27_wind.scd (the rustle, edge tones and swell),
# renders eleven cases (calm, rustle, whistle, gust, the \windDetail
# SynthDef) with scsynth in non-real-time mode to a WAV file, and prints
# level, click rate and edge-tone pitch per case. It exits non-zero if the
# calm case sounds, another case is silent or clips, or a pitch differs
# from 0.2 u / d by more than 1 %. Nothing is played. The
# score seeds the server's random generator, so a second render gives the
# same samples.
#
# Usage: tools/wind_nrt.sh [output.wav] [seed]
#   default output: $TMPDIR/wind_nrt.wav, overwritten; default seed 27

set -u
SCLANG="${SCLANG:-/Applications/SuperCollider.app/Contents/MacOS/sclang}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SCRATCH="${TMPDIR:-/tmp}"
OUT="${1:-${SCRATCH%/}/wind_nrt.wav}"
SEED="${2:-27}"

perl -e 'alarm shift; exec @ARGV' 300 "$SCLANG" "$ROOT/tools/sc/wind_nrt.scd" \
  "$ROOT/audio/supercollider/27_wind.scd" "$OUT" "$SEED" \
  </dev/null 2>&1 | grep -E "^(CALM|RUSTLE|WHISTLE|GUST|DETAIL|RESULT)|ERROR"
code=${PIPESTATUS[0]}
exit $code
