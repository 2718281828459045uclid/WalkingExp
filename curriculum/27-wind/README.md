# Lesson 27. Wind

Lesson scene: `game/scenes/lessons/27_wind.tscn`. Open it and press **Cmd+R** (Run Current Scene; F6 on Windows and Linux). **Cmd+B** (Run Project; F5 on Windows and Linux) runs the newest lesson's scene instead (`run/main_scene`). The scenes of Lessons 00–26 are unchanged.

## 1. Orientation

The 7022 plants of Lesson 26 stand still, and the wind of Lesson 06 is a direction and a strength computed from the player's height. This lesson makes one wind field for the whole scene, bends every plant by it in the vertex shader, and drives the audio from the same field. It asks six questions:

1. How is a wind field built that looks like gusts sweeping over the ground, and how far apart in space and time are two points of it alike? (noise from travelling waves, correlation; P1–P4)
2. How does a stem answer the wind? (the damped harmonic oscillator, natural frequency from length, step and sinusoidal response, resonance; P5–P7)
3. How can a vertex shader, which remembers nothing from one frame to the next, show an oscillator? (the steady state; P8, P9)
4. How do one CPU and thousands of shader runs read the same wind? (global shader parameters, precision; P10)
5. How does Lesson 24's designed wind combine with the gusts? (P11)
6. What does the audio need from the field, and what can Lesson 06's `/wind` not carry? (P12)

The method: `WindField` (a Resource) draws eight plane waves from a seed; `WindDriver` (a node) advances each wave's phase every frame on the CPU and sends the waves, the base wind and a map of Lesson 24's designed field to every shader as global shader parameters. `shaders/wind/wind_field.gdshaderinc` evaluates the field on the GPU; `WindMath` evaluates the same formulas in GDScript from the same values. `plant_wind.gdshader` treats each plant, each branch and each leaf as a damped oscillator and computes its exact steady response to the waves in `vertex()`; `SwayingPlantField`, a subclass of Lesson 26's `PlantField`, gives each layer its stiffness through instance uniforms and integrates one sample plant per layer on the CPU (`StemOscillator`) to check the shader's formula. `FieldWindReporter` makes Lesson 06's reporter send `/wind` from the field; `WindAudioReporter` sends `/env/wind` with what `/wind` cannot carry, and `audio/supercollider/27_wind.scd` turns it into leaf rustle, edge tones and a gust swell.

Goal served (`plan.md`): "a natural environment with rocks, vegetation, flowing water ...", "diagetic audio using physical simulation and synthesis to create natural sounds", and "beautiful lighting that remains performant".

Files:

| File | Role |
|---|---|
| `game/src/wind/wind_field.gd`, `game/data/wind/valley_wind.tres` | `WindField` (Resource): base wind, gust amount, wavelengths, spread, drift, spectrum exponent, seed; `build_waves()`, `advection_velocity()`, `omegas()`, `phases_at()`, `pack()`. |
| `game/src/wind/wind_math.gd` | `WindMath` (static): the field and the stem response on the CPU, function for function the shader include: `design_velocity()`, `mean_velocity()`, `gust()`, `velocity()`, `gain()`, `lag()`, `response()`, `response_rate()`, `amplification()`, `bend()`, `plant_frequency()`; `GLOBAL_NAMES`. |
| `game/src/wind/wind_driver.gd` | `WindDriver` (Node): the scene's one wind. Strength (Delete), phases, the design map, `globals` sent with `RenderingServer.global_shader_parameter_set()`; `sample()`, `describe()`. |
| `game/shaders/wind/wind_field.gdshaderinc` | The 14 `global uniform`s and the wind functions on the GPU. |
| `game/project.godot` | `[shader_globals]`: the 14 globals with types and defaults; input action `cycle_wind_strength` (Delete); `run/main_scene`. |
| `game/src/wind/stem_oscillator.gd` | `StemOscillator`: x'' + 2ζωx' + ω²x = f integrated by semi-implicit Euler or RK4; closed forms (`step_response()`, `resonance_frequency()`, `peak_gain()`, `settling_time()`). |
| `game/src/wind/stem_response.gd`, `game/data/wind/grass_sway.tres`, `scrub_sway.tres`, `tree_sway.tres` | `StemResponse` (Resource): natural frequency, damping, bend of a layer's plants and branches; flutter. |
| `game/shaders/plants/plant_wind.gdshader`, `game/data/plants/plant_wind_material.tres` | Lesson 26's plant shader with the wind in `vertex()` and three wind views. Lesson 26's fragment part is copied unchanged. |
| `game/src/wind/swaying_plant_field.gd` | `SwayingPlantField` (extends `PlantField`): instance uniforms per layer, extra cull margins, each plant's phase kept, sample plants followed on the CPU; wind views (Shift+Delete). |
| `game/src/audio/field_wind_reporter.gd` | `FieldWindReporter` (extends Lesson 06's `SpatialAudioReporter`): `/wind` from the field at the listener. |
| `game/src/audio/wind_audio_reporter.gd` | `WindAudioReporter`: `/env/wind speed gust foliage edge` (speed the mean \|U\|, gust g). |
| `audio/supercollider/27_wind.scd` | SynthDef `\windDetail` (rustle, edge tones, swell) and its responders. |
| `game/src/lessons/wind.gd` | Scene root. Extends `plants_from_rules.gd` (Lesson 26); **Delete**, **Shift+Delete**; writes `HUD/WindLabel`. |
| `game/scenes/lessons/27_wind.tscn` | The Lesson 26 scene with `Wind`, `WindAudio`, `HUD/WindLabel`; `Plants` and `SpatialReporter` with the subclasses. |
| `tools/wind.sh`, `tools/godot/wind.gd` | Measurements (P answers, O3–O5, O7, the Tweak answers). Headless. |
| `tools/wind_gpu.sh`, `tools/godot/wind_gpu.gd` | The shader's wind read back from the GPU and compared with `WindMath` (O2); frame time (O6). Windowed. |
| `tools/wind_nrt.sh`, `tools/sc/wind_nrt.scd` | Offline render of block 1 of `27_wind.scd`: levels, click rates, edge-tone pitch (O8). |
| `game/tests/test_27_wind_math.gd`, `test_27_wind_scene.gd` | Tests (section 3.8). |
| `docs/decisions/0027-shared-wind-field.md` | Why travelling waves, global shader parameters, phases from the CPU, a stateless steady-state oscillator, a CPU copy, and a second OSC message. |

Controls, in the running game: **Delete** cycles the wind strength s: windy (2, the start), gale (3), calm (0), as designed (1). **Shift+Delete** cycles the wind views of the plants, drawn as emitted color on Lesson 26's ramp from dark blue (0) through green to yellow (1): off; gust factor 1 + g at each plant's root (ramp over 0 to 2); bend angle over the limit of 1.2 rad; dynamic amplification of each plant (ramp over 0 to 2; above 1 near resonance, P7). A wind view covers Lesson 26's views (Home) while it is on. Every key of the Lesson 26 scene still works. No standard gamepad button is free; the keys have none.

The HUD label `WindLabel` sits below Lesson 26's `PlantLabel` and is shown with it (F7 swaps the labels with the other lessons' labels). Its first line: the keys, the strength, the speed at which the gusts travel, the weight of Lesson 24's design (or "uniform until Lesson 24's design" in the first seconds), the wind view. The second: the wind at the player (speed, compass direction toward which it blows, gust factor g), then the values of the audio, which are computed at the listener, the camera a few meters behind the player ("at the camera"): |w| there, the `/wind` strength sent to SuperCollider (|w| / 12 m/s), the foliage and edge values of `/env/wind`. The third: for the sample plant of each layer, the bend the shader shows and the bend integrated on the CPU, and the plant's natural frequency. While Lesson 24's `WaterLabel` is shown (Space), `WindLabel` keeps its first line only.

Reading:

- Jos Stam, "Stochastic Dynamics: Simulating the Effects of Turbulence on Flexible Structures", *Computer Graphics Forum* 16(3), 1997 (Eurographics '97): a turbulent wind as a sum of modes with a Kolmogorov spectrum, and the modal response of a structure to it, evaluated in the frequency domain. The closest source of this lesson's method.
- Mikio Shinya, Alain Fournier, "Stochastic Motion: Motion Under the Influence of Wind", *Computer Graphics Forum* 11(3), 1992 (Eurographics '92): wind as a random field, plants as damped oscillators driven by it.
- Jerry Tessendorf, "Simulating Ocean Water", SIGGRAPH course notes, 2001: a surface as a sum of waves with a spectrum; the same idea for water.
- A. P. French, *Vibrations and Waves*, W. W. Norton, 1971: chapter 3 (free vibrations, damping) and chapter 4 (forced vibrations, resonance).
- G. I. Taylor, "The Spectrum of Turbulence", *Proceedings of the Royal Society of London A* 164, 1938, 476–490: frozen turbulence (a pattern carried by the mean flow).
- A. N. Kolmogorov, "The local structure of turbulence in incompressible viscous fluid for very large Reynolds numbers", *Doklady Akademii Nauk SSSR* 30, 1941 (English: *Proceedings of the Royal Society of London A* 434, 1991, 9–13): the −5/3 spectrum.
- V. Strouhal, "Über eine besondere Art der Tonerregung", *Annalen der Physik und Chemie* 241(10), 1878, 216–251: the Aeolian tone of a wire or rod in an airstream (vortex shedding), f = St u / d. This lesson calls the tone of air past a rock edge or twig an edge tone in this Aeolian sense; in acoustics "edge tone" also names the tone of a jet striking a wedge, which follows other laws.
- Tiago Sousa, "Vegetation Procedural Animation and Shading in Crysis", *GPU Gems 3*, chapter 16, Addison-Wesley, 2007: vertex-shader bending of plants with per-vertex weights.
- Kurt Pelzer, "Rendering Countless Blades of Waving Grass", *GPU Gems*, chapter 7, Addison-Wesley, 2004.
- Godot documentation: "Shading language", sections "Global uniforms" and "Per-instance uniforms"; class reference `RenderingServer.global_shader_parameter_set()`.

Full entries: `docs/references.md`.

No earlier exercise is solved here. Lesson 24 R2 (design the wind as Lesson 24 did, take its co-exact part, or animate it) stays a question: this lesson takes Lesson 24's designed field as it is, the exact part included, as the map M(p), and adds the animation on top. Lesson 26 E5 (trees and the player) stays open: the plants have no collision. Lesson 06 E5 (per-emitter send rates) stays open: `/env/wind` has its own reporter and rate. Among earlier scripts and tests, `test_26_plants_scene.gd` alone changed in behavior: it hands its `run/main_scene` check to `test_27_wind_scene.gd`, and Lesson 26's section 3.9 says so. Earlier texts changed where this lesson made them stale: decision 0026 and Lesson 26's known limits in `docs/architecture.md` note that Delete is now taken; Lesson 06's and Lesson 24's known limits say where the Lesson 27 scene uses the wind; decision 0003's list of message classes names the fixed `/env/wind` arguments; the header of `tools/godot/capture.gd` names `WindDriver`.

Earlier questions that point here: Lesson 06 R3 (what a wind field must provide to the audio), Lesson 20 R4 (triplanar mapping on moving plants), Lesson 24 R2 (how to design the wind field), Lesson 25 R2 (wind ripples on the water), Lesson 26 R1 and P11 (which channels of the encoding the wind reads). Reread them before section 3.

## 2. Predict

Work these on paper before reading the code. The scene's values: base wind U0 = (2, 0.2) m/s; eight waves with wavelengths between 4 and 48 m, directions within ±35° of U0, gust standard deviation 0.2, drift ±0.15; strengths 0, 1, 2, 3; grass 1.8 Hz with ζ = 0.3, scrub 1.2 Hz with ζ = 0.15, trees 0.5 Hz with ζ = 0.1 (at scale 1); reference speed 8 m/s.

- **P1. A sum of waves.** The gust factor is g(p, t) = Σ_k a_k cos(ψ_k), ψ_k = K_k · p + θ_k − Ω_k t, with eight starting phases θ_k drawn with uniform density from [0, 2π). (a) Over a random phase, what are the mean and the variance of one term a cos ψ? (b) Independent phases add variances. What must Σ a_k² be for a standard deviation of 0.2? (c) What bound on |g| follows from the amplitudes? The scene's amplitudes sum to 0.777; how close to it do you expect the measured extremes to come? (d) A sum of many independent terms is close to Gaussian. Estimate the probability that g < −0.5 for a standard deviation of 0.2. Why does the event g < −0.5 matter for a force proportional to 1 + 2g?
- **P2. Correlation in space.** C(r) = ⟨g(p) g(p + r)⟩, averaged over p and t. (a) Show that C(r) = Σ_k (a_k² / 2) cos(K_k · r). Which cross terms vanish, and why? (b) All wave vectors lie within ±35° of the wind. Along the wind, how far apart are two points before their gusts are unrelated (the first zero of C)? Across the wind? Which is longer, and why? (c) What would C(r) look like with one wave? What do eight waves of different wavelengths and directions buy?
- **P3. Correlation in time.** (a) At a fixed point, show that C(τ) = ⟨g(p, t) g(p, t + τ)⟩ = Σ_k (a_k² / 2) cos(Ω_k τ). (b) Taylor's frozen turbulence: a pattern carried without change by a velocity V satisfies g(p, t) = g(p − V t, 0). Show that this requires Ω_k = K_k · V. (c) The scene uses Ω_k = (K_k · V)(1 + ε_k), ε_k within ±0.15. Follow a point that moves with V. Show that its correlation is Σ (a_k² / 2) cos(ε_k K_k · V τ). What happens with ε = 0? (d) At strength 2 (V about 4 m/s along U0), what is the period at a fixed point of the 4.3 m wave and of the 42 m wave?
- **P4. The spectrum.** Kolmogorov: in the inertial range the energy per unit wavenumber falls as E(k) ∝ k^(−5/3). The wavelengths are spaced by a constant ratio c, so wave k stands for the band [k, c k] of wavenumbers. (a) Show that the energy in such a band is proportional to k^(−2/3), so that a_k ∝ k^(−1/3) ∝ λ^(1/3). (b) The scene's longest wave is 42.4 m, its shortest 4.30 m. What is the ratio of their amplitudes? (c) With all amplitudes equal (exponent 0), would the first zero of C along the wind move closer or farther?
- **P5. A stem.** A stem bent by an angle θ about its root has moment of inertia I, a spring torque −k θ, a damping torque −c θ', and the wind's torque τ(t). (a) Write the equation of motion and bring it to θ'' + 2ζωθ' + ω²θ = τ / I. Express ω and ζ by I, k and c. (b) Without wind and for 0 < ζ < 1, show that θ = A e^(−ζωt) cos(ω_d t + φ) with ω_d = ω √(1 − ζ²). After what time has the envelope fallen to 1 %? Compute it for the three layers. (c) A wind that switches on at t = 0 with the torque I ω² (static angle 1): show that θ(t) = 1 − e^(−ζωt) (cos ω_d t + ζ / √(1 − ζ²) sin ω_d t), and that the first overshoot is e^(−πζ / √(1 − ζ²)). Compute it for ζ = 0.3, 0.15, 0.1.
- **P6. Frequency from length.** (a) A slender cantilever of length L, Young's modulus E, density ρ, cross-section A and second moment I_A has the first natural frequency ω₁ = (1.875)² √(E I_A / (ρ A)) / L². For a solid round stem of radius r (I_A = π r⁴ / 4), show that ω₁ ∝ r / L². Doubling the length at the same radius changes ω by which factor? (b) Lesson 26 scales each plant by s in every direction, so r and L both grow by s. Show that ω ∝ 1 / s. A grass tuft of scale 0.42 against one of 1.3: ratio of frequencies? (c) The shader turns a vertex at root weight u by θ u about the root. For a straight vertical stem of length L, show that the sideways offset of a point at height u L is about θ L u² for small θ. What is the slope at the ground? How does a rigid turn (offset θ L u) differ?
- **P7. A sinusoidal wind.** (a) Drive the oscillator with ω² cos(Ω t). Try θ = Re(X e^(iΩt)) and show that the steady state is |H| cos(Ω t − φ) with |H| = ω² / √((ω² − Ω²)² + (2ζωΩ)²) and φ = atan2(2ζωΩ, ω² − Ω²). (b) Show that |H| is largest at Ω = ω √(1 − 2ζ²), with the peak value 1 / (2ζ √(1 − ζ²)), and that it exists for ζ < 1/√2. Evaluate both for ζ = 0.1 and ζ = 0.3. (c) What are |H| and φ at Ω → 0, at Ω = ω, and at Ω = 2ω? Describe the three regimes in words: what does the stem do relative to the wind? (d) Wave k passes a fixed point with the frequency Ω_k. For a tree at 0.5 Hz and the waves at strength 2 (P3(d)), which waves fall near its resonance?
- **P8. Without memory.** (a) A vertex shader runs once per vertex per frame and writes nothing that survives the frame. Why can it not integrate θ'' = ... step by step? (b) The force is a sum of waves plus a constant. Why is the steady response the sum of the responses to each term (P7), and why is it the motion that every start converges to? How long until a start is forgotten (P5(b))? (c) What does the shader show at the moment the strength changes, and what would a real stem do? (d) Drag grows as |w| w = |U| U (1 + g)². The shader keeps 1 + 2g. What does dropping g² do to the mean bend (use P1(b))? In what fraction of space and time is 1 + 2g negative (P1(d))?
- **P9. Flutter.** A leaf of width d in a wind u sheds vortices at about f = 0.2 u / d (Strouhal). (a) For a 3 cm leaf at 4 m/s, what is f? The shader uses 2–6 Hz. (b) `wind_time` wraps at 64 s, so that it stays small in 32 bits. sin(2π f t) at the wrap jumps from sin(2π f · 64) to sin(0). Show that there is no jump when 64 f is an integer. What jump does f = 2.03 Hz give? (c) Why is flutter a sine and not an oscillator driven by the gusts?
- **P10. Precision.** (a) A 32-bit float has 24 significant bits. What is the spacing of neighboring values near 2π, near 100 and near 21 600? (b) The phase of wave k could be computed in the shader as θ_k − Ω_k t from the time t. After an hour at Ω = 6 rad/s, how large is Ω t, and how coarse are its steps? Compare with the change of phase per frame at 60 frames per second. (c) The CPU instead advances P_k ← P_k − Ω_k dt in 64 bits, wraps it to [0, 2π), and sends P_k. What is the largest rounding when it is stored in 32 bits? (d) Why does stepping the phases also help when the strength changes?
- **P11. Design and gusts.** U(p) = s ((1 − β) U0 + β M(p)), w = U (1 + g), with M Lesson 24's designed field. (a) Why multiply by (1 + g) instead of adding a gust velocity? What happens at a point where M = 0? (b) The waves travel with a single velocity V = s ((1 − β) U0 + β M̄), M̄ the area mean of M. Why not with the local U(p)? (c) M is stored at the 33 × 33 vertices of Lesson 24's design mesh, 4 m apart. Why place the texels on those vertices rather than resample the field onto a finer grid? (d) A GPU's linear texture filter rounds its weight to 1/256 on this machine. What error does that give between two texels that differ by 4 m/s, and why does the shader interpolate by hand?
- **P12. What the audio needs.** Lesson 06 sends `/wind strength az`, the strength clamped to [0, 1]. (a) An edge tone sounds at f = 0.2 u / d. Which quantity must reach SuperCollider for its pitch? At 6 m/s, what are the pitches for d = 4 mm and 6.5 mm? (b) Can the strength of `/wind` tell a steady 6 m/s from a mean of 5 m/s with a gust of +0.2? Why might the sound need both? (c) Leaves rustle where plants stand; wind whistles near rock. Which of these does the field know, and which must come from elsewhere? (d) Count the bytes of one `/env/wind` message with four floats. At 10 per second, how many bytes per second?

## 3. Read

### 3.1 The field: `wind_field.gd`, `wind_math.gd`

`WindField`'s header gives the formula of g and the Q/A on waves against scrolling fBm: a wave has one frequency at a fixed point, which an oscillator answers with the same frequency (P7), and the correlation of the field follows from the list of waves (P2). `build_waves()` draws, per wave, a wavelength in its log stratum (read the Q/A), a direction within the spread, a starting phase, a drift, and an amplitude λ^amplitude_exponent; the second Q/A normalizes the amplitudes to the variance gust_amount² (P1(b)). `advection_velocity()` is P11(b); `omegas()` is P3(c); `phases_at()` gives the phases for a constant Ω (the tests and tools use it; the driver steps instead, P10(d)). `pack()` builds the Dictionary of global values, keyed by the names of `WindMath.GLOBAL_NAMES`: `wind_mean` = (U0.x, U0.z, β, s), the waves in two lanes of four, and `wind_time` wrapped at 64 s.

`WindMath`'s header states the field and the stem equation, and the Q/A on how a GDScript function and a shader function can be the same: both read the same Dictionary. Compare each function with its namesake in the include (section 3.3). `design_velocity()` has the Q/A on interpolating by hand (P11(d)). `gust(globals, p, tau)` shifts the time by tau from the phases in the Dictionary; the integrator reads the force between frames through it. `gain()` and `lag()` are P7(a); `response()` is the shader's formula; `response_rate()` its time derivative, used to start an integrator on the steady state; `amplification()` the RMS of the response over the RMS of the force (the third wind view); `plant_frequency()` P6(b).

### 3.2 The driver and the global parameters: `wind_driver.gd`, `project.godot`

Read the header: what the node reads and whom it serves, the order in a frame (process priority −1, so the wind is current when the plants and the root read it), and the Q/A on sending phases instead of time (P10). `_ready()` builds the waves and sets an empty 1 × 1 map, so that the sampler is never unset. `advance()` builds the design map once Lesson 24's `SurfaceFlow` is ready, fades β in over `design_fade_seconds`, steps the phases (read the Q/A), and sends every value with `RenderingServer.global_shader_parameter_set()`. `build_design_map()` copies the (x, z) parts of the design's vertex vectors into `design_map` and into an RGF texture (read the Q/A on texels at the vertices, P11(c)). `sample()` returns U, g and w at a world point.

Open `game/project.godot` and find `[shader_globals]`: 14 entries, each with a type and a default value. A `global uniform` must be declared there before any shader that uses it can compile. The entries were written by a script that calls `ProjectSettings.set_setting("shader_globals/<name>", {"type": ..., "value": ...})` and `ProjectSettings.save()`, the same path as Project Settings → Shader Globals in the editor. One call of `global_shader_parameter_set()` reaches every material of every shader that declares the name. The renderer keeps the values on the GPU; `RenderingServer.global_shader_parameter_get()` is an editor function (in a game it reports an error and returns null), so `WindDriver` keeps its own copy in `globals`.

### 3.3 The include: `wind_field.gdshaderinc`

Read the header: the files it relates, the four scopes of values a shader receives (global uniform, uniform, instance uniform, INSTANCE_CUSTOM) and what each holds here, the field in words, and the Q/A on what a vertex shader can and cannot do (P8(a)). The globals follow, in two lanes of vec4 (a vec4 operation handles four waves at once). `wind_design_velocity()` fetches four texels and interpolates (read the Q/A). `wind_mean_velocity()` blends U0 and M (read the Q/A on the first seconds). `wind_gust()` has the Q/A on what one term looks like on the ground: bands perpendicular to K that move along K at Ω / |K| m/s. `wind_gain()` derives |H| in its Q/A (P7(a)). `wind_response()` has three Q/A: why 2g (P8(d)), why "+ φ" for a lag, and why the formula needs no memory (P8(b)).

### 3.4 The plant shader: `plant_wind.gdshader`

The header lists what the vertex shader does to one vertex in four steps; read it with Lesson 26's encoding table (`plant_mesher.gd`) open. The uniforms, varyings, `ramp()`, `band()` and the body of `fragment()` between the markers `FRAGMENT 26 BEGIN` and `FRAGMENT 26 END` are Lesson 26's, unchanged (the test compares them). The wind uniforms follow: `wind_view`, `wind_reference_speed`, `wind_max_bend`, the flutter frequencies; then the two instance uniforms (read the Q/A on instance uniforms).

In `vertex()`: the root is the last column of MODEL_MATRIX (read the Q/A: every vertex of a plant repeats the plant's work, O6). The plant's ω is the layer's ω divided by the scale (INSTANCE_CUSTOM.z) and spread by the phase (INSTANCE_CUSTOM.x). The plant angle is θ_ref (|U| / S_ref)² times the response, clamped. The rotation axis is up × downwind in the plant's own coordinates (read the Q/A on coordinates: the basis's transpose undoes the instance's rotation). The branch angle is a second response at the branch's pivot (CUSTOM0.xyz) with the frequency ω · ratio · (1 + order). Flutter (read the Q/A, P9) adds a sine on cards (COLOR.a) with a frequency rounded to 1/64 Hz. The vertex turns about the pivot by the branch angle times UV2.y, then about the root by the plant angle times UV2.x (read the Q/A on the root weight, P6(c)); the normal turns with it. The shadow pass runs the same `vertex()`, so shadows move with the plants. The debug values are computed when a wind view is on (read the Q/A). `fragment()` ends with the wind views, which cover Lesson 26's colors.

### 3.5 Per-layer stiffness: `stem_response.gd`, `swaying_plant_field.gd`

`StemResponse` holds a layer's natural frequency at scale 1, damping, bend at the reference speed, frequency jitter, and the branch values; `instance_parameters()` packs them into `wind_plant` and `wind_branch` (angles in radians, ω in rad/s). Open the three files in `data/wind/` and compare them with P5 and P6.

`SwayingPlantField`'s header lists the three things it adds after `PlantField._finish()`. Read the Q/A on overriding `_add_instance()`: PlantField writes each plant's phase into the MultiMesh buffer only, which the CPU cannot read back; the override computes the same hash and keeps it. `cull_margin()` has the Q/A on culling bent plants: a vertex at distance r turned by α moves 2 r sin(α / 2). `_pick_samples()` takes the plant of each layer nearest to `sample_near`; `_start_on_steady_state()` (read its Q/A) starts the integrator where the steady state is, so that any later difference between the two is the integrator's error or a transient (O5). `_process()` steps each sample's `StemOscillator` with the force read at the times RK4 asks for, and clamps the analytic value as the shader does; read its Q/A on the frame that picks the samples (a step in that frame would integrate the frame twice and start every sample with a transient of a few tenths of a degree). `shader_float()` reads a material uniform and falls back to the shader's default (the tests check that the fallbacks equal the defaults).

### 3.6 The oscillator: `stem_oscillator.gd`

Read the header (P5) and the Q/A on why the shader cannot use this class. `step()` has the Q/A on the two methods: semi-implicit Euler updates the velocity first and then the position with the new velocity, one force evaluation per step, frequency error about (ω dt)² / 24, stable for ω dt < 2; RK4 takes four slopes with weights 1, 2, 2, 1. The static functions are the closed forms of P5 and P7.

### 3.7 Audio: `field_wind_reporter.gd`, `wind_audio_reporter.gd`, `27_wind.scd`

`FieldWindReporter`'s header and its Q/A: Lesson 06's `SpatialAudioReporter` computes `/wind` from three exports; the subclass writes them from the field at the listener before each tick, so that the parent's own code sends the field, and the Lesson 06 scene, which uses the parent, keeps its height rule. `strength_of()` divides the speed by `full_speed` (12 m/s) and clamps.

`WindAudioReporter`'s header gives the message and two Q/A: why a second message, and why it sends the mean speed |U| and g rather than |w| (P12). `_physics_process()` computes the state only when a message is due (read the Q/A). `_build_cells()` sorts the plants into 4 m cells once (read the Q/A); `foliage_at()` sums a smooth kernel of the plants within 6 m, weighted by layer and scale squared, and maps the sum through 1 − exp(−x) (read the Q/A); `edge_at()` reads Lesson 07's signed distances through Lesson 26's `PlantWorld.Rock` list.

`27_wind.scd`: the header lists the message and the files, and derives the edge tone (P12(a)). Block 1 builds `~windDetailVoice` and the SynthDef `\windDetail` without a server: the rustle (Dust per loudspeaker, rate ∝ foliage u², read the two Q/A), the edge tones (a sine at St u / d per edge, read the Q/A on a sine against noise), the swell (silent for g ≤ 0; read the Q/A on why it reads g apart from the speed). All three use u = speed (1 + gust) = |w|, the speed of the air; the SynthDef Lags the controls (read the Q/A) and pans the whistle and swell from the wind's direction. Block 2 adds the responders `OSCdef(\envWind)` and `OSCdef(\windDetailAz)` (a second responder on `/wind` beside Lesson 06's). Block 3 reports, block 4 stops.

### 3.8 The root, the scene, the tests, the tools

`src/lessons/wind.gd` maps **Delete** (with Shift: the wind views; read the Q/A on reading Shift from the event) and writes `HUD/WindLabel` below `PlantLabel`; `_compass()` names a direction with Lesson 19's axes (north −z). The scene is the Lesson 26 scene with: the root renamed `WindLesson` and its script replaced; `SpatialReporter`'s script replaced by `FieldWindReporter` with `wind = ../Wind`; the node `Wind` before `Plants`; `Plants`' script replaced by `SwayingPlantField`, its material by `plant_wind_material.tres`, and the exports `responses`, `wind`, `sample_near` added; `WindAudio` after `Plants`; `HUD/WindLabel`. The player stands where Lesson 25 put him.

`test_27_wind_math.gd` checks: the names and types of the globals in the include, in `WindMath.GLOBAL_NAMES` and in `[shader_globals]`; `pack()`'s keys and types; the time wrap; the constants shared with the shaders (8 waves in two vec4 lanes, flutter rounded to 1/64 Hz, the reference speed and bend limit equal to `SwayingPlantField`'s fallbacks); the include's formula lines; Lesson 26's pieces unchanged in `plant_wind.gdshader`; the waves (strata, |K| = 2π/λ, spread, Σ a²/2 = 0.04, longer waves stronger), the measured standard deviation of g over 40 000 samples, the same seed giving the same waves; the map at nodes, between nodes and outside; U's blend; frozen advection without drift; `gust(tau)`; `WindDriver`'s stepped phases against `phases_at()` and unchanged by Delete; RK4 and Euler against the step response; the overshoot; the resonance peak and gain measured by a frequency sweep against P7(b); `gain()` and `lag()` at 0, ω and 10 ω; RK4 started on the steady state against `response()` for the three `StemResponse` files; `bend()` and `plant_frequency()`.

`test_27_wind_scene.gd` runs the scene: the wiring and the order of `Wind` and `Plants`; the 14 globals registered with the `RenderingServer` with their types (the headless renderer keeps the list, not the values); the phases moving; the design map equal to the design's vectors, β faded to 1, U = s M at a node; instance uniforms and cull margins on every chunk; every plant's phase kept; the sample plants nearest to the player and their integrators on the formula; `/wind` strength and azimuth from the field at the listener; `/env/wind` values (speed = |U|, gust = g, speed (1 + gust) = |w|) and rate; Delete and Shift+Delete; the HUD (the wind at the player, the audio values at the listener); the input map with the bindings of Lessons 15–26; no wind in the Lesson 26 scene. (It checked `run/main_scene` until Lesson 28 moved that check to `test_28_score_scene.gd`.)

`tools/wind.sh [field|correlation|oscillator|response|scene|tweaks|all]` prints the numbers of sections 4 and 8 (about 35 s for all; the scene part opens the Lesson 27 scene). `tools/wind_gpu.sh [frames] [rounds] [width] [output dir]` reads the shader's functions back from the GPU and measures frame time in a window (O2, O6; several minutes with the defaults). `tools/wind_nrt.sh` renders the audio offline (O8).

## 4. Run and observe

Open `scenes/lessons/27_wind.tscn` and press Cmd+R. The player stands on the stream's south bank, as in Lesson 25, and the wind starts at strength 2 (windy).

- **O1. The start.** Watch `WindLabel` in the first seconds. What does it say before Lesson 24's design exists, and when does that change? How does the wind at the player change as β fades in? Press **Delete** through the four strengths and read the speed at the player each time. Walk to (12, ·, 32), north of the stream (Lesson 24's view, Space, shows the arrows there). What do the plants do, and why (P11(a))?
- **O2. One wind, two copies.** Close the game and run `tools/wind_gpu.sh` (a window appears; several minutes). Read the READBACK lines: the constant's round trip, then the largest and RMS difference between GPU and CPU for g, U, M, the grass and tree responses, the amplification and the time. How large are the differences against the values? Where do they come from?
- **O3. Gusts on the ground.** Press **Shift+Delete** once (gust factor). Stand still and watch the bands of color move. Which way do they move, how fast, and how wide are the patches along and across the wind? Run `tools/wind.sh correlation` and compare the measured correlations with P2 and P3: the first zeros along and across the wind, at a fixed point, and in a frame that moves with the wind.
- **O4. Two integrators.** Run `tools/wind.sh oscillator`. Compare the step-response errors of Euler and RK4 at three time steps: by which factor does each error fall when dt is halved? Read Euler's frequency error against (ω dt)² / 24 and the largest |x| at ω dt = 1.9, 2.0 and 2.1. Compare the resonance lines with P7(b).
- **O5. Shader against integrator.** Read the third line of `WindLabel`: shader and integrated bend of the three sample plants. How close are they? Press **Delete** (windy to gale) and watch the two numbers of the tree: what does each do in the following seconds? Repeat with the grass. Run `tools/wind.sh response` and read the times until a start from rest, from the static bend and from the steady state stays within 1 % of the formula.
- **O6. Cost.** Read the TIMING lines of `tools/wind_gpu.sh`: no plants, Lesson 26's material, the wind material, the wind material in calm. What does the wind cost in the two views? Run it again with a width of 1280 (`tools/wind_gpu.sh 200 3 1280`). Does the cost depend on the number of pixels? What does that say about where the time goes (the Q/A at the root of `vertex()`)?
- **O7. Resonance.** Press **Shift+Delete** to the dynamic amplification view. Which layer shows yellow, and where? Press **Delete** through the strengths and watch it change. Run `tools/wind.sh response` and read the amplification per layer, strength and scale, and the gain of each wave for each layer. Compare with P7(d).
- **O8. Hearing the field.** Boot the server yourself (`s.boot`), run blocks 1–2 of `06_spatial_audio.scd`, then blocks 1–2 of `27_wind.scd`, then start the game. Walk from the stream into the grass and to the boulders south of the start; use block 3 of `27_wind.scd` to read the values. Press **Delete** to calm and to gale. What changes in the bed, in the rustle, in the whistle? Then, without a server, run `tools/wind_nrt.sh` and compare its tone pitches with P12(a) and its click rates with the rustle's formula (60 foliage (u / 4)² per second).

## 5. Tweak

Restore each change after the observation. `WindDriver` builds the waves of `valley_wind.tres` in its `_ready()`, `StemResponse` values reach the shader when the plants appear, and `FieldWindReporter` reads its exports every tick: change the files in `data/wind/` or the node's exports in the Inspector, save, and run again (Cmd+R). No scene but the Lesson 27 scene reads these files.

- **T1. Stronger gusts.** In `valley_wind.tres`, set **Gust Amount** to 0.4. Predict the fraction of space and time where 1 + 2g < 0 (P1(d)). Watch the grass at gale.
- **T2. The spectrum.** Set **Amplitude Exponent** to 0, then 1. Watch the gust view. Which patches dominate? Predict the change of the first zero of C along the wind (P4(c)).
- **T3. Drift.** Set **Drift** to 0, then 0.5. Follow one patch of the gust view with your eye. How long does it keep its shape?
- **T4. A tree's damping.** In `tree_sway.tres`, set **Damping Ratio** to 0.02, then 0.5. Watch the trees and the amplification view. Predict the peak gain and the settling time (P5(b), P7(b)).
- **T5. Soft grass.** In `grass_sway.tres`, set **Natural Frequency Hz** to 0.5, then 4. Watch the grass in the amplification view.
- **T6. Without the design.** In `valley_wind.tres`, set **Design Weight** to 0, then 0.5. Where do the plants bend now, and how fast is the wind at the player and at (12, ·, 32)?
- **T7. The bed's range.** Select `SpatialReporter` and set **Full Speed** to 6. Watch `/wind strength` on the HUD at windy. How often is it at 1?

## 6. Exercises

- **E1 ★ Wind with height.** Near the ground the mean wind follows the log law u(z) = (u* / κ) ln(z / z₀). Scale the bend of each plant by the ratio of the speed at its crown height to the speed at 2 m (z₀ = 0.03 m for short grass), raised to the power that the drag law requires (which power? read `plant_angle` in the shader and P8(d)), in the shader and in `WindMath`. Which layer changes most? Keep the two copies equal: extend the test.
- **E2 ★ Edge tones with direction.** An edge sings when the wind crosses it, not when it runs along it. In `WindAudioReporter`, multiply `edge` by |ŵ × n|, n the horizontal part of the rock's SDF gradient (Lesson 07 `gradient()`). Walk around a boulder at windy: where does the whistle sound now?
- **E3 ★★ Branches on branches.** A twig of order 2 turns about its own pivot and about the root, not with its parent branch, so seams can open at strong bends. Store the parent branch's pivot and order in a second custom channel (CUSTOM1) in `PlantMesher`, and rotate a vertex three times: twig, parent branch, plant. Compare the gale in the bend view before and after. Which Lesson 26 tests and which Lesson 26 text must change?
- **E4 ★★ Transients in the shader.** After Delete, the shader jumps to the new steady state while a real stem rings (O5). Send one more global value: the time since the last change of strength and the old static bend. In `vertex()`, add the free motion e^(−ζωt) (A cos ω_d t + B sin ω_d t) that starts from the old state (P5(b)), with A and B from the jump. Compare the sample plants on the HUD.
- **E5 ★★ The player in the wind.** Drag on a person is F = ½ ρ C_d A |w| w (ρ 1.2 kg/m³, C_d A about 0.7 m²). Read `WindDriver.sample()` at the player and push the body while standing and while climbing (Lesson 13's support polygon, Lesson 15's holds). At which speed does the balance monitor report a loss of support? Do not change Lesson 13's or Lesson 15's classes; add a node.
- **E6 ★★ Quadratic drag.** Replace 1 + 2g by (1 + g)² in the CPU sample plants (a force that is no longer a sum of waves) and keep the shader's formula. Measure the mean and RMS difference on the HUD and compare with P8(d). `tools/wind.sh response` holds a reference measurement (its numbers are in the folded P8 answer): one plant integrated outside the scene with both forces. Read it after your own measurement. Then derive the steady response to the g² term (products of two waves give the sum and difference frequencies) and add its mean to the shader.
- **E7 ★★★ Frequencies from the skeleton.** Compute each variant's natural frequency from its `PlantSkeleton` (P6(a): longest path L and the root radius r, with E and ρ for green wood and grass) and store it in the instance data instead of the layer's value. Compare the frequencies with the `StemResponse` files.
- **E8 ★★★ The plant's work once per plant.** The shader repeats the root's wind and two responses for every vertex (O6). Compute each plant's angle once per frame into a texture (one texel per instance; a canvas_item shader that includes the wind, or a compute shader through `RenderingDevice`) and read it in `vertex()` with the instance index. Measure the frame time with `tools/wind_gpu.sh`.

## 7. Reflect

- **R1.** Lesson 28 maps game state to music. The wind gives a strength, a gust factor at the listener and the foliage around the player. Which of these changes slow enough to steer a musical phrase, and which belong to the sound effects? What smoothing would you put between them?
- **R2.** Lesson 29 builds buses, reverb zones and ducking. The wind bed and the rustle cover a band of frequencies that footsteps and water also use. Which source should duck which, and should wind noise enter a reverb zone's send at all?
- **R3.** Lesson 25 R2 asked how wind ripples would combine with the flow's two phases. With `wind_field.gdshaderinc` included in the water shader, which value would you read, at which point, and how would you keep the ripple period from fighting the 64 s wrap of `wind_time`?
- **R4.** Lesson 31 builds editor tools. A designer moves Lesson 24's wind arrows and wants to see the plants respond in the editor. What must run in the editor for the global shader parameters to have values there, and what must not?
- **R5.** Lesson 06 R3 asked what a wind field must provide to the audio: a value at the listener, values at several points, a gradient. Which did this lesson send, and what would a value at several points (for example at each emitter) add?
- **R6.** The shader shows a steady state; the CPU integrates a few plants. Which effects of the real wind are lost by keeping only steady states (gust onsets, a branch swinging past its rest after a lull), and where in a walk through the valley would the player notice?

## 8. Answers

<details><summary>P1</summary>

(a) Over a uniform phase, ⟨cos ψ⟩ = 0 and ⟨cos² ψ⟩ = 1/2: mean 0, variance a²/2.

(b) Σ a_k² / 2 = 0.2² = 0.04, so Σ a_k² = 0.08. `build_waves()` scales the amplitudes to this (test: Σ a_k²/2 = 0.040 to 1e-12).

(c) |g| ≤ Σ a_k = 0.777. The bound needs all eight cosines at +1 (or −1) at once, which the phases reach only by chance; the measured extremes over 200 000 samples are −0.714 and +0.698 (`field`). Mean +0.0001, standard deviation 0.2000.

(d) Gaussian estimate: P(g < −0.5) = P(Z < −2.5) = 0.62 %. Measured: 1 + 2g < 0 in 0.464 % of the samples; 1 + g < 0 in none. The sum of eight bounded terms has lighter tails than a Gaussian. Where 1 + 2g < 0 the linearized force points against the wind, and the plants lean upwind for a moment (P8(d)).
</details>

<details><summary>P2</summary>

(a) g(p) g(p + r) = Σ_j Σ_k a_j a_k cos(ψ_j) cos(ψ_k + K_k · r). The product of two cosines is half the cosine of the difference plus half the cosine of the sum. For j ≠ k both contain (K_j − K_k) · p or (K_j + K_k) · p and the phases θ_j ± θ_k, which average to 0 over p (and over the independent phases). For j = k the sum term averages to 0 and the difference term is cos(K_k · r). So C(r) = Σ (a_k² / 2) cos(K_k · r).

(b) Along the wind, K_k · r ≈ |K_k| r: the short waves decorrelate within a few meters. Across, K_k · r = |K_k| r sin(angle), with angles within ±35°: much smaller arguments. Measured first zeros of the formula: along 6.11 m, across 36.8 m (`correlation`). Measured correlations agree with the formula to 0.012 (for example along, 2 m: 0.615 against 0.621; across, 12 m: 0.393 against 0.381). The gusts are long patches across the wind, short along it.

(c) One wave: C(r) = (a² / 2) cos(K · r), periodic, never decaying: stripes. Eight waves of wavelengths 4.3–42 m and different directions add cosines that leave phase with each other: C swings negative (−0.47 along the wind at 16 m) and decays toward zero (+0.05 at 32 m), and the pattern does not repeat within the terrain.
</details>

<details><summary>P3</summary>

(a) As P2 with K_k · r replaced by the change of phase −Ω_k τ: C(τ) = Σ (a_k² / 2) cos(Ω_k τ).

(b) g(p − V t, 0) = Σ a_k cos(K_k · p − (K_k · V) t + θ_k). Equal to g(p, t) for all p and t when Ω_k = K_k · V.

(c) Following p + V τ: ψ_k changes by K_k · V τ − Ω_k τ = −ε_k (K_k · V) τ. So C = Σ (a_k² / 2) cos(ε_k K_k · V τ). With ε = 0 the argument is 0 and C stays at 1: a frozen pattern carried without change. Measured first zeros at strength 2: 1.70 s at a fixed point, 16.6 s in the moving frame (`correlation`; measured against formula at 4 s: −0.365 against −0.353 fixed, 0.794 against 0.802 moving).

(d) Ω = |K| |V| cos(angle) (1 + ε): for the 4.30 m wave (|K| 1.46 rad/m, −21°, ε +0.05) at strength 2 on U0, Ω = 5.72 rad/s, period 1.10 s; for the 42.4 m wave, Ω = 0.55 rad/s, period 11.4 s (`field`). A wave of wavelength λ passes in about λ / |V|.
</details>

<details><summary>P4</summary>

(a) ∫_k^{ck} k'^(−5/3) dk' = (3/2) k^(−2/3) (1 − c^(−2/3)) ∝ k^(−2/3). A wave carries the variance a²/2 of its band, so a² ∝ k^(−2/3) and a ∝ k^(−1/3) ∝ λ^(1/3).

(b) (42.36 / 4.30)^(1/3) = 2.143. Measured a_7 / a_0 = 0.1375 / 0.0641 = 2.143.

(c) With equal amplitudes the short waves weigh as much as the long ones, and C falls faster: the first zero along the wind moves closer. Measured (T2): 4.74 m at exponent 0, 6.11 m at 1/3, 8.70 m at 1.
</details>

<details><summary>P5</summary>

(a) I θ'' = −k θ − c θ' + τ, so θ'' + (c / I) θ' + (k / I) θ = τ / I. With ω = √(k / I) and 2ζω = c / I: ζ = c / (2 √(k I)).

(b) Try θ = e^(λt): λ² + 2ζωλ + ω² = 0, λ = −ζω ± i ω √(1 − ζ²). The real solution is A e^(−ζωt) cos(ω_d t + φ). The envelope falls to 1 % at t = ln(100) / (ζω) = 4.61 / (ζω): grass (ω 11.31 rad/s, ζ 0.3) 1.36 s, scrub (7.54, 0.15) 4.07 s, trees (3.14, 0.1) 14.7 s (`oscillator`).

(c) The particular solution is 1; the homogeneous part must cancel θ(0) = 1 and θ'(0) = 0 at the start, which gives the formula. The first maximum is at ω_d t = π, where θ − 1 = e^(−ζωπ/ω_d) = e^(−πζ / √(1 − ζ²)): 0.372 for ζ 0.3, 0.621 for 0.15, 0.729 for 0.1. Measured (test, dt 1/240 s): 0.3723 for ζ 0.3.
</details>

<details><summary>P6</summary>

(a) E I_A / (ρ A) = E (π r⁴ / 4) / (ρ π r²) = E r² / (4ρ), so √(...) = (r / 2) √(E / ρ) and ω₁ = (1.875)² (r / 2) √(E / ρ) / L² ∝ r / L². Doubling L at the same r divides ω by 4.

(b) r → s r and L → s L: ω → (s r) / (s L)² · const = ω / s. A tuft of scale 0.42 against one of 1.3: 1.3 / 0.42 = 3.1 times the frequency. In the scene the grass's scales run from 0.42 to 1.30 (the layer's range times Lesson 26's moisture factor), and with the ±20 % jitter the grass frequencies run from 1.13 to 5.14 Hz; scrub 0.82–2.28 Hz; trees 0.44–0.84 Hz (`scene`).

(c) The point at height uL turns about the root by θu: its sideways offset is uL sin(θu) ≈ θ L u². d(offset)/d(height) = 2θu: 0 at the ground, 2θ at the tip. A rigid turn gives θ L u, with the slope θ already at the ground: the stem would tilt at its base instead of bending. The static deflection of a cantilever also starts with zero slope and grows as the square of the height near the root.
</details>

<details><summary>P7</summary>

(a) Each derivative multiplies X e^(iΩt) by iΩ: (ω² − Ω² + 2iζωΩ) X = ω². X = ω² / (ω² − Ω² + 2iζωΩ). |X| = |H| as given; arg X = −φ with φ = atan2(2ζωΩ, ω² − Ω²). The steady state is |H| cos(Ωt − φ).

(b) |H| is largest where D(Ω²) = (ω² − Ω²)² + 4ζ²ω²Ω² is smallest: dD/d(Ω²) = −2(ω² − Ω²) + 4ζ²ω² = 0, Ω² = ω²(1 − 2ζ²), real for ζ < 1/√2. There D = 4ζ²ω⁴(1 − ζ²), so |H| = 1 / (2ζ √(1 − ζ²)). ζ 0.1: Ω = 0.9899 ω, peak 5.025; ζ 0.3: 0.9055 ω, 1.747. Measured by a frequency sweep (test, ζ 0.1): peak at 0.9900 ω, gain 5.025.

(c) Ω → 0: |H| → 1, φ → 0: the stem follows the wind (quasi-static). Ω = ω: |H| = 1 / (2ζ), φ = 90°: the stem moves fastest when the force is largest, the resonance. Ω = 2ω: |H| = 1 / √(9 + 16ζ²) ≈ 1/3, φ near 180°: the stem moves against the force, little (0.330 and 172.4° for ζ 0.1; `oscillator`).

(d) The tree at scale 1: ω = 3.14 rad/s. The waves at strength 2 on the scene's advection pass at 0.09–0.95 Hz (`scene`); per wave on the base wind, Ω / ω runs from 1.82 down to 0.18 (`response`). Waves 1 to 3 (Ω/ω 1.30, 0.91, 0.74) have gains 1.35, 3.93 and 2.09: the 8.7 m wave lies near the tree's resonance. Its amplification is 1.64 at scale 1.
</details>

<details><summary>P8</summary>

(a) Integrating needs θ and θ' from the previous step. A vertex shader has no storage that survives the frame and cannot read the result of another run; it receives uniforms and vertex data and writes a position.

(b) The equation is linear: the response to a sum of forces is the sum of the responses. The constant gives the static bend; each wave gives |H_k| cos(ψ_k + φ_k). Any start adds a free motion that decays as e^(−ζωt) (P5(b)), so all starts converge to the steady state within a few 1 / (ζω): 1.4 s for grass, 4.1 s for scrub, 15 s for trees to 1 %. Measured (`response`, strength 2): from rest 1.29, 4.30, 15.3 s; from the static bend 1.01, 3.16, 11.4 s; from the steady state 0 s (it never leaves the 1 % band).

(c) The shader shows the new steady state in the next frame: the plants jump. A real stem rings and settles over the times of (b). The CPU sample plants show the difference (O5).

(d) (1 + g)² = 1 + 2g + g². ⟨g²⟩ = 0.04, so the true mean force is 4 % larger than the linearized one. Measured over 100 s of integration (`response`): mean bend +4.1 % for all three layers; the RMS difference between the quadratic and the linearized response is 18 % of the RMS gust response. 1 + 2g < 0 in 0.46 % of space and time (P1(d)).
</details>

<details><summary>P9</summary>

(a) 0.2 · 4 / 0.03 = 27 Hz. A leaf's real flutter mixes shedding with its own stiffness and the twig's; the shader's 2–6 Hz is a visual choice for leaves on twigs.

(b) sin(2π f (t − 64)) = sin(2π f t − 2π · 64 f): equal to sin(2π f t) when 64 f is an integer. `round(f · 64) / 64` makes it so. For f = 2.03 Hz, 64 f = 129.92: the phase jumps by 0.08 · 2π = 0.50 rad (29°) every 64 s.

(c) Flutter is self-excited: the flow behind the leaf sheds vortices at a frequency set by the leaf and the speed, and the leaf moves at that frequency. The gust waves pass at 0.09–0.95 Hz, far below a leaf's 2–6 Hz, where |H| is near 1 (P7(c); 1.00 to 1.28 for a 2 Hz leaf with ζ 0.1): driven by the gusts, the leaf follows them in the quasi-static regime, at the gusts' own frequencies. The steady state of a linear oscillator holds only the frequencies of its force, so once the transients decay it never moves at its own 2–6 Hz. The shader adds that motion as a sine.
</details>

<details><summary>P10</summary>

(a) Between 2^n and 2^(n+1) the spacing is 2^(n−23): near 2π (between 4 and 8) 4.8e-7; near 100 (64–128) 7.6e-6; near 21 600 (16 384–32 768) 1.95e-3 (`field`).

(b) Ω t = 6 · 3600 = 21 600 rad, in steps of 0.002 rad. One frame advances the phase by 6 / 60 = 0.1 rad, so the rounding is 2 % of a frame's motion, and grows with time (after ten hours, 0.016 rad: 16 %). The largest |Ω| at gale on U0 is 8.58 rad/s: 30 887 rad after an hour.

(c) At most half the spacing below 2π: 2.4e-7 rad. Measured over 1000 wrapped phases: 2.37e-7 rad.

(d) When the strength changes, Ω changes. θ − Ω t with the new Ω would put the pattern at a different place at once; adding −Ω dt each frame changes only its speed (test: Delete leaves the phases in place).
</details>

<details><summary>P11</summary>

(a) Gusts are fluctuations of the local wind: where the mean wind is strong, gusts are strong; in a sheltered place both are weak. A multiplicative factor keeps the direction of U and scales the speed. Where M = 0 (with β = 1) the wind is 0 whatever g does: the plants stand still. The design has such a point at (12, ·, 32), |M| = 0.004 m/s (`scene`).

(b) One V for all waves keeps each wave a plane wave with one frequency Ω_k everywhere, which the steady-state formula needs (P7). With the local U the phase would depend on p in a way that is not K · p − Ω t, and a point would see a frequency that changes along the wave. The area mean of M is (2.07, 0.18) m/s, close to U0 = (2.0, 0.2) m/s; the waves travel at 4.16 m/s at strength 2.

(c) Lesson 24's solver stores one vector per vertex. Texels on the vertices make bilinear interpolation between texels the same as the interpolation between the solver's values; a finer resampling would add a second interpolation and its error.

(d) A weight error of up to 1/512 (half of 1/256) times a difference of 4 m/s: up to 0.008 m/s, and the CPU would compute a different value from the GPU. The shader interpolates with 32-bit weights of its own; the readback finds 4.8e-7 for M (O2).
</details>

<details><summary>P12</summary>

(a) The speed in m/s. 0.2 · 6 / 0.004 = 300 Hz; 0.2 · 6 / 0.0065 = 185 Hz. The strength of `/wind` is clamped at 1 and scaled by an arbitrary full speed: it cannot give a pitch.

(b) No: both give |w| = 6 m/s, strength 0.5. A steady 6 m/s and a gust peak sound alike in level but differ in what follows: the gust falls back. The bed follows |w| (smoothed by its 1 s Lag), mean and gust together, and cannot tell the two apart. `/env/wind` sends the mean speed |U| and g apart. The detail synth forms u = |U| (1 + g) = |w| for the pitch and the rustle, and lets its swell sound only while g > 0, scaled by |U|: the steady 6 m/s has no swell, the 5 m/s wind in a gust of +0.2 has one.

(c) The field knows the speed and the gust factor everywhere. Where plants stand comes from Lesson 26's placement; where rock is from Lesson 07's SDFs. `/env/wind` adds both as foliage and edge values.

(d) Address "/env/wind": 9 characters and a terminating zero, padded to 12 bytes. Type tags ",ffff": 5 characters and a zero, padded to 8. Four floats: 16. Together 36 bytes; 360 bytes per second at 10 Hz.
</details>

<details><summary>O1</summary>

Until the design exists `WindLabel` reads "uniform until Lesson 24's design": the wind is s U0 = 4.02 m/s everywhere at windy. The design map appears 207 frames (7.3 s) into the scene headless; β then rises from 0 to 1 over 2 s, and the plants are in place after 626 frames (10.3 s). At the player (22, −33.5) M = (3.05, 0.82) m/s: U = 3.16 m/s as designed, 6.32 windy, 9.47 at gale, 0 in calm; with the gust factor there (+0.16 at that moment) |w| = 3.67, 7.33, 11.0 m/s (`scene`). At (12, ·, 32) the design is calm (|M| 0.004 m/s): the plants stand upright at every strength, to within a fraction of a degree, and the gust view still shows bands (g is defined everywhere; it multiplies a mean wind close to 0). The fastest node is (44, −20) at 4.27 m/s.
</details>

<details><summary>O2</summary>

Measured at 128 × 128 points between −69.5 and 69.5 m (Apple M1 Pro, Metal): the constant 1.2345678 returns bit for bit. Largest |GPU − CPU|: g 1.4e-6 (values up to 0.72), U 9.5e-7 (up to 8.0 m/s), M 4.8e-7, grass response 3.9e-6 (up to 2.5), tree response 6.4e-6 (up to 3.2), amplification 8.9e-8, wind_time 4.6e-8. Two runs at different moments of the wind gave the same orders of magnitude. The differences come from 32-bit arithmetic on the GPU (and its cos and atan) against 64-bit GDScript from the same 32-bit inputs; they are a few units of the last place of the values. Relative to the largest values, the differences are at most 2e-6 (g and the tree response).
</details>

<details><summary>O3</summary>

The bands drift downwind (east, a little south) at about 4 m/s at windy, and change shape as they go. Along the wind the patches are a few meters long (first zero of C at 6.1 m), across it tens of meters (36.8 m). At a fixed point the gust factor loses its value within about 1.7 s; following a patch, within about 17 s (`correlation`; the measured values agree with the formulas of P2 and P3 to about 0.02).
</details>

<details><summary>O4</summary>

Step-response errors over 5 s (`oscillator`): grass at 1/120, 1/60, 1/30 s: Euler 0.043, 0.088, 0.183; RK4 8.6e-7, 1.4e-5, 2.3e-4. Halving dt halves Euler's error (first order) and divides RK4's by about 16 (fourth order). Euler's frequency error at ω dt 0.1, 0.2, 0.5, 1.0: 4.17e-4, 1.67e-3, 1.07e-2, 4.72e-2 against (ω dt)² / 24 = 4.17e-4, 1.67e-3, 1.04e-2, 4.17e-2 (the exact discrete value, cos(Ω dt) = 1 − (ω dt)² / 2, agrees to all digits). Largest |x| from a start at 1: 3.2 at ω dt 1.9 (stable, large overshoot of the discrete map), 1.2e4 at 2.0, 1.2e6 at 2.1 (unstable). At dt 1/60 s the limit is ω = 120 rad/s, 19 Hz, above every plant of the scene. The resonance lines reproduce P7(b): 0.9899 ω and 5.025 for ζ 0.1.
</details>

<details><summary>O5</summary>

In steady wind the two numbers agree to the displayed digits from the moment the plants appear (measured in a window over 600 frames: equal to 1e-4°; test: within 1e-6 rad over 120 frames, bends up to 0.39 rad). After Delete the shader's number jumps to the new steady state; the integrated one overshoots and rings: the grass settles in about 1.3 s, the scrub in about 4 s, the tree in about 15 s (`response`: from rest 1.29, 4.30, 15.3 s; settling_time 1.36, 4.07, 14.7 s). A start on the static bend (no velocity) settles sooner than a start from rest (1.01, 3.16, 11.4 s), because it starts nearer the steady state.
</details>

<details><summary>O6</summary>

Measured at 3840 × 2160, 3 rounds of 200 frames (Apple M1 Pro, Metal; median frame time): start view: no plants 25.80 ms, Lesson 26 26.78 ms, wind 29.40 ms (+2.62 ms against Lesson 26), wind in calm 27.01 ms (+0.24). Valley view: 20.74, 22.32, 26.03 (+3.71), 22.73 (+0.41). At 1280 × 720 (3 rounds of 200 frames): +2.97 ms and +3.78 ms, on frames of 7.6 and 8.8 ms: the cost does not depend on the number of pixels. The time goes to the vertex shader: every vertex of 1.8 million triangles (in the main pass and again in the shadow pass) evaluates the root's wind and two responses of eight waves (sqrt, atan and cos per wave). In calm the vertex shader skips the bend (|U| = 0), and the cost falls to Lesson 26's. E8 moves the per-plant work out of the vertex shader.
</details>

<details><summary>O7</summary>

In the start view (`tools/wind_gpu.sh` saves it as `start_wind_view_3.png`) the grass and most scrub show green (amplification near 1, the middle of the ramp), the willow on the right and a few shrubs pale yellow: amplification up to 1.94 for the trees at strength 2, against 1.11 for the grass and 1.35 for the scrub (`scene`). Per scale and strength (`response`, on the base wind): trees at scale 1: 1.42, 1.64, 1.59 at strengths 1, 2, 3; scrub at scale 1: 1.02, 1.14, 1.32; grass at scale 1: 1.01, 1.03, 1.09. The grass (1.1–5.1 Hz) lies above the waves' frequencies (0.09–0.95 Hz at strength 2) and follows the wind as a quasi-static stem (gains 1.00–1.24); the trees (0.44–0.84 Hz) lie among them (P7(d)). As the strength rises, every Ω_k rises in proportion and the waves sweep through the trees' resonance: the amplification does not grow without bound, because eight discrete waves hit a narrow peak only now and then.
</details>

<details><summary>O8</summary>

In the scene: the bed (Lesson 06) follows the field's speed through `/wind` (strength |w| / 12: 0.64 at windy at the start, 0 in calm); the rustle grows in the grass and among the scrub (foliage 0.52 at the start camera; 0.15–0.59 along x from the start, `scene`); the whistle appears within 3 m of rock (edge 0.26 at the start camera) and rises in pitch at gale; the swell sounds while a gust is above the mean. Offline (`tools/wind_nrt.sh`, seed 27): tones 150.2, 300.2, 600.2 Hz at 3, 6, 12 m/s against St u / d = 150, 300, 600 Hz for d = 4 mm (one zero crossing more in the 2.49 s window adds 0.2 Hz). At a mean speed of 6 m/s with gust −0.5, 0, +0.5 the tone follows u = speed (1 + gust): 150.2, 300.2, 450.2 Hz against 150, 300, 450 Hz (the tool fails a pitch more than 1 % off). Click rates at foliage 1: 12, 100, 343 per second at 2, 5, 10 m/s against 15, 94, 375 from the formula (a Poisson count over a short render); calm silent; no case clips (largest peak −7.1 dB, the whistle at 12 m/s).
</details>

<details><summary>T1</summary>

Measured: standard deviation 0.400, extremes −1.43 and +1.38, 1 + 2g < 0 in 10.9 % and 1 + g < 0 in 0.46 % of space and time (Gaussian estimate for g < −0.5 at 0.4: 10.6 %). At gale the grass leans upwind in patches for a moment, and more plants reach the 1.2 rad limit.
</details>

<details><summary>T2</summary>

Measured: exponent 0: all amplitudes 0.100; first zero of C along the wind 4.74 m, in time 1.33 s. Exponent 1/3: 0.064 to 0.138; 6.11 m, 1.70 s. Exponent 1: 0.020 to 0.196; 8.70 m, 2.31 s. At 0 the short waves weigh as much as the long ones and the pattern changes within a few meters; at 1 the 42 m wave dominates and the field rises and falls in long, slow surges.
</details>

<details><summary>T3</summary>

Measured first zero of C in the moving frame: drift 0: none within 400 s (a frozen pattern carried along); 0.15: 16.6 s; 0.5: 5.0 s. With drift 0 a patch keeps its shape across the terrain; at 0.5 it dissolves within a few seconds.
</details>

<details><summary>T4</summary>

Measured (tree at scale 1): ζ 0.02: peak gain 25.0, settling 73 s, amplification 1.70, 1.99, 1.86 at strengths 1–3; ζ 0.1: 5.03, 14.7 s, 1.42, 1.64, 1.59; ζ 0.5: 1.15, 2.9 s, 1.04, 1.01, 0.96. The peak gain grows fivefold from 0.1 to 0.02, the amplification much less: the waves are discrete and seldom sit on the narrow peak. With ζ 0.5 the trees follow the wind without swinging, and the CPU sample's overshoot after Delete falls from 0.73 to 0.16 (P5(c)).
</details>

<details><summary>T5</summary>

Measured (ζ 0.3): 1.8 Hz: amplification 1.03 at strength 2, 1.09 at 3; 0.5 Hz: 1.18, 1.15; 4 Hz: 1.01, 1.01. At 0.5 Hz the grass sits among the waves and lags them (the gust bands and the grass's lean no longer line up); at 4 Hz it follows each gust at once. ζ 0.3 keeps the peak low (1.75) in all three cases.
</details>

<details><summary>T6</summary>

Design weight 0: U = s U0 everywhere, 4.02 m/s at windy, toward the east; the map is not read (the shader's condition on β). The calm spot at (12, ·, 32) bends like everything else, and the plants on the mound and in the valley bend alike. Design weight 0.5 at the player: |s ((U0 + M) / 2)| = 5.15 m/s against 6.32 m/s at β 1 (`scene`). The gusts travel at s times the blend of U0 and the mean of M: 4.02 m/s at β 0, 4.16 m/s at β 1.
</details>

<details><summary>T7</summary>

At windy the speed at the player runs from 2.84 to 9.91 m/s over 600 s of wind; it exceeds 6 m/s 58.8 % of the time, 12 m/s never (`scene`). With full speed 6 the strength is clamped at 1 for more than half of the time and the bed loses its gusts; with 12 it stays between 0.24 and 0.83. These numbers are computed at the player; the HUD's strength comes from the camera, a few meters away, where the field has other values.
</details>
