# 0026. Plants from L-systems and space colonization, placed on Poisson-disk candidates by terrain rules, drawn by chunked MultiMeshes

Status: accepted, 2026-12-04 (Lesson 26).

## Context

Lesson 26 adds vegetation: scrub and grass fields, with L-systems, space colonization and Poisson-disk sampling as the mathematics and `MultiMeshInstance3D` as the engineering topic. Constraints and measured facts:

- The vegetation must follow the terrain: slope (Lesson 01's gradient), curvature (Lesson 22's discrete mean curvature on Lesson 24's terrain mesh), water (Lesson 24's upstream area, Lesson 25's channel), rock (Lesson 07's signed distances), and the player's paths (the climbing face's base, the crawl gap, the slab, the step row, the gallery).
- Lesson 27 animates the plants with wind. It needs, per vertex, how far from the root and from the branch base a point lies, the branch's pivot and order, and per instance a phase.
- Earlier lesson scenes must keep running unchanged; the Lesson 25 scene computes for about 9 s headless before its stream exists (`StreamSurface.is_ready()`).
- GDScript costs, measured: one Bridson pass over the 128 m terrain at r 0.55 m (the grass) takes 7.1 s; a 12 m periodic tile, 61 ms. One creosote (7 generations) 6.6–7.8 ms; one desert willow (400 attraction points) about 47 ms per build.
- MultiMesh: in headless runs the buffer is empty and `get_instance_*` returns defaults; the mesh must be set before the buffer. Visibility ranges and frustum culling act per node, not per instance.
- Godot 4.6.2 multiplies the instance color into the vertex COLOR; with `cull_disabled` it flips the normal of back faces.
- No standard gamepad button is free. Home, End and Insert are free keys (decision 0025).

## Decision

1. **Two generators behind one Resource interface.** `PlantModel.build(variant, lod)` returns mesh arrays. `LSystemPlant` rewrites a parametric, stochastic, bracketed L-system (rules as text, expressions by Godot's `Expression`) and interprets it with a 3D turtle (ABOP §1.5: H = +y, L = −x, U = +z; tropism of chapter 2). `ColonizedPlant` grows a tree toward attraction points in an ellipsoidal crown (Runions, Lane, Prusinkiewicz 2007) with pipe-model radii. `GrassClump` writes curved blades. `LSystemPlant` and `ColonizedPlant` feed a `PlantSkeleton` (segments, leaves) to `PlantMesher`; `GrassClump` writes its blades into `PlantMesher` without a skeleton. Seeds: each variant v uses the model's seed + v.
2. **A fixed vertex encoding for Lesson 27** (`PlantMesher` header): COLOR.rgb albedo, COLOR.a 1 on cards (leaves, blades) and 0 on bark; UV2.x root weight (path length from the root over the longest path); UV2.y branch weight (distance from the branch base over the branch's length); CUSTOM0 = (pivot xyz, branch order) as RGBA float; INSTANCE_CUSTOM = (phase, moisture, scale, 0).
3. **Candidates by Poisson-disk sampling, then rules that only remove.** Scrub and trees: one Bridson pass (k 30) over the terrain. Grass: a periodic Bridson tile (distances wrap) of 12 m repeated over the terrain. `PlantLayer.evaluate()` applies, in order: keep-clear box, water clearance, rock clearance, slope limit, then thinning with probability density · lerp(dry, wet, moisture) · clamp(1 − w_H H, 0, 1) · slope softness. Thinning never moves a point, so the kept set keeps the spacing. Dart throwing (Cook 1986) stays in `PoissonDisk` for comparison.
4. **Moisture** = max(smoothstep(3, 8, TWI), 1 − smoothstep(0, 6 m, water distance)), TWI = ln(a / max(|∇h|, 0.01)) with a the upstream area per meter of contour (Beven and Kirkby 1979).
5. **World queries on Lesson 24's 129² grid, exact near the thresholds** (`PlantWorld`): H, TWI, water distance and rock distance stored per vertex, with bilinear interpolation between vertices; within 2 m of the water or a rock, the exact distance (channel segments in 4 m buckets; `SdfShape.evaluate()` at the ground and 0.6 m above, times the node's uniform scale).
6. **Per-candidate random numbers from a hash** of (layer seed, candidate index, purpose), so a rule change does not reshuffle the yaw, scale, color and variant of unaffected plants.
7. **One `MultiMeshInstance3D` per chunk, variant and level of detail**, internal children of an internal top-level holder per layer. Two levels for scrub and trees (fewer tube sides and every second leaf far away) switched by visibility ranges with margins; grass one level, no shadows. Instance data are written in the MultiMesh buffer layout on the worker thread.
8. **One shader** for all plants (`plant.gdshader`): albedo darkened toward the root, BACKLIGHT on cards only, six debug views of the encoding.
9. **Computation after the stream, on a `WorkerThreadPool` task**; `PlantField` joins the group `computes_after_start`.
10. **Keys**: Home cycles six views, End the layer sets, Insert distance culling (keyboard only).

## Consequences

- No script, shader or scene of Lessons 00–25 changes in behavior. `test_25_water_scene.gd` hands its `run/main_scene` check to `test_26_plants_scene.gd`; Lesson 25's README says so. `tools/godot/capture.gd`'s header names `PlantField`. Lesson 25's README (section 3.4), a comment in `stream_channel.gd` and Lesson 25's known limits record that `StreamChannel._buckets` stays empty (a cast copies the packed array); that code is unchanged.
- In the Lesson 26 scene, the plants appear about 1.6 s after the stream (headless: about 10.7 s after the scene starts). The first placement: 5860 grass tufts of 33 209 candidates, 1137 shrubs of 1802, 25 trees of 427.
- The grass repeats every 12 m before the rules thin it; the rules and per-instance variation hide the period.
- Plants are static: no collision, no wind (Lesson 27), no interaction with footsteps.
- Lesson 26 shows the WaterLabel of Lesson 24 only while Lesson 24's view is on (Space), so that the plant label fits on the screen. While WaterLabel is shown, `PlantLabel` keeps its key line only; at 1280 × 720 the full plant lines would overlap `LightLabel`.
- Free keys left: F11 (macOS Show Desktop), Delete, Pause, the keypad, modifier combinations. No standard gamepad button is free. (Lesson 27 took Delete, decision 0027; Lesson 29 took F11 and keypad Enter, decision 0029; Lesson 30 took keypad +, decision 0030.)
