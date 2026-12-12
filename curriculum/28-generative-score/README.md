# Lesson 28. Generative score

Lesson scene: `game/scenes/lessons/28_generative_score.tscn`. Open it and press **Cmd+R** (Run Current Scene; F6 on Windows and Linux). **Cmd+B** (Run Project; F5 on Windows and Linux) runs the newest lesson's scene instead (`run/main_scene`). The scenes of Lessons 00–27 are unchanged.

Complete Lesson 04 exercise E5 before reading this lesson; it contains one solution. (`OscDecoder` reads OSC packets, the inverse of `OscEncoder`, and `OscReceiver` binds UDP port 9000 and calls a function per received address. The round-trip measurement of E5, Godot → sclang → Godot over 1000 echoes, is not part of this lesson and stays open.)

## 1. Orientation

Since Lesson 04 the game has told SuperCollider what happens: footsteps, balance, water, wind. Everything heard so far is a sound effect, an answer to an event or to a value at the listener. This lesson adds music: a score that SuperCollider composes while the game runs, steered by what the player does, and a channel back from SuperCollider so that the game knows where the music is. It asks six questions:

1. What should the music know about the game? Many values change every tick, a few change the state of play. How are dozens of numbers reduced to a handful of musical controls? (the mapping layer; P3, P4)
2. How does a control avoid flickering when its input wobbles around a threshold? (one-pole smoothing, hysteresis, a least time between changes; P3, P5)
3. How can a program choose chords that are neither fixed nor random? (Markov chains, stationary distributions, mixing; P1, P2)
4. How does a melody obey rules that a chain cannot know? (constraint rules, rejection sampling, an order in which rules give way; P6, P7)
5. How do OSC messages reach patterns that are already playing? (`Pdefn`, `Pdef`, quantization, the order of events at one time; P10, P11)
6. How does the game learn when a beat sounds, given that a message arrives before the sound and is read up to a frame late? (time tags, latency, jitter, two clocks; P8, P9)

The method: `ScoreMapper` reads seven nodes of the scene every physics tick (player, climb, posture, balance, day cycle, wind, stream), reduces them to five controls (intensity, density, tension, register, mode) and one traversal state (walk, crouch, crawl, scramble, climb, air), filters each so that it changes at a musical pace, and sends `/music/controls` ten times per second and `/music/traversal` on each change. `audio/supercollider/28_score.scd` writes the controls into `Pdefn`s. Three patterns read them: the harmony steps a Markov chain over six chords once per bar, with a transition matrix that moves from a calm matrix to a tense one as tension rises; the bass plays the bar's root; the lead draws scale steps from a second chain and redraws until the note keeps four voice-leading rules (R1–R4); the pad's voicing keeps a fifth (R5). The traversal state swaps the lead's pattern at the next bar line. A beat routine sends every beat back to Godot as a time-tagged bundle. `OscReceiver` reads port 9000, `BeatFollower` holds each beat until its time tag and pulses a disc on the HUD at the moment the beat sounds, and measures latency and jitter.

Goal served (`plan.md`): "music and audio that is primarily diagetic and interactive/generative", and "I will create music too but would love the music to be partly generative, ... so that the player's movements and environment influence the audio as well as the composition."

Files:

| File | Role |
|---|---|
| `game/src/audio/osc_decoder.gd` | `OscDecoder` (static): `decode()` reads a message or a bundle (nested to `MAX_DEPTH` 8) into `Message`s with address, type tags, arguments and the bundle's time tag; types i f s S b h d T F N I; errors as text. `tag_to_unix()`. |
| `game/src/audio/osc_receiver.gd` | `OscReceiver` (Node): binds `bind_address:port` (127.0.0.1:9000), `poll()` once per frame, `register(address, callable)`, the signal `message_received`, counters; `listen()` moves it to another port. |
| `game/src/music/score_mapping.gd`, `game/data/music/score_mapping.tres` | `ScoreMapping` (Resource): every number of the mapping layer (section 3.3). |
| `game/src/music/hysteresis_levels.gd` | `HysteresisLevels`: levels of a value with a dead band around each threshold and a least time (dwell) between changes; one level per change. |
| `game/src/music/score_mapper.gd` | `ScoreMapper` (Node): inputs, targets, filters, levels, traversal state with a hold; `/music/controls`, `/music/traversal`; `describe()`. |
| `game/src/music/beat_follower.gd` | `BeatFollower` (Node): `/music/beat` and `/music/bar` from an `OscReceiver`; pulses at the time tag; latency, headroom, jitter, late beats. |
| `game/src/music/beat_pulse.gd` | `BeatPulse` (Control): a ring and a disc that flashes with `BeatFollower.pulse_value()`. |
| `audio/supercollider/28_score.scd` | The score: block 1 data and functions (chains, voicing, rules), block 2 SynthDefs, block 3 patterns and the beat routine, block 4 responders and start (needs the server), block 5 report, block 6 stop. |
| `game/src/lessons/generative_score.gd` | Scene root. Extends `wind.gd` (Lesson 27); writes `HUD/ScoreLabel` and places `HUD/BeatPulse`. No key. |
| `game/scenes/lessons/28_generative_score.tscn` | The Lesson 27 scene with `Score`, `MusicIn`, `Beat`, `HUD/ScoreLabel`, `HUD/BeatPulse`. |
| `game/project.godot` | `run/main_scene`. No input action. |
| `tools/score.sh`, `tools/godot/score.gd` | Measurements in the scene: start, terrain heights, pauses and leans, register changes on the mound, cost, rate (O1–O3, O6, T1–T3). Headless, about 30 s. |
| `tools/score_patterns.sh`, `tools/sc/score_patterns.scd` | The chains, the patterns' events, the rules, the density, `Pdefn` and `Pdef` control, the order of events on a clock (O5, O7, O9, O10). sclang, no server, about 20 s. |
| `tools/score_roundtrip.sh`, `tools/godot/beat_listen.gd`, `tools/sc/score_beats.scd` | sclang's beat routine against an `OscReceiver` and a `BeatFollower`: tag spacing, latency, jitter, headroom (O4, T4). No server, about 40 s for 64 beats. |
| `tools/score_nrt.sh`, `tools/sc/score_nrt.scd` | Offline render of six scenarios: notes, peak and RMS (O8). |
| `game/tests/test_28_osc_decoder.gd`, `test_28_score_mapper.gd`, `test_28_beat_follower.gd`, `test_28_score_scene.gd` | Tests (section 3.8). |
| `docs/decisions/0028-generative-score.md` | Why a receiver node and not an autoload, why fixed `/music/*` addresses, why the mapping layer lives in Godot, why a chain with rules, why time-tagged beats. |

Controls, in the running game: none new. Every key of the Lesson 27 scene still works. No standard gamepad button is free.

The HUD label `ScoreLabel` sits below Lesson 27's `WindLabel` and is shown with it (F7 swaps the labels with the other lessons' labels). To make room, `StreamLabel` and `PlantLabel` keep their key lines while `ScoreLabel` is shown; Lessons 25 and 26 show them in full in their own scenes. The first line: the traversal state, intensity, density, tension, register, mode, and, when smoothing or hysteresis is off, which of the two is on (T1, T2). The second: the inputs (speed, altitude and filtered altitude, balance margin, lean, sun elevation, |w| at the player, distance to the water) and the number of `/music/controls` sent. The third: the return channel (its port, or why it could not bind), then the last beat: bar, beat, tempo, chord and mode, latency median, jitter, smallest headroom, late beats. The disc to the right of the label flashes on each beat: full on the downbeat, at 0.55 on the other three. While Lesson 24's `WaterLabel` is shown (Space), `ScoreLabel` keeps its first line only.

Reading:

- Lejaren A. Hiller, Leonard M. Isaacson, *Experimental Music: Composition with an Electronic Computer*, McGraw-Hill, 1959: the Illiac Suite, with counterpoint rules applied to random choices and Markov chains of intervals.
- Charles Ames, "The Markov Process as a Compositional Model: A Survey and Tutorial", *Leonardo* 22(2), 1989, 175–187.
- J. R. Norris, *Markov Chains*, Cambridge University Press, 1997: chapter 1 (stationary distributions, convergence, expected return times).
- Charles M. Grinstead, J. Laurie Snell, *Introduction to Probability*, 2nd edition, American Mathematical Society, 1997: chapter 11 (Markov chains), with worked examples and fewer prerequisites than Norris.
- Johann Joseph Fux, *The Study of Counterpoint* (from *Gradus ad Parnassum*, 1725), translated and edited by Alfred Mann, W. W. Norton, 1965: the rules against parallel fifths and octaves, stepwise motion, a leap followed by a step back.
- Dmitri Tymoczko, *A Geometry of Music*, Oxford University Press, 2011: voice leading as a distance between chords; efficient voice leading.
- Karen Collins, *Game Sound*, MIT Press, 2008: chapter 8 (dynamic and adaptive audio): music that follows the state of play.
- Winifred Phillips, *A Composer's Guide to Game Music*, MIT Press, 2014: horizontal resequencing and vertical layering, the two ways game music follows play.
- Otto H. Schmitt, "A Thermionic Trigger", *Journal of Scientific Instruments* 15(1), 1938, 24–26: the trigger with two thresholds.
- SuperCollider help: "Pattern Guide 06g: Data Sharing", `Pdef`, `Pdefn`, `Pbind`, `Prout`, `TempoClock`, `Quant`, `NetAddr` (`sendBundle`).
- Godot documentation: class reference `PacketPeerUDP` (`bind()`, `get_packet()`, `get_available_packet_count()`).

Full entries: `docs/references.md`. This lesson has no geometry; there is no DDG reading.

Lesson 04 exercise E5 is solved here (decoder and receiver; the gate notice above). Lesson 04 E6 (address patterns) stays open: `OscReceiver` matches whole addresses. Lesson 13 E4 (a step that answers a push) stays open: the tension reads the margin as Lesson 13 measures it. Among earlier scripts and tests, `test_27_wind_scene.gd` alone changed in behavior: it hands its `run/main_scene` check to `test_28_score_scene.gd`, and Lesson 27's section 3.8 says so. Earlier texts changed where this lesson made them stale: decision 0003's list of message classes names the fixed `/music/*` addresses and decision 0028; `docs/architecture.md` no longer says that nothing listens on port 9000.

Earlier questions that point here: Lesson 04 R4 (a global receiver), Lesson 12 R4, Lesson 15 R4, Lesson 16 R3 (which body events suit a score, at which rate), Lesson 17 R5, Lesson 19 R4 (light and time of day as inputs), Lesson 23 R6, Lesson 24 R5, Lesson 25 R3, Lesson 26 R3, Lesson 27 R1 (which world values change slow enough to steer a phrase). Reread them before section 3.

## 2. Predict

Work these on paper before reading the code. The scene's values: the controls go out 10 times per second at 60 physics ticks per second. Intensity rises with time constant 1 s and falls with 4 s; density follows with 2 s; tension rises with 0.3 s and falls with 2.5 s; the altitude for the register is filtered with 3 s. Register thresholds 2 and 7 m with band 0.75 m and dwell 4 s; mode thresholds −4° and 8° of sun elevation with band 1.5° and dwell 4 s. A new traversal state counts after 0.3 s. The harmony has six chords (I, ii, iii, IV, V, vi), the tempo is 66 + 30 · intensity beats per minute, four beats to the bar.

- **P1. A three-chord chain.** Tonic T, subdominant S, dominant D. Each bar the next chord is drawn from the row of the current one: T → (T, S, D) with probabilities (0, 0.5, 0.5); S → (0.25, 0, 0.75); D → (1, 0, 0). (a) Write the matrix P. Starting on T, what is the distribution after one bar, after two? (b) A stationary distribution π satisfies π P = π and sums to 1. Solve for π by hand. (c) Kac's formula: the mean number of bars between two visits of a state i is 1 / π_i. How many bars on average between two tonics? (d) The eigenvalues of P are 1 and a pair λ, λ̄. Use the trace (sum of eigenvalues) and the determinant (product) to find them. How fast does the distribution after n bars approach π, and why does it overshoot and come back?
- **P2. The score's chain.** The score's matrix is P(t) = (1 − t) C + t T for tension t, with C a calm matrix and T a tense one (both in `28_score.scd`). (a) Why is P(t) a transition matrix for every t in [0, 1]? (b) Is the stationary distribution of P(0.5) the average of those of C and T? Argue from π(t) P(t) = π(t). (c) The tense matrix sends more probability to V and vi and less back to I. What happens to the mean wait between tonics? (d) The error after n bars shrinks as |λ₂|ⁿ. With |λ₂| ≈ 0.3, how many bars until a change of tension is heard in the chord frequencies?
- **P3. A filter for controls.** y ← y + (x − y) a with a = 1 − e^(−Δt/τ) per tick. (a) After a step of x from 0 to 1, show that y(nΔt) = 1 − e^(−nΔt/τ). What fraction is reached at t = τ, and when is 90 % reached? (b) Why does the result not depend on the tick rate? Compare with a = Δt/τ after 1 s with τ = 1 s at 30 and 144 ticks per second. (c) Intensity uses τ = 1 s rising and 4 s falling. After a sprint ends, how long until the intensity is down to 10 % of its height? Why might music want a slower fall than rise?
- **P4. Tension from balance.** The target is danger × lean × stillness: danger = clamp((0.03 − margin) / 0.05, 0, 1), lean = clamp(|shift| / 0.05 m, 0, 1), stillness = clamp(1 − speed / 0.6 m/s, 0, 1); in the air the target is 1. (a) Lesson 13 measured the walking body outside its static support polygon in 93 % of the ticks. What would danger alone send while the player walks? (b) Standing still, the margin depends on where the walk left the feet. Without the lean factor, what would a pause sound like if the margin there is −0.07 m? (c) A full weight shift (0.10 m) to one side gives a margin of +0.025 m, to the other −0.156 m. What targets follow? (d) A 25 cm step down puts the player in the air for 0.18 s (Lesson 02). If the target read that state at once, how high would the tension rise through the 0.3 s rise time, and how long would the fall take to 10 %?
- **P5. Hysteresis.** Two levels meet at a threshold t₁. The level moves up when the value exceeds t₁ + h and down when it falls below t₁ − h. (a) The value is t₁ + A sin(ωt). For which A does the level never change? With h = 0, how many changes per period? (b) The terrain's ripples have wavelengths 23 m and 17 m and amplitude 1.4 m. Walking at 1.5 m/s, what period does a 23 m ripple have, and how much of it passes the 3 s filter (|H| = 1 / √(1 + (ωτ)²))? Is h = 0.75 m enough on its own? (c) What does the dwell (4 s) bound that the band does not? (d) Why does `HysteresisLevels` move one level per change even when the value jumps past two thresholds?
- **P6. Density as rhythm.** Each beat of the walk lead gets 0, 1, 2 or 4 notes with weights 0.5(1 − d), 0.5, d, 0.6d² (no rest on the downbeat). (a) Write the expected number of notes E(d) on a downbeat and on another beat. (b) Evaluate the mean per beat over a bar at d = 0, 0.5, 1. (c) Why keep the downbeat free of rests?
- **P7. Proposals and rules.** The lead draws a step from its chain, makes a note, and redraws while a rule is broken, at most 12 times; then it takes the nearest scale note that keeps the rules. (a) Show that the accepted note is distributed as the chain's row restricted to the allowed notes and renormalized. (b) If one proposal in five passes, how often does the loop fall back after 12 tries? One in two? (c) R1 (range) and R3 (chord tone on the downbeat) always hold. When no note keeps all rules, R4 (parallel fifths and octaves) gives way first, then R2 (leaps over a fifth). Why this order? (d) When can no note keep all rules?
- **P8. Bytes.** (a) Count the bytes of `/music/controls` with tags `fffiii`. (b) A beat bundle holds `/music/beat` with `iiiff` (bar, beat, beats per bar, tempo, lead), and on downbeats also `/music/bar` with `iss` (bar, chord name of at most 3 letters, mode name of 6 or 7 letters). Count the bundle on a downbeat and on another beat (`#bundle` + 0, an 8-byte time tag, a 4-byte size before each element). (c) Bytes per second of each stream at 96 beats per minute?
- **P9. Two clocks.** sclang stamps a beat with tag = s + lead, s the routine's logical time of the beat, lead = 0.2 s. The packet leaves at about s and is read by the game at a, the first frame after it arrives. (a) Define the latency L = a − (tag − lead) and the headroom tag − a. Which one decides whether the pulse can be shown on time? (b) Both programs read the system clock: Godot through `Time.get_unix_time_from_system()`, sclang when it converts logical time to an OSC time tag. What would a constant offset between two machines' clocks do to L and to the headroom? (c) The game reads packets once per frame. If arrival times have uniform density over a frame of length T, what mean and standard deviation does polling add to L? Evaluate for 60 and 30 frames per second. (d) What happens when lead < L?
- **P10. Patterns that listen.** `Pbind(\amp, Pdefn(\scoreIntensity), ...)` and `Pdefn(\scoreIntensity, 0.7)` from an `OSCdef`. (a) When does a playing pattern see the new value? (b) `Pdef(\scoreLead).quant = 4`. When does a new source take over? (c) At a bar line the harmony steps the chain, and the bass and the lead read the chord. All three are scheduled at the same beat on one clock. What decides which runs first, and what goes wrong if the lead runs first? (d) The harmony starts with `Quant(4, 0, 0.05)`: it is scheduled 0.05 beats early, and its sounds are delayed by the same amount. How many milliseconds is that at 96 beats per minute, and why does it fix (c)?
- **P11. Tempo and tags.** (a) What are the beat periods at intensity 0.3 and 1? (b) The beat routine waits one beat between bundles and stamps each with its logical time plus lead. How far apart are two tags, and how much does it matter when the routine's thread wakes late? (c) The tempo changes at a bar line. What happens to the spacing of the two tags around it?

## 3. Read

### 3.1 Decoding: `osc_decoder.gd`

Read the header: the files it relates, the layouts of a message and a bundle, the types, and the Q/A on why `decode()` returns an error text instead of calling `push_error()`. `decode()` hands the packet to `_read_element()`, which checks the size (a multiple of 4) and tells a message from a bundle by its first byte (read the Q/A). `_read_message()` reads the address, the type tag string (read the Q/A on messages without one) and one block per tag with a `StreamPeerBuffer` set to big-endian; each read first checks that the bytes are there (`_has()`). `_read_bundle()` reads the time tag and the elements, each preceded by its size, and calls `_read_element()` for each with depth + 1; deeper than `MAX_DEPTH` is refused. `tag_to_unix()` has the Q/A on the special tag 1, "immediately". `_read_string()` has the Q/A on the one-element Array used as a position that the function can move.

Compare `_read_message()` with Lesson 04's `OscEncoder.encode_message()` line by line: each write there has its read here.

### 3.2 Receiving: `osc_receiver.gd`

Read the header and its two Q/A: why a node in the lesson scene and not an autoload like Lesson 04's `Osc` sender (Lesson 04 R4), and when packets are read (once per frame, so the recorded arrival is the poll time; O4). `listen()` binds and, on failure, keeps the node silent with a reason in `last_error` (read the Q/A on a warning against an error). `poll()` reads every waiting packet, stamps it with both clocks, decodes it, counts malformed packets, and dispatches each message. `dispatch()` calls the handlers registered for the message's address, counts messages that nobody registered, and emits `message_received`.

### 3.3 The mapping layer: `score_mapping.gd`, `score_mapper.gd`

`ScoreMapper`'s header lists the seven nodes it reads, the messages, and the order in a physics tick (after `BalanceMonitor`, priority −1). `_physics_process()` reads the inputs, waits for the first tick with ground under the player (read the Q/A; O1), updates the controls and sends at `send_rate_hz` through Lesson 04's `RateClock`. `read_inputs()` takes the speed from the change of position (read the Q/A on climbing) and looks for the water ten times per second (read the Q/A; O6). `classify()` names the traversal state from the controllers, climbing first. `update_controls()` advances the held traversal state (read the Q/A), computes the targets, filters them with `follow()` (read the Q/A on two time constants; P3) or copies them when `smoothing` is off, and runs the two `HysteresisLevels`.

The numbers, in `ScoreMapping` and `data/music/score_mapping.tres`, and where each comes from:

- Intensity: speed / `speed_full` + effort. `speed_full` = 3 m/s is about the walking speed at full stick: the WALK lines of `tools/score.sh` read 3.03–3.04, 2.42, 2.82–2.85 and 3.08–3.10 m/s after 1.5 s forward, left, back and right on the valley's slopes. The effort adds 0.05 crouched, 0.25 crawling, 0.45 scrambling, 0.5 climbing, 0.3 in the air: the slow traversals sound as busy as walking or more, though the body moves slower. Rise 1 s, fall 4 s (P3).
- Density: 0.3 + 0.4 · clamp(|w| / 8 m/s) + 0.3 · e^(−d/6 m). 8 m/s is Lesson 27's reference speed. The water term falls to 1/e at 6 m from the nearest wet point: near the stream the lead gets busier, as water is busy. Time constant 2 s both ways.
- Tension: danger × lean × stillness, 1 in the air (P4; read the two Q/A at `tension_target()`). `safe_margin` 0.03 m is the margin of the unshifted stance at Lesson 14's spawn; `edge_margin` −0.02 m lies just outside the polygon; `lean_full` 0.05 m is half of Lesson 14's `side_range`; `still_speed` 0.6 m/s is a slow shuffle. Rise 0.3 s (danger is heard at once), fall 2.5 s.
- Register: the feet's altitude filtered with 3 s, thresholds 2 and 7 m, band 0.75 m, dwell 4 s. Over the 128 m square the terrain spans −5.10 to 13.26 m; 55 % of the area lies below 2 m (the valley and the stream's banks), 35 % between 2 and 7 m (the slopes), 10 % above 7 m (the mound's top). The band and the filter against the ripples: P5, O3.
- Mode: the sun's elevation (Lesson 19), thresholds −4° and 8°, band 1.5°, dwell 4 s. Below −4° (twilight) aeolian, between −4° and 8° (the low sun around sunrise and sunset) dorian, above 8° ionian. The sun stands still unless Lesson 19's time scale or scrub runs.
- Traversal: a new state counts after 0.3 s, longer than the 0.18 s in the air of a 25 cm step down (Lesson 02).

### 3.4 The messages

`/music/controls intensity density tension register mode traversal`, tags `fffiii`, 10 per second: three floats in [0, 1], the register −1/0/1, the mode 0/1/2 (aeolian, dorian, ionian), the traversal state 0–5. `controls_message()` builds the array. `/music/traversal name`, tag `s`, at the start and on each accepted change: the same state as a word, so that the lead can change on the event without comparing integers ten times per second. Both go through the `Osc` autoload to sclang's port 57120, as every message since Lesson 04. The beat messages travel the other way (section 3.7). Decision 0028 fixes the addresses and argument lists; decision 0003 reserves port 9000.

### 3.5 Hysteresis: `hysteresis_levels.gd`

Read the header: the diagram of the band around each threshold, the rules for up and down, and the Q/A on a band and a dwell together (P5). `plain_level()` counts the thresholds below a value. `reset()` starts at the plain level with no dwell to wait out. `update()` decides the target level, one step at most (read the Q/A; P5(d)), and changes after the dwell has passed. The tests check each rule (section 3.8).

### 3.6 The score: `28_score.scd`, blocks 1–3

The header lists the messages in both directions, the tools, which blocks need a server, and the rules R1–R5:

- R1 range: the lead note lies in the lead window of the bar's register.
- R2 leap: at most 7 semitones from the previous note.
- R3 downbeat: the first note of a bar is a chord tone (in the climb, scramble and crawl leads, every note).
- R4 parallels: no parallel perfect fifths or octaves against the bass.
- R5 pad: while the register stays, no pad voice moves more than 5 semitones.

Block 1 builds `~score`, an Event whose functions take `self` (read the Q/A on an Event against a class). The data: the root (D, MIDI 62), three modes as scale steps, six chord names, the calm and tense matrices (read the comment above each: what the calm one favors, how the tense one avoids the tonic), the pad, lead and bass windows per register. The functions:

- `matrixAt()` blends the two matrices (read the Q/A; P2(a)); `stationaryOf()` finds π by power iteration (read the Q/A; P2(d)); `pickIndex()` draws an index from a row of weights.
- `chordStep()` draws the next chord; `scaleMidi()`, `scaleIndexOf()`, `chordTones()` map scale steps to MIDI notes in the bar's mode.
- `voicingFor()` chooses the pad's three notes: of all voicings of the chord in the register's window with a span of at most an octave, the one closest to the previous voicing in total semitone motion (read the Q/A; R5 follows from it in practice, and the tool checks it).
- `bassFor()` and `tempoFor()`.
- `stepRow()` is the lead's chain: steps of −4 to +4 scale steps, steps common, leaps rare, a leap of a fourth or more followed more often by a move back of a second or a third (read the Q/A on a formula against a table).
- `isParallel()` and `ruleBroken()` test R1–R4 for a candidate note, with a list of rules to skip.
- `leadNote()` is P7: proposals from the chain, then the fallback and the order in which rules give way (read the two Q/A; O9).
- `subdivisionFor()` is P6. `newState()` and `advanceBar()` hold and advance the harmony's state at each bar line.

Block 2 defines three SynthDefs: `\scorePad` (two detuned saws through a resonant low-pass filter), `\scoreLead` (a sine with its octave and a delayed vibrato), `\scoreBass`. Block 3 sets the five `Pdefn`s, then `Pdef(\scoreHarmony)` (one event per bar; `advanceBar()` in a `Pfunc` steps the state, the event plays the voicing), `Pdef(\scoreBass)` (the root on beats 1 and 3) and `melodyLead()`, which builds a lead `Pbind`: a `Prout` yields duration, rest flag and downbeat flag per note (read the Q/A on how it knows where the bar starts), and a `Pfunc` chooses the note with `leadNote()`. `leadFor()` gives each traversal state its lead: walk follows the density; crouch the same, softer; climb and scramble eighths of chord tones; crawl half notes in the low window; air rests. `setLead()` swaps the source of `Pdef(\scoreLead)`, which waits for the next bar line (`quant` 4).

### 3.7 The beat clock: `startBeats()`, `beat_follower.gd`, `beat_pulse.gd`

`startBeats()` in block 3 plays a routine on the score's clock: on every beat it sends one bundle, `/music/beat` and on downbeats `/music/bar`, with `sendBundle(lead, ...)`. Read the Q/A: the time is added to the routine's logical time, so the tag is the moment the beat sounds, not the moment the thread woke (P11(b)). Block 4 starts it with `s.latency` as the lead and starts the patterns from `clock.schedAbs(1, ...)` (read the Q/A on the harmony's 0.05 beats; P10(d)).

`BeatFollower`'s header has the diagram of the three times (logical time, arrival, tag) and the definitions of latency, headroom and jitter (P9). `on_beat()` reads the arguments, records latency and headroom, and either holds the pulse until its tag or, if the beat is already late, shows it at once (read the two Q/A). `release()` shows the held pulses whose time has come; `pulse_value()` decays the last pulse as e^(−t/0.12 s). `latency_quantile()`, `latency_median()` and `latency_jitter()` read the last `window` beats. `BeatPulse` redraws every frame from `pulse_value()`.

### 3.8 The root, the scene, the tests, the tools

`src/lessons/generative_score.gd` extends Lesson 27's root, cuts `StreamLabel` and `PlantLabel` to their key lines (read the Q/A), stacks `PlantLabel`, `WindLabel` and `ScoreLabel`, and writes the score's lines and the return channel's. The scene is the Lesson 27 scene with the root renamed `GenerativeScoreLesson` and its script replaced; the nodes `Score`, `MusicIn` and `Beat` after `WindAudio`; `HUD/ScoreLabel` and `HUD/BeatPulse`. The player stands where Lesson 25 put him.

`test_28_osc_decoder.gd` checks: a 40-byte `/music/beat` written out byte by byte; round trips through `OscEncoder` (strings of 0–8 characters for the padding) and `OscBundle` (time tag to within 1 µs); h d b T F N I written by hand; the tag 1 and a message outside a bundle give 0, a bundle in a bundle gives its own tag; nine broken messages refused, a bundle with a broken second element keeps the first message; 8 nested bundles read, 9 refused; `OscReceiver` on a local port with a handler, the signal, the counters, and a second receiver on a held port.

`test_28_score_mapper.gd` checks: `follow()` reaches 1 − 1/e at τ at 30, 60 and 144 ticks per second, 90 % after τ ln 10, falls to 1/e after 4 s and to 10 % after 4 ln 10 s; `HysteresisLevels`' plain levels, band, dwell and one level per change; a wobble of ±0.7 m around a threshold with h = 0.75 m changes nothing in 60 s, ±0.8 m changes at most once per dwell, without band or dwell it changes twice per period; the targets of the default mapping; the traversal hold (11 ticks in the air ignored, a climb accepted after 19 ticks) and the `/music/traversal` packets on the wire; `/music/controls` with tags `fffiii` in 48 bytes.

`test_28_beat_follower.gd` checks `BeatFollower` with messages built by hand at chosen times: `latency_of()`; a beat ahead of its tag waits and pulses at its tag; downbeat and offbeat strengths; the decay; a late beat and a beat tagged "immediately"; median, largest and jitter of known latencies; the window; `/music/bar`.

`test_28_score_scene.gd` runs the scene with the `Osc` autoload pointed at a local socket: the wiring; nothing sent while the player falls onto the terrain, then `/music/traversal walk` once and the levels of the spawn; `/music/controls` at 10 per second with the mapper's values; `MusicIn` moved to a free port, a beat bundle sent over UDP that waits and pulses at its tag, chord and mode on the HUD; the water distance once the stream exists; the HUD; the input map with the bindings of Lessons 15–27; no score in the Lesson 27 scene. (It checked `run/main_scene` until Lesson 29 moved that check to `test_29_mix_scene.gd`.)

`tools/score.sh` prints O1–O3, O6 and the T1–T3 counts. `tools/score_patterns.sh [bars] [seed]` prints O5, O7, O9 and O10. `tools/score_roundtrip.sh [beats] [max fps] [lead]` prints O4 and T4. `tools/score_nrt.sh [output] [bars] [seed]` renders O8. None boots the real-time server.

## 4. Run and observe

Open `scenes/lessons/28_generative_score.tscn` and press Cmd+R. The player drops onto the stream's south bank, as in Lessons 25–27. The score itself runs in sclang (O8); without it, `ScoreLabel` shows the controls and "no /music/beat yet".

- **O1. The start.** Watch the second line of `ScoreLabel` and the count of `/music/controls` sent in the first second. When does the count start, and what are the register and the mode? Run `tools/score.sh` and read the START line. Compare with the Q/A in `_physics_process()`.
- **O2. Pauses and leans.** Walk a few steps in each direction and stop. Read the margin on the second line and the tension on the first after each stop. Then hold the right trigger (or `shift_weight_right`), then the left. Read the PAUSE and LEAN lines of `tools/score.sh`. How many pauses stand outside the polygon, and what would the tension be without the lean factor (P4(b))?
- **O3. Around the mound.** Walk a circle around the mound at the height where the slope flattens (about 7 m, 23 m from its center). Watch the register on the first line and the filtered altitude on the second. Read the CONTOUR lines of `tools/score.sh`: on five circles near the 7 m contour, how many register changes does each variant make (no filter or band, the filter only, filter with band and dwell)? Which of the two, filter or band, removes more changes here?
- **O4. The return channel.** Close the game and run `tools/score_roundtrip.sh 64 0`, then `64 60` and `64 30` (max frames per second 0 = uncapped). Read the FRAMES, TAGS, LATENCY, HEADROOM and ARRIVAL lines. How does the latency's median and jitter change with the frame rate? Compare with P9(c). How close are the tags to 60/tempo apart, and how far apart are the clock steps (P11(b))?
- **O5. The chord chain.** Run `tools/score_patterns.sh` and read the STATIONARY, EMPIRICAL and RETURN lines. Compare π at tension 0, 0.5 and 1 with P2(b), the convergence with P2(d), and the mean bars between tonics with 1 / π_I (P1(c), P2(c)).
- **O6. Cost.** Read the COST and RATE lines of `tools/score.sh`. What does the mapper cost per tick, and what does one call of the stream's `nearest_water()` cost? What share of all OSC the scene sends is the score's?
- **O7. A lead per traversal.** Read the STREAM, RULES and DENSITY lines of `tools/score_patterns.sh`: notes per beat and the size of the steps for walk, climb, crawl, crouch and air; notes per beat against the density at five densities (P6).
- **O8. Hearing it.** Boot the server yourself (`s.boot`), run blocks 1–4 of `28_score.scd`, then start the game. The third line of `ScoreLabel` shows the beats; the disc flashes. Walk, stop, lean with the triggers, climb the boulders (key 0), crawl (F3), walk to the stream and up the mound; use block 5 to read the controls and the rule outcomes. What changes first after each action: tempo, density, chords, register, the lead's pattern? Then, without a server, run `tools/score_nrt.sh` and read the six SCENARIO lines: notes, peak and RMS per scenario. Listen to the file it writes.
- **O9. Rules that give way.** In the RULES lines, find the notes chosen by fallback, relaxed and forced, and the R4 violations. Why does the climb lead fall back more often than the walk lead (P7(b))? When do relaxed notes occur (read the Q/A in `leadNote()`)?
- **O10. Order at a bar line.** Read the ORDER lines: the patterns played as rests on a fast clock, with and without the harmony's timingOffset, the harmony started before or after the other two. How many lead downbeats read another bar's chord in each case (P10(c))? Run the tool a second time. Does the count repeat?

## 5. Tweak

Restore each change after the observation. `ScoreMapper` reads `score_mapping.tres` every tick: select the `Score` node and change its exports, or open the file in the Inspector, while the game runs (Remote tab) or before pressing Cmd+R. No scene but the Lesson 28 scene reads these files. The changes in `28_score.scd` take effect when the block is run again.

- **T1. Without smoothing.** Select `Score` and turn **Smoothing** off. Walk, stop, lean. What do intensity and tension do now? Walk around the mound as in O3: how many register changes would the band and dwell leave on the five circles without the altitude filter (the TWEAK line, "no filter, band + dwell")?
- **T2. Without hysteresis.** Turn **Hysteresis** off (band 0, dwell 0, traversal hold 0). Walk around the mound and step down from a rock. How many register changes on the five circles ("filter only")? What does `/music/traversal` do on a step down?
- **T3. The band.** In `score_mapping.tres`, set **Register Band** to 0, then 1.5. Read the TWEAK line ("filter + dwell, band 0", "filter + band 1.5 m + dwell"). With band 1.5 m, at which filtered altitudes does the high register begin and end? Is it still reachable on the mound?
- **T4. No lead time.** Run `tools/score_roundtrip.sh 32 60 0`, then `32 60 0.01` (lead 0 s and 10 ms). How many beats are late? Predict the result from O4's latency at 60 frames per second. What would the HUD's disc do in the game?
- **T5. A slower stream.** Set **Send Rate Hz** on `Score` to 2. Which parts of the music respond later, and by how much? Which do not change at all (the harmony reads its controls once per bar)?
- **T6. A faster tension.** Set **Tension Fall** to 0.3. Lean left and release the trigger. How long does the tension take to fall to 10 % now (P3(c))? How does the harmony respond, given that it reads the tension once per bar?

## 6. Exercises

- **E1 ★ A section message.** Decision 0003 named `/music/section` as an example. In `28_score.scd`, send `/music/section name` when the harmony returns to the tonic after at least 8 bars away from it, and name the section by the mode. Register a handler on `MusicIn` and show the section on the HUD. How often does it fire at tension 0 and at tension 1 (compare with P2(c))?
- **E2 ★ Uphill and downhill.** Intensity reads the speed. Add the vertical speed (filtered) as a second input so that climbing up a slope sounds busier than walking down it, without changing the walk on flat ground. Which weight makes the difference audible but keeps intensity below 1 at a run uphill?
- **E3 ★★ A receiver thread.** `OscReceiver` reads its socket once per frame, and O4 measured what that adds. Read the socket on a `Thread` that blocks on `PacketPeerUDP.wait()`, stamp the arrival there, and hand the messages to the main thread with a `Mutex`-guarded queue. Measure the latency median and jitter at 60 and 30 frames per second with `tools/score_roundtrip.sh` and compare. What must happen in `_exit_tree()`?
- **E4 ★★ Two bars of memory.** Replace the harmony's chain with a second-order chain: the next chord depends on the last two. Build its 36 rows from the first-order matrix and a rule of your choice (for example, after IV–V the tonic is likelier). Compute the stationary distribution of chord pairs and the mean return time to I, and compare with O5. Extend `score_patterns.scd`.
- **E5 ★★ Clocks on two machines.** On two machines the system clocks differ by an unknown offset θ. Add `/music/ping t1` from Godot, answered by sclang with `/music/pong t1 t2 t3` (its receive and send times), and estimate θ and the round-trip delay as NTP does (RFC 5905, section 8). Subtract θ in `BeatFollower`. Test on one machine with an artificial offset added to sclang's tags.
- **E6 ★★ Cadences.** Phrases end on the tonic. Make the harmony end every eighth bar on I and the seventh on V, through rules on the chain (reject and redraw, as the lead does) rather than by changing the matrices. How do π and the return time change? How often must the chain redraw?
- **E7 ★★★ Steps on the beat.** Lesson 05's gait clock decides when the feet strike. When the player walks at a pace near the tempo, adjust the gait frequency by a few percent so that heel strikes fall on beats, using `BeatFollower`'s tags as the target. Do not change Lesson 05's classes; add a node. Measure the offset between strikes and beats before and after, and decide when the adjustment must let go.
- **E8 ★★★ A matrix from music.** Write down the chord sequence of twenty folk tunes or chorales in Roman numerals, count the transitions, and estimate a transition matrix with add-one smoothing. Compare its stationary distribution and |λ₂| with the calm matrix's. Use it as the calm matrix and listen.

## 7. Reflect

- **R1.** Lesson 29 builds buses, reverb zones and ducking. The score shares the band of frequencies with footsteps, water and wind. Which should duck the music, and should the music enter a reverb zone's send at all, given that it is not diegetic?
- **R2.** The mapping layer lives in Godot, and the musical decisions live in sclang. Where would you put a rule like "no new chord while the player is in the air"? What does each side know that the other does not?
- **R3.** The beat now reaches the game. Which game events could wait for the next beat or bar (a hold taken, a top-out, a plant's sway), and which must never wait? How much delay is acceptable before an action feels unresponsive?
- **R4.** With music driving the game (R3, E7) and the game driving the music, a loop forms. Could the loop run away (the music speeds the player, the player speeds the music)? Which filter of this lesson would break it, and where would you put it?
- **R5.** Lesson 30 swaps assets while the game runs. A composer edits `score_mapping.tres` or a block of `28_score.scd` while playing. Which of the two takes effect at once, which at the next bar, and what state is lost when a block is run again?
- **R6.** Lesson 15 R4 asked which climb values suit a rate and which suit events; Lesson 27 R1 asked which wind values change slow enough to steer a phrase. This lesson filtered every input with seconds-long time constants. Which input of the scene would you leave unfiltered, sent as an event, because its suddenness is the musical point?

## 8. Answers

<details><summary>P1</summary>

(a) Rows T, S, D: P = [[0, 0.5, 0.5], [0.25, 0, 0.75], [1, 0, 0]]. From T: after one bar (0, 0.5, 0.5); after two, (0, 0.5, 0.5) P = (0.5 · 0.25 + 0.5 · 1, 0, 0.5 · 0.75) = (0.625, 0, 0.375).

(b) π_S = 0.5 π_T (only T leads to S); π_D = 0.5 π_T + 0.75 π_S = 0.875 π_T; π_T (1 + 0.5 + 0.875) = 1. So π = (8, 4, 7) / 19 = (0.421, 0.211, 0.368).

(c) 19 / 8 = 2.375 bars between tonics.

(d) Trace 0, determinant 0.375. So λ + λ̄ = −1 and λ λ̄ = 0.375: λ² + λ + 0.375 = 0, λ = −0.5 ± 0.354 i, |λ| = √0.375 = 0.612. The distance to π shrinks as 0.612ⁿ; the complex pair turns the error by 145° per bar, so the distribution swings past π and back. Computed from T: Σ|π_n − π| = 0.842, 0.421, 0.204, 0.107, 0.095, 0.073, 0.037, 0.018 after 1–8 bars.
</details>

<details><summary>P2</summary>

(a) Each entry of P(t) is a weighted average of two entries in [0, 1] with weights summing to 1, and each row sums to (1 − t) + t = 1.

(b) No. π(t) solves a linear system whose matrix depends on t; the solution is a ratio of polynomials in t, not linear in t. Measured (O5): π(0.5) minus the average of π(0) and π(1) is (0.0086, 0.0031, −0.0027, −0.0013, 0.0035, −0.0112) for (I, ii, iii, IV, V, vi): small, not zero.

(c) π_I falls from 0.2572 (t = 0) to 0.1918 (0.5) and 0.1092 (1); the mean wait 1 / π_I grows from 3.89 to 5.21 and 9.16 bars. Measured over 100 000 bars: 3.88, 5.21, 9.15.

(d) Measured from the tonic, Σ|π_n − π| after 1, 2, 4, 8 bars: 0.360, 0.075, 0.0038, 0.000019 at t = 0 and 0.383, 0.105, 0.022, 0.00043 at t = 1. |λ₂| = 0.268 at t = 0, 0.354 at t = 0.5, 0.395 at t = 1; in all three, λ₂ is one of a complex pair (at t = 0, −0.167 ± 0.210 i; at t = 1, −0.208 ± 0.336 i, from an eigenvalue routine). The tool finds |λ₂| as the mean decay of the error over 2000 bars. The ratio of two successive errors is not |λ₂|: the error turns as it shrinks, so the ratio oscillates around |λ₂| (after 9–12 bars it averages 0.28, 0.342 and 0.405 at the three tensions). After four bars the chord frequencies are within a few percent of the new π: a change of tension is heard within one or two phrases. At 75 beats per minute, four bars are 12.8 s.
</details>

<details><summary>P3</summary>

(a) Each tick multiplies the error x − y by (1 − a) = e^(−Δt/τ); after n ticks it is e^(−nΔt/τ). At t = τ: 1 − 1/e = 63.2 %. 90 % at t = τ ln 10 = 2.30 τ. Test: 0.632121 after 1 s at 30, 60 and 144 Hz (largest difference between the rates 3 × 10⁻¹⁵); 0.8997 after 138 ticks (2.30 s).

(b) The product of n factors e^(−Δt/τ) depends only on nΔt. With a = Δt/τ instead (computed): (1 − 1/30)³⁰ = 0.3616 and (1 − 1/144)¹⁴⁴ = 0.3666 of the step remain after 1 s, against e^(−1) = 0.3679: the filter would run faster at low tick rates, and its speed would depend on the frame rate.

(c) 4 ln 10 = 9.2 s (test: 0.0998 after 9.21 s). A slow fall keeps the energy of a sprint for a phrase or two after it ends; a fall as fast as the rise would make the music sound switched.
</details>

<details><summary>P4</summary>

(a) Danger near 1 in most ticks of a walk (margins down to −0.236 m in Lesson 13): the tension would follow every step. Stillness removes it at walking speed.

(b) Danger = (0.03 + 0.07) / 0.05 > 1, clamped: tension 1 in the pause. O2 shows that most pauses stand outside the polygon.

(c) Lean 1 in both. Right: danger (0.03 − 0.025) / 0.05 = 0.1, target 0.1. Left: danger 1, target 1.

(d) Target 1 for 0.18 s with τ = 0.3 s: 1 − e^(−0.6) = 0.45. The fall from 0.45 to 10 % of that height takes 2.5 ln 10 = 5.8 s. The held traversal state ignores the 0.18 s, so the target stays where it was.
</details>

<details><summary>P5</summary>

(a) The value reaches t₁ ± A. The level changes only if A > h. With h = 0 the value crosses t₁ twice per period: two changes per period. Test: ±0.7 m with h = 0.75 m, no change in 60 s; ±0.8 m with dwell 4 s, 12 changes; ±0.7 m without band or dwell, 60 changes in 60 s (30 periods of 2 s).

(b) Period 23 / 1.5 = 15.3 s, ω = 0.41 rad/s, ωτ = 1.23, |H| = 0.63: 0.88 m of the 1.4 m pass. The 17 m ripple (11.3 s) keeps 0.51, 0.72 m. A filtered ripple of 0.88 m centered near a threshold exceeds h = 0.75 m. The prediction: the filter and the band together hold the level in most places, neither alone. The measurement on the mound (O3, T1) weakens it: the band with its dwell, without the filter, leaves 12 of 46 changes, against 9 with the filter as well.

(c) The dwell bounds the rate of changes whatever the input does: at most one per 4 s. The band bounds nothing in time; a value that swings by more than 2h changes the level on every swing.

(d) The next update moves on after the dwell, so a jump arrives one level at a time. The score passes through the middle register, which sounds as motion.
</details>

<details><summary>P6</summary>

(a) Other beats: E(d) = (0.5 + 2d + 2.4d²) / (0.5(1 − d) + 0.5 + d + 0.6d²). Downbeat: E(d) = (0.5 + 2d + 2.4d²) / (0.5 + d + 0.6d²).

(b) Mean per beat (E_down + 3 E_other) / 4: d = 0: (1 + 3 · 0.5) / 4 = 0.625; d = 0.5: 1.582; d = 1: 2.333. Measured over 200 bars per density (O7): 0.635, 1.585, 2.364; at 0.25 and 0.75, 1.131 and 1.965 against 1.107 and 1.995.

(c) R3 needs a chord tone at the start of every bar; a rest there would leave the bar without its anchor.
</details>

<details><summary>P7</summary>

(a) Let A be the allowed set and p_i the chain's row. The first accepted proposal is note i ∈ A with probability Σ_k (1 − p(A))^k p_i = p_i / p(A): the row restricted to A and renormalized (when the loop does not run out).

(b) (1 − 1/5)¹² = 0.069; (1 − 1/2)¹² = 0.00024. Measured (O9): the climb lead, every note a chord tone, fell back for 225 of 3200 notes (7.0 %), which corresponds to a pass rate near 0.2; the walk lead, a chord tone on the downbeat only, for 17 of 2629 notes (0.65 %).

(c) R1 keeps the lead in its register and R3 keeps it in the harmony: breaking either is heard as a wrong note. A parallel octave is heard as a thinning of two voices into one, a leap over a fifth as an awkward jump; both are milder, and the parallel the mildest in a texture where the bass is soft.

(d) After a change of register the previous note can lie near the edge of the new window, so that the chord tones within a fifth of it are one or two, and these may form parallel octaves or fifths with the moving bass (O9).
</details>

<details><summary>P8</summary>

(a) "/music/controls" 15 bytes + 1 zero = 16; ",fffiii" 7 + 1 = 8; six 4-byte values 24: 48 bytes (test).

(b) `/music/beat`: 12 + 8 + 20 = 40 bytes. `/music/bar`: "/music/bar" 10 + 2 → 12, ",iss" 4 + 4 → 8, the int 4, the chord name (at most 3 letters + 1) 4, the mode name (6 or 7 letters + 1 or 2 zeros) 8: 36 bytes. Bundle: 8 + 8 + (4 + 40) = 60 bytes; on a downbeat + (4 + 36) = 100 bytes. Encoded with `OscEncoder` and `OscBundle`: 40, 36, 60, 100.

(c) Controls: 10 × 48 = 480 bytes per second (measured: 480, O6). Beats at 96 beats per minute: 1.6 beats per second × (3 · 60 + 100) / 4 = 112 bytes per second.
</details>

<details><summary>P9</summary>

(a) Headroom tag − a = lead − L. The pulse can be shown on time when the headroom is positive.

(b) An offset θ between the clocks adds θ to L and subtracts it from the headroom; one machine cannot measure it from these messages alone (E5).

(c) Uniform delay over [0, T]: mean T/2, standard deviation T/√12. 60 frames per second (T = 16.7 ms): 8.3 ms and 4.8 ms. 30 frames per second: 16.7 ms and 9.6 ms. Measured (O4, the run in the table): jitter 5.4 ms at 60, 10.2 ms at 30, 2.6 ms uncapped (frames 6.9 ms apart: 2.0 ms predicted). Over repeated runs the jitter ranged from 4.8 to 6.0 ms at 60 frames per second, 9.7 to 10.7 ms at 30 and 2.2 to 2.7 ms uncapped: from T/√12 to about 1.2 ms above it. Medians in the table 12.8, 17.4 and 6.3 ms against T/2 = 8.3, 16.6 and 3.5 ms; over repeated runs the median ranged from 8.5 to 12.8 ms at 60 frames per second, 14.2 to 19.6 ms at 30 and 4.2 to 6.6 ms uncapped. These ranges are those of the runs measured (O4), not bounds; your runs may fall outside them. The median of 64 values spread with uniform density over T has a standard error near T/(2√64) = T/16 (1.0 ms at 60, 2.1 ms at 30); the rest of the excess, and what the jitter has beyond T/√12, comes from the moments sclang's thread wakes and the trip through the operating system.

(d) The beat is read after its time: `BeatFollower` counts it as late and shows the pulse at once (T4).
</details>

<details><summary>P10</summary>

(a) At its next event: the `Pbind` asks the `Pdefn`'s stream for a value at each event (the PDEF line of `tools/score_patterns.sh`: two events read 0.25 and 0.75 around the change).

(b) At the next multiple of 4 beats: the next bar line.

(c) Events scheduled for the same time on a `TempoClock` run in an order the queue does not promise. If the lead's downbeat runs before the harmony's event, it reads the previous bar's chord and bass, and R3 and R4 are tested against the wrong chord.

(d) 0.05 × 60 / 96 = 31 ms. The harmony's event is evaluated 31 ms before the bar line, so its state is ready when the bass and lead events of the bar line run; its notes still sound on the line. Measured (O10, two runs): without the offset and with the harmony started after the other two patterns, 1 lead downbeat (of 33 or 34 per run) read another bar's chord; with the offset, none, in both orders.
</details>

<details><summary>P11</summary>

(a) Intensity 0.3: 75 beats per minute, 0.8 s per beat. Intensity 1: 96, 0.625 s.

(b) 60 / tempo. A late wake does not move the tag, which is computed from logical time; it shortens the headroom and nothing else. Measured (O4): between clock steps the tag spacing equals 60/96 s; the tool prints 0.000 µs, and the tags reach Godot as 64-bit Unix seconds near 1.8 × 10⁹, whose resolution is 0.24 µs. Once every 20.000 s (32 beats at 96 per minute) one gap is off by a clock step. sclang converts logical time, kept on a steady clock, to the system clock with an offset that it re-estimates every 20 s. A step is the change of that offset since the last estimate: the drift between the two clocks over 20 s, plus any adjustment the operating system made to the system clock in that time. Over about thirty runs the steps measured from −4675 to +138 µs. Most lay within ±0.2 ms, a few percent of the latency's jitter (0.14 ms against 5.4 ms at 60 frames per second); the largest, −4675 µs in one uncapped run, is about 1.7 times that run's jitter (2.68 ms). The steps have no fixed bound, and `beat_listen.gd` prints their size without judging it; it fails only when two steps lie less than 19 s apart.

(c) `advanceBar()` sets the tempo 0.05 beats before the bar line (P10(d)); the wait from beat 4 to the downbeat runs 0.95 beats at the old tempo and 0.05 at the new, so that spacing lies between the two periods. `tools/score_roundtrip.sh` holds the intensity, and so the tempo, constant.
</details>

<details><summary>O1</summary>

`START after 27 physics ticks: altitude 1.41 m -> register low; sun 18.8° -> mode ionian; traversal walk`. On the first tick the player's position reads 0; the capsule then falls until tick 27. Nothing is sent before; `/music/traversal walk` goes out on the landing tick, `/music/controls` from then on.
</details>

<details><summary>O2</summary>

Seven runs of `tools/score.sh`. At the spawn: margin −0.068 m, outside, in every run. After walking 1.5 s and standing 2 s: forward +0.053 to +0.059 m (stable) in every run; left −0.127 to −0.086 m (outside); back +0.075 m (stable) twice, −0.234 to −0.187 m (outside) five times; right −0.072 to −0.066 m (outside). 26 of 35 pauses stood outside, margins from −0.234 to +0.075 m. Every pause gave tension 0 (lean 0); without the lean factor the twenty-six would have given 1. The pauses differ between runs because the walk stops at a different phase of the cycle.

Leans after 1.5 s: right, margin +0.020 to +0.025 m, target 0.10–0.20, tension 0.27–0.34; left, margin −0.156 to −0.163 m, target 1.00, tension 0.99. Two further runs, identical to each other, gave a right pause at −0.063 m and a right lean at margin +0.027 m, target 0.06, tension 0.25: the values depend on the phase at which the walk stops, and the ranges above are those of the runs measured, not bounds. The tension to the right stands above its target because the shift passes through smaller margins on its way and the fall (2.5 s) is slower than the rise (0.3 s).
</details>

<details><summary>O3</summary>

```
CONTOUR r 20.8 m, 87 s: start 7.72 m (high), heights 5.47 to 9.85 m, filtered 6.02 to 9.30 m; register changes: plain 8, filter only 6, filter + band 0.75 m + dwell 4 s 2
CONTOUR r 21.8 m, 91 s: start 7.77 m (high), heights 5.32 to 9.34 m, filtered 5.85 to 8.82 m; register changes: plain 8, filter only 4, filter + band 0.75 m + dwell 4 s 2
CONTOUR r 22.8 m, 96 s: start 7.85 m (high), heights 5.23 to 8.77 m, filtered 5.71 to 8.29 m; register changes: plain 10, filter only 2, filter + band 0.75 m + dwell 4 s 2
CONTOUR r 23.8 m, 100 s: start 7.94 m (high), heights 5.17 to 8.17 m, filtered 5.50 to 7.94 m; register changes: plain 10, filter only 8, filter + band 0.75 m + dwell 4 s 2
CONTOUR r 24.8 m, 104 s: start 8.01 m (high), heights 4.67 to 8.01 m, filtered 4.97 to 8.01 m; register changes: plain 10, filter only 4, filter + band 0.75 m + dwell 4 s 1
CONTOUR all five circles: plain 46, filter only 24, filter + band + dwell 9
```

Totals: 46 without filter or band, 24 with the filter, 9 with filter, band and dwell. Which removes more here: the band with its dwell. Without the filter it leaves 12 of the 46 changes (T1), the filter alone 24; together they leave 9. Each circle keeps one or two changes, where the filtered altitude leaves the band [6.25, 7.75] m around 7 m; the filtered ranges show that it does so on every circle. These are changes the music should make. (The circles are walked offline on terrain heights, at 1.5 m/s and 60 ticks per second; every lap starts at the plain level of its first point, here high.)
</details>

<details><summary>O4</summary>

64 beats at 96 beats per minute, lead 0.2 s:

| max fps | mean frame | latency median | 99th pct. | largest | jitter | headroom smallest | median | clock steps |
|---|---|---|---|---|---|---|---|---|
| uncapped | 6.90 ms | 6.28 ms | 11.17 ms | 11.32 ms | 2.63 ms | 188.7 ms | 193.8 ms | 2, +127.8 and +129.2 µs |
| 60 | 16.65 ms | 12.78 ms | 23.45 ms | 24.69 ms | 5.41 ms | 175.3 ms | 187.3 ms | 2, +128.5 µs |
| 30 | 33.29 ms | 17.39 ms | 36.96 ms | 37.97 ms | 10.22 ms | 162.0 ms | 184.4 ms | 2, +128.5 and +128.7 µs |

Between the steps, every tag spacing equals 60/96 s (TAGS: 0.000 µs, at a tag resolution of 0.24 µs); the steps lie 20.000 s apart (P11(b)). The latency changes from run to run. Over eight runs uncapped the median ranged from 4.2 to 6.6 ms, over eleven runs at 60 frames per second from 8.5 to 12.8 ms, over six runs at 30 from 14.2 to 19.6 ms; the jitter varied less (2.2–2.7, 4.8–6.0, 9.7–10.7 ms). Your runs may fall outside these ranges.

No beat late, no packet malformed, every `/music/bar` received (chords I iii vi I IV ii I vi IV V V IV V V I IV with seed 28). In this run the jitter exceeds T/√12 by about 0.6 ms (P9(c)). The standard deviation of arrival spacing minus tag spacing, 4.1, 8.5 and 14.8 ms, is 1.45 to 1.58 times the jitter. Independent polling delays would give √2. They are not independent: frames come at a near-constant period T, so from one beat to the next the arrival moves within its frame by f T, with f the fractional part of (beat period / T). With the delay d uniform over the frame, the next delay is d − f T (probability 1 − f) or d + (1 − f) T (probability f); the difference has mean 0 and standard deviation T √(f(1 − f)), which is √(12 f(1 − f)) times T/√12. At 60 frames per second, 625 / 16.65 = 37.54 frames per beat, f = 0.54: 8.3 ms, 1.73 times T/√12. At 30, f = 0.77: 13.9 ms (1.45 times); uncapped, f = 0.58: 3.4 ms (1.71 times). The measured values lie above these by the wake times of sclang's thread and the variation of the frame period. The ratio ranges from 0 (a beat period that is a whole number of frames: every beat waits the same) to √3 (half a frame left over).
</details>

<details><summary>O5</summary>

| tension | I | ii | iii | IV | V | vi |
|---|---|---|---|---|---|---|
| 0 | 0.2572 | 0.1286 | 0.0698 | 0.1838 | 0.2226 | 0.1380 |
| 0.5 | 0.1918 | 0.1458 | 0.0664 | 0.1335 | 0.2977 | 0.1649 |
| 1 | 0.1092 | 0.1567 | 0.0683 | 0.0858 | 0.3659 | 0.2142 |

Residual max |π P − π| 0.0 at all three. Over 100 000 steps, the largest |frequency − π| is 0.0009, 0.0007 and 0.0011. Mean bars between tonics 3.88, 5.21, 9.15 against 1 / π_I = 3.89, 5.21, 9.16. Convergence: P2(d). The melody chain's stationary distribution of steps −4 to +4: (0.019, 0.038, 0.125, 0.289, 0.058, 0.289, 0.125, 0.038, 0.019), mean |step| 1.46 scale steps; 100 000 free steps differ from it by at most 0.0025.
</details>

<details><summary>O6</summary>

`update_controls()` and the inputs: mean 39–41 µs per tick, largest 136–154 µs, over 240 ticks of walking (seven runs). `nearest_water()`: 92–102 µs per call, ten calls per second: about 1 ms per second, which is why it runs at 10 Hz and not every tick. `/music/controls`: 10.0 per second, 480 bytes per second, out of 10 900–11 100 bytes per second that the scene sends to sclang in all (Lessons 04–28).
</details>

<details><summary>O7</summary>

400 bars per lead, seed 28, the controls changing every 16 bars:

| lead | notes | per beat | mean \|interval\| | largest |
|---|---|---|---|---|
| walk | 2629 | 1.64 | 2.40 semitones | 7 |
| climb | 3200 | 2.00 | 2.54 | 7 |
| crawl | 800 | 0.50 | 2.35 | 7 |
| crouch | 2629 | 1.64 | 2.40 | 7 |
| air | 0 | 0 | – | – |

Crouch equals walk in notes (the same pattern, softer). Pad voices moved at most 4 semitones within a register in every lead. DENSITY: P6(b).
</details>

<details><summary>O8</summary>

`tools/score_nrt.sh`, 6 bars per scenario, seed 28, 108.1 s rendered:

| scenario | length | tempo | notes | peak | RMS |
|---|---|---|---|---|---|
| walk calm | 19.2 s | 75 | 55 | −14.5 dB | −22.7 dB |
| walk dense | 17.1 s | 84 | 78 | −12.0 dB | −20.8 dB |
| climb high | 15.0 s | 96 | 78 | −9.2 dB | −18.9 dB |
| crouch | 20.0 s | 72 | 58 | −13.4 dB | −23.7 dB |
| crawl low | 17.8 s | 81 | 42 | −13.9 dB | −21.8 dB |
| air tense | 16.0 s | 90 | 30 | −13.8 dB | −21.0 dB |

No NaN, no clipping, no silence. Each scenario has 30 notes of pad (3 per bar) and bass (2 per bar); the rest are the lead's: none in the air, 12 half notes crawling, 48 eighths climbing. A second render with seed 28 gives the same samples (the files differ in nothing but the timestamp of their PEAK chunk); seed 29 changes the note counts of walk calm, walk dense and crouch (67, 83, 57) and leaves those of climb, crawl and air. The live part of O8 needs your ears; the tools do not boot the real-time server.
</details>

<details><summary>O9</summary>

Walk: 2610 notes from the chain, 17 by fallback, 2 relaxed, 0 forced; 2 R4 violations, which are the 2 relaxed notes. Climb: 2973, 225, 2, 0; 2 R4 violations. Crawl: 739, 61, 0, 0. R1, R3 and R5 held on every note; R2 held on every note (no forced note). The climb lead must hit a chord tone on every note, so fewer proposals pass (P7(b)). All four relaxed notes fall in the bar of a register change or the bar after it, as `leadNote()`'s Q/A describes.
</details>

<details><summary>O10</summary>

Two runs: with the offset, no lead downbeat read another bar's chord, the harmony started first or last (33 or 34 downbeats per case). Without the offset, with the harmony started first, none; started last, 1 lead downbeat in both runs (of 33 or 34; the count of downbeats varies between runs). With the offset the order follows from the times and does not depend on how the clock's queue orders equal times.
</details>

<details><summary>T1</summary>

Intensity and tension jump with every change of speed or margin; the lead's density changes from one beat to the next, and the harmony takes whatever value is current at the bar line. On the five circles: 12 register changes with band and dwell on the raw heights, against 9 with the filter (TWEAK line).
</details>

<details><summary>T2</summary>

24 register changes on the five circles with the filter alone, against 9 (TWEAK line). Without the hold, the 11 ticks in the air of a step down send `/music/traversal air` and, 0.18 s later, `walk`: `setLead()` replaces the lead's source twice, and each replacement waits for a bar line (`test_28_score_mapper.gd` shows the hold accepting a state after 19 ticks and, with hysteresis off, on the next tick).
</details>

<details><summary>T3</summary>

Band 0 with the dwell: 24 changes, the same as the filter alone: on these circles the filtered altitude never crosses a threshold twice within 4 s, so the dwell removes nothing. Band 1.5 m: 1 change. The high register then begins at 8.5 m of filtered altitude and ends below 5.5 m. Every lap starts in the high register (the CONTOUR lines' start, 7.72 to 8.01 m, lies above 7 m), so no lap enters it; only the r 24.8 m lap, whose filtered altitude falls to 4.97 m, leaves it, and that exit is the one change. The other four laps stay high, since their filtered minimum (5.50 to 6.02 m) does not fall below 5.5 m. The register is still reachable: walking up from the valley, it is entered where the filtered altitude exceeds 8.5 m. The r 20.8 m and r 21.8 m laps reach that height (9.30 and 8.82 m), and the mound's upper slopes exceed it.
</details>

<details><summary>T4</summary>

Lead 0: 32 of 32 beats late in two runs, smallest headroom −19.1 and −21.4 ms, median −9.4 and −11.3 ms. Lead 10 ms: 12, 16, 16, 16, 17, 20 and 22 of 32 late in seven runs, median headroom from −1.5 to +1.0 ms. A beat is late when its latency exceeds the lead, so the share of late beats is the share of latencies above 10 ms. In the runs of O4 the latency's median at 60 frames per second lay between 8.5 and 12.8 ms, around 10 ms: whether a run has fewer or more than half its beats late depends on where its median falls. These counts and ranges are those of the runs measured, not bounds; your runs may fall outside them. In the game the disc would flash on arrival, up to a frame plus a few ms after the beat sounds, and, since synths started by sclang with the same lead would also start late, the music itself would play late.
</details>

<details><summary>T5</summary>

A change reaches sclang up to 0.5 s after it happens instead of 0.1 s (and the Pdefns change in steps 0.5 s apart). The lead reads density and intensity per note, so its response is delayed by up to 0.4 s more. The harmony reads its controls once per bar (3.2 s at 75 beats per minute): the extra delay disappears within the bar's wait. `/music/traversal` is sent on change, not at the rate, and is unaffected. (Derived from the code; not measured.)
</details>

<details><summary>T6</summary>

2.5 ln 10 = 5.8 s becomes 0.3 ln 10 = 0.69 s. The lead's next notes follow the tension; the harmony samples it at the next bar line, so a lean shorter than a bar may leave no trace in the chords at all. (Derived from P3; not measured.)
</details>
