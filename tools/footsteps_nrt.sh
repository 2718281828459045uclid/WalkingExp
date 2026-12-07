#!/usr/bin/env bash
# footsteps_nrt.sh — checks audio/supercollider/05_footsteps.scd offline.
#
# Runs sclang in batch mode with tools/sc/footsteps_nrt.scd, which
#   1. runs blocks 2-4 (responder, report, stop) with a stand-in for the
#      server's address, sends five /foot/step messages to itself, and
#      checks what the responder would send to scsynth (RESPONDER lines);
#   2. takes block 1, renders 27 steps (3 surfaces x 3 impacts x 3
#      slopes) with scsynth in non-real-time mode to a WAV file, and
#      prints peak and RMS per step (STEP lines).
# No real-time server is booted and nothing is played. Exit code: the
# number of failed checks.
#
# Usage: tools/footsteps_nrt.sh [output.wav]   (default: a temporary file)

set -u
SCLANG="${SCLANG:-/Applications/SuperCollider.app/Contents/MacOS/sclang}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="${1:-$(mktemp -t footsteps).wav}"

perl -e 'alarm shift; exec @ARGV' 120 "$SCLANG" "$ROOT/tools/sc/footsteps_nrt.scd" \
  "$ROOT/audio/supercollider/05_footsteps.scd" "$OUT" </dev/null 2>&1 | grep -E "^(RESPONDER|steps |STEP|RESULT)|ERROR"
code=${PIPESTATUS[0]}
exit $code
