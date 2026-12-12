# 0025. A stream in a carved valley, a level channel along a Lesson 24 water path, two-phase flow mapping, semi-Lagrangian foam, /env/water

Status: accepted, 2026-11-28 (Lesson 25).

## Context

Lesson 25 adds flowing water: a stream that follows the terrain gradient, a flow-map shader with scrolling normals, foam, depth and edge fade, and a sound. Constraints and measured facts:

- Lesson 24's water paths on Lesson 01's terrain end in ripple pits after 1–16 m (80 minima at 1 m spacing). A water path from (62, −43) on that terrain ends in a sink after 16.2 m.
- Filling the pits is Lesson 24 exercise E5. A later lesson must not rely on an exercise, and a lesson that implements one must open with a notice (CLAUDE.md).
- Lesson 01 exercise E2 asks for a Gaussian ridge along a straight line (perpendicular distance, its gradient). Lesson 01's exercises stay unsolved by later code.
- Earlier lesson scenes must keep running unchanged; every scene from Lesson 01 on shares `data/terrain/sandbox_height_field.tres`.
- `SurfaceFlow` (Lesson 24) gives the streamline of −∇h from a spring, the upstream area per vertex and a flow map of −∇h with a fixed byte encoding.
- Across a valley floor, −∇h of the bed points toward the axis. Measured on the Lesson 25 stream grid: the largest ‖∇u‖ of the bed field at 10 m/s per unit slope is 2.9 /s, against 0.33 /s for a velocity along the stream.
- GDScript costs: the stream's channel and foam grid about 1.2–1.3 s once (worker thread); one foam step on 3731 wet nodes about 5.2 ms run back to back, 5.5–8 ms on the scene's worker thread at 15 Hz.
- Headless runs have no GPU; nothing here may need one.

## Decision

1. **A new height field, not pit filling.** `ValleyHeightField` (a `HeightField` subclass) blends Lesson 01's terrain toward a falling floor f(x) = f0 + s x + a sin(k_f x) inside a band around a meandering axis z = z0 + A sin(k x), with the weight (1 − d²)³, d the offset along z over the half width. Outside the band the terrain is Lesson 01's, bit for bit. Only the Lesson 25 scene assigns `data/terrain/valley_height_field.tres`. Values: r = 12 m, z0 = −42 m, A = 5 m, wavelength 64 m, f0 = −0.9 m, s = 0.05, a = 0.05 m over 16 m. The floor stays at least 1.02 m below the base terrain along the axis; a water path from (62, −43) runs 144.6 m to the west edge; 39 of 39 test springs along the valley reach it. With s = 0.04 the path ends in a sink after 24 m. The offset along z and the blend toward a floor profile differ from Lesson 01 E2 (perpendicular distance to a straight line, a Gaussian term added); E2 stays open.
2. **The stream as a level channel along Lesson 24's water path** (`StreamChannel`). The streamline of the first spring is resampled every 1 m and smoothed (12 passes of [1/4, 1/2, 1/4]); depth D = 0.02 a^0.4 from the largest upstream area within 1.5 m (non-decreasing downstream; Leopold and Maddock's downstream depth exponent), clamped to [0.08, 0.6] m; level = bed + D, averaged over 7 samples, never rising downstream; speed from Manning's formula with the level's slope, n = 0.07, clamped to [0.05, 2.5] m/s; wet half widths by a search for the bank. The surface is flat across each sample.
3. **Channel flow, not bed flow, on the water.** The velocity on the water is U(s) along the centerline's tangent (`FoamField.velocities`, written to a channel map in Lesson 24's byte encoding with range 2.5 m/s). Lesson 24's flow map stays available as technique 3 (sheet flow) for comparison.
4. **Two-phase flow mapping in the fragment shader** (`stream_water.gdshader`, `FlowPhases`): phases half a period apart, triangle weights, sample offsets (phase − 1/2) T, the second copy shifted by (0.37, 0.61) tile, slopes blended and divided by √(w0² + w1²). T = 1.2 s: the largest stretch (T/2)‖∇u‖ is 0.20 on the channel flow, and 1.2 divides Godot's 3600 s time rollover. The ripple map is a baked normal map (2 m tile).
5. **Foam carried on the CPU by semi-Lagrangian steps** (`Advection`, `FoamField`): a 0.5 m grid over the wet area, sources from convergence, acceleration (each above a threshold) and the distance to the stones (Lesson 07's SDF at the water level), rise and decay, a midpoint backtrace, substeps that keep the Courant number at or below 1, 15 steps per second on a `WorkerThreadPool` task, uploaded as an RG8 texture. The shader breaks the density up with the carried ripples.
6. **Depth from the mesh** (UV2.x = level − bed at each vertex): edge fade over 0.12 m, Beer–Lambert transmittance over 2d / cos θ, Fresnel (Schlick, f0 0.02) added to the alpha. Lighting by Lesson 17's `custom_light.gdshaderinc` with light_model 3 (GGX) and light_f0 0.02; SPECULAR 0.354 for Godot's sky reflections (f0 = 0.16 · SPECULAR²).
7. **Audio through Lesson 06's emitters.** A `SoundEmitter` of kind `\stream` (id 3) is moved to the nearest water point by `WaterAudioReporter`; `SpatialAudioReporter` positions it as any emitter. `/env/water ffff` (speed, flow, foam, distance) at 10 Hz, in decision 0003's environment class (`/env/...`, 1–10 Hz), sets the synth's parameters through `OSCdef(\envWater)` in `audio/supercollider/25_water.scd`. The bubbles follow f0 r ≈ 3 m/s (Minnaert), decay β = π f0 δ with δ = 0.04, and rise f(t) = f0 (1 + 0.1 β t) (van den Doel's ξ).
8. **Keys**: Page Up cycles six water views, Page Down four techniques (keyboard only).

## Consequences

- No script, shader or scene of Lessons 00–24 changes. `test_24_flow_scene.gd` hands its `run/main_scene` check to `test_25_water_scene.gd`; the Lesson 24 README says so.
- In the Lesson 25 scene the terrain has 69 minima (5 inside the valley band, on its banks) instead of 80; 779 of 1024 census seeds end in 68 sinks and 245 leave the map. Lesson 24's HUD lines show these numbers there.
- The stream's centerline is 132.7 m long (the streamline 144.4 m); depth 0.08–0.57 m, speed 0.52–2.17 m/s, wet half widths 0.96–6.0 m; the level had to be raised at 3 samples.
- The stream appears about 1.3 s after `SurfaceFlow` is ready (headless: 9.0 s after the scene starts, of which 1.3 s are the stones' CPU mesh). `tools/render_check.sh` waits for it through the group `computes_after_start`.
- The water ignores the stones in its velocity (water passes under them); foam rings mark the contact. Water elsewhere on the terrain (ponds in the pits) is not drawn.
- Foam blur depends on the step rate: at 15 Hz the Courant number of the foam step is 0.07–0.29, and a blob moved a distance L spreads by σ² = L Δx (1 − C) (measured on a line: equal to the formula within 0.02 m²).
- Free keys left: F11 (macOS Show Desktop), Delete, Home, End, Insert, Pause, the keypad, modifier combinations. No standard gamepad button is free. (Lesson 26 took Home, End and Insert, decision 0026; Lesson 29 took F11 and keypad Enter, decision 0029; Lesson 30 took keypad +, decision 0030.)
