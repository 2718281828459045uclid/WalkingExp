#!/usr/bin/env bash
# score_nrt.sh — renders the Lesson 28 score offline and checks its levels.
#
# Runs sclang in batch mode with tools/sc/score_nrt.scd, which runs blocks
# 1-3 of audio/supercollider/28_score.scd, pulls the harmony, bass and lead
# streams bar by bar through six scenarios (walk calm, walk dense, climb
# high, crouch, crawl low, air tense), renders the notes with scsynth in
# non-real-time mode to a WAV file and prints the notes, peak and RMS per
# scenario. Nothing is played. The language's random generator is seeded,
# so a second render gives the same notes.
#
# Usage: tools/score_nrt.sh [output.wav] [bars per scenario] [seed]
#   default output: $TMPDIR/score_nrt.wav, overwritten; 6 bars; seed 28

set -u
SCLANG="${SCLANG:-/Applications/SuperCollider.app/Contents/MacOS/sclang}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SCRATCH="${TMPDIR:-/tmp}"
OUT="${1:-${SCRATCH%/}/score_nrt.wav}"
BARS="${2:-6}"
SEED="${3:-28}"

perl -e 'alarm shift; exec @ARGV' 300 "$SCLANG" "$ROOT/tools/sc/score_nrt.scd" \
  "$ROOT/audio/supercollider/28_score.scd" "$OUT" "$BARS" "$SEED" \
  </dev/null 2>&1 | grep -E "^(SCENARIO|RESULT)|ERROR"
exit ${PIPESTATUS[0]}
