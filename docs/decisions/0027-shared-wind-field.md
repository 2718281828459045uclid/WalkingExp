# 0027. One wind field of travelling waves, sent as global shader parameters, with a stateless steady-state oscillator per plant and a CPU copy for gameplay and audio

Status: accepted, 2026-12-04 (Lesson 27).

## Context

Lesson 27 moves the plants of Lesson 26 in the wind and drives the audio from the same wind. Vertex-shader animation and a shared wind field are the engineering topics; noise fields and damped oscillators the mathematics. Constraints and measured facts:

- Lesson 24 designed a wind over the terrain (`FieldDesign`, arrows interpolated harmonically on the 33 × 33 design mesh, 4 m apart). It exists about 7 s after the scene starts (headless), when `SurfaceFlow.is_ready()`.
- Lesson 26's vertex encoding: UV2.x root weight, UV2.y branch weight, CUSTOM0 = (pivot, order), COLOR.a 1 on cards; INSTANCE_CUSTOM = (phase, moisture, scale, 0). 7022 plants in `MultiMeshInstance3D` chunks, one material copy for all.
- A vertex shader keeps nothing between frames and cannot read other vertices: it cannot integrate an equation of motion.
- Lesson 06 sends `/wind strength az` (strength 0..1 from the player's height) in its bundle, and `\windBed` plays it. Its scene must keep its behavior.
- Measured on this machine (Apple M1 Pro, Metal): a texture sampled with a linear filter interpolates with weights rounded to 1/256 (1.203125 where 1.2 was exact); an instance uniform reaches every instance of a MultiMesh; `RenderingServer.global_shader_parameter_get()` is an editor-only function and returns null in a game, so the CPU must keep its own copy of the values it sends.
- 32-bit floats: near 21 600 rad (Ω t after an hour at 6 rad/s) neighboring values lie 0.00195 rad apart; in [0, 2π) at most 4.8e-7 rad.
- Delete is the last free key of the navigation block (decision 0026). No standard gamepad button is free.

## Decision

1. **The field** w(p, t) = U(p) (1 + g(p, t)) on the ground plane, m/s. U(p) = s ((1 − β) U0 + β M(p)): M is Lesson 24's designed field sampled at the design mesh's vertices (a 33 × 33 map), U0 a base wind, β = 1 in the scene (faded in over 2 s once the design exists), s the strength (Delete: 0, 1, 2, 3). g is a sum of 8 plane waves a_k cos(K_k · p + θ_k − Ω_k t): wavelengths stratified on a log scale from 4 to 48 m, directions within ±35° of the base wind, amplitudes ∝ λ^(1/3) (Kolmogorov in log bands) normalized to a standard deviation of 0.2, Ω_k = (K_k · V)(1 + ε_k) with V the advection velocity (s times the blend of U0 and the area mean of M) and ε_k within ±0.15 (Taylor's frozen turbulence with drift).
2. **Global shader parameters** (`project.godot [shader_globals]`, 14 entries written through `ProjectSettings`): `wind_mean` (U0, β, s), `wind_map` (RGF texture), `wind_map_rect`, the waves in two vec4 lanes (`wind_kx_a/b`, `wind_kz_a/b`, `wind_amplitude_a/b`, `wind_omega_a/b`, `wind_phase_a/b`) and `wind_time` (wrapped at 64 s). `WindDriver` sets them every frame with `RenderingServer.global_shader_parameter_set()` and keeps the same Dictionary for the CPU. Any shader that includes `shaders/wind/wind_field.gdshaderinc` reads the wind.
3. **Phases from the CPU.** The CPU advances each phase in 64 bits (P_k ← P_k − Ω_k dt, wrapped to [0, 2π)) and sends the phases, not the time. A change of strength changes the waves' speed without a jump.
4. **The map is interpolated by hand.** The shader reads the four texels around p with `texelFetch()` and interpolates them; `WindMath.design_velocity()` does the same on the CPU.
5. **A stateless oscillator per plant.** Each plant is a damped oscillator θ'' + 2ζωθ' + ω²θ = ω² θ_ref |U| U / S_ref² · (1 + 2g) (linearized drag). The shader evaluates its exact steady state, wave by wave, with the gain |H(Ω)| and the lag φ(Ω): θ = θ_ref |U|² / S_ref² (1 + 2 Σ a_k |H_k| cos(ψ_k + φ_k)), clamped at 1.2 rad. The plant bends about its root by θ times the root weight; each branch bends about its pivot by its own steady state (frequency ratio times 1 + order) times the branch weight; cards flutter with a sine whose frequency is a multiple of 1/64 Hz. The axis is up × downwind in the plant's coordinates.
6. **Per-layer stiffness in instance uniforms** (`wind_plant`, `wind_branch`) from one `StemResponse` per layer; per-plant frequency ω / scale spread by the instance phase.
7. **A CPU copy** (`WindMath`, static functions on the packed Dictionary) answers gameplay and audio, and a `StemOscillator` (RK4) integrated for one sample plant per layer checks the shader's formula in the running game.
8. **Audio**: `FieldWindReporter`, a subclass of Lesson 06's `SpatialAudioReporter`, writes the parent's exports `wind_from`, `wind_base`, `wind_per_meter` from the field at the listener before each tick, so Lesson 06's own code sends `/wind` from the field. `WindAudioReporter` sends `/env/wind speed gust foliage edge` (ffff, 10 Hz) for what `/wind` cannot carry: the mean speed |U| in m/s and the gust factor g apart from it, the foliage around the listener and the nearness of rock. The synth forms the speed of the air u = |U| (1 + g) = |w| for the edge-tone pitch (Strouhal) and the rustle, and lets its swell sound only while g > 0, scaled by |U|. Sending |U| rather than |w| keeps the synth from dividing by 1 + g. `audio/supercollider/27_wind.scd` plays leaf rustle, edge tones and a gust swell on top of Lesson 06's bed. This fixes the arguments of the provisional `/env/wind speed direction` in decision 0003's table: the direction stays in `/wind az`, relative to the listener, as decision 0007 placed it.
9. **Additive classes**: `SwayingPlantField` extends `PlantField` (overrides `_add_instance()` to keep each plant's phase and `_finish()` to set the instance uniforms and cull margins); `plant_wind.gdshader` copies Lesson 26's uniforms, varyings, `ramp()`, `band()` and fragment body unchanged (a test compares them).
10. **Keys**: Delete cycles the strength; Shift+Delete cycles the wind views (gust factor, bend angle, dynamic amplification).

## Consequences

- No script, shader or scene of Lessons 00–26 changes in behavior. `test_26_plants_scene.gd` hands its `run/main_scene` check to `test_27_wind_scene.gd`; Lesson 26's README says so. `tools/godot/capture.gd`'s header names `WindDriver`.
- The GPU and the CPU agree to 1.4e-6 for g and 6.4e-6 for the response (readback, `tools/wind_gpu.sh`).
- The vertex shader repeats the per-plant work (the root's wind, two responses of eight waves) for every vertex, in the main pass and in the shadow pass. Measured at 3840 × 2160: +2.6 ms (start view) and +3.7 ms (valley view) against Lesson 26's material, the same at 1280 × 720 (vertex work); in calm the bend is skipped and the difference is 0.2–0.4 ms (Lesson 27 O6).
- The shader shows no transients: after Delete each plant is at its new steady state at once; the CPU sample plants ring and settle (O5).
- The linearized drag drops the g² term: the mean bend is 4 % low and the gust response differs by 18 % RMS from the quadratic one (P8). 1 + 2g < 0, a force against the wind, in 0.46 % of space and time.
- A branch of order 2 turns about its own pivot and the root, not with its parent branch: thin seams can open where a twig meets its branch at strong bends.
- The waves repeat: the field is quasi-periodic, with no growth or decay of individual gusts beyond the drift.
- The map is clamped outside the terrain; the wind has no height dependence.
- Free keys left: F11 (macOS Show Desktop), Pause, the keypad, modifier combinations. No standard gamepad button is free. (Lesson 29 took F11 and keypad Enter, decision 0029; Lesson 30 took keypad +, decision 0030.)
