# 0028. A generative score: a mapping layer in Godot, fixed `/music/*` addresses, Markov harmony with constraint-filtered melody in sclang, and time-tagged beats received by a scene node

Status: accepted, 2026-12-04 (Lesson 28).

## Context

Lesson 28 adds music that follows the state of play. Its engineering topics are a game-state mapping layer and `Pdef` / `Pbind` control from OSC; its mathematics Markov chains and constraint rules. Constraints and measured facts:

- Decision 0003 reserves UDP port 9000 for SuperCollider → Godot and names `/music/beat bar beat` and `/music/section name` as examples. Until this lesson nothing in Godot listened (decision 0005, consequences); Lesson 04 exercise E5 asked for a receiver.
- The scene sends about 11 000 bytes of OSC per second to sclang already (Lessons 04–27; measured with `tools/score.sh`). Its values change every tick; most are sound-effect controls.
- The balance margin of Lesson 13, standing still on the valley after a walk, lies outside the static support polygon in 26 of 35 measured pauses (margins −0.234 to +0.075 m); while walking it is outside in 93 % of the ticks (Lesson 13).
- A 25 cm step down leaves the player in the air for 0.18 s (Lesson 02). The scene drops the player onto the terrain: the score's inputs read 0 on the first tick and "air" for 27 ticks.
- The terrain's ripples (1.4 m, wavelengths 23 and 17 m) move the feet's altitude by more than a meter along a walk; on circles around the mound near 7 m, the plain level of the altitude changes 46 times in five laps.
- sclang's `NetAddr.sendBundle(time, ...)` inside a routine stamps the bundle with the routine's logical time plus `time`. Measured: tag spacing equal to 60/tempo to the resolution of a float64 Unix time near 1.8 × 10⁹ s (0.24 µs), apart from one clock step every 20 s, when sclang re-estimates the offset between its steady clock and the system clock. A step is the change of that offset since the last estimate: the drift between the two clocks, plus any adjustment the operating system made to the system clock. Measured from −4675 to +138 µs (most within ±0.2 ms); the size has no fixed bound.
- Frame polling of a socket adds a delay with a spread of one frame: measured latency jitter 4.8–6.0 ms at 60 frames per second, 9.7–10.7 ms at 30.
- Events at the same beat on a `TempoClock` run in an order the clock does not promise. Measured: without an offset, 1 lead downbeat (of 33 or 34 per run) read another bar's chord when the harmony was started after the lead.

## Decision

1. **The mapping layer lives in Godot.** `ScoreMapper` reduces the game's state to five controls and one traversal state, filters them (one-pole filters with separate rise and fall time constants; `HysteresisLevels` with a dead band and a least time between changes for register and mode; a 0.3 s hold for the traversal state), and sends them. Every number sits in `ScoreMapping` (`data/music/score_mapping.tres`). The score in sclang receives musical controls, not game state.
2. **Fixed addresses**, Godot → sclang (port 57120, through the `Osc` autoload):

| Address | Types | Arguments | When |
|---|---|---|---|
| `/music/controls` | `fffiii` | intensity 0..1, density 0..1, tension 0..1, register −1/0/1 (low, mid, high), mode 0/1/2 (aeolian, dorian, ionian), traversal 0–5 (walk, crouch, crawl, scramble, climb, air) | 10 times per second, from the first tick with ground under the player |
| `/music/traversal` | `s` | `walk`, `crouch`, `crawl`, `scramble`, `climb` or `air` | at the start and on each accepted change |

   sclang → Godot (port 9000), one bundle per beat, time-tagged with the moment the beat sounds (logical time + `s.latency`):

| Address | Types | Arguments | When |
|---|---|---|---|
| `/music/beat` | `iiiff` | bar (from 0), beat in the bar (0 = downbeat), beats per bar, tempo (beats per minute), lead (s) | every beat |
| `/music/bar` | `iss` | bar, chord (Roman numeral), mode name | in the downbeat's bundle |

   `/music/section` of decision 0003 stays an example (Lesson 28 exercise E1).
3. **Tension needs a deliberate lean.** The tension target is danger (from the margin) × lean (Lesson 14's sideways weight shift) × stillness, and 1 in the air. Without the lean factor the score would be tense in most pauses (the measured margins above).
4. **The receiver is a node in the scenes that want the music**, not an autoload. `OscReceiver` binds 127.0.0.1:9000 in `_ready()`, reads its socket once per frame, and dispatches by whole address to registered callables; on a taken port it warns and stays silent. `OscDecoder` is a static reader of OSC 1.0 messages and bundles (types i f s S b h d T F N I, nesting to depth 8), returning error texts instead of raising errors.
5. **The game follows the beat at its time tag.** `BeatFollower` holds each beat until its tag and pulses then; a beat read after its tag counts as late and pulses at once. It reports latency L = arrival − (tag − lead), headroom tag − arrival, and jitter (standard deviation of L) over the last 64 beats. Both programs read the same system clock; the offset between machines is not estimated (exercise E5).
6. **Harmony from a Markov chain over six chords** whose transition matrix is (1 − t) calm + t tense, stepped once per bar. **The lead** draws scale steps from a second chain and redraws until the note keeps the rules R1 (range), R2 (leap ≤ 7 semitones), R3 (chord tone on the downbeat; on every note in the climb, scramble and crawl leads), R4 (no parallel fifths or octaves against the bass); after 12 draws it takes the nearest scale note that keeps them. When none does, R4 gives way first, then R2; R1 and R3 always hold. The pad's voicing minimizes the total semitone motion (R5: at most 5 semitones per voice while the register stays, checked).
7. **Patterns read `Pdefn`s** that the `OSCdef`s write; the traversal state swaps the source of `Pdef(\scoreLead)` at the next bar line (`quant` 4). The harmony plays with `Quant(4, 0, 0.05)`: it is evaluated 0.05 beats before each bar line, so the bass and the lead read the bar's chord. All three start from `clock.schedAbs(1, ...)` on a new clock.
8. **Tools without the real-time server.** `tools/score_patterns.sh` checks the chains, the events, the rules and the order of events in sclang batch mode; `tools/score_roundtrip.sh` runs the beat routine against a Godot receiver; `tools/score_nrt.sh` renders six scenarios offline.

## Consequences

- No script, shader or scene of Lessons 00–27 changes in behavior. `test_27_wind_scene.gd` hands its `run/main_scene` check to `test_28_score_scene.gd`; Lesson 27's README says so. Decision 0003's list of message classes names the fixed `/music/*` addresses; decision 0005's consequences note the receiver.
- Port 9000 is bound by every run of the Lesson 28 scene, `tools/check.sh` included. A second copy of the game warns and runs without the return channel; tests and tools move their receivers to free ports with `listen()`.
- The beat pulse lags its tag by up to one frame (it is drawn in the first frame after the tag), and the brightness is computed from the tag, not from the frame.
- The mapper costs about 40 µs per physics tick (largest about 150 µs); the stream's `nearest_water()`, about 100 µs per call, runs ten times per second.
- On the valley, register changes on five laps around the mound fall from 46 (plain thresholds) to 24 (filter), 12 (band and dwell without the filter) and 9 (filter, band and dwell); the dwell removed none there.
- Rare rule relaxations remain: 4 relaxed notes (R4 broken) in 6629 lead notes over 400 bars of walk, climb and crawl, each in the bar of a register change or the next.
- The harmony samples its controls once per bar (3.2 s at 75 beats per minute): a lean or a sprint shorter than a bar may leave no trace in the chords.
- Free keys left: as after decision 0027. Lesson 28 adds no input action. (Lesson 29 took F11 and keypad Enter, decision 0029; Lesson 30 took keypad +, decision 0030.)
