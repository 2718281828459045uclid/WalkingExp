# Lesson 29. Mix and space

Lesson scene: `game/scenes/lessons/29_mix_and_space.tscn`. Open it and press **Cmd+R** (Run Current Scene; F6 on Windows and Linux). **Cmd+B** (Run Project; F5 on Windows and Linux) runs the newest lesson's scene instead (`run/main_scene`). The scenes of Lessons 00–28 are unchanged.

## 1. Orientation

Since Lesson 05 every SynthDef has written to the hardware outputs: footsteps, emitters, the stream, wind, and the score each reach the loudspeakers on their own, at levels chosen one lesson at a time. Measured offline, the five families differ in loudness by 32 LU. No sound knows where the player stands: the crawl gap and the open field sound alike. This lesson joins these sounds into one mix and gives the world acoustic spaces. It asks six questions:

1. How do sounds from five lessons pass through one chain of faders, sends, effects and a limiter, given that the server runs synths in an order? (buses, groups, order of execution; P11)
2. What is a room's sound, as a signal? (the impulse response, convolution, RT60, image sources; P1, P2, P5)
3. How is a decay time measured, and how is a convolution with 130 000 taps afforded in real time? (Schroeder's integral, T20, partitioned convolution, latency; P3, P4)
4. How does the reverb change as the player walks from one space into another, without a jump at the boundary? (soft boxes, compositing by priority, equal-power crossfades; P6)
5. How are levels set by measurement, and how does one sound make room for another? (loudness by BS.1770, faders from targets, ducking with a compressor's side chain; P7, P8)
6. How does a sampled sound join a synthesized mix, and what happens when SuperCollider is absent? (which engine plays what; matching Godot's reverb to the impulse responses; P9, P10)

The method: `audio/supercollider/29_mix.scd` builds four groups (source, strip, fx, master) and a block of private buses, one stereo bus per family. Each family passes through a `\mixStrip` (fader, post-fader reverb send, and for the voice a mono key bus). `\mixDuck` lowers ambience, wind and music while the voice is loud, `\mixZoneReverb` convolves the send with four impulse responses, one per zone, and `\mixMaster` limits the sum at −1 dBFS. Block 4 replaces the responders of Lessons 05 (`\footStep`), 06 (`\emitterPos`, `\wind`) and 27 (`\envWind`) with copies that start each synth on its family's bus, and points the score's `Pdef`s at the music bus. The impulse responses are rendered offline by `tools/mix_assets.sh`: image sources of a box for the early reflections, a noise tail under an exponential decay for the rest. In Godot, four `ReverbZone` boxes with soft edges mark the open field, the crawl gap, the hollow and the climbing face. `ZoneReporter` composites their weights at the player into shares that sum to 1 and sends them as `/env/zone` ten times per second; the server crossfades the four convolutions by them. A sampled voice line (F11) plays in SuperCollider when it answers `/mix/ready`, and otherwise in Godot, through buses whose reverbs `tools/mix_godot.sh` fitted to the impulse responses by measurement. Every level and decay of the lesson is checked by GDScript measuring code (`AudioMeasure`) that reads both engines' output.

Goal served (`plan.md`): "music and audio that is primarily diagetic and interactive/generative", and the plan's audio design: SuperCollider for synthesis, Godot's players "available for sounds that need no synthesis" (decision 0003).

Files:

| File | Role |
|---|---|
| `audio/supercollider/29_mix.scd` | The mix: block 1 data and functions (families, faders, zones, image sources, bus plan, crossfade gains), block 2 SynthDefs (`\mixImpulseResponse`, `\mixStrip`, `\mixDuck`, `\mixDuckProbe`, `\mixZoneReverb`, `\mixMaster`, `\mixSample`, `\mixTap`), block 3 buffers (needs the server), block 4 groups, buses, synths and routed responders, block 5 report, block 6 stop. |
| `game/src/mix/reverb_zone.gd` | `ReverbZone` (Area3D, `@tool`): a box with a soft edge on physics layer 20; `box_weight()`, `weight_at()`, `bus_name_for()`. |
| `game/src/mix/zone_blend.gd` | `ZoneBlend` (static): `composite()` (the "over" operator by priority), `gains()` (square roots), `dominant()`. |
| `game/src/audio/zone_reporter.gd` | `ZoneReporter` (Node): shares at the player every physics tick; one `/env/zone` bundle with all zones at `send_rate_hz` (10). |
| `game/src/mix/voice_line.gd` | `VoiceLine` (Node): plays the sample through SuperCollider (`/mix/voice`) or Godot (one dry player, one wet player per zone); routes auto, SuperCollider, Godot. |
| `game/src/mix/voice_sample.gd`, `game/data/audio/vo_murmur_01.tres` | `VoiceSample` (Resource): the sample named for both engines, the `AudioStream` Godot plays and its index in `~mix.sampleFiles`. The `.tres` points at the `.wav`; the scene assigns the `.tres` (decision 0004). |
| `game/src/mix/mix_bus_layout.gd`, `game/data/audio/mix_bus_layout.tres` | `MixBusLayout` (static): builds Master (hard limiter), Voice and `Reverb_<zone>` buses; `volume_for()`. The `.tres` is written by `tools/mix_godot.sh fit`. |
| `game/src/mix/impulse_response.gd` | `ImpulseResponse` (static): the CPU twin of `\mixImpulseResponse` for the tests: decay envelope, noise tail, taps, energy normalization. |
| `game/src/mix/audio_measure.gd`, `game/src/mix/wav_file.gd` | `AudioMeasure` (static): peak, RMS, energy, Schroeder's decay curve, T20 and T30, C50, K-weighting, gated loudness, settling times. `WavFile`: reads and writes WAV as 32-bit float. |
| `game/assets/audio/ir/` | `ir_open_field.wav`, `ir_crawl_gap.wav`, `ir_hollow.wav`, `ir_climbing_face.wav` (48 kHz, 32-bit float, 2 channels, unit mean energy per channel: the mean of Σ h² over the two channels is 1), `ir_manifest.json`, `.gdignore`. |
| `game/assets/audio/samples/vo_murmur_01.wav` | The voice line: a formant-filtered pulse, 2.101 s, 48 kHz, 16-bit mono, imported as PCM; `vo_murmur_01.tres` refers to it. |
| `game/src/lessons/mix_and_space.gd` | Scene root. Extends `generative_score.gd` (Lesson 28); assigns the bus layout, binds F11, writes `HUD/MixLabel`. |
| `game/scenes/lessons/29_mix_and_space.tscn` | The Lesson 28 scene with four `ReverbZone`s, `ZoneAudio`, `Voice` and `HUD/MixLabel`. |
| `game/project.godot` | `run/main_scene`; the input action `play_voice_line`. |
| `tools/mix_assets.sh`, `tools/sc/mix_assets.scd`, `tools/godot/mix_measure.gd` (mode `ir`) | Renders the impulse responses, the manifest and the voice line offline; measures RT60, C50, energy (O2). About 6 s. |
| `tools/mix_nrt.sh`, `tools/sc/mix_nrt.scd`, `tools/godot/mix_measure.gd` (mode `nrt`) | Five offline renders and their measurement: stems, zone returns, crossfades, duck, voice, full mix (O3–O6). About 16 s. |
| `tools/mix_godot.sh`, `tools/godot/mix_godot.gd` | Godot's side: `fit` (about 2.5 min) fits the reverb buses and writes the layout; `check` (about 50 s) measures it against `voice.wav` (O7). |
| `game/tests/test_29_mix_math.gd`, `test_29_mix_scene.gd` | Tests (section 3.10). |
| `docs/decisions/0029-mix-and-space.md` | Why one mix in SuperCollider, why weighted boxes and not Area3D reverb, why synthetic impulse responses, which engine plays what, why a bus layout written by a tool. |

Controls, in the running game:

| Key | Action |
|---|---|
| F11 or keypad Enter | Play the voice line (`play_voice_line`) |
| Shift+F11 or Shift+keypad Enter | Next voice route: auto, SuperCollider, Godot |

Every key of the Lesson 28 scene still works. No standard gamepad button is free. macOS assigns F11 to Show Desktop by default; use keypad Enter, or fn+F11, or turn the shortcut off in System Settings.

The HUD label `MixLabel` sits below Lesson 28's `ScoreLabel` and is shown with `LightLabel` (F7 swaps the labels with the other lessons' labels). The first line: the zones at the player with their shares above 0.005 ("open_field 1.00" at the spawn). The second: the number of `/env/zone` bundles sent and the room size and damping of the dominant zone's Godot reverb bus. The third: the voice's route, the engine it would use now and why ("no /mix/ready" or "SuperCollider ready"), and the engine of the last play. While Lesson 24's `WaterLabel` is shown (Space), `MixLabel` keeps its first line only, and `WaterLabel` keeps its key line and its `last:` line, which describes the newest water path (a spring's until Shift+Space adds one); the labels below it move up. Without the cut, the left column would reach `LightLabel` in the 1280 × 720 window (`MixLabel`'s box 13 px into `LightLabel`'s; Lesson 30's `AssetLabel` on `LightLabel`'s second line). The Lesson 24 scene shows `WaterLabel` in full.

The zones: the open field everywhere (the default). The hollow is the fog-filled ground in front of the climbing face, between the start and the face (Lesson 19 O6). The climbing face's zone covers the 2 m in front of the face and overlaps the hollow's. The crawl gap is the low roofed passage (Lesson 16's `CrawlGap`) at x = −7, z = 52, 8.5 m in +x from the slab (Lesson 17 O2). From the spawn the hollow lies about 80 m away.

Reading:

- Heinrich Kuttruff, *Room Acoustics*, 5th edition, Spon Press, 2009: chapter 4 (image sources), chapter 5 (exponential decay, the diffuse field).
- Manfred R. Schroeder, "New Method of Measuring Reverberation Time", *JASA* 37(3), 1965, 409–412.
- ISO 3382-1:2009: T20, T30, C50.
- Jont B. Allen, David A. Berkley, "Image method for efficiently simulating small-room acoustics", *JASA* 65(4), 1979, 943–950.
- Julius O. Smith III, *Mathematics of the Discrete Fourier Transform*, 2nd edition, 2007: chapters 7 and 8 (the convolution theorem, cyclic and acyclic convolution, zero padding).
- William G. Gardner, "Efficient Convolution without Input-Output Delay", *JAES* 43(3), 1995, 127–136.
- ITU-R BS.1770-4 (2015) and EBU R 128 (2020): loudness, K-weighting, gating, the −23 LUFS programme target.
- libebur128 (https://github.com/jiixyj/libebur128), `ebur128.c`: the analog prototypes of the two K-weighting stages, the source of the constants above `AudioMeasure.k_weighting()`.
- Udo Zölzer (editor), *DAFX*, 2nd edition, Wiley, 2011: chapter 4 (dynamics: peak followers, side chains), chapter 5 (reverberation).
- Thomas Porter, Tom Duff, "Compositing Digital Images", SIGGRAPH 1984: the "over" operator.
- Gordon E. Peterson, Harold L. Barney, "Control Methods Used in a Study of the Vowels", *JASA* 24(2), 1952: the formants of the voice line.
- SuperCollider help: "Order of execution", `Group`, `Bus`, `In`, `PartConv`, `Buffer` (`preparePartConv`), `Compander`, `Limiter`, `PlayBuf`, `Score`.
- Godot documentation: manual page "Audio buses"; class reference `AudioServer`, `AudioBusLayout`, `AudioEffectReverb`, `AudioEffectCapture`, `Area3D` (reverb bus properties).

Full entries: `docs/references.md`, section "Room acoustics, convolution and mixing". This lesson has no surface geometry; there is no DDG reading.

No earlier exercise is solved here. Among earlier scripts and tests, `test_28_score_scene.gd` alone changed in behavior: it hands its `run/main_scene` check to `test_29_mix_scene.gd`, and Lesson 28's section 3.8 says so. Earlier texts changed where this lesson made them stale: decision 0003 names `/env/zone`, `/mix/voice` and `/mix/ready`; the lists of free keys in decisions 0024–0028, in Lesson 18 E2, Lesson 19 section 1, Lesson 22 section 1 and in `docs/architecture.md` no longer list F11 or keypad Enter as free.

Earlier questions that point here: Lesson 06 R4 (the ratio of direct to reverberant sound as a distance cue), Lesson 07 R5 (early reflections from rock), Lesson 18 R5 (occlusion as a measure of enclosure), Lesson 25 R4 (the valley's reverb), Lesson 26 R4 (absorption by vegetation), Lesson 27 R2 and Lesson 28 R1 (which source ducks which; whether wind and music enter a reverb send). Reread them before section 3.

## 2. Predict

Work these on paper before reading the code. The scene's values: 48 kHz in SuperCollider, control blocks of 64 samples. Zones: open field RT60 0.8 s, wet −16 dB; crawl gap 0.7 s, −8 dB; hollow 1.8 s, −12 dB; climbing face 1.2 s, −10 dB. Each impulse response is 1.5 RT60 long with unit mean energy per channel (the mean of Σ h² over its two channels is 1). `PartConv` with an FFT of 2048 points. Duck: threshold −26 dBFS, slope above 0.4, attack (clamp) 10 ms, release (relax) 350 ms. Speed of sound 343 m/s.

- **P1. Convolution.** A linear, time-invariant system is described by its response h to a unit impulse. (a) Write the output y[n] for an input x as a sum over h. What comes out when x is a single sample of 1 at n = 0? (b) The send carries a click; the zone's return is the impulse response times its wet gain. What energy (Σ y²) returns for each zone, in dB? (c) For white noise of power σ² at the input, show that the output power is σ² Σ h². What changes when the input has its energy in one band of frequencies? (d) The hollow's impulse response has 129 664 frames. How many multiply-adds per second does direct convolution cost for one channel, and for all four zones on two channels (the four files: 57 664, 50 432, 129 664 and 86 464 frames)?
- **P2. RT60.** RT60 is the time in which the energy of a decay falls by 60 dB. (a) Write the amplitude envelope a(t) of an exponential decay with reverberation time RT60, and its time constant τ (a = e^(−t/τ)). Evaluate τ for the four zones. What is the time constant of the energy? (b) `\mixImpulseResponse` uses `XLine.ar(1, 0.000001, rt60 * 2)`. Show that this envelope falls by 60 dB in RT60. (c) The file is cut at 1.5 RT60. At what level, relative to the start, is the envelope cut?
- **P3. Measuring the decay.** (a) Schroeder's energy decay curve is EDC(t) = Σ h² from t to the end. Show that for an exponential envelope it is a straight line in dB with slope −60/RT60 dB per second. T20 fits a line between −5 and −25 dB and extends it to −60 dB: how is RT60 computed from the fit's slope? (b) Why fit the backward sum and not 10 log₁₀ h²(t) itself, when h is noise under an envelope? (c) The file ends at 1.5 RT60. Write EDC(t) for a cut exponential and estimate how much the cut bends the curve at −35 dB, the end of the T30 fit. (d) Clarity C50 = 10 log₁₀ (energy in the first 50 ms / energy after). For a pure exponential that starts at t = 0, show that C50 = 10 log₁₀ (10^(0.3/RT60) − 1) and evaluate it for the four zones. Which way do a predelay (6–30 ms, with a rise of 10–50 ms) and strong early reflections move it?
- **P4. Partitioned convolution.** `PartConv` cuts the impulse response into partitions of N/2 = 1024 samples, pads each to N = 2048, and transforms each once. Per 1024 input samples it computes one forward FFT, multiplies the input spectrum with each partition's spectrum (delayed by its partition index), sums, and computes one inverse FFT. (a) How many partitions has each zone? `PartConv`'s help gives the spectrum buffer's size as N times the number of partitions: compute it for the hollow. (b) What latency do you expect, in samples and in milliseconds? (c) Estimate the multiplications per output sample for the hollow and compare with P1(d). (d) With N = 512, what happens to the latency and to the work per sample?
- **P5. Image sources.** Mirror the listener (who is also the source) across a wall: the image's distance is the length of the reflected path. Each reflection multiplies the amplitude by the wall's factor, and the path's length divides it (1/r, gain 1 at 1 m). (a) The crawl gap is a box 1.1 m wide (x), 0.9 m high (y) and 2.4 m long (z), open at both ends. The listener stands at (0.55, 0.4, 1.2) from a corner. Factors: side walls 0.9, floor 0.8, ceiling 0.9, ends 0. Compute delay (ms), gain and pan (the x component of the direction to the image) of the four first-order taps. (b) The strongest second-order tap combines a side wall and the ceiling. Compute it. (c) The open field: the floor alone reflects (factor 0.7), the listener's ears 1.6 m above it. Compute its one tap.
- **P6. Zones that overlap.** A zone's weight per axis is 1 inside the core box (|p_i| ≤ half_i), 0 beyond half_i + fade_i, and 1 − smoothstep(0, fade_i, |p_i| − half_i) between; the weight is the product over the three axes. (a) What is the weight on the face of the collision box, whose half extents are half + fade/2? A quarter of the way into the edge on one axis? At a corner of the soft region where two axes are each halfway in? (b) Shares by priority, highest first: share_k = w_k Π (1 − w_j) over the zones j above k; the default zone takes what remains. The player stands where the climbing face's weight is 0.5 and the hollow's is 1 (face priority 2, hollow 1). Compute the shares, and prove that shares always sum to 1. (c) The reverb gains are √share. The four returns are uncorrelated, so their powers add. Show that the summed power of a crossfade between two zones of equal power stays constant. With gains equal to the shares instead (an amplitude crossfade), how deep is the dip at share 0.5? (d) The crawl gap returns 7.0 dB more power than the open field. With the amplitude crossfade, where is the deepest dip below the straight line between the two powers, and how deep?
- **P7. Ducking.** `Compander` follows the level of its control input (the key) with a peak follower: toward a higher level with coefficient 0.1^(1/(clamp · rate)) per sample, toward a lower one with 0.1^(1/(relax · rate)). Above the threshold it multiplies the signal by (level / threshold)^(slopeAbove − 1). (a) A square-wave key at −14 dBFS: what is the duck's depth in dB? (b) The key starts from silence. When does the gain reach 90 % of its depth, measured in dB? (c) The key stops. When is the gain back within 10 % of the depth (in dB) from 0 dB, and when is it back at 0 dB? (d) With slope above 0.1 and release 1 s, recompute (a) and (c).
- **P8. Levels.** BS.1770 loudness: K-weighting (a high shelf, then a high-pass), mean square z_i per channel, L = −0.691 + 10 log₁₀ Σ z_i in LUFS. (a) A 997 Hz sine of amplitude 1 on one channel reads −3.01 LUFS. What does the constant −0.691 compensate? (b) The raw families measure −29.8 (steps), −39.1 (ambience), −44.1 (wind), −20.2 (music) and −11.9 LUFS (voice). The targets are −26, −34, −36, −30 and −23 LUFS. Compute the faders. (c) The voice goes through its send (−12 dB) into each zone's reverb at its wet level. From P1(b), how many LU below the dry voice do you expect each return? The impulse responses are noise that was filtered (open field 100–5000 Hz, crawl gap 200–4500, hollow 80–6000, climbing face 100–8000) and then scaled to unit energy. The voice's energy lies within these bands. Revise your estimate. (d) `VoiceLine`'s Godot path plays the wet copy of zone k at fader + send + 10 log₁₀(share_k) dB. Why 10 log₁₀ and not 20 log₁₀? Evaluate at share 0.25.
- **P9. Matching Godot's reverb.** `AudioEffectReverb` has no impulse response; it has a room size and a damping in [0, 1]. Its decay time grows with the room size. (a) `tools/mix_godot.sh fit` finds each room size by bisection over [0, 1], eight halvings. How wide is the final interval? What must hold for bisection to work, and what if the target lies below the decay at room size 0? (b) A reverb whose response to a unit impulse has energy E is scaled by the bus volume −10 log₁₀ E + wet dB. Why? The fit measured E = 0.976, 1.565, 2.129 and 1.551 for the four zones: compute the volumes. (c) Equal impulse energy is not equal loudness: what property of the two reverbs besides energy decides the voice's loudness (P8(c))?
- **P10. Bytes.** (a) Count the bytes of `/env/zone 1 0.25 crawl_gap` (tags `ifs`). (b) One bundle holds the four zones (open_field, crawl_gap, hollow, climbing_face): `#bundle` + 0, an 8-byte time tag, a 4-byte size before each message. Count it. (c) Bytes per second at 10 bundles per second? Compare with Lesson 28's `/music/controls` (480 bytes per second).
- **P11. Order on the server.** The server runs nodes from the head of the default group to its tail, depth first, once per control block of 64 samples. A synth writes a family bus with `Out.ar`; a strip reads it with `In.ar`. (a) If the strip ran before the source in a block, what would it read? (`In.ar` against `InFeedback.ar`.) (b) Why four groups in a row, and not one group with synths placed after each other? (c) How many private audio channels does the bus plan use, with two output channels (five stereo families, then duck, send and master, stereo, then a mono key)?

## 3. Read

### 3.1 The impulse responses: `29_mix.scd` block 1, `\mixImpulseResponse`, `mix_assets.scd`, `impulse_response.gd`

Read the header of `29_mix.scd`: the files it relates, the three messages, which blocks need a server, and the order of execution (section 3.5). In block 1, `~mix.zones` holds each zone's id and name (the same as the scene's `ReverbZone`s), RT60, predelay and rise, `earlyDb`, filters, `wetDb`, and the box of its early reflections: size, listener position, six reflection factors. Read the Q/A on `XLine` and RT60 above `decayTau` (P2). `imageCoordinate()` places the image of index m on one axis (even m shifted, odd m mirrored); `faceFactor()` counts the hits on each of the two faces (read the Q/A); `imageTaps()` walks all images up to order 3, multiplies the factors, divides by the distance, and keeps the 16 strongest taps (P5).

In block 2, `\mixImpulseResponse` renders one zone: a click delayed and panned per tap (the early part, channels 0–1) and two channels of white noise under `XLine` with an onset after the predelay (the tail, channels 2–3; read the Q/A on noise and the comment on the onset), both through the zone's low and high cut. The onset is silent for `predelay` seconds, then follows `Env`'s segment of curvature 2 over `rise` seconds: with u = (t − predelay) / rise it rises as (e^(2u) − 1) / (e² − 1), 0.27 at the middle of the rise, slow at first and steep at the end. `tools/sc/mix_assets.scd` runs blocks 1–2, renders each zone in a `Score` with the server's generator seeded (seed + zone id), balances early and tail at `earlyDb` (read the Q/A) and scales the sum so that the mean of Σ h² over left and right is 1, writes `ir_<name>.wav`, then the voice line (read the Q/A on vowels: a pulse at 104–138 Hz through three band-pass filters at the formants of a hum and of the vowels /ɑ/ (father), /ɔ/ (law) and /ɛ/ (bed)), then `ir_manifest.json` (read the Q/A). The voice is rendered, normalized from a raw peak of −26.3 dBFS to −1 dBFS, and written as 16-bit PCM.

`game/src/mix/impulse_response.gd` repeats the decay on the CPU: `decay_amplitude()`, `time_constant()`, `tail()` with `onset()` (read the Q/A on `Env`'s curve), `add_taps()`, `normalize_energy()`. The game does not convolve; the tests synthesize tails with it and measure them.

### 3.2 Measuring sound: `audio_measure.gd`, `wav_file.gd`, `mix_measure.gd`

`AudioMeasure`'s header states the two standards it follows. Read `energy_decay_db()` and its Q/A on integrating backward (P3(b)); `decay_fit()` fits a least-squares line between two levels of the curve and returns RT60 = −60 / slope and r²; `clarity_db()` is C50. `k_weighting()` computes the two biquads of BS.1770 for any rate from the analog prototypes (read the Q/A; the test checks the 48 kHz coefficients against the standard's tables); `k_filter()` runs them; `loudness()` forms 400 ms blocks with 75 % overlap and applies the two gates (read the Q/A). `settle_time()` and `db_curve()` serve the duck's measurement.

`WavFile.read()` walks the RIFF chunks (read the Q/A) and converts 16-, 24- and 32-bit integer and 32-bit float samples (read the Q/A on `to_float32_array()`). `tools/godot/mix_measure.gd` has two modes: `ir` measures each file of the manifest, `nrt` the five renders of `tools/mix_nrt.sh`. `ir` fails when T20 or T30 differs from the zone's RT60 by more than 5 % (`TOLERANCE`). The figure is the just-noticeable difference of reverberance in ISO 3382-1:2009, Annex A (5 % of the early decay time): an error below it lies under the threshold at which listeners notice a change of decay. SuperCollider renders, Godot measures: one implementation judges both engines (decision 0029, item 9).

### 3.3 Zones in the world: `reverb_zone.gd`, `zone_blend.gd`, `zone_reporter.gd`

`ReverbZone`'s header has the weight curve as a diagram, the meaning of the collision box (where each axis's factor is 0.5; the product is 0.5 on its faces, 0.25 on its edges and 0.125 at its corners), and two Q/A: why not Area3D's own reverb (section 3.4) and why physics layer 20. `box_weight()` is P6(a) (read the Q/A in the loop). `weight_at()` moves the point into the zone's local frame, so a rotated parent rotates the box. `_apply()` keeps an internal `CollisionShape3D` at `shape_half_extents()`; the zones never enter a `.tscn` with a generated shape. `priority` is Area3D's own property.

`ZoneBlend.composite()` is P6(b): read the header's example and the Q/A on the sort with a tie-breaker. `gains()` is P6(c); `dominant()` serves the HUD.

`ZoneReporter`'s header lists the message and its two Q/A: why the player's position and not the camera's, and why every bundle carries all zones. `_physics_process()` computes the shares every tick (the HUD and `VoiceLine` read them) and sends at `send_rate_hz` through Lesson 04's `RateClock` with `Osc.send_bundle()`. `message_for()` builds one message; the math test checks its 40 bytes.

The scene's four zones:

| Node | id | priority | Core half extents (m) | Fade (m) |
|---|---|---|---|---|
| `Zones/OpenField` | 0 | 0 (default) | 500, 200, 500 | (ignored) |
| `CrawlGap/ReverbZone` | 1 | 3 | 0.55, 0.45, 1.2 | 0.6, 0.6, 1.2 |
| `HollowFog/ReverbZone` | 2 | 1 | 5, 2, 3.5 | 2, 2, 2 |
| `ClimbFace/ReverbZone` | 3 | 2 | 2.5, 2.7, 1 | 1, 1.5, 1 |

Each zone is a child of the node that makes the space, so it follows it: the crawl gap's zone is the box of P5 (1.1 × 0.9 × 2.4 m); the hollow's has the fog volume's center, and its collision box (the per-axis 0.5 contours) lies on the fog volume's sides (12 × 9 m) and 1.5 m above its top; the climbing face's lies in front of the face, inside the hollow's core box in x and z and at the height of a player on the ground (its top reaches above the core), so that it paints over a hollow weight of 1 by priority (P6(b)).

### 3.4 Godot's reverb: `mix_bus_layout.gd`, `mix_godot.gd`

Godot offers reverb in two places: an `Area3D` can send the `AudioStreamPlayer3D`s inside it to a reverb bus, and any bus can hold an `AudioEffectReverb`. A scratch probe (two overlapping areas with different priorities, Jolt, Godot 4.6.2) found the player's reverb bus to follow the order in which the areas entered the tree: the area added second won in both orders, whatever its priority. Every zone of this scene lies inside the open field. The lesson therefore does not use Area3D reverb; `VoiceLine` crossfades its own wet players (section 3.9).

`MixBusLayout`'s header lists the buses and its Q/A on code against the editor's Audio panel. `build()` replaces all buses; `reverb_for()` sets dry 0, wet 1, predelay feedback 0, spread 1, high-pass 0, and the fitted room size, damping and predelay; `volume_for()` is P9(b). `tools/godot/mix_godot.gd`'s header describes the three stages of `fit` and the checks of `check`. Headless, Godot's Dummy driver mixes in real time at 44.1 kHz; an `AudioEffectCapture` on the measured bus returns the frames. Read the two Q/A in `_fit()`: damping 1.0 when 0.5 cannot reach the target, and bisection. The measured results, which `game/data/audio/mix_bus_layout.tres` holds:

| Zone | Target RT60 | Damping | Room size | Measured RT60 | Impulse energy E | Volume from E | Voice correction | Bus volume |
|---|---|---|---|---|---|---|---|---|
| open field | 0.80 s | 0.5 | 0.178 | 0.799 s | 0.976 | −15.89 dB | +1.24 dB | −14.65 dB |
| crawl gap | 0.70 s | 1.0 | 0.119 | 0.700 s | 1.565 | −9.95 dB | +3.59 dB | −6.36 dB |
| hollow | 1.80 s | 0.5 | 0.697 | 1.795 s | 2.129 | −15.28 dB | −0.79 dB | −16.07 dB |
| climbing face | 1.20 s | 0.5 | 0.514 | 1.200 s | 1.551 | −11.91 dB | −0.95 dB | −12.86 dB |

Room size 0 decays in 0.701 s with damping 0.5 (the FIT lines print it) and in 0.635 s with damping 1.0 (measured with `_measure()` in a scratch copy of the tool): Godot's reverb cannot ring shorter than 0.635 s. The Godot route must reach each zone's RT60, so no target may lie below that floor. The crawl gap's 0.7 s is a choice 10 % above it; a passage of 1.1 by 0.9 m would ring shorter in nature (decision 0029).

### 3.5 Buses and groups: `29_mix.scd` blocks 1 and 4

The header draws the order of execution: the default group holds the groups source, strip, fx and master, in that order. Block 4 reads the Q/A on four groups (P11(b)), allocates one contiguous block of private channels with `Bus.audio(s, mix.busCount)`, and gives each entry of `busPlan()` its first channel with `assignBuses()` (P11(c)). Then one `\mixStrip` per family in the strip group: input the family bus, output the duck bus for ducked families and the master bus for the others, the send bus, and the key bus, written by the voice alone (`keyGain` 1). `\mixStrip` (block 2) multiplies by the fader through `Lag` (no clicks when a fader moves), writes the signal, the send (post-fader: a family that is turned down sends less to the reverb), and the mono key.

### 3.6 Routing the earlier sources: `29_mix.scd` block 4

`mix.familyOf` names the family of every SynthDef of Lessons 05, 06, 25, 27 and 28. Lesson 13's `\balanceTone`, a test tone started by hand from its block 3, stays outside the mix on the hardware outputs. `route.(defName)` returns `[out: bus]` for that family; another file calls it as `~mix[\route].(defName)` (read the comment above `route`). Read the Q/A on copies of the earlier responders: an `OSCdef` with an existing key replaces the earlier one, so `\footStep` (Lesson 05), `\emitterPos` and `\wind` (Lesson 06) and `\envWind` (Lesson 27) are the earlier responders with `route.(...)` and the source group added. Lesson 25's `\envWater` needs no copy: it starts no synth and only sets the `\stream` synth that `\emitterPos` starts. Synths already running on the hardware outputs (emitters, wind) are released and restart on their buses with the next message. Read the Q/A on the score: `Pdef(name).set(\out, ..., \group, ...)` reaches every event of the score's `Pbind`s, which set neither key. `OSCdef(\envZone)` writes one zone's weight per message into `mix.weights` and sets the reverb's `weights` array; `OSCdef(\mixVoice)` plays a sample on the voice bus. The heartbeat routine sends `/mix/ready` to port 9000 once per second. Block 6 frees all of it; the blocks 2 of Lessons 05, 06 and 27 restore the unrouted responders.

### 3.7 The effects: `\mixZoneReverb`, `\mixDuck`, `\mixMaster`

Block 3 prepares the spectra: read the Q/A on why the impulse response is prepared (P4). `\mixZoneReverb` runs one `PartConv` per zone and channel on the send bus, each multiplied by √(Lag(weight, 0.3 s)) × wet (read the Q/A above `zoneGains` in block 1; P6(c)). The `Lag` (60 dB in 0.3 s, a time constant of 43 ms) smooths the steps of 0.1 s between `/env/zone` bundles. All four zones run all the time; a zone with weight 0 costs as much as one with weight 1.

`\mixDuck` and `\mixDuckProbe` share one function, so the probe measures the duck by construction: read the Q/A on how `Compander` ducks (P7). The probe passes a constant 1 through the same `Compander`, so its output is the gain. `\mixMaster` is a `Limiter` with 10 ms of lookahead at −1 dBFS.

### 3.8 Faders from loudness: `mix.families`, `tools/mix_nrt.sh`

`mix.families` holds, per family, the fader, the send (`nil`: none), whether the voice ducks it, and the loudness target the fader was measured against:

| Family | Raw loudness | Target | Fader | Send | Ducked |
|---|---|---|---|---|---|
| steps | −29.8 LUFS | −26 LUFS | +3.8 dB | −14 dB | no |
| ambience | −39.1 LUFS | −34 LUFS | +5.1 dB | −10 dB | yes |
| wind | −44.1 LUFS | −36 LUFS | +8.1 dB | none | yes |
| music | −20.2 LUFS | −30 LUFS | −9.8 dB | none | yes |
| voice | −11.9 LUFS | −23 LUFS | −11.1 dB | −12 dB | no |

The raw values come from `stems.wav` of `tools/mix_nrt.sh`: steps four per second at impact 3, crickets at 10 m, a bird at 15 m and the stream at 8 m, the wind bed at strength 0.3 with the detail at 4 m/s, the walk score at intensity 0.5 and density 0.5, the voice line once. The targets are choices: the voice in front (−23 LUFS, R 128's programme level), the steps 3 LU behind it, the music 7 LU behind, ambience and wind as a bed. Neither wind nor music is sent to the reverb: the wind has no source position, and the music is not diegetic (Lesson 27 R2, Lesson 28 R1). Steps and the voice are not ducked: they belong to the player. The tool fails when a fader is more than 0.5 dB from its target.

### 3.9 Which engine plays what: `voice_line.gd`

Read `VoiceLine`'s header: the two engines, the rule (a sound whose material is a recording plays from a sample; a sound that follows the game's state from moment to moment is synthesized), the files it controls, the levels in both engines (P8), and the Q/A on why "auto" waits for `/mix/ready`. The export `sample` is a `VoiceSample` (`voice_sample.gd`): the scene assigns `data/audio/vo_murmur_01.tres`, which holds the imported `.wav` for Godot and the index 0 for `/mix/voice`, so one Data resource names the sample in both engines. `_ready()` registers the handler on `MusicIn` (Lesson 28's `OscReceiver`) and makes the internal players: read the Q/A on plain `AudioStreamPlayer`s. `engine_now()` decides; `play()` sends `/mix/voice` or starts the dry player and every wet player in the same frame, so that they start in the same mix block. `_process()` updates the wet volumes while the line plays, so the reverb follows the player who walks. `wet_volume_db()` is P8(d). `_exit_tree()` stops the players.

The Godot path reaches the same loudness as SuperCollider's because `tools/mix_godot.sh fit` corrects each bus by the voice's measured return (stage 3; P9(c)): with the volumes from impulse energy alone, Godot's returns differed from SuperCollider's by −1.3 (open field), −3.6 (crawl gap), +0.7 (hollow) and +1.0 LU (climbing face). The tone differs: Godot's reverb has no early reflections and its own spectrum.

### 3.10 The root, the scene, the tests, the tools

`src/lessons/mix_and_space.gd` extends Lesson 28's root. Read the Q/A in `_ready()` on why the bus layout is set before `super()`. `_unhandled_input()` reads Shift from the event, as Lesson 27's Shift+Delete. `_update_hud()` places `MixLabel` below `ScoreLabel` and writes the three lines; with Lesson 24's view on, it first cuts `WaterLabel` (read the Q/A) and moves `StreamLabel`, `PlantLabel`, `WindLabel`, `ScoreLabel` and the beat disc up under it. The scene is the Lesson 28 scene with the root renamed `MixAndSpaceLesson`, its script replaced and `bus_layout` assigned; the four `ReverbZone`s; `ZoneAudio` (player and the four zones); `Voice` (the sample `data/audio/vo_murmur_01.tres`, `ZoneAudio`, `MusicIn`, fader −11.1 dB, send −12 dB); `HUD/MixLabel`. Earlier scenes keep Godot's default bus layout.

`test_29_mix_math.gd` checks: `box_weight()` at the center, on the core's corner, at half + fade, at the 0.5 contour, a quarter into the edge (0.84375) and as a product over axes; `composite()` (the hollow's edge alone, the face over the hollow, three zones, sums to 1, ties, clamping), `gains()` with summed power 1, `wet_volume_db()`; `/env/zone` written out byte by byte (40 bytes) and the four-zone bundle (192 bytes) through `OscDecoder`; a(RT60) = 10⁻³, τ = RT60 / (3 ln 10), noise tails of 0.7, 1.2 and 1.8 s measured by T20 and T30 within 2 %; the onset against three values of `Env.at()` printed by sclang; taps, normalization; BS.1770's K-weighting coefficients within 10⁻⁹, a 997 Hz sine at −3.01 LUFS, a gain of −12 dB as −12 LU.

`test_29_mix_scene.gd` runs the scene with the `Osc` autoload pointed at a local socket: the bus layout on the `AudioServer` (Master with the limiter at −1 dB, Voice, four reverb buses with the manifest's predelays, each sending to Master); the four zones on layer 20 with the manifest's ids and names and their collision boxes at the per-axis 0.5 contours; shares of 1 at the centers of the crawl gap and the hollow, in front of the climbing face, and in the open field at the spawn; along a walk from the hollow's center to the face, shares that sum to 1 and a face share that never falls; `/env/zone` bundles of four messages with tags `ifs`, 10 in 60 physics ticks; the voice: "auto" plays in Godot without `/mix/ready`, sends `/mix/voice 0` after a `/mix/ready` arrives over UDP, F11 plays and Shift+F11 cycles; `MixLabel`'s place and its first line under Lesson 24's view, with `WaterLabel` cut to its key line; the input map; no zones in the Lesson 28 scene; the voice fader and send of `ir_manifest.json` in `VoiceLine`'s defaults and in the `Voice` node of every lesson scene from 29 on. (It checked `run/main_scene` until Lesson 30 moved that check to `test_30_registry_scene.gd`.)

`tools/mix_assets.sh [seed]` prints TAP, IR and SAMPLE lines (O2). `tools/mix_nrt.sh [folder] [seed]` prints STEM, ZONE, FADE, DUCK, VOICE and MASTER lines (O3–O6). `tools/mix_godot.sh fit|check [folder]` prints FIT, GODOT and VOICE lines (O7); run `mix_nrt.sh` first with the same folder. None boots the real-time server or plays a sound.

## 4. Run and observe

Open `scenes/lessons/29_mix_and_space.tscn` and press Cmd+R. The player drops onto the stream's south bank, as in Lessons 25–28. Press F7 until `LightLabel` and `MixLabel` show.

- **O1. Zones on the HUD.** Read `MixLabel`'s first line at the spawn. Walk to the hollow, down into the fog, toward the climbing face and back; then to the crawl gap, and crawl through it (F3). Watch the shares: where does a zone begin to take a share, where does it reach 1, and do the shares ever fail to sum to 1? Compare the hollow-to-face walk with P6(b).
- **O2. The impulse responses.** Run `tools/mix_assets.sh`. Read the TAP lines and compare the crawl gap's and the open field's taps with P5. Read the IR lines: T20, T30, r², C50, energy per channel. Compare with P2 and P3(d). Open the four files in an audio editor and listen: which sounds like the space it names?
- **O3. Convolution's delay.** Run `tools/mix_nrt.sh` and read the ZONE lines: the latency of each return, its RT60 and its energy against the wet level. Compare with P1(b) and P4(b).
- **O4. Crossfades.** Read the FADE lines: pink noise through the send while the weights move from the open field to the crawl gap in 20 steps of 0.1 s, once with gains √w and once with gains w. Compare the deepest dips with P6(c) and (d).
- **O5. The duck.** Read the DUCK lines: the depth, attack and release under a square-wave key, then the gain under the voice. Compare with P7. How does the duck under the voice compare with the duck under the test key, and why?
- **O6. Loudness.** Read the STEM, VOICE and MASTER lines. Check the faders of P8(b) and the wet levels of P8(c). Does the full mix reach the limiter's ceiling? How much does its loudness change from zone to zone?
- **O7. Godot against SuperCollider.** Run `tools/mix_godot.sh check` (after `mix_nrt.sh`). Read the GODOT and VOICE lines. Then, in the game, walk into the crawl gap and press F11: without SuperCollider, "auto" plays the line in Godot. Press it in the hollow and in the open field. Which zone's reverb is easiest to hear, and why (P8(c))?
- **O8. Hearing the mix.** Boot the server yourself (`s.boot`), run blocks 1–2 of 05, 06, 25 and 27, blocks 1–4 of 28, then blocks 1–4 of `29_mix.scd`, then start the game. `MixLabel`'s third line turns to "SuperCollider ready". Walk from the open field into the hollow and to the face; crawl into the gap. Press F11 near the stream, with the music playing, and listen to the music and the stream fall under the voice. Run block 5 for the weights, the gains and the node tree. Then press Shift+F11 to force the Godot route and compare the two engines' reverb on the same line in the same place.

## 5. Tweak

Restore each change after the observation. Changes to `29_mix.scd` take effect in the offline tools at their next run (they read the file) and in the live mix when the block is run again. The scene's nodes can be changed in the Remote tab while the game runs.

- **T1. A deeper, slower duck.** In block 1 of `29_mix.scd`, set `mix.duck` to `slopeAbove: 0.1, release: 1.0`. Run `tools/mix_nrt.sh` and read the DUCK lines. Compare with P7(d). How does the voice key's mean gain change?
- **T2. A smaller FFT.** Set `mix.fftSize = 512` and run `tools/mix_nrt.sh`. Read the ZONE and FADE lines. Compare the latency with P4(d). Does the RT60 change? What does the change cost (P4(d))?
- **T3. Without the square root.** In `\mixZoneReverb`, delete `.sqrt` after `.max(0)`. Run `tools/mix_nrt.sh`. The "equal power" line now measures gains w, and the "amplitude" line gains w². Compare with P6(c) and (d). Which lines fail?
- **T4. The Godot route.** In the game, press Shift+F11 until the route reads Godot; play the line in each zone. Then choose the SuperCollider route without SuperCollider running and press F11. What does the player hear, and what would "auto" have done?
- **T5. A hard edge.** Select `CrawlGap/ReverbZone` in the Remote tab and set **Fade Meters** to (0.01, 0.01, 0.01). Crawl through the gap and watch the shares. With SuperCollider running, listen to the reverb as you cross the edge. What does the `Lag` of 0.3 s in `\mixZoneReverb` still smooth?
- **T6. A louder voice.** Set the voice's `targetLufs` to −20 and run `tools/mix_nrt.sh`. Read the STEM line for the voice: which fader would meet the target, and why does the tool fail? Where else is the voice's fader stored? Which copy does `tools/mix_assets.sh` rewrite (the manifest), which copies does no tool rewrite (the scene's `Voice`), and which check notices when they differ?

## 6. Exercises

- **E1 ★ A fifth zone.** Lesson 25 R4 asked what reverb the valley around the stream would have. Add a `ReverbZone` along the stream with its own id and name, a row in `~mix.zones` with a box from the valley's width and depth, render it with `tools/mix_assets.sh`, fit it with `tools/mix_godot.sh fit`, and add it to `ZoneAudio` and `\mixZoneReverb`. Which of the three tools needs no change at all?
- **E2 ★ Duck depth per family.** The wind and the music are ducked alike. Give each ducked family its own depth: one `\mixDuck` per family, or a second duck bus. Measure each depth with a probe in `tools/sc/mix_nrt.scd` (run by `tools/mix_nrt.sh`). Which family needs the deepest duck for the voice to stay intelligible?
- **E3 ★★ Zones from rays.** Lesson 18 R5 asked whether occlusion measures enclosure. Cast 32 rays from the player in fixed directions each 0.1 s, count the hits within 10 m, and derive an enclosure fraction. Use it to blend the open field into a "near rock" zone wherever no box was placed. Compare its value inside the crawl gap, in the hollow and on the open field with the box shares.
- **E4 ★★ Convolution without the delay.** O3 measured 20 ms of latency. Gardner's method convolves the first part of the response without partitions and the rest with them. Convolve the first 1024 samples with a short FFT (`Convolution2` with a small frame, or a sum of delayed taps for the early reflections), the rest with `PartConv` on the response shifted by 1024 samples, and measure the latency and the RT60 with the ZONE method. What does it cost in CPU (block 5, `s.avgCPU`)?
- **E5 ★★ A loudness meter in the game.** Capture the Master bus in Godot (`AudioEffectCapture`), K-weight it with `AudioMeasure.k_filter()` and show the momentary loudness (400 ms) and the short-term loudness (3 s) on the HUD. Play the voice line through the Godot route in each zone and compare with the VOICE lines.
- **E6 ★★ Early reflections in Godot.** Godot's reverb has no early taps, so the crawl gap's C50 differs from the impulse response's +4.8 dB. Add an `AudioEffectDelay` (or several) before the reverb on `Reverb_crawl_gap` with the taps of P5, measure C50 of the bus in `mix_godot.gd`, and compare with the IR line.
- **E7 ★★★ RT60 from geometry.** Sabine's formula gives RT60 = 0.161 V / (S ᾱ) for volume V and surface S with mean absorption ᾱ. Compute each zone's RT60 from its box and plausible absorption for rock, soil and vegetation (Lesson 26 R4). For the hollow, take V and S from the terrain and the rocks around it (the meshes' areas with Lesson 21's halfedge mesh). Compare with the chosen RT60s and explain the difference for the open field, where Sabine's assumptions fail.
- **E8 ★★★ A mix that follows the score.** The faders are fixed. Make the music's fader follow Lesson 28's intensity within ±3 dB, and make the duck's threshold follow the music's loudness, so that the voice stays 7 LU above the music in every section. Measure the voice-to-music difference over a rendered score at three intensities.

## 7. Reflect

- **R1.** The voice line is the one sample of the game. Lesson 30 swaps assets while the game runs. Which sounds of Lessons 05–28 would you replace with recordings, and what would each lose that the synthesized version follows (impact, slope, wind speed, distance)?
- **R2.** The zones are sampled at the player's position, while the listener of Lesson 06 is the camera. In which situations should the reverb follow the camera instead, and what would a third-person camera that hangs outside the crawl gap then hear?
- **R3.** The loudness targets are choices made once. Should the voice stand 7 LU above the music in every place and at every intensity? Who should own these numbers in a team: the composer, the sound designer, a tool?
- **R4.** Godot's reverb matches the impulse responses in decay time and loudness but not in tone or early reflections. A player without SuperCollider hears the Godot route. How much does the difference matter, and what would it cost to convolve in Godot (a GDExtension, an `AudioEffect` written in C++)?
- **R5.** The duck reacts 9 ms after the voice starts. A line the game plans to play could duck before it starts, and Lesson 28's beats arrive with time tags ahead of their sound. Which events in the game are known in advance, and which sounds could lead them?
- **R6.** Lesson 32 builds dialogue boxes. A line of text could carry its own voice sample, loudness and zone. What should the dialogue Resource hold, and which of this lesson's classes would it call?

## 8. Answers

<details><summary>P1</summary>

(a) y[n] = Σ_k h[k] x[n − k]. A single sample of 1 at n = 0 gives y = h: the system's output is its impulse response.

(b) Σ h² = 1 (the mean of the two channels; each channel lies within 2 % of it, O2), times the wet gain squared: 10^(wet/10). −16, −8, −12 and −10 dB. Measured (O3): −16.08, −8.00, −12.00 and −9.97 dB.

(c) For uncorrelated input samples of variance σ², the output is a sum of independent terms h[k] x[n − k], whose variances add: σ² Σ h². By Parseval, Σ h² is the mean of |H(f)|² over all frequencies. An input with its energy in one band receives the mean of |H(f)|² over that band, which can be larger or smaller than Σ h² (P8(c)).

(d) One multiply-add per tap and output sample: 129 664 × 48 000 = 6.2 × 10⁹ per second for one channel of the hollow. All four zones on two channels: (57 664 + 50 432 + 129 664 + 86 464) × 2 × 48 000 = 3.1 × 10¹⁰ per second.
</details>

<details><summary>P2</summary>

(a) a(t) = 10^(−3t / RT60) = e^(−t/τ) with τ = RT60 / (3 ln 10) = RT60 / 6.908: 0.1158 s (open field), 0.1013 s (crawl gap), 0.2606 s (hollow), 0.1737 s (climbing face). The energy a² falls with time constant τ / 2.

(b) `XLine` falls from 1 to 10⁻⁶, 120 dB in amplitude, in 2 RT60 along an exponential: 60 dB in RT60.

(c) At 1.5 RT60 the envelope is 90 dB below its start. The files hold 57 664, 50 432, 129 664 and 86 464 frames (1.201, 1.051, 2.701 and 1.801 s).
</details>

<details><summary>P3</summary>

(a) With h²(t) = A e^(−2t/τ), EDC(t) = (A τ / 2) e^(−2t/τ). In dB, 10 log₁₀ EDC(t) = const − (20 / (τ ln 10)) t = const − (60 / RT60) t. RT60 = −60 / slope (dB per second). T20 measures the time for 20 dB of the line and multiplies by 3.

(b) h is noise: the square of one sample is a random fraction of the envelope, and 10 log₁₀ h² jumps by tens of dB from sample to sample, down to −∞ at zero crossings. The backward sum averages these fluctuations and is monotone. Schroeder showed that it equals the average over many decays of interrupted noise (the reading).

(c) EDC(t) ∝ e^(−2t/τ) − e^(−2T/τ) with T = 1.5 RT60, so e^(−2T/τ) is 10⁻⁹ of the start (−90 dB). At −35 dB, EDC is 10^(−3.5) of the start; the cut subtracts 10⁻⁹, a relative change of 10^(−5.5), 1.4 × 10⁻⁵ dB. The cut does not affect T30.

(d) Energy before 50 ms: (τ/2)(1 − e^(−0.1/τ)); after: (τ/2) e^(−0.1/τ). Ratio e^(0.1/τ) − 1, and 0.1 / τ = 0.3 ln 10 / RT60, so C50 = 10 log₁₀ (10^(0.3/RT60) − 1): +1.37 dB (0.8 s), +2.26 dB (0.7 s), −3.30 dB (1.8 s), −1.09 dB (1.2 s). A predelay moves energy out of the first 50 ms and lowers C50; strong early reflections inside 50 ms raise it. Measured (O2): +0.7, +4.8, −8.0 and −1.3 dB. The crawl gap's taps (2–5 ms, `earlyDb` 0) raise it by 2.5 dB; the hollow's predelay of 30 ms with a rise of 50 ms and its weak early part (`earlyDb` −8) lower it by 4.7 dB.
</details>

<details><summary>P4</summary>

(a) ⌈frames / 1024⌉: 57, 50, 127 and 85 partitions. The hollow's spectrum buffer: 2048 × 127 = 260 096 samples.

(b) The first FFT needs a full partition of 1024 input samples: 1024 samples (21.33 ms) expected. Measured (O3): 960 samples (20.00 ms) in all four zones. The input arrives in control blocks of 64 samples; the FFT runs in the block that completes the partition and its output begins in that same block, whose first sample is number 960: the latency is N/2 − 64.

(c) Per 1024 samples, 127 × 1025 complex multiply-adds (one per partition and bin): 127 per output sample, about 4 × 127 = 508 real multiplications, plus the two FFTs' share, on the order of 2 × 2048 × log₂ 2048 / 1024 = 44 operations per sample. Against 129 664 multiply-adds per sample for direct convolution: more than 200 times fewer.

(d) N = 512: partitions of 256 samples, latency 256 − 64 = 192 samples (4.00 ms; measured in T2). The hollow needs ⌈129 664 / 256⌉ = 507 partitions of 257 bins per 256 samples: 509 complex multiply-adds per sample, four times as many. Shorter partitions lower the latency and raise the cost.
</details>

<details><summary>P5</summary>

(a) Floor: image 2 × 0.4 = 0.8 m away, 2.33 ms, gain 0.8 / 0.8 = 1.0, pan 0. Ceiling: 2 × (0.9 − 0.4) = 1.0 m, 2.92 ms, gain 0.9, pan 0. Side walls: 2 × 0.55 = 1.1 m, 3.21 ms, gain 0.9 / 1.1 = 0.818, pan +1 and −1. The ends reflect nothing. Measured (O2, TAP): 2.33 ms / 1.0 / 0; 2.92 / 0.9 / 0; 3.21 / 0.818 / ±1.

(b) Image at (1.1, 1.0) m off in x and y: distance √(1.1² + 1.0²) = 1.487 m, 4.33 ms, gain 0.9 × 0.9 / 1.487 = 0.545, pan 1.1 / 1.487 = ±0.74. Measured: 4.33 ms / 0.545 / ±0.74. (Side wall and floor: 1.36 m, gain 0.529, the next weaker.)

(c) 3.2 m, 9.33 ms, gain 0.7 / 3.2 = 0.219, pan 0. Measured: 9.33 ms / 0.219 / 0.
</details>

<details><summary>P6</summary>

(a) On the collision box's face, |p_i| − half_i = fade_i / 2: smoothstep(0.5) = 0.5, weight 0.5. A quarter in: smoothstep(0.25) = 3 · 0.0625 − 2 · 0.015625 = 0.15625, weight 0.84375 (test). At the corner, two axes at 0.5: 0.25.

(b) Face first: 0.5. Hollow: 1 × (1 − 0.5) = 0.5. Open field: (1 − 0.5)(1 − 1) = 0 (test). Sum: after the k-th zone the remainder is Π_{j ≤ k} (1 − w_j); each zone takes w_k times the previous remainder, which is the previous remainder minus the new one. The taken parts telescope to 1 − Π (1 − w_j), and the default zone takes Π (1 − w_j).

(c) Gains √(1 − w) and √w on uncorrelated returns of equal power P: (1 − w) P + w P = P for every w. Gains 1 − w and w: ((1 − w)² + w²) P, at w = 0.5 half the power: −3.01 dB.

(d) Powers P and kP, k = 10^0.7 = 5.01. The straight line is (1 − w) P + w k P; the amplitude crossfade gives (1 − w)² P + w² k P. The ratio is smallest at w = 0.31: −3.70 dB. Measured (O4): −0.31 dB for √w (predicted 0) and −4.21 dB for w (predicted −3.70); largest errors against the predicted curves 0.41 and 0.95 dB. The 20 steps and the `Lag` of 0.3 s move the weights along a smoothed staircase, and the level of 0.1 s of noise fluctuates.
</details>

<details><summary>P7</summary>

(a) The key's level is 12 dB above the threshold; the gain is (slopeAbove − 1) × 12 dB = −0.6 × 12 = −7.2 dB. Measured (O5): −7.21 dB.

(b) The follower rises as K (1 − 0.1^(t / 10 ms)) toward the key's level K. 90 % of the depth in dB is −6.49 dB, when the level stands 10.82 dB above the threshold, 0.87 K: 0.1^(t / 10 ms) = 0.13, t = 8.9 ms. Measured: 9.0 ms.

(c) The follower falls as K · 0.1^(t / 350 ms), 20 dB per 350 ms. Within 10 % of the depth (−0.72 dB) once the level is 1.2 dB above the threshold, 10.8 dB down: 350 × 10.8 / 20 = 189 ms. At 0 dB once 12 dB down: 210 ms. Measured: 189 ms and 210 ms.

(d) Slope 0.1: −0.9 × 12 = −10.8 dB. Release 1 s: within 10 % (−1.08 dB) at 1.2 dB above the threshold, 10.8 dB down, 540 ms; at 0 dB after 600 ms. Measured (T1): −10.82 dB, 541 ms, 600 ms.
</details>

<details><summary>P8</summary>

(a) K-weighting raises a 997 Hz tone by about 0.691 dB; the constant cancels it, so that a full-scale sine on one channel (mean square 0.5) reads 10 log₁₀ 0.5 = −3.01 LUFS. Test: −3.010 LUFS.

(b) Fader = target − raw: +3.8, +5.1, +8.1, −9.8, −11.1 dB. Measured (O6): every family within 0.05 dB of its target after its fader.

(c) From impulse energy: send + wet = −28, −20, −24 and −22 dB below the dry voice. Measured (O6): −21.5, −13.4, −18.5 and −17.4 LU, 4.6 to 6.6 LU above the estimate. Filtering white noise to a band and then scaling it to unit energy puts all the energy in the band: inside it |H(f)|² averages about 24 000 Hz / bandwidth, +6.9 dB (open field), +7.5 dB (crawl gap), +6.1 dB (hollow), +4.8 dB (climbing face) for ideal band edges. The voice receives this in-band gain (P1(c)). The measured excesses, 6.5, 6.6, 5.5 and 4.6 LU, follow the same order; the filters' slopes (12 dB per octave) widen the band, which lowers the gain.

(d) The gain in amplitude is √share; 20 log₁₀ √share = 10 log₁₀ share. Share 0.25: −11.1 − 12 − 6.0 = −29.1 dB (test: `wet_volume_db()`).
</details>

<details><summary>P9</summary>

(a) 1/256 = 0.0039 of room size (snapped to 0.001). Bisection needs a decay time that grows with room size, so that the sign of measured − target tells which half holds the match. At room size 0 the decay is 0.701 s with damping 0.5 (measured), above the crawl gap's 0.70 s. The tool measures room size 0 first and, when its decay exceeds the target, bisects with damping 1.0, whose decay at room size 0 (0.635 s) lies below the target. A target below 0.635 s has no match in [0, 1]: every halving keeps the lower half, and the fit ends at room size 0.002 with a decay longer than the target.

(b) The bus volume multiplies the response's energy by 10^(volume/10); with volume −10 log₁₀ E + wet, a unit impulse returns 10^(wet/10), as `\mixZoneReverb` does with a unit-energy response. −15.89, −9.95, −15.28 and −11.91 dB.

(c) The spectrum of the response over the voice's band (P8(c)). The impulse responses concentrate their energy in their filter bands; Godot's reverb has its own frequency response, duller with more damping. The crawl gap, at damping 1.0, needed the largest correction (+3.59 dB).
</details>

<details><summary>P10</summary>

(a) "/env/zone" 9 bytes + 3 zeros = 12; ",ifs" 4 + 4 zeros = 8; the int 4 and the float 4; "crawl_gap" 9 + 3 = 12: 40 bytes (test).

(b) The name changes the size: open_field 10 + 2 = 12 → 40 bytes; crawl_gap 40; hollow 6 + 2 = 8 → 36; climbing_face 13 + 3 = 16 → 44. Bundle: 8 + 8 + 4 × 4 + 40 + 40 + 36 + 44 = 192 bytes (test).

(c) 1920 bytes per second, four times the 480 bytes per second of `/music/controls`.
</details>

<details><summary>P11</summary>

(a) `In.ar` reads zeros from a bus that no synth has written in the current block; `InFeedback.ar` would read the previous block's data, 64 samples (1.33 ms) late. Either way the strip would miss the source.

(b) A synth added later (a footstep, a new emitter) goes into its group with `Synth(..., groups[\source])` and lands before every strip, whatever the moment. With one group, each new synth would need an explicit place relative to the others.

(c) 5 × 2 + 3 × 2 + 1 = 17 channels (block 1 prints the count).
</details>

<details><summary>O1</summary>

`test_29_mix_scene.gd` reads shares of 1.00 at the centers of the crawl gap and the hollow, in front of the climbing face and at the spawn (open field). Sampled in 21 steps from the hollow's center (5.5, 0.9, 43.5) to the face zone's center (5.5, 2.26, 46.0) with a scratch harness: the hollow holds 1 to z = 44.0; the face's share rises over the next meter (its fade) through 0.157, 0.5 at z = 44.5 and 0.844 to 1 at z = 45.0; the hollow's share falls by the same amount; the open field stays at 0. From the hollow's center toward −x: hollow 1 to 5 m (its core), 0.844 at 5.5 m, 0.5 at 6 m (the fog volume's side), 0.156 at 6.5 m, 0 at 7 m, where the open field takes all. In the crawl gap the share rises over 0.6 m across and 1.2 m along the passage; the zone's priority 3 paints over the others.
</details>

<details><summary>O2</summary>

| Zone | Frames | T20 | T30 | C50 | Energy L / R | Peak |
|---|---|---|---|---|---|---|
| open field | 57 664 | 0.797 s (−0.4 %, r² 0.9999) | 0.803 s (+0.4 %) | +0.7 dB | 0.981 / 1.019 | −9.1 dBFS |
| crawl gap | 50 432 | 0.702 s (+0.3 %, r² 0.9999) | 0.702 s (+0.3 %) | +4.8 dB | 1.000 / 1.000 | −14.8 dBFS |
| hollow | 129 664 | 1.811 s (+0.6 %, r² 1.0000) | 1.812 s (+0.7 %) | −8.0 dB | 1.001 / 0.999 | −13.4 dBFS |
| climbing face | 86 464 | 1.204 s (+0.3 %, r² 0.9999) | 1.199 s (−0.1 %) | −1.3 dB | 1.007 / 0.993 | −10.4 dBFS |

No NaN. Every T20 and T30 lies within 0.7 % of its target, inside the 5 % at which `mix_measure.gd` fails (section 3.2). The energies sum to 2 (the mean of left and right is scaled to 1). The six strongest taps per zone (delay, gain, pan): crawl gap as in P5; open field one tap, 9.33 ms / 0.219; hollow 9.33 ms / 0.187 (floor), 26.24 ms / 0.033 twice (the ends, 9 m), 27.85 ms / 0.019, 34.99 ms / 0.025 at ±1 (the side walls, 12 m); climbing face 11.66 ms / 0.213 (the face at 2 m), 9.33 ms / 0.187 (floor), 14.93 ms / 0.100 (face and floor). The voice line: 100 864 frames (2.101 s), raw peak −26.3 dBFS, written at −1 dBFS. A second run with seed 29 writes the same samples; libsndfile's PEAK chunk holds a time stamp, so the files' bytes differ.
</details>

<details><summary>O3</summary>

```
ZONE open_field    latency 960 samples (20.00 ms), RT60 0.797 s (target 0.80 s, -0.4 %), energy -16.08 dB (wet -16 dB)
ZONE crawl_gap     latency 960 samples (20.00 ms), RT60 0.702 s (target 0.70 s, +0.3 %), energy -8.00 dB (wet -8 dB)
ZONE hollow        latency 960 samples (20.00 ms), RT60 1.811 s (target 1.80 s, +0.6 %), energy -12.00 dB (wet -12 dB)
ZONE climbing_face latency 960 samples (20.00 ms), RT60 1.204 s (target 1.20 s, +0.3 %), energy -9.97 dB (wet -10 dB)
```

The latency is P4(b). It adds to each zone's predelay (6–30 ms) before the first reflection is heard. The RT60s of the returns equal those of the files (O2).
</details>

<details><summary>O4</summary>

```
FADE equal power (gains sqrt w)  open -51.4 dB, gap -44.4 dB, deepest dip below the power line -0.31 dB (predicted -0.00 dB), largest error against prediction 0.41 dB
FADE amplitude (gains w)         open -51.2 dB, gap -44.0 dB, deepest dip below the power line -4.21 dB (predicted -3.70 dB), largest error against prediction 0.95 dB
```

The gap returns 7.0 dB more than the open field (P6(d)). The equal-power crossfade holds the power line within 0.4 dB; the amplitude crossfade sags by 4 dB a third of the way across.
</details>

<details><summary>O5</summary>

```
DUCK test key -14.0 dBFS: depth -7.21 dB (predicted -7.21 dB), tone -7.21 dB, attack (90 % in dB) 9.0 ms, release (90 %) 189 ms, back to 0 dB after 210 ms (attack 10 ms, release 350 ms set)
DUCK voice key: mean gain -3.03 dB, deepest -5.28 dB over 5.0-7.2 s
```

The tone (a 220 Hz sine at −20 dBFS through `\mixDuck`) falls by the probe's depth. The voice key is shallower. The voice after its fader peaks at −12.1 dBFS on the key (raw peak −1.0 dBFS, fader −11.1 dB), 13.9 dB above the threshold, but these peaks are short pulses of the glottal wave, and the follower, rising with a 10 ms clamp, does not reach them: the deepest gain, −5.28 dB, corresponds to a followed level 8.8 dB above the threshold (−5.28 / 0.6). Between syllables the level falls below the threshold and the gain recovers.
</details>

<details><summary>O6</summary>

```
STEM steps    raw -29.8 LUFS, fader +3.8 dB -> -26.0 LUFS, target -26 LUFS (fader for target +3.8 dB), peak -8.7 dBFS
STEM ambience raw -39.1 LUFS, fader +5.1 dB -> -34.0 LUFS, target -34 LUFS (fader for target +5.1 dB), peak -26.9 dBFS
STEM wind     raw -44.1 LUFS, fader +8.1 dB -> -36.0 LUFS, target -36 LUFS (fader for target +8.1 dB), peak -31.4 dBFS
STEM music    raw -20.2 LUFS, fader -9.8 dB -> -30.0 LUFS, target -30 LUFS (fader for target -9.8 dB), peak -12.2 dBFS
STEM voice    raw -11.9 LUFS, fader -11.1 dB -> -23.0 LUFS, target -23 LUFS (fader for target -11.1 dB), peak -1.0 dBFS
VOICE dry -23.2 LUFS
VOICE open_field    wet -44.7 LUFS (-21.5 LU against dry)
VOICE crawl_gap     wet -36.6 LUFS (-13.4 LU against dry)
VOICE hollow        wet -41.7 LUFS (-18.5 LU against dry)
VOICE climbing_face wet -40.6 LUFS (-17.4 LU against dry)
MASTER peak -4.21 dBFS (ceiling -1 dBFS), integrated -23.3 LUFS
MASTER open_field    0.0-3.5 s: -24.1 LUFS
MASTER crawl_gap     3.5-7.0 s: -22.8 LUFS
MASTER hollow        7.0-10.5 s: -22.8 LUFS
MASTER climbing_face 10.5-14.0 s: -23.6 LUFS
```

The wet levels: P8(c). The master peaks 3.2 dB under the ceiling, so the limiter does not act in this render. Its loudness changes by 1.3 LU from section to section (−24.1 to −22.8 LUFS); the voice, at 6 s, falls in the crawl gap's section.
</details>

<details><summary>O7</summary>

```
GODOT open_field    RT60 0.799 s (target 0.80 s, -0.1 %), impulse energy -14.76 dB (wet -16 dB)
GODOT crawl_gap     RT60 0.700 s (target 0.70 s, +0.0 %), impulse energy -4.41 dB (wet -8 dB)
GODOT hollow        RT60 1.795 s (target 1.80 s, -0.3 %), impulse energy -12.79 dB (wet -12 dB)
GODOT climbing_face RT60 1.200 s (target 1.20 s, +0.0 %), impulse energy -10.95 dB (wet -10 dB)
VOICE dry: Godot -22.7 LUFS, SuperCollider -22.7 LUFS (+0.0 LU)
VOICE wet open_field    Godot -44.3 LUFS, SuperCollider -44.3 LUFS (+0.0 LU)
VOICE wet crawl_gap     Godot -36.2 LUFS, SuperCollider -36.2 LUFS (-0.0 LU)
VOICE wet hollow        Godot -41.5 LUFS, SuperCollider -41.5 LUFS (+0.0 LU)
VOICE wet climbing_face Godot -40.2 LUFS, SuperCollider -40.2 LUFS (-0.0 LU)
```

The impulse energies differ from the wet levels by the voice corrections of section 3.4: the buses match the voice's loudness, not the impulse's energy. The measurement window starts 0.25 s into each zone's segment, so the levels differ from those of O6 by 0.2–0.5 LU. The check took 48 s; `fit` took about 2 min 20 s. The crawl gap is the easiest to hear: its return is 13.4 LU below the dry line against 17.4–21.5 LU elsewhere (P8(c)).
</details>

<details><summary>O8</summary>

The live mix needs your ears; the tools do not boot the real-time server. Block 5 prints the weights (the shares last received), the reverb gains √w, each family's fader, send, duck flag and target, the duck's settings, and the node tree: the four groups with the source synths, five strips, the duck and the reverb, and the master. The duck under the voice is O5's: about 3 dB on average, 5 dB at its deepest.
</details>

<details><summary>T1</summary>

```
DUCK test key -14.0 dBFS: depth -10.82 dB (predicted -10.82 dB), tone -10.82 dB, attack (90 % in dB) 9.0 ms, release (90 %) 541 ms, back to 0 dB after 600 ms (attack 10 ms, release 1000 ms set)
DUCK voice key: mean gain -6.44 dB, deepest -9.33 dB over 5.0-7.2 s
```

P7(d). The voice key's mean gain doubles in dB (−3.03 to −6.44): the steeper slope deepens the duck, and the release of 1 s holds it through the gaps between syllables.
</details>

<details><summary>T2</summary>

Latency 192 samples (4.00 ms) in all four zones; RT60 and energy unchanged (0.797, 0.702, 1.811, 1.204 s). The FADE dips move by less than 0.1 dB (−0.36 and −4.12 dB). The cost: P4(d).
</details>

<details><summary>T3</summary>

```
FADE equal power (gains sqrt w)  open -51.4 dB, gap -44.4 dB, deepest dip below the power line -3.76 dB (predicted -0.00 dB), largest error against prediction 3.76 dB
FAIL equal power (gains sqrt w) crossfade differs from prediction by 3.76 dB
FADE amplitude (gains w)         open -51.2 dB, gap -44.0 dB, deepest dip below the power line -10.20 dB (predicted -3.70 dB), largest error against prediction 6.61 dB
FAIL amplitude (gains w) crossfade differs from prediction by 6.61 dB
```

The first line now measures gains w: −3.76 dB against P6(d)'s −3.70. The second measures gains w²: ((1 − w)⁴ + k w⁴) / ((1 − w) + k w) is smallest at w = 0.40, −10.04 dB (computed with k = 10^0.7). Both lines fail: the tool's predictions assume the square root.
</details>

<details><summary>T4</summary>

Godot route: the line plays with the zone's Godot reverb in every zone. SuperCollider route without SuperCollider: `/mix/voice 0` goes to port 57120 and nothing answers; the player hears nothing. "Auto" would have played in Godot, because no `/mix/ready` arrived within 2.5 s (the scene test checks both cases).
</details>

<details><summary>T5</summary>

The crawl gap's share jumps between 0 and 1 within a centimeter of the passage's box. `Lag`'s time is the time to come within 60 dB of the target (SuperCollider help, `Lag`): a one-pole filter with time constant 0.3 / 6.908 = 43 ms. Each jump becomes a glide of 0.3 s, so the reverb does not click; but the change follows the moment of crossing, not the distance into the passage. `VoiceLine`'s Godot path has no lag: its wet volumes jump with the share.
</details>

<details><summary>T6</summary>

The STEM line reports the fader for the target as −20 − (−11.9) = −8.1 dB and fails, since the table's fader (−11.1 dB) is 3.0 dB from it. The voice's fader lives in three places: `mix.families` (SuperCollider, the source), `ir_manifest.json` (`voice_gain_db`, written by `tools/mix_assets.sh` from the table, read by `tools/mix_godot.sh`), and the copies in Godot: the `Voice` node of each scene from Lesson 29 on (`volume_db`), `VoiceLine`'s default, and from Lesson 32 `DialogueSound.blip_volume_db`. `tools/mix_godot.sh check` builds its own `VoiceLine` from the manifest's values and loads no scene, so it follows the manifest. No tool rewrites the Godot copies. `test_29_mix_scene.gd` (and `test_32_dialogue_scene.gd` for the blip) compare them with the manifest, so after a change to `mix.families` and a rerun of `tools/mix_assets.sh` the tests fail until every copy follows. A Resource read by both the scene and the tools would hold it in one place.
</details>
