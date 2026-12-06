#!/usr/bin/env bash
# score_patterns.sh — checks the Lesson 28 score without a server.
#
# Runs sclang in batch mode with tools/sc/score_patterns.scd, which runs
# blocks 1-3 of audio/supercollider/28_score.scd (data, SynthDefs,
# patterns) and checks: the transition matrices, the stationary
# distributions and the chains' empirical frequencies, the events of the
# harmony, bass and lead patterns (asStream / next) over many bars, the
# constraint rules R1-R5 on every note, the notes per beat against the
# density, Pdefn and Pdef control, and the order in which the patterns run
# on a clock (played as rests: no server, no sound). Exits with the number
# of failed checks.
#
# Usage: tools/score_patterns.sh [bars per lead] [seed]
#   defaults: 400 bars, seed 28

set -u
SCLANG="${SCLANG:-/Applications/SuperCollider.app/Contents/MacOS/sclang}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BARS="${1:-400}"
SEED="${2:-28}"

perl -e 'alarm shift; exec @ARGV' 300 "$SCLANG" "$ROOT/tools/sc/score_patterns.scd" \
  "$ROOT/audio/supercollider/28_score.scd" "$BARS" "$SEED" \
  </dev/null 2>&1 | grep -E "^(MATRIX|STATIONARY|EMPIRICAL|RETURN|MELODY|STREAM|RULES|DENSITY|PDEF|ORDER|RESULT|FAIL)|ERROR"
exit ${PIPESTATUS[0]}
