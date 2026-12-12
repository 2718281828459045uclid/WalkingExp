# Lesson 25. Flowing water

Lesson scene: `game/scenes/lessons/25_flowing_water.tscn`. Open it and press **Cmd+R** (Run Current Scene; F6 on Windows and Linux). **Cmd+B** (Run Project; F5 on Windows and Linux) runs the newest lesson's scene instead (`run/main_scene`). The scenes of Lessons 00–24 are unchanged.

## 1. Orientation

Lesson 24 found where water runs: along −∇h, across the triangles of the terrain, into the pits of the ripples. It handed over a flow map. This lesson makes water that the player can stand beside: a stream with a surface, a speed, foam and a sound. It asks seven questions:

1. Lesson 24's water stops in a pit after 1 to 16 m. How is a terrain made on which water runs for a hundred meters, without filling pits (Lesson 24 exercise E5)? (P1)
2. Which way does the surface of a stream flow? Is it −∇h of the bed? (P2, O3)
3. How does a still mesh show moving water? Why must a texture carried by the flow be reset, how is the reset hidden, and how long may a period be? (the flow-map technique; P3, P4)
4. What does it mean to carry a quantity along −∇h on a grid, and what does a time step cost in accuracy? (semi-Lagrangian advection, the Courant number; P5–P7)
5. Where does foam form, and how does it travel? (P8)
6. How deep is the water, how much of the bed shows through, and how much sky does it reflect? (P9, P10)
7. What does a stream sound like, and how does the game tell SuperCollider? (P11, P12)

The method: a `ValleyHeightField` carves a meandering valley into Lesson 01's terrain, in this scene only; Lesson 24's `SurfaceFlow` traces water from a spring at the valley's head; `StreamChannel` turns that streamline into a channel with a level, a depth, a width and a speed; `FoamField` holds the channel's velocity on a grid and carries foam down it with `Advection`; the shader `stream_water.gdshader` scrolls a ripple normal map with two phases (`FlowPhases` is its CPU copy); `StreamSurface` builds and runs all of it. `WaterAudioReporter` sends `/env/water` and moves a Lesson 06 sound emitter onto the nearest water; `audio/supercollider/25_water.scd` turns it into bubbles.

Goal served (`plan.md`): "a natural environment with rocks, vegetation, flowing water ...", "music and audio that is primarily diagetic and interactive/generative, including natural sounds", and "beautiful lighting that remains performant".

Files:

| File | Role |
|---|---|
| `game/src/terrain/valley_height_field.gd` | `ValleyHeightField` (extends `HeightField`): Lesson 01's terrain blended toward a falling floor inside a band around a meandering axis; `axis_z()`, `axis_point()`, `floor_at()`, `floor_slope_at()`, `valley_weight()`. |
| `game/data/terrain/valley_height_field.tres` | Its values. Assigned only in the Lesson 25 scene. |
| `game/src/water/flow_phases.gd` | `FlowPhases`: the two-phase formulas of the shader on the CPU (`phase`, `weights`, `carried_time`, `sample_point`, `contrast`, `stretch`, `longest_period`). |
| `game/src/water/advection.gd` | `Advection`: semi-Lagrangian steps on a grid (`departure`, `step_coordinates`, `step_scalars`, bilinear sampling, `courant`, `substeps`); enum `Backtrace` {EULER, MIDPOINT}. |
| `game/src/water/stream_channel.gd` | `StreamChannel`: centerline, bed, upstream area, depth, level, surface slope, speed, wet half widths; `nearest()`, `velocity_at()`, `wet_half_width()`; `resample()`, `smooth()`, `manning_speed()`, `hydraulic_depth()`. |
| `game/src/water/foam_field.gd` | `FoamField`: the grid over the stream; velocity, wet weight, distance to the stones, div u, u · ∇\|u\|, foam source and density; `step()`, `channel_image()`, `foam_bytes()`. |
| `game/src/water/stream_surface.gd` | `StreamSurface` (Node3D): waits for Lesson 24, builds the channel and the foam grid on a worker thread, the mesh on the main thread; steps the foam; views and techniques; `nearest_water()`, `describe()`. |
| `game/shaders/water/stream_water.gdshader` | The water surface: two-phase scrolling ripples, foam, depth and edge fade, Fresnel; six debug views; Lesson 17's `light()` included. |
| `game/data/water/stream_water_material.tres` | Its uniform values. |
| `game/assets/textures/tex_water_ripple_normal.png` | The ripple normal map (256², 2 m tile), written by `tools/bake_normal_map.py`. |
| `game/data/rocks/stream_stones.tres` | Three small tors (Lesson 07) standing in the stream. |
| `game/src/audio/water_audio_reporter.gd` | `WaterAudioReporter`: `/env/water` at 10 Hz; moves the water emitter. |
| `audio/supercollider/25_water.scd` | `~waterVoice` (bubbles and rush), SynthDef `\stream`, OSCdef `\envWater`. |
| `game/src/lessons/flowing_water.gd` | Scene root. Extends `flow_on_surfaces.gd` (Lesson 24); **Page Up**, **Page Down**; writes `HUD/StreamLabel`. |
| `game/scenes/lessons/25_flowing_water.tscn` | The Lesson 24 scene with the valley, a spring at its head, `StreamStones`, `Stream`, `Emitters/Water`, `WaterAudio`, `HUD/StreamLabel`; the player on the stream's bank. |
| `game/project.godot` | Input actions `cycle_water_view` (Page Up), `cycle_water_technique` (Page Down); `run/main_scene`. |
| `tools/flowing_water.sh`, `tools/godot/flowing_water.gd` | Measurements (O1, O4–O7, the Tweak answers). Headless. |
| `tools/water_nrt.sh`, `tools/sc/water_nrt.scd` | Offline render of the stream sound (O8). Plays nothing. |
| `game/tests/test_25_water_math.gd`, `test_25_water_scene.gd` | Tests (section 3.9). |
| `docs/decisions/0025-stream-from-a-valley.md` | Why a carved valley, a level channel, two phases, CPU foam, `/env/water`. |

Controls, in the running game: **Page Up** cycles the water's views: lit; flow (hue = direction, brightness = speed); phase weights (w0 red, w1 green); stretch (checkers carried by each phase); foam (density white, source red, stones blue); depth (yellow shallow to blue deep, a contour every 0.1 m). **Page Down** cycles the techniques: two phases on the channel flow (the default); one phase; still; two phases on Lesson 24's sheet flow (−∇h of the bed). Every key of the Lesson 24 scene still works; **Space** shows Lesson 24's views (the scene starts with them off). No standard gamepad button is free; the keys have none.

The HUD label `StreamLabel` sits below Lesson 24's `WaterLabel` (top left; F7 swaps both with the other lessons' labels). It lists the technique and the view; the channel's length, depth and speed ranges; the foam grid, its step time, rate, substeps and backtrace; the foam's area and the build times; the last `/env/water` values. The stream's emitter adds a line to Lesson 06's emitter list in `HUD/Label` (F7): the label holds 28 lines, and its last line, Lesson 11's body line, lies below a 720-pixel window. Lesson 21's and Lesson 22's labels (keys - and `) cover `WaterLabel` and `StreamLabel` (Known limits, Lesson 24, in `docs/architecture.md`).

Reading:

- Alex Vlachos, "Water Flow in Portal 2", SIGGRAPH 2010 course *Advances in Real-Time Rendering in 3D Graphics and Games*: the two-phase flow map.
- Jos Stam, "Stable Fluids", *SIGGRAPH 1999*, pp. 121–128: the semi-Lagrangian step.
- Keenan Crane, *Discrete Differential Geometry* (`discreteDifferentialGeometry.pdf`). §4.6.1, p. 68: div, grad and curl; §4.6.5, pp. 71–72: the divergence as ⋆d⋆; §4.7.3, pp. 75–76: the divergence theorem, and in the discrete setting the divergence as flux through a boundary. Printed page numbers; the PDF page index is one higher.
- Luna B. Leopold, Thomas Maddock Jr., *The Hydraulic Geometry of Stream Channels and Some Physiographic Implications*, U.S. Geological Survey Professional Paper 252, 1953: width, depth and velocity as powers of the discharge.
- Ven Te Chow, *Open-Channel Hydraulics*, McGraw-Hill, 1959: Manning's formula and tables of n.
- M. Minnaert, "On musical air-bubbles and the sounds of running water", *Philosophical Magazine* 16, 1933, pp. 235–248.
- Kees van den Doel, "Physically based models for liquid sounds", *ACM Transactions on Applied Perception* 2(4), 2005, pp. 534–546.
- William Moss, Hengchin Yeh, Jeong-Mo Hong, Ming C. Lin, Dinesh Manocha, "Sounding Liquids: Automatic Sound Synthesis from Fluid Simulation" (*ACM Transactions on Graphics* 29(3), 2010): restates the formulas of the two papers above (section 3.1).

Full entries: `docs/references.md`.

No earlier exercise is solved here. Lesson 24 E5 (fill the pits) stays open: this scene avoids the pits with a different terrain, and the pits of Lesson 01's terrain outside the valley still hold their water. Lesson 01 E2 (a Gaussian ridge along a straight line, with its gradient) stays open: the valley measures its offset along z from a curved axis and blends toward a floor profile; the perpendicular distance to a line and its gradient are not written anywhere. Lesson 24 E2 (travel time along a path) stays open: the channel's speed is never integrated along the path. Lesson 06 E5 (a moving source on a flight path, with per-emitter send rates) stays open: the water emitter moves, but its rate is Lesson 06's for all emitters. Lesson 08 E6 (one mesh per stone) stays open: the three stones are one union in one mesher. Among earlier scripts and tests only `test_24_flow_scene.gd` changed: it hands its `run/main_scene` check to `test_25_water_scene.gd`, and the Lesson 24 README says so. Earlier texts changed where this lesson made them stale: decision 0024 and Lesson 24's known limits in `docs/architecture.md` note that Page Up and Page Down are now taken; Lesson 20's section 3.3 no longer calls the scrolling water normals RNM's problem (P4(c)); the header of `tools/godot/capture.gd` names `StreamSurface`.

Earlier questions that point here: Lesson 05 R5 (how `/foot/step` grows when water appears), Lesson 19 R3 (what a water shader needs from the sky), Lesson 20 R2 (which blend fits two scrolled normal maps; this lesson blends slopes, P4(c)), Lesson 23 R4 (which scalar makes water run along a rock) and Lesson 24 R1 (which channels of the flow map scrolling normals and foam need; where ponds go). Reread them before section 3.

## 2. Predict

Notation: h(x, z) the height of the bed; b the base terrain of Lesson 01; u a velocity on the water surface (m/s); T the period of one phase (s); C the Courant number; Δx a grid spacing; D a depth; S a surface slope.

- **P1. A valley that drains.** `ValleyHeightField` sets h = b + w (f − b) with w = (1 − d²)³ for |d| < 1 (0 outside), d = (z − c(x)) / r, c(x) = z0 + A sin(kx), f(x) = f0 + s x + a sin(k_f x). (a) Show that h = f on the axis and that ∂h/∂z = 0 there. (b) Expand w for small d. Show that across the valley h ≈ f + 3 d² (b − f), and that the curvature across, ∂²h/∂z², is 6 (b − f) / r². Compute it for b − f = 1 m and 4.5 m with r = 12 m. (c) Why can no point of the axis be a local minimum if a k_f < s? Evaluate a k_f for a = 0.05 m and a wavelength of 16 m against s = 0.05. (d) The streamline runs on Lesson 24's mesh, not on the smooth surface. A vertex is a pit if all its neighbors are higher (Lesson 24 P6(c)). A vertex 0.5 m beside the axis has a neighbor 1 m downstream at 1 m beside the axis. With the floor falling by f' per meter and the curvature κ of (b), write the height difference between the two. For which f' can the neighbor be higher when κ = 0.19 /m? What does that say about a gentle floor in a meandering valley?
- **P2. Which way the surface flows.** (a) Near the axis, at 2 m from it, take κ = 0.1 /m and f' = 0.05. Estimate the cross component and the down-valley component of −∇h, and the angle of −∇h from the valley's direction. (b) A stream's surface is level across. Which slope moves its water, and in which direction? (c) The streamline from Lesson 24 zigzags across triangles. One pass of the filter [1/4, 1/2, 1/4] multiplies a sinusoidal wiggle of wavelength L samples by a factor. Find it (substitute e^(2πi n/L)). What do 12 passes do to a zigzag (L = 2), a wiggle of L = 4, and the meander (L ≈ 64 samples at 1 m)?
- **P3. The period of a flow map.** A copy of the ripple pattern carried for a time τ shows, at p, the pattern found at X(p) = p − u(p) τ. (a) Compute the Jacobian of X. Show that the pattern is stretched or compressed by at most |τ| ‖∇u‖ (relative, to first order). (b) Each copy runs τ from −T/2 to +T/2. For ‖∇u‖ = 0.325 /s, which T keeps the stretch below 0.25? (c) Where in the period is |τ| largest, and what is the copy's weight there? Find the largest of w · |τ| over the period. (d) Name two reasons why T cannot be made as small as one likes. (Hint: what changes 2/T times per second, and how far does the pattern move in one period?) Why do 1.2 s and 0.3 s suit Godot's TIME, which starts again from 0 after 3600 s?
- **P4. The flat moment.** Two ripple patterns a and b, independent, of equal RMS slope σ and mean zero, are blended as w0 a + w1 b with w0 + w1 = 1. (a) What is the RMS slope of the blend at w = (1/2, 1/2)? (b) What factor restores σ at every moment? (c) Why blend slopes and not unit normals?
- **P5. A backtrace in a rotation.** The velocity u = ω (−z, x) turns the plane about the origin. (a) For a uniform flow u = const, show that one Euler step X(p) ← X(p − u Δt) is exact for every Δt. Why does bilinear interpolation add no error when X is the texture coordinate field X(p, t) = p − u t? (b) In the rotation, the Euler departure point of a point at radius r lies at radius r √(1 + (ω Δt)²). Over half a turn (θ = π) in steps of Δt, estimate the accumulated error. Evaluate it for ω = 0.5 /s, r = 5 m, Δt = 0.1 s. (c) How should the error change when Δt halves, for Euler and for the midpoint rule?
- **P6. The Courant number.** C = |u| Δt / Δx. The foam grid has Δx = 0.5 m and steps 15 times per second; the stream runs at 0.52 to 2.17 m/s. Compute C. The semi-Lagrangian step is stable for every C: then what goes wrong when the departure point lies several cells away?
- **P7. Numerical blur.** On a line, with u > 0 and C ≤ 1, the step sets q_i ← (1 − C) q_i + C q_{i−1}. (a) Read this as one step of a random walk of a particle of q. Show that the variance grows by C (1 − C) Δx² per step. (b) Over a distance L, how many steps, and how much variance? (c) Which blurs more: half the time step, or twice? Which C gives no blur at all? (d) At 15 Hz, how far does a foam patch spread (σ) on the way from a stone to where it has decayed, 3.3 m downstream?
- **P8. Foam.** Without transport, dF/dt = S (1 − F) / t_rise − F / t_decay. (a) Find the steady value for S = 1, t_rise = 1 s, t_decay = 2.5 s. (b) Downstream of a source the water carries F away at speed U. Over what length does F fall by a factor e when U = 1.33 m/s? (c) For u = U t̂ along a stream, show that div u ≈ dU/ds and u · ∇|u| = U dU/ds near the centerline (t̂ changes only with s). What does that say about where the convergence source and the acceleration source switch on?
- **P9. Light through water.** (a) Water's index of refraction is about 1.33. Compute f0 = ((n − 1)/(n + 1))². Lesson 17 found Godot's built-in f0 = 0.16 SPECULAR²: which SPECULAR gives water's f0? (b) Light goes down to the bed and back up through depth d, at an angle θ from the vertical. Write the transmittance with an absorption coefficient α (Beer–Lambert). Evaluate it for d = 0.27 m, α = 2.5 /m, at θ = 0° and 60°. (c) With Schlick's approximation, how much does the surface reflect at 0°, 60°, 80° and 85° from the normal? Why does the shader add this to the alpha?
- **P10. Depth, width, speed.** (a) The depth is D = 0.02 a^0.4 (a in m²), clamped to [0.08, 0.6] m. Evaluate it at the spring (a ≈ 18 m²) and at the outlet (a ≈ 2990 m²). (b) For the parabolic cross-section of P1(b), h − f = ½ κ y² (y across), how wide is water of depth D? How does the width grow with a? Leopold and Maddock observed width growing about as the 0.5 power of the discharge: why can this terrain's channel not do so? (c) Manning: U = D^(2/3) S^(1/2) / n. Compute U for D = 0.3 m, S = 0.04, n = 0.07, and for n = 0.035.
- **P11. A bubble.** Minnaert's frequency is f0 = (1 / 2πr) √(3 γ p0 / ρ). (a) With γ = 1.4, p0 = 101 325 Pa, ρ = 1000 kg/m³, compute f0 r. Which radius rings at 440 Hz? (b) The SynthDef draws radii between 0.8 mm and 6 mm / (1 + speed). Which pitch range does still water have, and which water at 2 m/s? (c) A ring decays as e^(−βt), β = π f0 δ. Show that the number of cycles in one time constant does not depend on r, and evaluate it for δ = 0.04. (d) Bubbles arrive at 15 + 250 · speed · flow + 300 · foam per second. How many at speed 1, flow 1, foam 0?
- **P12. The message.** `/env/water` carries four 32-bit floats. (a) Count its bytes in OSC (address padded to 4, type tags ",ffff" padded, arguments). At 10 Hz, how many bytes per second? (b) The \stream synth also receives the water's distance through Lesson 06's `/emitter/pos`. By how many decibels does Lesson 06's gain 2 m / d drop from 2 m to 8 m?

## 3. Read

### 3.1 The valley: `valley_height_field.gd`

Read the header: the axis, the offset d, the weight w and the blend. The two Q/A answer P1(a)–(c) in words. `height()` calls `super(p)` (Lesson 01's `height()`) and returns it unchanged outside the band; `gradient()` is the product rule of its Q/A, with w'(d) = −6 d (1 − d²)² and ∇d = (−c'(x), 1) / r. Compare each line with your own derivative, then read how `test_25_water_math.gd` checks it with central differences of 1 cm (section 3.9; Lesson 01 E1 asks why the step matters). `axis_z()`, `floor_at()` and `floor_slope_at()` are the curves c and f and the slope f'. With `valley_half_width` 0 the class is identical to the base `HeightField` (tested).

The values are in `data/terrain/valley_height_field.tres`: Lesson 01's five values and r = 12 m, z0 = −42 m, A = 5 m, a meander wavelength of 64 m, f0 = −0.9 m, s = 0.05, a = 0.05 m over 16 m. Only the Lesson 25 scene's Terrain uses this file.

### 3.2 Lesson 24 in this scene

Nothing in `SurfaceFlow` changes. The scene gives it one more spring, first in the list, at (62, −43), the valley's head; its water path is `water_paths[0]`. The terrain mesh, the accumulation and the flow map are computed for the new height field. `SurfaceFlow.start_view` is OFF (5) so that Lesson 24's ribbons do not lie on the stream; **Space** shows them.

### 3.3 Two phases: `flow_phases.gd`

The header states the technique: two copies, each carried for one period and restarted, half a period apart, with triangle weights that are 0 at each copy's restart. `carried_time()` has the Q/A on the −1/2 (P3(c)); `contrast()` the Q/A on the flat moment (P4); `stretch()` and `longest_period()` are P3(a)–(b). These functions exist so that tests and tools can check the shader's formulas; the shader itself (section 3.6) computes the same lines per pixel.

### 3.4 The channel: `stream_channel.gd`

Read the header's six steps, then `_build()` step by step:

1. `resample()`, `smooth()` (read the Q/A on the zigzag, P2(c)), `resample()` again. The tangent t and the left normal (read the Q/A: t turned +90° about +y).
2. The bed height from the height field; the upstream area from Lesson 24's `accumulation.upstream`, the largest value within `accumulation_radius` (`_largest_upstream()`; the steepest-descent chains of Lesson 24 run in single lines of vertices, which the streamline need not touch), then the running maximum: area never shrinks downstream.
3. `hydraulic_depth()`: D = c a^e, clamped.
4. The level: bed + depth, averaged over 2 · `level_smoothing` + 1 samples, then the running minimum. Read the Q/A on what happens where the bed rises above the falling level.
5. The surface slope by central differences of the level, and `manning_speed()`.
6. `bank_distance()`: steps of 0.1 m outward until the bed reaches the level, then 12 bisections.

`nearest()` finds the closest point of the centerline; it is meant to search only the samples in the 3 × 3 buckets of 4 m around the query (read the Q/A for a point far from the stream). In Godot 4.6.2 the buckets stay empty: `_build()` appends through a cast, `(_buckets[key] as PackedInt32Array).append(i)`, and the cast copies the packed array, so the append changes the copy (found and measured in Lesson 26; see the Q/A of `SpaceColonization._hash_add()`). Every query therefore takes the far-point branch and searches all segments: the result is exact, and the cost grows with the number of samples. The code is left as it was measured, so that the timings of this lesson and of Lesson 26 hold. `value_at()`, `velocity_at()` and `wet_half_width()` read the per-sample arrays at a `Nearest`.

### 3.5 Carrying foam: `advection.gd`, `foam_field.gd`

`Advection`'s header states the transport equation, its solution along the paths of the water, and the two steps of the semi-Lagrangian method. Read `departure()` with its Q/A (P5), `substeps()` with its Q/A (P6), and `step_coordinates()` with the Q/A on the inflow edge. `step_scalars()` runs the backtrace in grid coordinates (velocities divided by Δx, times Δt) and reads `outside_value` for departure points outside the grid.

`FoamField`'s header gives the grid layout and the foam equation (P8). `_build()` finds for every node of a rectangle around the centerline its nearest centerline point, keeps the nodes within the wet width plus `blend_meters`, stores the channel velocity there, and evaluates the stones' SDF at the water level where a node lies within their bounding box (read the Q/A). `update_derivatives()` computes div u and u · ∇|u| by central differences (read the Q/A and DDG §4.7.3, p. 75: the divergence is the flux through a small boundary over its area). `_sources()` adds the three causes over their thresholds (read the Q/A on the threshold). `step()` splits the equation: transport, then decay and growth at each node. `channel_image()` writes the velocity in Lesson 24's byte encoding (`FlowMap.encode_velocity`, range `max_speed`), the wet weight and the stone distance; `foam_bytes()` writes the density and the source.

### 3.6 The shader: `stream_water.gdshader`

Read the header's Q/A in order: what moves, why a single carried coordinate fails, how two phases hide the reset (the ASCII plot of the weights), how far a copy is carried, where u comes from. Then `fragment()` in its seven numbered parts:

1. The velocity: decoded from the channel map (`decode_velocity()` is Lesson 24's formula), or from Lesson 24's flow map for technique 3, or zero. Read `stream_uv()`: why half a texel.
2. The phases and weights; technique 1 forces one copy.
3. `ripple_slope()` (read its two Q/A: slopes against normals, and the direction of green) and the contrast division.
4. The normal: up minus the slope, from the mesh's coordinates to the world (MODEL_MATRIX) to the camera (VIEW_MATRIX). No tangent frame is needed on a flat strip (compare Lesson 20 section 3.2).
5. Foam: the CPU density, broken up by the steepness of the carried ripples, and a ring at the stones.
6. Depth and alpha: Beer–Lambert over 2d / cos θ and Fresnel (P9). Read the Q/A on why the reflection belongs in the alpha.
7. The debug views, drawn through EMISSION.

The file ends with `#include` of Lesson 17's `custom_light.gdshaderinc`; the material sets `light_model` 3 (GGX) and `light_f0` 0.02.

### 3.7 The node: `stream_surface.gd`

Read the header: what each export is, and the order of events. `_process()` waits for `SurfaceFlow.is_ready()`, then `_start()` copies the path (the terrain pieces of `water_paths[path_index]`, in the Terrain's coordinates) and the stones' shapes with their transforms, and starts `_work()` (read its Q/A). `_finish()` builds the mesh with `build_mesh()` (read the Q/A on the corner order; UV2.x carries the depth to the shader), the two textures, and sets the material copy's uniforms. `_advance_foam()` (read its Q/A) starts one foam step at a time on a worker task and uploads the result when it ends; `nearest_water()` reads a snapshot of the foam taken at the upload, never the arrays a running step writes (read its Q/A on the clamp to the wet width).

### 3.8 Sound: `water_audio_reporter.gd`, `25_water.scd`

`WaterAudioReporter`'s header lists the message and its arguments. The address belongs to the environment class of decision 0003 (`/env/...`, 1–10 Hz). `_physics_process()` asks the stream for the water nearest the camera, moves the emitter there every tick (read the Q/A) and sends `/env/water` at `send_rate_hz` through a Lesson 04 `RateClock`. `message_for()` is static, so the test encodes it without a scene.

In `25_water.scd`, block 1 checks that Lesson 06's `~spatialize` exists, then defines `voice` (stored as `~waterVoice`): the bubble rate, the radius range, twelve voices each with its own `Dust` (read the Q/A), per bubble a radius held by `TExpRand`, f0 = 3 / r, β = π f0 δ, the time since the trigger from `Sweep`, the rising pitch, an envelope with a 0.3 ms rise, and a band of noise for the rush. SynthDef `\stream` has Lesson 06's argument names, so that Lesson 06's OSCdefs start and position it like any emitter; block 2's OSCdef `\envWater` finds the synths of kind `\stream` in Lesson 06's `~emitters` (read the Q/A) and sets speed, flow and foam.

### 3.9 The root, the scene, the tests, the tools

`src/lessons/flowing_water.gd` turns the camera toward `look_at_xz` (read the Q/A), maps **Page Up** and **Page Down**, and writes `HUD/StreamLabel` below `WaterLabel` (read the Q/A). The scene is the Lesson 24 scene with: the root renamed `FlowingWaterLesson` and its script replaced; `start_pitch_degrees` −12; the Terrain's field `valley_height_field.tres`; the player at (22, ·, −33.5); `SurfaceFlow.start_view` OFF and the spring (62, −43) first; the nodes `Emitters/Water` (SoundEmitter id 3, kind `stream`, amp 0.5, marker hidden), `StreamStones` (CurvatureMesher, `stream_stones.tres`, cell 0.1 m, at (19.35, −0.15, −37.59)), `Stream`, `WaterAudio` and `HUD/StreamLabel`.

`test_25_water_math.gd` checks: uniform flow exact at C = 0.8 and 4.6; the rotation's first and second order; a spike moved one cell at C = 1; the blur of a blob against L Δx (1 − C); no new maxima; substeps; the phase weights (sum, zero at each reset, the hidden jump); the contrast; the period bound; the valley's gradient, the base terrain outside the band, the floor on the axis and falling; the channel's resampling, smoothing, Manning, depth, level, `nearest()` and its sides; divergence and u · ∇|u| of linear fields; decay; the channel image's bytes; the `/env/water` bytes.

`test_25_water_scene.gd` runs the scene: the wiring, the two worker tasks, the path to the west edge, the mesh along the path (every row's centerline point within 1.5 m of the streamline, rows flat at the level, every triangle facing up), the material's textures and uniforms, the keys, the foam's uploads (on the worker thread, and on the main thread with `threaded` off), the emitter on the nearest water, the rate of `/env/water`, the HUD, the input map with the bindings of Lessons 15–24, and the Lesson 24 scene's untouched terrain. (It checked `run/main_scene` until Lesson 26 moved that check to `test_26_plants_scene.gd`.)

`tools/flowing_water.sh [valley|advection|phases|channel|foam|tweaks|all]` rebuilds the scene's computation without the scene and prints the numbers of sections 4 and 8 (about 45 s for all). `tools/water_nrt.sh [out.wav] [seed]` renders the sound offline; the seed fixes the random bubbles, so a second render gives the same samples.

## 4. Run and observe

Open `scenes/lessons/25_flowing_water.tscn` and press Cmd+R. The player stands on the south bank; the camera looks west, upstream of the three stones, toward the low sun (17:30, the day cycle stopped, as in Lesson 20).

- **O1. The start.** Watch `WaterLabel` and `StreamLabel`. How long until the stream appears, and what comes before it? Read Lesson 24's lines: how many minima, sinks and boundary exits now, against Lesson 24's scene (80 minima; 944 seeds in 79 sinks, 80 off the map)? Which water path is 145 m long, and how did it end? Run `tools/flowing_water.sh valley` and compare the margins and curvatures with P1(b).
- **O2. The reset.** Press **Page Down** once (one phase). Watch one spot of water for ten seconds. What happens once per period, and how long is the period? Press **Page Up** twice (phases): which weight stays at 1 in this technique? Then press it four more times, back to lit.
- **O3. Sheet flow.** Press **Page Down** twice more (sheet flow) and **Page Up** once (flow). Compare the colors with the channel flow (Page Down once more, back to the first technique). Then the stretch view (Page Up twice) under both techniques. Where do the checkers tear, and within how many periods? Compare with P2(a) and P3.
- **O4. Phases and stretch.** In the first technique, watch the phases view and the stretch view. Do the squares stay square? Run `tools/flowing_water.sh phases`: the largest ‖∇u‖ of the channel flow and of the sheet flow, where the largest lies, the periods they allow (P3(b)), and the RMS slope of a blend (P4).
- **O5. Foam.** Press **Page Up** to the foam view. Where are the sources (red), where the stones (blue rings), where the trails (white)? How long are the trails behind the stones? Run `tools/flowing_water.sh foam`: the percentiles of div u and u · ∇|u|, the share of nodes with a source, the foam after 1, 5, 10, 20 s, the profile behind the middle stone. Compare with P8.
- **O6. Advection, measured.** Run `tools/flowing_water.sh advection`. Read the uniform-flow lines: why is the error largest for the smallest step? Read the rotation lines: the error within 5 m of the center against P5(b)–(c), and the error over the whole grid. Read the blob lines against P7.
- **O7. Rate and cost.** On the HUD, read the foam step's time and the rate. In the foam lines of the tool, compare the profiles behind the stone and the totals at 5, 15 and 60 Hz, with both backtraces. Does the in-game foam depend on the backtrace?
- **O8. Sound.** Boot the server yourself, run `06_spatial_audio.scd` blocks 1 and 2, then `25_water.scd` blocks 1 and 2, and walk along the stream (upstream: shallow and slow; downstream: deeper). Read the audio line of the HUD. Then run `tools/water_nrt.sh`: how do level, bubbles per second and zero crossings change with speed, flow and foam, and with distance? Run it again with another seed (`tools/water_nrt.sh out.wav 3`): which numbers move, and by how much? Compare with P11(d) and P12(b).
- **O9. Depth and edges.** Press **Page Up** to the depth view and walk to the water's edge. Where are the contours closest together? Back in the lit view, look straight down at the edge and then along the stream at a low angle: where does the bed show, where the sky?

## 5. Tweak

Restore each change after the observation. `Stream` and `SurfaceFlow` compute once at the start: change their exports in the Inspector of the scene and run again (Cmd+R). Material values (data/water/stream_water_material.tres) are read by `Stream` at the start too; the node works on a copy.

- **T1. The period.** Set **Flow Period** in the material to 0.3, then 4.8. What do you see at each, and which bound of P3 does each violate?
- **T2. No contrast correction.** Turn **Preserve Contrast** off. Watch the lit view at a low angle toward the sun. What pulses, and at which frequency?
- **T3. A gentler floor.** In `data/terrain/valley_height_field.tres` set **Floor Slope** to 0.04 (only the Lesson 25 scene uses this file). Where does the first spring's water go now? Is there a stream? Compare with P1(d).
- **T4. Foam rate.** On `Stream`, set **Foam Step Hz** to 60, then to 5. What happens to the step time on the HUD and to the foam behind the stones? Set **Max Courant** to 0.1 at 5 Hz: how many substeps?
- **T5. Winding.** In `build_mesh()`, change the indices to `[a, b, a + 1, b, b + 1, a + 1]`. Predict, then run. Then look at the surface from below with the editor's free camera; the player cannot go under the water.
- **T6. Smoother bed, faster water.** On `Stream`, set **Manning N** to 0.035. Read the speed range on the HUD and watch the ripples.
- **T7. Absorption.** Set **Absorption** in the material to 0, then 10. What does each look like straight down and along the stream?
- **T8. Backtrace.** On `Stream`, set **Backtrace** to Euler. Can you see a difference? Why (P6)?

## 6. Exercises

- **E1 ★ Froude number.** Show U and the Froude number Fr = U / √(g D) of the nearest water on the HUD. Where along the stream is the flow supercritical (Fr > 1)? Mark those reaches in the flow view.
- **E2 ★ A splash layer.** Append a fifth argument to `/env/water` (Lesson 04's rule: new arguments at the end): the largest foam source within 3 m of the listener. Add a layer of bursts to `\stream` that answers it, and extend `tools/water_nrt.sh` to measure it.
- **E3 ★★ Water around the stones.** Near a stone, remove the part of u that points into it: u ← u − max(0, u · n) n · (1 − smoothstep(0, r, d)), n the unit gradient of the SDF (Lesson 07 `gradient()`), d the distance. Write it in `FoamField._build()`. Compare the stretch view and the foam trails before and after. Is the new field still free of divergence where the old one was?
- **E4 ★★ Cubic interpolation.** Add a Catmull–Rom option to `Advection.step_scalars()`. Measure the blob's σ² against C as in O6. Does a value ever exceed the old maximum now? Clamp each result to the range of the 4 × 4 neighbors and measure again.
- **E5 ★★ Three phases.** Write a version of the shader with three copies a third of a period apart and weights that sum to 1 and vanish at each copy's reset. Compute the contrast factor and the largest weighted stretch, and compare with two phases.
- **E6 ★★ Advected coordinates in the game.** Keep two coordinate fields on the foam grid, step them with `step_coordinates()` (each reset to X = p at its own phase), upload them as an RG float texture, and add a technique that reads the ripple map at those coordinates instead of p − u τ. Compare the stretch checkers in the bends and the cost per step.
- **E7 ★★ Water footsteps.** When a foot is below the water level (`nearest_water()` depth and the foot's height), send Lesson 05's `/foot/step` with a new surface and write a SynthDef of it: a splash and a few large bubbles.
- **E8 ★★★ Shallow water.** Replace the prescribed U by the shallow-water equations on the foam grid: height H and velocity v, with semi-Lagrangian advection of v, the pressure term −g ∇(h + H), and Manning friction. Start from the channel's level and speed. Does the solution keep the level of section 3.4? Where do standing waves form behind the stones?
- **E9 ★ Night water.** Run the day cycle (Lesson 19, the time-scale key) through dusk. Which uniforms of the material would you drive from `DayCycle` so the water stays readable at night? Try one.

## 7. Reflect

- **R1.** Lesson 26 places plants. Which quantities of this lesson (distance to the water, depth, the wet width, the valley weight w) would decide where reeds, scrub and bare rock go?
- **R2.** Lesson 27 drives plants and audio with one wind field. Wind also ruffles water. How would a second set of ripples carried by the wind combine with the flow's two phases, and which periods would each need?
- **R3.** Lesson 28 maps game state to music. The nearest water's speed, flow and foam arrive ten times per second. Which would you map to tempo, which to density, which to timbre? Is the stream part of the score or of the ambience?
- **R4.** Lesson 29 builds buses and reverb zones. The valley's walls are close to the stream. What reverb would a listener in the valley hear, and how would you find its size from the terrain?
- **R5.** Lesson 24 R4 asked which holds would be wet. Which parts of the stones are wet now, and how would the rock shader of Lesson 20 show it (darker albedo, lower roughness) from the stone's distance to the water level?
- **R6.** Lesson 31 builds editor tools. An editor that lets you draw the stream's path by hand would bypass Lesson 24's streamline. What would `StreamChannel` need instead, and what would keep a drawn stream from running uphill?

## 8. Answers

<details><summary>P1</summary>

(a) On the axis d = 0, w = 1: h = b + (f − b) = f. ∂h/∂z = ∂b/∂z (1 − w) + (f − b) ∂w/∂z; with w = 1 and ∂w/∂d = −6 d (1 − d²)² = 0 at d = 0, both terms vanish.

(b) (1 − d²)³ = 1 − 3d² + 3d⁴ − d⁶, so w ≈ 1 − 3d² and h ≈ f + 3d² (b − f) to second order (b and f vary along z only through b; at the axis the term (1 − w) ∂b/∂z is of order d²·∂b/∂z and does not change the curvature at d = 0). With d = (z − c)/r, ∂²/∂z² of 3 (z − c)² (b − f) / r² is 6 (b − f) / r². For r = 12 m: 0.042 /m at b − f = 1 m, 0.19 /m at 4.5 m. Measured (`valley`): the margin b − f runs from 1.024 m (at x = 55.1) to 4.556 m, so the curvature from 0.043 to 0.190 /m.

(c) On the axis h = f(x), and f'(x) = s + a k_f cos(k_f x) ≥ s − a k_f > 0: along the axis h falls toward −x everywhere, so every axis point has a lower point next to it. a k_f = 0.05 · 2π/16 = 0.0196 < 0.05; f' runs from 0.0304 to 0.0696.

(d) The upstream vertex sits at f + ½ κ (0.5)², the downstream one at f − f' + ½ κ (1)². The neighbor is higher when f' < ½ κ (1 − 0.25) = 0.375 κ = 0.071 for κ = 0.19 /m. Every f' of this floor (0.030–0.070) lies below that, so a vertex whose downstream neighbors all sit farther from the axis can be a pit, where the meander crosses the grid at an angle. Whether one forms depends on where the vertices fall; the streamline also leaves vertices through faces. Measured: with s = 0.05 the first spring's water reaches the west edge after 144.6 m and 39 of 39 springs along the valley do; with s = 0.04 it ends in a sink after 24 m (T3). On Lesson 01's terrain the same spring's water ends in a sink after 16.2 m. The valley band holds 5 minima at s = 0.05, all 4.5 to 11.8 m from the axis: on the banks and at the band's rim.
</details>

<details><summary>P2</summary>

(a) Across: about κ · 2 m = 0.2; along: 0.05. The angle from the valley's direction is arctan(0.2 / 0.05) ≈ 76°: −∇h of the bed points almost straight at the axis. Measured on the stream's grid: the bed field (at 10 m/s per unit slope) has ‖∇u‖ up to 2.9 /s, nine times the channel flow's 0.33 /s (O4).

(b) The slope of the water surface, which is level across: its gradient points along the stream, so the water moves along the centerline's tangent, downhill along the level. −∇h of the bed is the direction of a thin sheet of rain water (Lesson 24), not of a stream that fills its bed.

(c) For q_n = e^(2πi n/L): ¼ e^(−iφ) + ½ + ¼ e^(iφ) = ½ (1 + cos φ) = cos²(φ/2), φ = 2π/L, so the factor is cos²(π/L). L = 2: 0 (one pass removes it); L = 4: ½ per pass, 2.4 × 10⁻⁴ after 12; L = 64: 0.9976 per pass, 0.971 after 12 (the meander's amplitude shrinks by 3 %). Measured: the largest turn between segments is 90° on the streamline and 3.7° on the centerline.
</details>

<details><summary>P3</summary>

(a) ∂X/∂p = I − τ ∇u. A small vector δ maps to δ − τ (∇u) δ; its length changes by at most |τ| ‖∇u‖ |δ| (with ‖·‖ the largest singular value; the Frobenius norm is an upper bound, the one the tool measures).

(b) (T/2) · 0.325 ≤ 0.25 gives T ≤ 1.54 s. The scene uses 1.2 s: largest stretch 0.20. Measured (`phases`): channel 0.325 /s (99th percentile 0.223, which allows 2.24 s); the largest value lies at the stream's last meter, at (−63.5, −41.5), where the level's slope is taken one-sided.

(c) At phase 0 and 1, |τ| = T/2, where w = 0. With x = |phase − ½|, w = 1 − 2x and w · |τ| = (1 − 2x) x T, largest at x = ¼: T/8. At T = 1.2 s the weighted stretch is at most 0.15 · 0.325 = 0.049.

(d) The weights change 2/T times per second; below some T the cross-fade is seen as flicker. And in one period the pattern moves only |u| T: for slow water and a short period the ripples move a few centimeters before they are faded out, and the eye sees fading rather than flow. 3600 / 1.2 = 3000 and 3600 / 0.3 = 12 000 are whole numbers, so fract(TIME / T) is continuous at the rollover.
</details>

<details><summary>P4</summary>

(a) Var(w0 a + w1 b) = (w0² + w1²) σ², so the RMS is √(w0² + w1²) σ = σ / √2 ≈ 0.71 σ at w = (½, ½).

(b) Divide by √(w0² + w1²). Measured on the ripple map with the shader's shift (0.37, 0.61) tile: one copy 0.1229; at w0 = 0.75: 0.0962 without and 0.1217 with the division; at w0 = 0.5: 0.0855 without (0.696 of one copy; the two copies are not quite independent) and 0.1209 with it.

(c) The slope of a blended height is the blend of the slopes (differentiation is linear). The mean of two unit normals is shorter than 1 and points between them in a way that depends on both tilts; renormalized, it is not the normal of any blended height. Lesson 20 R2 asked which blend of its section 3.3 fits. None of them: UDN, whiteout and RNM lay a detail on a base, both at full strength (RNM rotates the detail into the frame of the base normal). The two phases are one pattern at two weights that sum to 1, neither the base of the other; their blend is a weighted mean, and the weighted mean of the slopes is the slope of the weighted mean of the heights. A second pattern laid on top of the flow's ripples, such as wind ripples (R2 of this lesson), would be a detail on a base, and there Lesson 20's blends apply.
</details>

<details><summary>P5</summary>

(a) X(p, t + Δt) = X(p − u Δt, t) = p − u Δt − u t = p − u (t + Δt): exact for any Δt. X is linear in p, and bilinear interpolation reproduces linear functions, so reading it between nodes adds nothing. Measured: largest error 7.6 × 10⁻⁵ m at Δt = 0.1 s (60 steps), 6.4 × 10⁻⁶ at 1 s (C = 1.52, 6 steps), 1.4 × 10⁻⁶ at 3 s (C = 4.57, 2 steps). These are the roundings of 32-bit `Vector2` positions near 10 m (spacing about 10⁻⁶ m), one per step: more steps, more rounding.

(b) Per step the radius grows by r ((1 + (ωΔt)²)^(1/2) − 1) ≈ ½ r (ωΔt)²; the angle is also short by about (ωΔt)³/3 per step. Over θ/(ωΔt) steps the radial error adds to about ½ r ω θ Δt = ½ · 5 · 0.5 · π · 0.1 = 0.39 m. Measured: 0.409 m within 5 m of the center (the farthest nodes are at 5 m).

(c) Euler: the error halves (first order). Midpoint: it falls by four (second order). Measured: Euler 1.86, 0.836, 0.409, 0.201 m at Δt 0.4, 0.2, 0.1, 0.05 s (ratios 2.22, 2.04, 2.03); midpoint 0.107, 0.0258, 0.00649, 0.00124 m (ratios 4.13, 3.98, 5.24). Over the whole grid the error is about 10 m at every step: at the inflow edges, X outside the grid is assumed to continue with slope 1 (the Q/A of `step_coordinates()`), which is wrong for a rotation.
</details>

<details><summary>P6</summary>

C = |u| / (15 · 0.5): 0.07 at 0.52 m/s, 0.29 at 2.17 m/s. One substep suffices (`substeps()` returns 1; at a 1 s step it would return 5). With C of several cells the backtrace samples u at two points and steps straight across the cells between them: in a bend it cuts the corner, and near a stone it would jump over the change of velocity. Stability says nothing about that; accuracy does.
</details>

<details><summary>P7</summary>

(a) A particle of q stays with probability 1 − C and moves one cell with probability C: the variance of one step is C (1 − C) Δx² (a Bernoulli variable times Δx).

(b) L / (C Δx) steps; the variance grows by L Δx (1 − C).

(c) Halving the step halves C and raises the blur toward L Δx; doubling C toward 1 lowers it; C = 1 moves every value by one whole cell: no blur. Measured, blob of σ² = 1 m² moved 40 m on 0.5 m: growth 19.0, 18.0, 15.0, 10.0, 5.0, 0.0 m² at C = 0.05, 0.1, 0.25, 0.5, 0.75, 1.0, equal to the formula to 0.02 m²; at C = 1.5 (fraction ½ per step, 53 steps) 3.4 m².

(d) U = 1.33 m/s at the middle stone, C = 1.33 / 7.5 = 0.18: σ² = 3.3 · 0.5 · 0.82 = 1.35 m², σ ≈ 1.2 m along the flow. The blur acts along the flow only; across it the velocity has no component.
</details>

<details><summary>P8</summary>

(a) S (1 − F) / t_r = F / t_d gives F = S t_d / (S t_d + t_r) = 2.5 / 3.5 = 0.71. `FoamField.step()` takes steps of h: first the decay, F ← k F with k = e^(−h/t_d), then the growth, F ← F + S (1 − F) h / t_r. Its steady value is F = (S h/t_r) / (1 − k + k S h/t_r): for S = 1, 0.765 at 5 Hz, 0.731 at 15 Hz, 0.718 at 60 Hz, approaching 0.714 as h → 0.

(b) F decays as e^(−t / t_d) while it travels U t: the length is U t_d = 3.3 m. Measured behind the middle stone (`foam`, at the scene's 15 Hz): 0.55 at the stone, 0.60 at 1 m, 0.48 at 2 m, 0.42 at 4 m, 0.25 at 6 m, 0.15 at 8 m. None reaches the steady value 0.73 of (a): the water carries the foam on while it grows. The third stone stands 3 m downstream and adds its own foam; from 4 to 8 m the density falls by a factor 2.8, an e-folding length of about 3.9 m. The source region around each stone (the stone plus 0.6 m) keeps adding foam over its length, and the blur of P7 spreads the trail; both lengthen it.

(c) With u = U t̂: div u = t̂ · ∇U + U div t̂. `StreamChannel.velocity_at()` carries t̂ and U unchanged along each normal of the centerline. In a bend of radius R = 1/κ the field t̂ is then tangent to circles about the bend's center, and div t̂ = 0 (in polar coordinates about that center t̂ = θ̂, whose divergence is (1/ρ) ∂(1)/∂θ = 0). At an offset n toward the center, a step ds along the centerline is a step (1 − κ n) ds along the water's path, so t̂ · ∇U = (dU/ds) / (1 − κ n) and div u = (dU/ds) / (1 − κ n): equal to dU/ds on the centerline, with a correction of first order in the offset, κ n (10 % at n = 2 m in a bend of 20 m radius). ∇|u| = ∇U, so u · ∇|u| = U (dU/ds) / (1 − κ n), U dU/ds on the centerline. Convergence foam (div u < 0) marks slowing water, acceleration foam (dU/ds > 0) speeding water: the two sources switch on at opposite ends of each riffle. Measured: div u has percentiles −0.183, −0.098, 0.005, 0.100, 0.223 /s (1st, 5th, 50th, 95th, 99th); u · ∇|u| −0.309, 0.005, 0.171, 0.386 m/s² (1st, 50th, 95th, 99th).
</details>

<details><summary>P9</summary>

(a) (0.33 / 2.33)² = 0.0201. SPECULAR = √(0.02 / 0.16) = 0.354, the material's `water_specular`.

(b) e^(−2αd / cos θ): 0.259 at 0° and 0.067 at 60° (`tweaks`). This takes the path at the angle in air. The ray bends where it enters the water (Snell: sin θ_w = sin θ / 1.33; θ_w = 40.6° at θ = 60°), so the path in the water is 2d / cos θ_w = 2.63 d, and the transmittance at 60° is 0.169. The shader keeps the air angle (section 3.6, part 6): its water turns opaque toward the horizon sooner than real water, where Fresnel's reflection takes over the pixel (c).

(c) 0.020, 0.051, 0.398, 0.641 at 0°, 60°, 80°, 85°. The alpha decides how much of the pixel is the water's own light. The reflected fraction F belongs to it whatever the depth; without it shallow water at a grazing angle would let the bed through where a real stream mirrors the sky.
</details>

<details><summary>P10</summary>

(a) 0.02 · 18^0.4 = 0.064 m → clamped to 0.08 m; 0.02 · 2990^0.4 = 0.49 m. Measured: depth from 0.080 to 0.566 m (mean 0.334 m): the averaging and the running minimum of the level lift the outlet's depth above the formula. Where the smoothed centerline crosses higher ground, the level is raised to keep `min_depth` (section 3.4, step 4): at 3 of 134 samples (`channel`; the HUD's path line).

(b) ½ κ y² = D at y = √(2D/κ): width 2√(2D/κ) ∝ D^0.5 ∝ a^0.2. A river cuts its own bed and widens it as the discharge grows; this valley's shape is fixed by its formula, and the width follows the depth through the fixed curvature. Measured: the wet width divided by 2√(2D/κ) (κ from P1(b)) has a median of 1.01 (10th–90th percentile 0.92–1.09).

(c) 0.3^(2/3) · 0.2 / 0.07 = 1.28 m/s; with n = 0.035, 2.56 m/s. Measured over the stream: n = 0.07 gives 0.52–2.17 m/s (mean 1.40); n = 0.035 gives 1.03–2.50 m/s, with 89 of 134 samples at `max_speed` (T6).
</details>

<details><summary>P11</summary>

(a) √(3 · 1.4 · 101 325 / 1000) / 2π = √425.6 / 6.283 = 3.28 m/s. 440 Hz: r = 7.5 mm (6.8 mm with the code's 3.0 m/s).

(b) At speed 0: 3 / 0.006 = 500 Hz to 3 / 0.0008 = 3750 Hz. At 2 m/s the largest radius is 2 mm: 1500 to 3750 Hz. Measured zero crossings of the rendered left channel: 3940 per second at speed 0 and 9200 at speed 2 (seed 25; 3640–4180 and 8820–9330 over nine seeds; the rush's noise band also rises with speed).

(c) In one time constant 1/β the bubble rings f0 / β = 1 / (π δ) cycles, whatever f0: 8.0 cycles for δ = 0.04.

(d) 15 + 250 = 265 per second. Measured (`tools/water_nrt.sh`, impulses on the third channel over 2.5 s, seed 25): 18 per second at speed 0 (expected 15), 255 at speed 1 and flow 1 (265), 493 at speed 2 and flow 1 (515), 532 with foam 1 (565); over nine seeds 11–18, 255–272, 493–529 and 532–583. Dust is a Poisson process: at 15 per second, 2.5 s hold 37.5 bubbles on average with a standard deviation of √37.5 ≈ 6.1, ±2.4 per second; at 515 per second, ±14 per second.
</details>

<details><summary>P12</summary>

(a) "/env/water" is 10 characters + a null = 11, padded to 12; ",ffff" + null = 6, padded to 8; four floats 16: 36 bytes (tested). 360 bytes per second, plus the UDP and IP headers.

(b) 20 log₁₀(8 / 2) = 12.0 dB. Measured RMS of `\stream` at 2, 8, 32 m: −31.9, −44.0, −56.1 dB (seed 25), 12.1 dB per factor 4 at both steps. The three renders start from the same seed and hold the same bubbles; the 0.1 dB beyond the gain's 12.0 dB is Lesson 06's air low-pass, whose cutoff falls from 18.5 kHz at 2 m to 8.8 kHz at 32 m.
</details>

<details><summary>O1</summary>

Headless: the first frame blocks the main thread for about 5.7 s while the meshes of the earlier lessons and the stones are built; the game is frozen until it ends, 6.3 s after the start. The Lesson 24 scene's first frame takes 4.1 s; the stones' mesh (1.3 s on the CPU) is most of the difference. Windowed runs build the stones' pass 1 on the GPU, and the first frame takes about 4.9 s. From then on the frames run while `SurfaceFlow` computes on its worker thread for 1.4 s (ready at 7.7 s) and the stream's task takes about 1.3 s more: the stream appears 9.0 s after the start (8.3 s windowed). After the first two frames the longest frame is 27 ms headless (30 ms windowed), the one in which `SurfaceFlow` hands over its results.

Lesson 24's lines: 69 minima, 78 maxima, 144 saddles; 779 of 1024 seeds in 68 sinks, 245 off the map (most of the valley's seeds leave at the west edge); the first water path is 145 m long and ends at the boundary. The gradient line reads mean 0.0328 and largest 0.1045 against Lesson 01's analytic gradient: the valley's banks curve more than the ripples, and the mesh's first-order error grows with the curvature (Lesson 24 P3(a)). `valley`: margin 1.024–4.556 m, curvature 0.043–0.190 /m.
</details>

<details><summary>O2</summary>

Once every 1.2 s the whole surface jumps: the single copy's offset goes from −u T/2 to +u T/2 in one frame (1.8 m at 1.5 m/s; the test measures the jump with `FlowPhases.sample_point()`). In the phases view of this technique the surface is pure red: w0 = 1.
</details>

<details><summary>O3</summary>

Channel flow: one hue along the stream, changing with the bends. Sheet flow: the two halves of the stream show opposite cross directions (the left half and the right half point toward the middle, P2(a)), and the stretch checkers shear into streaks within each period: (T/2) ‖∇u‖ = 0.6 · 2.9 = 1.8, against 0.20 for the channel flow. The bound of P3(b) would ask for T ≤ 0.17 s on the sheet flow.
</details>

<details><summary>O4</summary>

The squares shear a little and stay readable: the largest stretch is 0.20 and 99 % of the wet nodes stay below (T/2) · 0.223 = 0.13. In the phases view the surface goes red–yellow–green–yellow–red with period 1.2 s and the same color everywhere: the weights depend on time only. Tool numbers: P3(b), P4(b).
</details>

<details><summary>O5</summary>

In the start view the sources sit around the stones (blue rings, 0.6 m), with white trails downstream. The convergence and acceleration sources lie farther downstream, out of view: of the 357 nodes over a threshold, 282 lie between x = −68 and −40 m (the last 25 m of the stream, where the level steepens toward the west edge), 1 near x = −30, 72 between x = −24 and −8 m, and 2 between x = 8 and 16 m. Measured (`foam`): 168 nodes over the convergence threshold, 189 over the acceleration threshold, 90 within 0.6 m of a stone; 447 of 3731 wet nodes (12.0 %) have S > 0. Foam 25.0, 50.8, 52.8, 53.0 m² after 1, 5, 10, 20 s at 15 Hz (the scene's HUD: 53 m²): steady after about 5 s (two decay times); 2.2 % of the wet nodes above 0.5. Trail behind the middle stone: P8(b).
</details>

<details><summary>O6</summary>

Uniform flow: P5(a), rounding. Rotation: P5(b)–(c); the 10 m error over the grid comes from the inflow edges. Blob: P7(c).
</details>

<details><summary>O7</summary>

The HUD shows 5.5 to 8 ms per step at 15 Hz on a worker thread (median 7.6 ms over 20 s, headless and windowed), one substep. The tool's `foam` line runs the steps back to back and measures 5.2 ms; T4 shows how the step time in the scene changes with the rate. Tool (`foam`), behind the middle stone at 0, 2, 4, 6, 8 m: 0.60, 0.51, 0.44, 0.26, 0.16 at 5 Hz (C = 0.6 at 1.5 m/s); 0.55, 0.48, 0.42, 0.25, 0.15 at 15 Hz (0.2); 0.53, 0.47, 0.41, 0.25, 0.15 at 60 Hz (0.05). Totals after 20 s: 57.0, 52.9, 51.5 m² with Euler and 57.2, 53.0, 51.5 m² with the midpoint rule. The rate changes the total by up to 11 % (5 Hz against 60 Hz); part of it is the split of decay and growth, whose steady value rises with the step (P8(a)). The backtrace changes it by less than 0.4 %, because the flow turns little within a step (C ≤ 0.9 even at 5 Hz, bends of about 20 m radius).
</details>

<details><summary>O8</summary>

`tools/water_nrt.sh` (probe at 2 m ahead, measured from 2.5 s of each 5 s case; seed 25, and the range over nine seeds, 25 and 1–8):

| speed (m/s) | flow | foam | peak (dB) | RMS (dB) | RMS, nine seeds | bubbles/s | nine seeds | expected | crossings/s |
|---|---|---|---|---|---|---|---|---|---|
| 0 | 0.2 | 0 | −24.7 | −42.8 | −44.3 to −40.6 | 18 | 11–18 | 15 | 3940 |
| 0 | 1.0 | 0 | −24.7 | −42.8 | −44.3 to −40.6 | 18 | 11–18 | 15 | 3940 |
| 0.5 | 0.2 | 0 | −22.0 | −39.1 | −39.8 to −37.8 | 37 | 37–43 | 40 | 5680 |
| 0.5 | 1.0 | 0 | −19.8 | −34.0 | −34.0 to −32.9 | 127 | 127–153 | 140 | 4620 |
| 1 | 0.2 | 0 | −23.8 | −37.2 | −37.6 to −36.9 | 64 | 62–71 | 65 | 6480 |
| 1 | 1.0 | 0 | −18.0 | −31.4 | −31.4 to −30.5 | 255 | 255–272 | 265 | 6120 |
| 2 | 0.2 | 0 | −19.1 | −35.4 | −35.4 to −34.9 | 106 | 106–127 | 115 | 9200 |
| 2 | 1.0 | 0 | −17.6 | −27.3 | −27.3 to −27.0 | 493 | 493–529 | 515 | 9200 |
| 1 | 1.0 | 1 | −17.9 | −28.6 | −28.6 to −28.1 | 532 | 532–583 | 565 | 4850 |

At speed 0 the two rows are equal: flow enters the bubble rate and the rush's level only in a product with the speed, and with one seed the two renders draw the same bubbles. The RMS rises by 15.5 dB from still water to fast, full water (speed 2, flow 1; 13.4 to 17.3 dB over the nine seeds), and the density by a factor of 27 (expected 515 / 15 = 34). The sparse cases vary most between seeds: at 15 bubbles per second a few bubbles more or less move the RMS by up to 3.7 dB. No case clips or holds NaN. `\stream` itself at 2, 8, 32 m: RMS −31.9, −44.0, −56.1 dB (P12(b)). In the game the HUD's audio line at the start reads about 1.07 m/s, flow 0.82, distance 6.6 m.
</details>

<details><summary>O9</summary>

The contours crowd at the edges, where the bed rises fastest across the stream, and spread in the middle (a parabola's slope grows with the distance from its bottom). Straight down the bed shows through (transmittance 0.26 at 0.27 m depth, more in the shallower water near the edge, which also fades out over 0.12 m); along the stream at a low angle the water turns to a mirror of the sky and the sun (Fresnel 0.40 at 80°).
</details>

<details><summary>T1</summary>

At 0.3 s the weights cross-fade 6.7 times per second: the surface shimmers, and slow water moves its ripples only a few centimeters before they fade (P3(d)); the stretch is at most 0.05. At 4.8 s the stretch reaches 0.78 (weighted 0.20): the checkers and the ripples smear in the faster reaches before each fade. 4.8 also divides 3600.
</details>

<details><summary>T2</summary>

The ripples flatten twice per period, at 2 / 1.2 = 1.67 Hz, most visible in the sun's glint: the RMS slope falls from 0.123 to 0.086 (P4(b)) and the highlight swells and shrinks with it.
</details>

<details><summary>T3</summary>

The first spring's water stops in a sink after 24.0 m, at (40, −46); the margin below the base terrain also drops to 0.41 m (`tweaks`). `Stream` builds a channel of 22.7 m (24 samples, depth 0.08–0.26 m) that ends at the sink: no stream reaches the stones (P1(d)).
</details>

<details><summary>T4</summary>

At 60 Hz the HUD's step time falls to about 5.7 ms; at 5 Hz it rises to about 16 ms (medians over 20 s, headless; 7.6 ms at 15 Hz). The arithmetic of a step does not depend on dt, and the tool, which runs the steps back to back, measures 5.2 ms; why a worker that waits between steps takes longer for each was not isolated (the processor's clock and caches are candidates). At 60 Hz the worker thread is busy for about 0.3 s of every second, and the foam is weaker near the stones (0.53 against 0.55 at the middle stone; O7). At 5 Hz the foam texture changes five times per second, each time by about 0.27 m near the middle stone (1.33 m/s · 0.2 s, half a texel); the shader's ripples still move every frame. With Max Courant 0.1 at 5 Hz, `substeps()` returns ⌈2.5 / 5 / 0.5 / 0.1⌉ = 10.
</details>

<details><summary>T5</summary>

The triangles turn counterclockwise seen from above: the surface faces down and is culled from above (`cull_back`). Seen from below in the editor it appears. The test's check "all triangles face up" fails.
</details>

<details><summary>T6</summary>

Speeds 1.03–2.50 m/s, 89 of 134 samples clamped at 2.5 m/s (`channel`): two thirds of the stream runs at the cap, the mean rises from 1.40 to 2.28 m/s, and the ripples move about 1.6 times faster; the largest carried distance |u| T / 2 reaches 1.5 m, three quarters of a tile.
</details>

<details><summary>T7</summary>

At 0 the water lets the bed through everywhere and only the reflection remains: a glassy film whose alpha is Fresnel alone (0.02 straight down). At 10 the transmittance at 0.27 m is 0.005: the water is opaque and dark except at the 0.12 m edge fade.
</details>

<details><summary>T8</summary>

No visible difference: at 15 Hz the foam totals differ by 0.1 m² of 53 (52.9 and 53.0 m², O7). With C ≤ 0.3 and bends of about 20 m radius the departure points of both rules lie within a few millimeters of each other; the midpoint rule pays off when the flow turns within a step (P5(c)).
</details>
