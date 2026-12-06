#!/usr/bin/env bash
# score_roundtrip.sh — sends the Lesson 28 beat clock from sclang to Godot
# and measures what arrives.
#
#   1. Starts Godot in the background with tools/godot/beat_listen.gd. It
#      binds the first free UDP port from 9100 upward (a running game holds
#      9000) and prints "PORT <n>".
#   2. Runs sclang with tools/sc/score_beats.scd, which runs blocks 1-3 of
#      audio/supercollider/28_score.scd and sends the beat bundles of block
#      3's beat routine to that port.
#   3. Waits for Godot, which prints the measurements (tag spacing, latency,
#      jitter, headroom) and exits 0 when every beat arrived on time with
#      tag spacing equal to 60 / tempo apart from the clock steps that
#      sclang makes once per 20 s (see beat_listen.gd).
# No SuperCollider server is booted; nothing is played.
#
# Usage: tools/score_roundtrip.sh [beats] [max fps] [lead seconds]
#   defaults: 48 beats, max fps 0 (uncapped), lead 0.2

set -u
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
SCLANG="${SCLANG:-/Applications/SuperCollider.app/Contents/MacOS/sclang}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BEATS="${1:-48}"
FPS="${2:-0}"
LEAD="${3:-0.2}"
LOG="$(mktemp -t score_roundtrip)"

perl -e 'alarm shift; exec @ARGV' 120 "$GODOT" --headless --path "$ROOT/game" \
  -s "$ROOT/tools/godot/beat_listen.gd" -- "$BEATS" "$FPS" >"$LOG" 2>&1 &
godot_pid=$!

# Wait up to 20 s for the PORT line.
port=""
for i in $(seq 1 200); do
  port="$(sed -n 's/^PORT \([0-9]*\)$/\1/p' "$LOG")"
  [ -n "$port" ] && break
  sleep 0.1
done
if [ -z "$port" ]; then
  echo "FAIL  Godot did not report a port"
  cat "$LOG"
  kill $godot_pid 2>/dev/null
  exit 1
fi

# sclang gets stdin from /dev/null (see sc_check.sh) and at most 100 s.
perl -e 'alarm shift; exec @ARGV' 100 "$SCLANG" "$ROOT/tools/sc/score_beats.scd" \
  "$ROOT/audio/supercollider/28_score.scd" "$port" "$BEATS" "$LEAD" \
  </dev/null 2>&1 | grep -E "^(SEND|SENT)|ERROR"
wait $godot_pid
code=$?
grep -E "^(PORT|FRAMES|BEATS|TAGS|LATENCY|HEADROOM|ARRIVAL|CHORDS|RESULT)|ERROR|SCRIPT ERROR" "$LOG"
rm -f "$LOG"
exit $code
