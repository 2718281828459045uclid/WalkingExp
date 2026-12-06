#!/usr/bin/env bash
# mix_assets.sh — renders the Lesson 29 assets offline and measures them.
#
# 1. sclang in batch mode with tools/sc/mix_assets.scd, which runs blocks
#    1-2 of audio/supercollider/29_mix.scd and renders with scsynth in
#    non-real-time mode:
#      game/assets/audio/ir/ir_<zone>.wav     one impulse response per zone
#      game/assets/audio/ir/ir_manifest.json  the zone table for Godot
#      game/assets/audio/samples/vo_murmur_01.wav   the voice line
#    and prints per zone the image-source taps (TAP lines, README P5)
# 2. Godot, headless (tools/godot/mix_measure.gd ir): reads each impulse
#    response and prints its RT60 from Schroeder's backward integration
#    (T20 and T30) against the zone's target, its clarity C50, peak, and
#    NaN count. Fails when an RT60 is more than 5 % off.
# Renders are seeded: a second run writes the same files. Nothing is
# played. After a new sample, Godot reimports it (tools/check.sh does).
#
# Usage: tools/mix_assets.sh [seed]     default seed 29

set -u
SCLANG="${SCLANG:-/Applications/SuperCollider.app/Contents/MacOS/sclang}"
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SCRATCH="$(mktemp -d -t mix_assets)"
SEED="${1:-29}"

perl -e 'alarm shift; exec @ARGV' 300 "$SCLANG" "$ROOT/tools/sc/mix_assets.scd" "$ROOT" "$SCRATCH" "$SEED" \
  </dev/null 2>&1 | grep -E "^(IR|TAP|SAMPLE|RESULT)|ERROR"
code=${PIPESTATUS[0]}
if [ $code -ne 0 ]; then
  exit $code
fi
"$GODOT" --headless --path "$ROOT/game" -s "$ROOT/tools/godot/mix_measure.gd" -- ir 2>&1 | grep -E "^(IR|RESULT|FAIL)|ERROR"
exit ${PIPESTATUS[0]}
