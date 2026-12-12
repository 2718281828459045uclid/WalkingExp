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
# The responder counts every /foot/step that reaches sclang's language
# port (57120 unless another sclang holds it) and does not check the
# sender. A Godot scene running at the same time sends /foot/step to
# 127.0.0.1:57120; a message that arrives during part 1 (about 0.55 s) is
# counted with the five test messages, and RESPONDER checks fail on
# unchanged code. The check assumes that no other process sends
# /foot/step to that port during the run.
# The score seeds the server's random generator before each step, so a
# second render gives the same samples; another seed shows the spread
# between renders. The score file goes beside the output (<output>.osc)
# and is removed after the render.
#
# Usage: tools/footsteps_nrt.sh [output.wav] [seed]
#   default output: a temporary file; default seed 8

set -u
SCLANG="${SCLANG:-/Applications/SuperCollider.app/Contents/MacOS/sclang}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="${1:-$(mktemp -t footsteps).wav}"
SEED="${2:-8}"

perl -e 'alarm shift; exec @ARGV' 120 "$SCLANG" "$ROOT/tools/sc/footsteps_nrt.scd" \
  "$ROOT/audio/supercollider/05_footsteps.scd" "$OUT" "$SEED" </dev/null 2>&1 | grep -E "^(RESPONDER|steps |STEP|RESULT)|ERROR"
code=${PIPESTATUS[0]}
exit $code
