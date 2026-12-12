# Lesson 26. Plants from rules

Lesson scene: `game/scenes/lessons/26_plants_from_rules.tscn`. Open it and press **Cmd+R** (Run Current Scene; F6 on Windows and Linux). **Cmd+B** (Run Project; F5 on Windows and Linux) runs the newest lesson's scene instead (`run/main_scene`). The scenes of Lessons 00–25 are unchanged.

## 1. Orientation

The terrain of Lesson 25 has rock, a valley and a stream, and no plants. This lesson grows grass tufts, creosote-like scrub and small trees, and places 7022 of them on the terrain by rules read from earlier lessons. It asks seven questions:

1. How does a short set of rewriting rules produce a branching plant, and how fast does its description grow? (L-systems; P1–P3)
2. How does a word of symbols become a shape in three dimensions? (the turtle; P4)
3. How does a tree fill a crown without a rule per branch? (space colonization; P5)
4. How are points spread over a surface so that none crowd and no gap is left? (Poisson-disk sampling; P6, P7)
5. Where does a plant grow? (slope, curvature, wetness, water, rock, paths; P8, P9)
6. How are thousands of plants drawn, and what does each cost? (instancing, chunks, visibility ranges; P10)
7. What must each vertex carry so that Lesson 27 can move the plants in the wind? (P11)

The method: `LSystem` rewrites words of parametric modules; `PlantTurtle` reads a word and records segments and leaves in a `PlantSkeleton`; `SpaceColonization` grows a second kind of skeleton toward attraction points; `PlantMesher` turns skeletons into tubes and leaf cards with a fixed vertex encoding. Three `PlantModel` Resources (`LSystemPlant`, `ColonizedPlant`, `GrassClump`) hold the settings. `PoissonDisk` draws candidate positions; `PlantWorld` reports the slope, the mean curvature, a wetness index, the distance to the water and to the rocks at each candidate; each `PlantLayer` keeps or rejects it. `PlantField` runs all of it on a worker thread after the stream exists and draws the kept plants with `MultiMeshInstance3D` nodes, one per chunk of terrain, variant and level of detail.

Goal served (`plan.md`): "a natural environment with rocks, vegetation, flowing water ...", "as much as possible I want to use (differential) geometry ... to create surfaces and effects", and "beautiful lighting that remains performant".

Files:

| File | Role |
|---|---|
| `game/src/plants/l_system.gd` | `LSystem`: `rewrite_string()` (plain strings), `bracket_depth_of_string()`, `bracket_depth()`; `Module`, `Rule`; `set_constants()`, `add_rule()`, `parse_word()`, `rewrite()` (parameters, conditions, weighted random choice); `to_text()`. |
| `game/src/plants/plant_turtle.gd` | `PlantTurtle`: `interpret(word)` → `PlantSkeleton`; the symbols in the header. |
| `game/src/plants/plant_skeleton.gd` | `PlantSkeleton`: segments (ends, radii, parent, order, path lengths, pivot) and leaves (position, frame, size); `longest_path()`, `disconnected_count()`, `bounds()`. |
| `game/src/plants/space_colonization.gd` | `SpaceColonization`: `grow(points)` with influence and kill distances, pipe-model radii; `to_skeleton()`; `remaining_points()`. |
| `game/src/plants/plant_mesher.gd` | `PlantMesher`: `skeleton_arrays()`, `grass_arrays()`, `triangle_count()`; the vertex encoding in the header. |
| `game/src/plants/plant_model.gd`, `l_system_plant.gd`, `colonized_plant.gd`, `grass_clump.gd` | `PlantModel` (Resource) and its three subclasses: `build(variant, lod)` → mesh arrays and `last_stats`. |
| `game/data/plants/creosote.tres`, `desert_willow.tres`, `grass_clump.tres` | The three models' values. |
| `game/src/plants/poisson_disk.gd` | `PoissonDisk`: `bridson()`, `dart_throwing()` (both with a periodic option), `smallest_distance()`, `gaps()`, `packing_fraction()`. |
| `game/src/plants/plant_world.gd` | `PlantWorld`: fields on Lesson 24's 129² grid and exact distances near the thresholds; `Site`, `site(p)`, `moisture()`. |
| `game/src/plants/plant_layer.gd` | `PlantLayer` (Resource): model, spacing, rules, instance variation, drawing ranges; `evaluate(site, random)` → `Reason`. |
| `game/data/plants/grass_layer.tres`, `scrub_layer.tres`, `tree_layer.tres` | The three layers. |
| `game/src/plants/plant_field.gd` | `PlantField` (Node3D): waits for the stream, places every layer on a worker thread, builds the meshes and the `MultiMeshInstance3D` chunks; views, layer sets, culling; `describe()`. |
| `game/shaders/plants/plant.gdshader`, `game/data/plants/plant_material.tres` | One shader for all plants: darker toward the root, light through the cards, six views of the encoding. |
| `game/src/lessons/plants_from_rules.gd` | Scene root. Extends `flowing_water.gd` (Lesson 25); **Home**, **End**, **Insert**; writes `HUD/PlantLabel`. |
| `game/scenes/lessons/26_plants_from_rules.tscn` | The Lesson 25 scene with `Plants` and `HUD/PlantLabel`. |
| `game/project.godot` | Input actions `cycle_plant_view` (Home), `cycle_plant_layers` (End), `toggle_plant_culling` (Insert); `run/main_scene`. |
| `tools/plants_from_rules.sh`, `tools/godot/plants_from_rules.gd` | Measurements (O1–O4, O6, the Tweak answers). Headless. |
| `tools/plant_perf.sh`, `tools/godot/plant_perf.gd` | Frame time against instances drawn (O8). Windowed. |
| `game/tests/test_26_plant_math.gd`, `test_26_plants_scene.gd` | Tests (section 3.9). |
| `docs/decisions/0026-plants-from-rules.md` | Why two generators, Poisson candidates, rules that remove and never move, chunked MultiMeshes, this vertex encoding. |

Controls, in the running game: **Home** cycles the plant views: lit; root weight (UV2.x); branch weight (UV2.y); branch order (CUSTOM0.w); instance phase (INSTANCE_CUSTOM.x); moisture (INSTANCE_CUSTOM.y). The debug views draw the value as emitted color on a ramp from dark blue (0) through green to yellow (1); the order view uses one color per order (brown 0, orange 1, green 2, blue 3, purple 4 and above). **End** cycles the layer sets: all, grass alone, scrub alone, trees alone, none. **Insert** switches distance culling off and on: off, every chunk draws its near level of detail at any distance and the far level is hidden. Every key of the Lesson 25 scene still works. No standard gamepad button is free; the keys have none.

The HUD label `PlantLabel` sits below Lesson 25's `StreamLabel` (top left; F7 swaps the labels with the other lessons' labels). While Lesson 24's view is off (the scene starts so), Lesson 24's `WaterLabel` is hidden and `StreamLabel` moves up; **Space** brings it back. While `WaterLabel` is shown, `PlantLabel` keeps its key line only: at the project's 1280 × 720 window the full plant lines would overlap `LightLabel`. `PlantLabel` lists the keys and their states; per layer the kept candidates, the spacing, the count removed by each rule, the variants, the triangles of one plant and of the layer, the chunk nodes and the drawing distances; and the build times.

Reading:

- Przemyslaw Prusinkiewicz, Aristid Lindenmayer, *The Algorithmic Beauty of Plants*, Springer-Verlag, New York, 1990 (ABOP; the authors distribute it as a PDF on algorithmicbotany.org). Chapter 1: §1.2 (DOL-systems), §1.3 (turtle interpretation), §1.5 (three dimensions), §1.6 (branching structures), §1.7 (stochastic L-systems), §1.10 (parametric L-systems). Chapter 2 (trees): the $ symbol and tropism.
- Adam Runions, Brendan Lane, Przemyslaw Prusinkiewicz, "Modeling Trees with a Space Colonization Algorithm", *Eurographics Workshop on Natural Phenomena*, 2007, 63–70.
- K. Shinozaki, K. Yoda, K. Hozumi, T. Kira, "A quantitative analysis of plant form — the pipe model theory. I. Basic analyses", *Japanese Journal of Ecology* 14(3), 1964, 97–105: the pipe model behind the radii of `SpaceColonization` (r^n = Σ r_child^n).
- Robert Bridson, "Fast Poisson Disk Sampling in Arbitrary Dimensions", *ACM SIGGRAPH 2007 Sketches*, article 22. Two pages.
- Robert L. Cook, "Stochastic Sampling in Computer Graphics", *ACM Transactions on Graphics* 5(1), 1986, 51–72: section on Poisson-disk distributions and dart throwing.
- K. J. Beven, M. J. Kirkby, "A physically based, variable contributing area model of basin hydrology", *Hydrological Sciences Bulletin* 24(1), 1979, 43–69: the index ln(a / tan β).
- Godot documentation: "Optimization using MultiMeshes"; class references `MultiMesh`, `GeometryInstance3D` (visibility range); "Visibility ranges (HLOD)".

Full entries: `docs/references.md`.

No earlier exercise is solved here. Lesson 24 E5 (fill the pits) stays open: the wetness index reads the upstream area as Lesson 24 computes it, so the pits of the ripples collect area and count as wet ground. Lesson 25 E3 (deflect the flow around the stones) stays open: the plants read the channel's wet width, not the velocity. Lesson 22's exercises stay open: the mean curvature is read from `DiscreteCurvature.compute()` as it stands. Among earlier scripts and tests, `test_25_water_scene.gd` alone changed in behavior: it hands its `run/main_scene` check to `test_26_plants_scene.gd`, and Lesson 25's section 3.9 says so. Earlier texts changed where this lesson made them stale: decision 0025 and Lesson 25's known limits in `docs/architecture.md` note that Home, End and Insert are now taken; the header of `tools/godot/capture.gd` names `PlantField`; Lesson 25's section 3.4, a comment in `stream_channel.gd` and Lesson 25's known limits record that `StreamChannel`'s buckets stay empty (found while writing `SpaceColonization._hash_add()`; the code is unchanged).

Earlier questions that point here: Lesson 18 R3 (which costs grow with the number of shadow casters; what instancing changes in the draw calls), Lesson 19 R5 (which costs of the sky grow with the number of plants), Lesson 20 R4 (triplanar mapping on plants), Lesson 24 R3 and Lesson 25 R1 (which quantities decide where grass, scrub and bare rock go). Reread them before section 3.

## 2. Predict

Notation: a word is a sequence of symbols (modules); a generation rewrites every module of a word at once. δ the turtle's default angle; H, L, U the turtle's heading, left and up vectors. D the segment length, d_i the influence distance and d_k the kill distance of space colonization. r the Poisson-disk radius; k Bridson's number of tries. θ a slope angle; H (on the terrain) the mean curvature; a an upstream area; TWI the wetness index.

- **P1. Algae.** a → ab, b → a. ABOP §1.2 starts this system from the axiom b; here the axiom is a, which drops ABOP's first word. (a) Write the first five words. (b) Let a_n and b_n count the a's and b's in generation n. Write a_{n+1} and b_{n+1} in terms of a_n and b_n, and show that the length ℓ_n = a_n + b_n satisfies ℓ_{n+1} = ℓ_n + ℓ_{n−1}. Which lengths follow 1, 2, 3?
- **P2. A bracketed plant.** F → F[+F]F[−F]F, starting from F. (a) How many F's does generation n contain? (b) Each F becomes 11 symbols; the other six (brackets and turns) are copied. Find the length L_n in closed form and evaluate it for n = 0 … 4. (c) What is the deepest nesting of brackets in generation n? (d) Why must a word with unbalanced brackets be refused before it is drawn?
- **P3. Parameters and chance.** (a) A(x) : x > 0.2 → F(x) A(x · r) with r = 0.5, from A(1). Write four generations. When does the rule stop applying, and what is the total length of the F's in the limit? Why is the condition evaluated with the module's own x? (b) Two rules for A with weights 3 and 1. Over 4000 A's, what fraction should become the first rule's successor, and with what standard deviation? (c) The creosote (`data/plants/creosote.tres`) starts with seven stems A(l, w, 0). While k < 4, an A branches (weight 0.55: a side branch A(·, ·, k + 1) and a continuation) or grows one leaf (weight 0.45: a continuation and no side branch); at k = 4, A becomes F K, and K becomes three leaves. Every A draws one F. Find the expected number of segments and of leaves of one plant. Which generation adds the leaves of K, and why must the plant be rewritten seven times?
- **P4. The turtle.** The turtle starts at the origin with H = +y, L = −x, U = +z; δ = 90°, each F one meter. Rotations follow the right-hand rule: + is +δ about U, & is +δ about L, \ is +δ about H. (a) Where does "F+F" end? (b) Where do the three segments of "F[&F]F" end? What does the turtle restore at ]? (c) Where does "F[\F]F" end, and why does the roll leave the branch where the stem goes? (d) Why must [ save the whole frame (H, L, U) and not the position alone? (e) Tropism bends H toward a vector T by the angle e |H × T| about H × T. When is the bend zero, and when is it largest?
- **P5. Space colonization.** The willow's crown is an ellipsoid centered 2.6 m above the root with radii (1.8, 1.3, 1.8) m and 400 attraction points; D = 0.18 m, d_i = 1.2 m, d_k = 0.36 m. (a) Can a point pull the root at the start? What has to grow first? (b) A single point lies at distance s from a node and nothing else pulls. Each step moves the tip D toward the point. Show that with d_k ≥ D the point is removed within ⌈s / D⌉ steps. What can happen when d_k < D/2? (c) Why does growth stop? Name the ways it can end. (d) The pipe model: a node's radius r satisfies r^n = Σ r_child^n. Two equal children of radius ρ: compute the parent's radius for n = 2, 2.2 and 3. A tree with N tips of radius r_tip: what is the root's radius? With r_tip = 6 mm and n = 2.2, how many tips give a root of 37 mm?
- **P6. Poisson-disk sampling.** No two samples closer than r. (a) Why does a background grid of cells r/√2 hold at most one sample per cell, and how many cells must be searched to test a candidate? (b) Bridson draws candidates in the annulus r ≤ ρ ≤ 2r around an active sample. Show that ρ = √(r² (1 + 3u)), u uniform in [0, 1], gives candidates uniform over the annulus's area, and that ρ = r (1 + u) does not. (c) Disks of radius r/2 around the samples never overlap. The densest arrangement (hexagonal) covers π / (2√3) of the plane. About how many samples fit in a 64 m square at r = 1 m? (d) Each pick of an active sample either adds a sample (at most k tries) or retires the sample (k tries). Bound the tries per sample. (e) Dart throwing draws uniform points and stops after M misses in a row. If a fraction p of the square is still free, how long is a run of misses on average? About which free fraction is left when it stops, for M = 30, 300, 3000?
- **P7. A periodic tile.** The grass uses one 12 m tile at r = 0.55 m, repeated over the 128 m terrain. (a) On a torus of side S, the distance between two points uses the difference d − S · round(d / S) in each coordinate. Why does a tile built with this distance keep r across its seams when copies are laid side by side? (b) The tile repeats every 12 m. Every candidate receives its random numbers from a hash of (layer seed, candidate index, purpose). Do two copies of the same tile point receive the same yaw, scale and keep decision? (c) Why a hash, and not one random generator stepped through the candidates in order?
- **P8. The rules.** A layer keeps a candidate if it lies outside every keep-clear box, at least water_clearance from the water, at least rock_clearance from a rock, on a slope no steeper than max_slope_degrees, and if a random number in [0, 1) falls below p = density · lerp(dry_density, wet_density, moisture) · clamp(1 − w_H · H, 0, 1) · (1 − smoothstep(θ_max − softness, θ_max, θ)). (a) The slope angle is θ = arctan |∇h|. What |∇h| belongs to the scrub's limit of 38°, the grass's 30°, the trees' 28°? (b) The scrub has softness 8°. What is p's slope factor at 34°? (c) The grass has density 1, dry 0.2, wet 1, w_H = 2.5 m. Compute p for a dry flat point (H = 0), a dry crest with H = 0.1 /m, a dry hollow with H = −0.1 /m, and a wet flat point. (d) Rejection never moves a candidate. Why do the kept points still keep the spacing r?
- **P9. Moisture.** Moisture = max(smoothstep(3, 8, TWI), 1 − smoothstep(0, 6 m, w)), with w the distance to the water's edge and TWI = ln(a / max(|∇h|, 0.01)), a the upstream area per meter of contour. (a) Compute TWI for a = 1 m (a vertex that drains no more than itself) on a slope of 0.05, and for a = 2000 m on a slope of 0.05. Which gives moisture near 1? (b) Why the clamp at 0.01? (c) The stream's water comes from far up the valley. Why does the TWI of the slope beside the stream not see it, and what does the second term add? (d) Lesson 22 measured the mean curvature H on meshes. On the terrain mesh, whose normals point up, which signs do you expect on the mound's top and on the valley's axis if crests and hollows are to differ? Check against O6.
- **P10. Drawing many plants.** (a) One instance carries a 3 × 4 transform, a color and four custom floats as 32-bit floats. How many bytes per instance, and for 7022 instances? (b) A grass tuft has 63 triangles, a creosote about 1200, a willow about 3300. With 5860 tufts, 1137 shrubs and 25 trees, how many triangles does the whole field hold at the near level? Which layer dominates? (c) Godot tests visibility (frustum and visibility range) per node. One `MultiMeshInstance3D` per layer would hold every instance in one node: what would the renderer draw when the camera sees any of it? What does a chunk size of 16 m buy, and what does it cost in draw calls? (d) Why does the far level of detail of the scrub keep the same number of segments and leaves, yet fewer triangles?
- **P11. What wind needs.** Lesson 27 will swing each vertex about pivots. (a) A plant bends as a whole about its root; the bend should be zero at the ground and grow toward the tips. Which stored number gives that weight, and why a path length rather than the height? (b) A side branch swings about its own base on top of its parent's swing. Which numbers locate that base and say how far along the branch a vertex sits? (c) Why must neighboring plants not swing in step, and which per-instance number prevents it? (d) Leaves and blades let light through; bark does not. Where is that recorded, and why there rather than in a second material?

## 3. Read

### 3.1 Rewriting: `l_system.gd`

Read the header: the two forms (plain strings and parametric modules), the text form of a word and of a rule, and the Q/A on integer division in `Expression`. `rewrite_string()` replaces every character at once by building a new string from the old one; it is P1 and P2 in code. `bracket_depth_of_string()` and `bracket_depth()` read the Q/A on balanced words (P2(d)).

`parse_rule()` splits a rule at "->", reads an optional weight in parentheses, an optional condition after ":", the predecessor's formal parameters, and each successor module's argument expressions; every expression is parsed once with the formal parameters and the constants as input names (`set_constants()` must come first). `rewrite()` applies one generation per pass: for each module `_choose()` finds the rules whose symbol matches and whose condition holds, picks one in proportion to the weights (read its Q/A), and evaluates the successor's arguments with the module's actual parameters followed by the constants. A module that no rule matches is copied. The random generator `rng` is seeded by the caller, so the same seed gives the same word.

### 3.2 The turtle: `plant_turtle.gd`, `plant_skeleton.gd`

Read the header's symbol table and the Q/A on the right-hand rule with its example (P4(a)). `interpret()` walks the word; `_forward()` draws a segment, tapers the radius, and bends the heading by tropism (`_bend()`, P4(e)); `_rotate()` turns all three vectors of the frame with one `Basis(axis, angle)`; `_level()` is $ (read its Q/A for the case H ∥ V). A [ pushes a copy of the whole `State` (P4(d)); read the Q/A on the order and pivot of a new segment: a branch that starts after [ has its parent's order plus one and its pivot at the point where it leaves the parent. Leaves get the frame `Basis(−L, H, U)` (read the Q/A).

`PlantSkeleton` stores segments and leaves in parallel arrays. `path_start` and `path_end` are distances along the plant from the root; `branch_start` the path length at the branch's base. Read the Q/A of `branch_ends()` (the length of a branch) and of `disconnected_count()`, which the tests use to check that every segment starts where its parent ends.

`LSystemPlant` (`l_system_plant.gd`) ties the two: `word(variant)` builds an `LSystem` from the Resource's axiom, rules and constants and seeds it with seed + variant; `skeleton(variant)` interprets it; `build(variant, lod)` meshes it. Open `data/plants/creosote.tres` in the Inspector and read its five rules against P3(c).

### 3.3 Space colonization: `space_colonization.gd`, `colonized_plant.gd`

Read the header: the three steps of one iteration and the four endings (P5(c)); `_step()` reports which of GREW, NO_PULL and NO_NEW_NODE happened. `grow()` hashes the points and the nodes into cells of the larger of d_i and d_k, so that every node within reach of a point lies in the 27 cells around it. Read the Q/A of `_grow_trunk()` (P5(a)), the two Q/A inside `_step()` (pulls that cancel; a node that would land on another), the Q/A of `_pipe_radii()` (children before parents because every child has a larger index; P5(d)) and of `to_skeleton()` (the thickest child continues the branch). The Q/A of `_hash_add()` records a measured fact of Godot 4.6.2: a cast of a packed array taken from a Dictionary is a copy.

`ColonizedPlant.attraction_points()` draws points with uniform density inside the crown's ellipsoid (read its Q/A); `colonize(variant)` seeds the generator with seed + variant and grows; `build()` adds leaves_per_tip leaves at every tip, each leaning 50° from the twig.

### 3.4 Meshes and the encoding: `plant_mesher.gd`, `grass_clump.gd`

Read the header's encoding table: it is P11's answer in the form Lesson 27 will read. `skeleton_arrays()` puts a ring of `sides` vertices at both ends of each segment (read the Q/A on the ring's frame) and two triangles per side, clockwise seen from outside (read the Q/A on the winding; Godot's front faces are clockwise). Leaves are diamond cards along their frame's y axis; `leaf_stride` 2 drops every second leaf at the far level. The root weight divides each vertex's path length by `longest_path()`; the branch weight divides the distance from the branch's base by the branch's length. `grass_arrays()` writes curved blades: each blade is its own branch with order 0 and its pivot at its base; read the Q/A on bending before stepping.

`PlantModel` (`plant_model.gd`) declares `build(variant, lod)`, `format_flags()` (CUSTOM0 as four 32-bit floats) and `last_stats`; read its Q/A on one seed per variant.

### 3.5 Poisson-disk sampling: `poisson_disk.gd`

Read the header (the two methods, the background grid and its Q/A, P6(a)). `bridson()` keeps an active list; read the Q/A on drawing in the annulus (P6(b)). A periodic run wraps each candidate into the rectangle and measures distances to the nearest copy (`_Grid.delta()`, read its Q/A; P7(a)). `dart_throwing()` counts misses in a row. `smallest_distance()`, `gaps()` (read its two Q/A) and `packing_fraction()` are the measurements of O3. `gaps()` searches three cells around a probe: distances below 3 r/√2 = 2.12 r are exact, and a probe with no sample that close counts as INF (a sample found farther away, in a corner of the search square, would be only an upper bound). In a periodic run whole cells fill the rectangle, each a little narrower than r/√2 (read the Q/A in `_Grid._init()`: with a narrow last column, pairs across the seam escaped the 5 × 5 search); the reach of `gaps()` shrinks with them.

`PlantField.candidates_of()` (in `plant_field.gd`) chooses between one Bridson pass over the terrain and a periodic tile repeated (read its Q/A; P7).

### 3.6 The rules: `plant_world.gd`, `plant_layer.gd`

`PlantWorld`'s header lists the sources (Lessons 01, 07, 22, 24, 25) and the two passes. `prepare()` fills four fields on the 129 × 129 grid of Lesson 24's terrain mesh: H from `DiscreteCurvature.compute()` (boundary vertices, where Lesson 22 returns NAN, get 0); the wetness index (read the Q/A; P9(a)–(b)); the distance to the water (read the Q/A of `_build_water()`: each channel segment lowers the values of the vertices near it, and registers itself in 4 m buckets); the distance to the rocks (each rock's `SdfShape.evaluate()` at the ground and 0.6 m above it, scaled to meters). `site(p)` interpolates (read the Q/A on bilinear interpolation) and replaces a distance below `exact_band` (2 m) by the exact one. `moisture()` has the Q/A on the larger of two terms (P9(c)).

`PlantLayer`'s header lists the rules in order; `evaluate()` returns the first rule that rejects, or THINNED, or KEPT (read the Q/A: the counts are the HUD's numbers). `keep_probability()` is P8's formula.

### 3.7 Instancing: `plant_field.gd`

Read the header: the files, the order of events, and the Q/A on one node per chunk (P10(c)). `_start()` copies from the scene tree what the worker needs: the terrain's transform; for each rock its `SdfShape` (from `shape`, or from `source.shape` for Lesson 23's `WeatheredRock`), the inverse of its transform and its scale (read the Q/A); for each keep-clear node the box of everything it draws, internal children included (`_drawn_bounds()`), grown by `path_clearance`. `_work()` runs on a `WorkerThreadPool` task. `place()` draws the candidates, asks the world and the layer, and writes each kept plant into a buffer per (chunk, variant) in the MultiMesh layout (read the Q/A in `_add_instance()` on the 20 floats; P10(a)); read the Q/A on the hash (P7(c)) and on `align_to_ground`. Then it builds each variant's mesh arrays at each level.

`place()` also stores the layer's triangle total at the near level (`result.triangles`), which `describe()` reads on every frame (read the Q/A of `layer_triangles()`). `_finish()` runs on the main thread: one `ArrayMesh` per variant and level; one `MultiMesh` per chunk, variant and level, mesh before buffer; one `MultiMeshInstance3D` each, an internal child of a top-level holder per layer, so nothing is saved into the scene file. `_apply_ranges()` sets the visibility ranges (read the Q/A on begin, end and margins). `cycle_view()`, `cycle_layers()`, `toggle_culling()` are the keys.

### 3.8 The shader: `plant.gdshader`

Read the header: what one instance gives the shader (MODEL_MATRIX, COLOR, INSTANCE_CUSTOM), and why the vertex data travel through varyings. Read the Q/A on `cull_disabled` (back faces) and the Q/A in `fragment()` on darkening toward the root. BACKLIGHT, Godot's light through a thin surface, is multiplied by COLOR.a, so bark gets none (P11(d)). The debug views write EMISSION on a black albedo so that the sun does not change the colors.

### 3.9 The root, the scene, the tests, the tools

`src/lessons/plants_from_rules.gd` maps **Home**, **End** and **Insert**, writes `HUD/PlantLabel` below `StreamLabel`, and hides Lesson 24's `WaterLabel` while that lesson's view is off (read the Q/A). The scene is the Lesson 25 scene with: the root renamed `PlantsFromRulesLesson` and its script replaced; the node `Plants` before the HUD, with seven rocks (`Rocks/Boulders`, `ClimbFace`, `StreamStones`, `Weathered`, `Formations/PileNear`, `PileFar`, `TorField`), seven keep-clear nodes (`ClimbFace`, `CrawlGap`, `Slab`, `StepRow`, `Gallery`, `Swatches`, `ColorStrip`), the three layers and the material; and `HUD/PlantLabel`. The player stands where Lesson 25 put him.

`test_26_plant_math.gd` checks: the algae's and F → F[+F]F[−F]F's lengths and bracket depths; unbalanced words; the parametric rule of P3(a); a rule without an arrow refused; weights 3 : 1 within 0.03 over 4000 rewrites; the creosote's words; the turtle's endpoints, orders, parents and pivots of P4; Bridson and dart throwing keep r, a periodic tile across its seams (and a 12 m tile at r = 0.7 m, whose last column of r/√2 cells would be narrow, compared pair by pair against a brute-force wrapped distance), Bridson's uncovered fraction and its bound of 2k tries per sample, dart throwing with 30 misses leaving gaps; candidates and hashes reproducible; space colonization ending by itself, parents before children, pipe radii, a connected skeleton, the crown reached; the vertex encoding's ranges, the same mesh from the same seed, a smaller far level, grass all cards; on a flat synthetic world, the water, a sphere rock and a box found and rejected, a 45° slope rejected, the softness band, thinning at density 0.25.

`test_26_plants_scene.gd` runs the scene: the wiring; the placement after the stream on a worker task; per layer the reasons add up and each of the four geometric rules removes some candidates; no kept plant within its clearances of water or rock, in a keep-clear box or above its slope limit (checked with the exact distances); none on the player's start; holders and chunks internal; instance counts; visibility ranges; COLOR, UV2 and CUSTOM0 in the meshes; the three keys; the scrub placed a second time equals the first placement; the HUD (with Lesson 24's view on, `PlantLabel` keeps its key line only); the input map with the bindings of Lessons 15–25; no `Plants` in the Lesson 25 scene. (It checked `run/main_scene` until Lesson 27 moved that check to `test_27_wind_scene.gd`.)

`tools/plants_from_rules.sh [lsystem|poisson|colonize|placement|tweaks|all]` prints the numbers of sections 4 and 8 (about 100 s for all; the one Bridson pass over the terrain at the grass's spacing takes 7 s of it). `tools/plant_perf.sh [frames] [rounds] [width] [output dir]` measures frame time in a window (section 4, O8).

## 4. Run and observe

Open `scenes/lessons/26_plants_from_rules.tscn` and press Cmd+R. The player stands on the stream's south bank, as in Lesson 25.

- **O1. The start.** Watch `PlantLabel`. When do the plants appear, against the stream? Read the counts: how many candidates per layer, how many kept, how many removed by each rule? Which rule removes most grass, and why that one (P8(c))? Run `tools/plants_from_rules.sh placement` and compare the counts and the times of the world's four fields.
- **O2. Words and turtles.** Run `tools/plants_from_rules.sh lsystem`. Compare the lengths with P1 and P2, the parametric line with P3(a), the turtle lines with P4. Read the creosote per generation: at which generation do the segments stop growing, and at which do most leaves appear (P3(c))? Compare the three variants' segments and leaves with your expected values.
- **O3. Two samplers.** Run `tools/plants_from_rules.sh poisson`. For each line read the points, the tries per sample, the time, the packing fraction, the smallest distance and the uncovered fraction. Compare Bridson with k from 3 to 100 and dart throwing with 30 to 3000 misses: which pairs leave about the same gaps, and what does each pay for it? Compare the packing fractions with P6(c). Read the grass lines: the tile against one pass over the terrain.
- **O4. The willow.** Run `tools/plants_from_rules.sh colonize`. How many iterations, how did each variant end, how many points were left, how thick is the root? Count the tips from the leaves (five per tip) and check P5(d). Walk to a tree (the nearest to the start stands across the stream, 9.4 m north of it, at (21.5, ·, −42.9)) and look up into the crown.
- **O5. The encoding.** Stand near a shrub and press **Home** through the views. In the root weight view, where is dark blue and where yellow, on a shrub and on a grass tuft? In the branch weight view, what does each side branch look like? In the order view, how many orders does a shrub show, and which color are its leaves? In the phase view, do neighbors match? Compare with P11.
- **O6. Where things grow.** Press **Home** to the moisture view and walk along the stream and up a slope. Where are the yellow plants? Press **End** through the layer sets. Where does the scrub grow, where the trees, where the grass? Find the base of the climbing face, the crawl gap and the slab: what grows there? Compare with P8 and P9(d), and with `tools/plants_from_rules.sh placement` (the mound top and valley axis line).
- **O7. Two sides, two colors.** In the lit view, look at a willow leaf from above and from below. Are both sides lit? In the scrub layer, the instance color is near white; in the grass layer it runs from straw to green. Where does the color of a blade come from: the mesh, the instance, or both (`PlantMesher`'s header, the shader's header)?
- **O8. Cost.** Press **Insert** and look toward the horizon: what appears beyond 45 m, and what happens to the shrubs past 30 m? Then close the game and run `tools/plant_perf.sh` (several minutes; a window appears). Read the frame time against the conditions: no plants, a quarter, half and all instances, each layer alone, culling off. Is the cost proportional to the instances drawn? What do the draw calls and the triangles of the main pass and of the shadow pass say?

## 5. Tweak

Restore each change after the observation. `Plants` computes once, after the stream: change the layer or model files (`data/plants/`) in the Inspector, save, and run again (Cmd+R). No scene but the Lesson 26 scene reads these files.

- **T1. Branching angle.** In `creosote.tres`, set the constant b to 15, then to 60. What changes in the shrub's shape? Does its height change?
- **T2. Slope limit.** In `scrub_layer.tres`, set **Max Slope Degrees** to 20, then 10 (and **Slope Softness Degrees** at most the limit). How many shrubs remain? Where?
- **T3. Curvature.** In `grass_layer.tres`, set **Curvature Weight** to 0, then −2.5. How many tufts? Can you see where they moved?
- **T4. Tree spacing.** In `tree_layer.tres`, set **Spacing** to 3, then 8. How many candidates and trees?
- **T5. Kill distance.** In `desert_willow.tres`, set **Kill Distance** to 0.18, then 0.72; then restore it and set **Influence Distance** to 0.6, then 2.4. Predict from P5(b), then compare the shape and the HUD's triangles.
- **T6. Chunks.** In `scrub_layer.tres`, set **Chunk Size** to 8, then 64. Read the chunk nodes on the HUD. What should each do to draw calls and to culling?
- **T7. Patience.** In `grass_layer.tres`, set **Attempts** (Bridson's k) to 5, then 1. Look at the grass from above (the editor's camera, or Lesson 24's view from the mound). What do the patches look like?

## 6. Exercises

- **E1 ★ Context-sensitive rules.** Add predecessors of the form `B < A > C` to `LSystem` (ABOP §1.8): a rule applies when the module's neighbors match, skipping brackets as ABOP describes. Test it with the signal-propagation example of §1.8 and measure how far a signal travels per generation.
- **E2 ★ Water under rocks.** The ground at a rock's foot collects runoff. Add a term to `PlantWorld.moisture()` that rises near a rock's base (from the rock distance at the ground) and see whether grass gathers around the boulders. Which tests must change, and why must the change not touch `PlantLayer`?
- **E3 ★★ Spacing from the ground.** Make the scrub's spacing depend on moisture: r(p) between 1.6 m (wet) and 3.2 m (dry). Adapt `PoissonDisk.bridson()` to a radius function (two samples p, q must be at least max(r(p), r(q)) apart; the grid cell must use the smallest r). Measure the smallest ratio of distance to radius.
- **E4 ★★ Billboards.** Replace the willow's far level by a crossed pair of textured cards rendered from the near mesh. Measure the frame time of the valley view with `tools/plant_perf.sh` against the far level of this lesson.
- **E5 ★★ Trees and the player.** Give each tree within 20 m of the player a `StaticBody3D` with a capsule along its trunk, created and freed as the player moves. Measure how many bodies exist at once along the stream.
- **E6 ★★ Growing around rock.** Remove attraction points that fall inside a rock (Lesson 07's SDF), and stop a branch that would enter one. Place a willow beside a boulder and compare its crown with an unobstructed one.
- **E7 ★ Shadows.** Switch **Cast Shadows** off for the scrub and measure the start and valley views with `tools/plant_perf.sh`. Which column changes? Is the difference visible in the lit view at 17:30?

## 7. Reflect

- **R1.** Lesson 27 drives plants and audio with one wind field. Which channels of the encoding will it read in `vertex()`, and which per-instance number keeps a field of grass from swaying in step? Where would a gust's position enter?
- **R2.** Lesson 05 chose a footstep sound from the terrain material. The player now walks through grass. Which number of this lesson would tell the footstep reporter how much grass is under a foot, without asking the renderer?
- **R3.** Lesson 28 maps game state to music. Is the density of plants around the player a state worth mapping? What would change it as the player walks from the mound to the stream?
- **R4.** Lesson 29 builds reverb zones. Vegetation absorbs and scatters sound. How would you derive an absorption value for a zone from the instance counts of this lesson?
- **R5.** Lesson 24 R3 asked which quantities decide where grass, scrub and bare rock go. Which of your answers did this lesson use, which did it leave out, and which would you add?
- **R6.** Lesson 31 builds editor tools. A designer wants to paint where scrub may grow. Which part of this lesson's pipeline would read the painted mask, and how would you keep the seeds stable while painting?

## 8. Answers

<details><summary>P1</summary>

(a) a, ab, aba, abaab, abaababa. ABOP's derivation from b gives b, a, ab, aba, abaab, with lengths 1, 1, 2, 3, 5: the same words, one generation later.

(b) Every a becomes ab (one a, one b) and every b becomes a: a_{n+1} = a_n + b_n, b_{n+1} = a_n. Then ℓ_{n+1} = a_{n+1} + b_{n+1} = (a_n + b_n) + a_n = ℓ_n + a_n, and a_n = a_{n−1} + b_{n−1} = ℓ_{n−1}. So ℓ_{n+1} = ℓ_n + ℓ_{n−1}: the Fibonacci numbers 1, 2, 3, 5, 8, 13, 21, 34. Measured (`lsystem`): 1, 2, 3, 5, 8, 13, 21, 34 for generations 0 to 7.
</details>

<details><summary>P2</summary>

(a) Each F becomes five F's: 5^n.

(b) L_{n+1} = L_n + 10 · 5^n (each F adds ten symbols). With L_0 = 1: L_n = 1 + 10 (5^n − 1) / 4 = 1 + 2.5 (5^n − 1). L_0 … L_4 = 1, 11, 61, 311, 1561. Measured: 1, 11, 61, 311, 1561 symbols; rewriting generation 4 took 0.19 ms.

(c) n: each generation puts every existing bracket pair inside one more pair (the F inside [+F] is rewritten into a word with its own brackets). Measured: depth 0, 1, 2, 3, 4.

(d) The turtle pops a saved state at every ]. With more ] than [ it would pop from an empty stack; with more [ than ] the word ends with saved states unused, which means a rule lost a symbol. `bracket_depth()` returns −1 for both, and the tests reject such words.
</details>

<details><summary>P3</summary>

(a) A(1) → F(1) A(0.5) → F(1) F(0.5) A(0.25) → F(1) F(0.5) F(0.25) A(0.125). In the fourth generation A(0.125) fails x > 0.2 and is copied; no rule applies from then on. The F's sum to 1.75 m; without the condition the sum would approach 2 m (a geometric series 1 + ½ + ¼ + …). The condition is evaluated with the module's own x because each A carries its own state: a rule in a parametric L-system sees the actual parameters of the module it rewrites, not a global value (ABOP §1.10). Measured: F(1.0)F(0.5)F(0.25)A(0.125).

(b) 3 / (3 + 1) = 0.75, with standard deviation √(0.75 · 0.25 / 4000) = 0.0068. Measured (test, seed 26): 0.755.

(c) While k < 4, each A gives one continuation and, with probability 0.55, one side branch: the expected number of A's at level k is 7 · 1.55^k. Segments: one F per A rewrite at k = 0 … 4: 7 (1 + 1.55 + 2.40 + 3.72 + 5.77) = 101. Leaves: 0.45 per A rewrite at k = 0 … 3, that is 0.45 · 7 (1 + 1.55 + 2.40 + 3.72) = 27, plus three per K, one K per A at k = 4: 3 · 40.4 = 121; together 148. The axiom P is rewritten in generation 1 (seven A's, nothing drawn); A at level k is rewritten in generation k + 2; the last A's (k = 4) become F K in generation 6; K becomes three leaves in generation 7. Measured (`lsystem`): generations 1 to 7 give 0, 7, 16, 31, 54, 94, 94 segments and 0, 5, 8, 15, 21, 21, 141 leaves; the three variants have 94, 100, 85 segments (mean 93) and 141, 149, 127 leaves (mean 139), heights 1.32–1.35 m, 7.5 ms per build.
</details>

<details><summary>P4</summary>

(a) The first F goes from (0, 0, 0) to (0, 1, 0). + turns the frame by 90° about U = +z: H = +y goes to −x (which is L). The second F ends at (−1, 1, 0).

(b) F: (0, 1, 0). [ saves the state. & turns by 90° about L = −x: H = +y goes to −z. F ends at (0, 1, −1). ] restores position (0, 1, 0), the frame, the radius and the branch data. F ends at (0, 2, 0). Measured: (0,1,0), (0,1,−1), (0,2,0); orders 0, 1, 0; parents −1, 0, 0.

(c) \ turns L and U about H: H is the axis, so it does not move, and F inside the bracket ends at (0, 2, 0), on top of the stem's next segment. A roll changes which way later + and & turns point, not where the turtle walks. Measured: (0, 2, 0) for both F[\F]F and F[/F]F.

(d) A branch turns the frame. If ] restored the position alone, the stem would continue in the branch's direction.

(e) |H × T| = sin of the angle between H and T: the bend is zero when H is parallel or antiparallel to T and largest when H is perpendicular to T. The creosote uses T = (0, 1, 0) with e = 0.08: stems that lean bend back up a little at each step.
</details>

<details><summary>P5</summary>

(a) The lowest point of the crown lies 2.6 − 1.3 = 1.3 m above the root, beyond d_i = 1.2 m. No point pulls the root, and the trunk must grow first: `_grow_trunk()` adds nodes straight up, D apart, until some point is within d_i of the top.

(b) While s > D the tip moves D closer: s − D, s − 2D, …. The first time the distance is at most D it is at most d_k (since d_k ≥ D), and the kill test after the step removes the point. That takes at most ⌈s / D⌉ steps. With d_k < D/2 a point can sit between two successive tips at a distance above d_k from each: the tip steps past it, and the point keeps pulling a node that grows away from it or back; the code refuses nodes within 0.1 D of an existing one, which stops the growth there, and the point stays. Measured (T5): d_k = 0.18 m (= D) leaves 24 points, 0.36 m leaves 4, 0.72 m removes all. The guarantee holds for a lone point; in the crown a point competes with others for its closest node (the pulls add), and a new node within 0.1 D of an old one is refused, so some points stay.

(c) Growth stops when (1) no point is left (NO_POINTS); (2) no remaining point has a node within d_i, so no node is pulled (NO_PULL); (3) nodes are pulled, but none can grow, because each new node would land within 0.1 D of an existing one or its pulls cancel (NO_NEW_NODE); or (4) after max_iterations steps. The willow's variants end by (3) after 24, 23 and 24 iterations with 4, 4 and 2 of 400 points left, in 42–45 ms (measured, `colonize`). The points left lie 0.36–0.52 m from their nearest node: beyond d_k = 0.36 m, so they are not removed, and well inside d_i = 1.2 m, so they still pull. The pulled node's new node falls on a node that already exists, the case of P5(b). Ending (2) occurs in T5 with d_i = 0.6 m.

(d) r_parent = ρ · 2^(1/n): 1.414 ρ (n = 2), 1.370 ρ (n = 2.2), 1.260 ρ (n = 3). At the root r = r_tip · N^(1/n), so N = (r / r_tip)^n = (37 / 6)^2.2 ≈ 55. Measured: variant 0 has a root of 37.4 mm and 280 leaves at five per tip, 56 tips (formula: 6 mm · 56^(1/2.2) = 37.4 mm); variant 1, 39.7 mm and 64 tips.
</details>

<details><summary>P6</summary>

(a) The diagonal of a cell of side r/√2 is r; two samples in one cell would be closer than r. A sample within r of p lies at most r / (r/√2) = √2 < 2 cells away in each direction: the 5 × 5 cells around p's cell.

(b) The area inside radius ρ is π ρ²; uniform over the annulus means ρ² uniform in [r², 4r²], ρ² = r² + 3r² u. With ρ = r (1 + u) equal steps of ρ hold unequal areas, and candidates crowd toward the inner circle (the density of ρ² is then proportional to 1/ρ).

(c) n π (r/2)² / A ≤ π / (2√3) = 0.9069 gives n ≈ 2A / (√3 r²) = 4729.6 for A = 4096 m², r = 1 m: about 4730. This density bound ignores the square's edges, where a disk of radius r/2 around a sample on the boundary reaches outside it. A hexagonal arrangement inside the square holds a few percent more (74 rows, 4773 samples). A strict bound counts the disks inside the square grown by r/2 on each side: 2 · 65² / √3 = 4879. Measured (`poisson`, 64 m square, r = 1 m): Bridson k = 30, three seeds, 2545, 2516, 2534 samples, packing 0.482–0.488, about 54 % of the hexagonal limit. Random packings stop below the hexagonal one: random sequential adsorption of disks ends near 0.547 (J. Feder, *Journal of Theoretical Biology* 87, 1980). Dart throwing with 3000 misses reached 0.480–0.505.

(d) There are n additions and n retirements; each costs at most k tries: at most 2k tries per sample. Measured: 36.6 tries per sample at k = 30 (bound 60), 114.4 at k = 100 (bound 200). In GDScript, 522 ms for 2545 samples.

(e) With free fraction p, each throw hits the free area with probability p; the expected run of misses before a hit is (1 − p) / p ≈ 1/p. A run of M misses becomes probable when p falls to a few times 1/M. Measured uncovered fractions (probes farther than r from every sample, three seeds): 0.13–0.17 at M = 30, 0.011–0.021 at M = 300, 0.0011–0.0032 at M = 3000; Bridson at k = 30 leaves 0.0013–0.0014. Dart throwing with 3000 misses and Bridson with k = 30 leave similar gaps at a similar cost here (25–42 against 37 tries per sample, 353–637 ms against 512–522 ms). Bridson's difference: it stops by a local rule after a bounded number of tries per sample, and k sets the coverage (k = 3: 0.053 uncovered; k = 10: 0.0064; k = 100: 0.0003), while dart throwing's stopping depends on luck over the whole square (seed 3 stopped at 0.0032).
</details>

<details><summary>P7</summary>

(a) A tile built on the torus has every pair of samples at least r apart in the wrapped distance, which is the smallest distance between any copies of the two points. Laying copies side by side places those copies next to each other across a seam, so no two neighbors across a seam are closer than r. Measured: smallest wrapped distance in the grass tile 0.5500 m (r = 0.55 m); 292 samples in 144 m², 61 ms; repeated over the terrain, 33 209 candidates in 62 ms, against 33 483 points and 7056 ms for one pass over 128 m.

(b) No. The candidates are enumerated tile by tile, and the index i of a copy differs from that of the same point in another tile; hash(seed, i, k) differs, so yaw, scale, variant, color and the keep decision differ. The positions repeat; the plants do not.

(c) With one generator, candidate i would receive the numbers that follow those of candidates 0 … i − 1. A rule change that rejects one candidate earlier changes how many numbers were drawn before i, and every later plant changes. The hash makes each candidate's numbers a function of its own index alone (read the Q/A in `plant_field.gd`). Measured: placing the scrub a second time reproduces all 1137 positions and variants (test).
</details>

<details><summary>P8</summary>

(a) |∇h| = tan θ: 0.781 (38°), 0.577 (30°), 0.532 (28°).

(b) smoothstep(30°, 38°, 34°): t = 0.5, 3t² − 2t³ = 0.5; factor 0.5.

(c) Dry flat: 1 · 0.2 · 1 = 0.2. Dry crest: 0.2 · (1 − 0.25) = 0.15. Dry hollow: clamp(1 + 0.25) = 1, p = 0.2. Wet flat: 1. For the grass, the curvature term thins crests and leaves hollows at the dry density. Measured over the scene: grass keeps 5860 of 33 209 candidates; thinning removes 21 583 of them, the largest count, because most of the terrain is dry (mean moisture of the kept tufts 0.25).

(d) Removing points from a set in which every pair is at least r apart leaves a set in which every pair is at least r apart. Only the coverage changes.
</details>

<details><summary>P9</summary>

(a) ln(1 / 0.05) = 3.0: moisture smoothstep(3, 8, 3.0) = 0. ln(2000 / 0.05) = ln 40 000 = 10.6: moisture 1. Measured on the scene's grid: TWI from 0.48 to 11.42; 618 of 16 641 vertices have smoothstep(3, 8, TWI) > 0.5.

(b) On flat ground |∇h| → 0 and the index → ∞. The clamp makes flat ground behave as a slope of 1 %.

(c) The index counts the area that drains through a point over the terrain's surface. The stream's water arrives along the channel from the valley's head; the slope beside the stream drains into the stream and receives none of it. The second term makes ground within 6 m of the water moist whatever its index. Measured: 1586 grid vertices lie within 3 m of the water.

(d) Lesson 22 fixes the sign: H is positive on a sphere with outward normals. The mound's top is a dome: its center of curvature lies below, and the upward normal points away from it, as the outward normal at the top of a sphere does: H > 0. The valley's floor is a trough: its center of curvature lies above, and the upward normal points toward it, as an inward normal of a sphere does: H < 0. Measured: H = +0.0213 /m at the mound's top (0, 0), −0.0928 /m on the valley axis at (10, −37.8); the grid's range is −0.147 to 0.199 /m. H > 0 marks crests, as `PlantLayer` assumes. With w_H = 2.5 m the grass's crest factor is at least 1 − 2.5 · 0.199 = 0.50.
</details>

<details><summary>P10</summary>

(a) 12 + 4 + 4 = 20 floats, 80 bytes; 7022 · 80 = 561 760 bytes. Godot's measured buffer layout (`_add_instance()`): the matrix row by row, then the color, then the custom data.

(b) 5860 · 63 = 369 180; 1137 shrubs at 1104–1298 triangles = 1 371 938; 25 trees at 3260–3300 = 81 900 (measured, `placement`). Together 1.82 million; the scrub holds three quarters of them.

(c) One node per layer would be drawn whole whenever any of it is in view: all its instances, every frame. 16 m chunks let the frustum and the visibility range skip most chunks; each visible chunk and variant is one draw call. Measured (`plant_perf`, start view): 92 draw calls for the plants (117 with all, 25 without); 382 scrub chunk nodes (191 per level), 192 grass and 28 tree nodes.

(d) The far level uses 3 tube sides instead of 5 and draws every second leaf: same skeleton, fewer vertices. Measured: creosote variant 0, 1222 triangles near, 706 far; willow variant 0, 3300 near, 1924 far; grass clump 63 and 27 (4 and 2 segments per blade).
</details>

<details><summary>P11</summary>

(a) UV2.x, the root weight: the path length from the root, over the longest path. A drooping branch tip can sit lower than its base; height would call it stiff. Path length grows along every branch toward its tip.

(b) CUSTOM0.xyz, the pivot (the branch's base in the plant's coordinates), and UV2.y, the branch weight (0 at the base, 1 at the tip); CUSTOM0.w, the order, says how many parent swings stack on it.

(c) A field of plants moving in step reads as one sheet; real plants differ in stiffness and in the gust each one meets. INSTANCE_CUSTOM.x, the phase, is a random number in [0, 1) per plant (O5: neighbors differ).

(d) In COLOR.a: 1 on cards, 0 on bark. One material serves all plants and one MultiMesh draws one mesh with one material; a second material would split each mesh into two surfaces.
</details>

<details><summary>O1</summary>

Measured (headless, `placement`): the stream is ready 9.09 s after the scene starts and the plants 10.71 s after, 1.6 s later. The worker takes 1614 ms: the world's fields 215 ms (curvature), 26 ms (wetness), 75 ms (water), 68 ms (rocks); grass candidates 67 ms and rules 412 ms; scrub candidates 390 ms, rules 23 ms, models 58 ms; trees 86 ms, 5 ms and 190 ms. Meshes and nodes on the main thread: 4 ms. Counts:

| Layer | Candidates | Path | Water | Rock | Slope | Thinned | Kept |
|---|---|---|---|---|---|---|---|
| grass | 33 209 | 968 | 1527 | 958 | 2313 | 21 583 | 5860 |
| scrub | 1802 | 50 | 121 | 59 | 15 | 420 | 1137 |
| trees | 427 | 11 | 25 | 20 | 40 | 306 | 25 |

Thinning removes most grass (P8(c)); for the trees, thinning by dryness (dry density 0).
</details>

<details><summary>O2</summary>

The lengths match P1 and P2 (answers there). The creosote stops adding segments after generation 6 (94 in generations 6 and 7) and adds 120 leaves in generation 7 (21 → 141), the leaves of K (P3(c)). The variants: 94/141, 100/149, 85/127 segments/leaves against the expected 101/148: each variant is one draw of the random choices, and the expected values are averages over many.
</details>

<details><summary>O3</summary>

See P6(c)–(e) for the numbers. Pairs with similar gaps: Bridson k = 30 (0.0013–0.0014 uncovered, 37 tries per sample) and dart throwing with 3000 misses (0.0011–0.0032, 25–42 tries); Bridson k = 5 (0.018) and dart throwing with 300 misses (0.011–0.021). Packing: 0.386 (k = 3) to 0.512 (k = 100), against 0.9069 for the hexagonal packing. The grass tile: 292 samples, 61 ms; the repeated tile gives 33 209 candidates in 62 ms; one pass over the terrain, 7056 ms (P7(a)).
</details>

<details><summary>O4</summary>

Measured: variants 0, 1, 2 grow 275, 263, 278 nodes in 24, 23, 24 iterations, end with "pulled nodes could not grow" (P5(c)), 4, 4, 2 points left, each 0.36–0.52 m from its nearest node; roots 37.4, 39.7, 38.3 mm; tops 3.57, 3.64, 3.66 m; longest paths 4.50, 4.50, 4.32 m; no disconnected segment; 42–45 ms each. Tips: 280 / 5 = 56 and 320 / 5 = 64 (P5(d)). The nearest tree to the start stands at (21.47, 1.61, −42.90) in world coordinates, 9.4 m from the start in the horizontal plane, on the stream's north side.
</details>

<details><summary>O5</summary>

Root weight: dark blue at the ground on every plant, yellow at the outer twig tips and the blade tips; on a grass tuft the root weight is f · l / l_max (f the fraction along the blade, l its length, l_max the clump's longest blade), so the longest blade alone reaches 1 at its tip, and the tips are narrow: tufts read blue to cyan. Branch weight: every side branch starts dark blue where it leaves its parent and turns yellow at its own tip; leaves run blue to yellow from stalk to tip. Order: the creosote's stems are order 0 (brown), their side branches 1 (orange) to 4; leaves carry their twig's order plus one. Phase: neighboring plants take unrelated colors (the hash, P7(c)).
</details>

<details><summary>O6</summary>

Moisture: yellow along the stream (within 6 m of the water) and in the valley's bottom; blue on the mound and the higher ground. Scrub: on the dry slopes and crests (mean moisture of kept shrubs 0.04; 28 of 1137 above 0.5). Trees: near the water (mean 0.60; 17 of 25 above 0.5). Grass: dense near the water and in the hollows, sparse on the dry ground (mean 0.25). The keep-clear boxes are bare: the climbing face's base, the crawl gap and the slab show no plant (the scene test checks every kept plant). Mound top and valley axis: see P9(d); on the axis the water distance is −2.02 m (in the water) and the moisture 1.
</details>

<details><summary>O7</summary>

Both sides of a leaf are lit: with `cull_disabled` Godot draws back faces and flips their normal to face the viewer (measured with a probe for this lesson: the normal in `fragment()` on a back face points toward the camera). The color is the product of the vertex color and the instance color (measured with a probe: vertex color (0.5, 1, 1) and instance color (1, 0, 0) gave (0.5, 0, 0)). The grass mesh carries gray shades (darker toward the base); the layer's dry and wet colors, varied by ±12 % per tuft, give the hue.
</details>

<details><summary>O8</summary>

With culling off, grass appears to the horizon and the shrubs past 30 m keep their near level. Measured (`tools/plant_perf.sh`, M1 Pro, Metal, offscreen 3840 × 2160, 200 frames × 3 rounds; the scene's lighting makes the base frame cost 21–26 ms):

| View / condition | Median frame (ms) | Main draws | Main triangles | Shadow triangles |
|---|---|---|---|---|
| start, no plants | 25.78 | 25 | 52 631 | 161 336 |
| start, 25 % | 25.99 | 117 | 108 728 | 289 068 |
| start, 50 % | 26.27 | 117 | 198 984 | 513 388 |
| start, all | 26.80 | 117 | 379 043 | 955 736 |
| start, culling off | 27.26 | 165 | 648 288 | 1 533 182 |
| valley, no plants | 20.74 | 97 | 147 597 | 284 760 |
| valley, 25 % | 21.07 | 223 | 232 346 | 462 064 |
| valley, 50 % | 21.47 | 223 | 364 008 | 745 126 |
| valley, all | 22.25 | 223 | 631 926 | 1 317 086 |
| valley, culling off | 23.63 | 432 | 1 651 128 | 2 700 904 |

The 5th and 95th percentiles lie within 0.9 ms of each median. The cost grows with the instances drawn, near linear in the valley view (+0.33, +0.73, +1.51 ms for 25, 50, 100 %); the draw calls do not change with the fraction (the same chunks are drawn, each with fewer instances). Alone, the scrub costs most (start: 26.40 ms; grass 26.13; trees 25.95): it holds most triangles and casts shadows, and the shadow pass draws more triangles than the main pass. Culling off adds 0.46 ms (start) and 1.38 ms (valley) to the full field.
</details>

<details><summary>T1</summary>

Measured (`tweaks`, variant 0): b = 32° (default): width 1.26 m; 15°: 1.14 m; 60°: 1.35 m; 94 segments and a height of 1.35 m in each. b turns the side branches away from their stem; the tallest stem continues without b, so the height stays.
</details>

<details><summary>T2</summary>

Measured: limit 38°: 1137 kept, 15 removed by slope; 20°: 421 kept, 671 by slope; 10°: 57 kept, 1372 by slope. The remaining shrubs stand on ground flatter than the limit.
</details>

<details><summary>T3</summary>

Measured: 5860 tufts at w_H = 2.5, 6232 at 0, 5593 at −2.5. The curvature term is small on this terrain (|H| ≤ 0.2 /m); the change is a few hundred tufts, on crests (w_H ≥ 0 removes them) or in hollows (w_H < 0).
</details>

<details><summary>T4</summary>

Measured: spacing 5 m: 427 candidates, 25 trees; 3 m: 1148 and 53; 8 m: 168 and 5. Candidates scale near 1/r² (427 · (5/3)² = 1186; 427 · (5/8)² = 167).
</details>

<details><summary>T5</summary>

Measured (variant 0): d_k = 0.36, d_i = 1.2: 275 nodes, 24 iterations, 4 points left; d_k = 0.18: 494 nodes, 26 iterations, 24 left (P5(b)); d_k = 0.72: 118 nodes, 21 iterations, all removed (a sparse crown); d_i = 0.6: 248 nodes, 23 iterations, 2 left, the only run that ends with no node within reach of a point (NO_PULL); d_i = 2.4: 267 nodes, 25 iterations, 4 left. The other runs with points left end with pulled nodes that could not grow (P5(c)). The kill distance sets the crown's density; the influence distance changes the node count little here (248–275).
</details>

<details><summary>T6</summary>

Measured: chunk size 16 m: 191 chunk keys (382 nodes with two levels); 8 m: 588 keys; 64 m: 12 keys. Smaller chunks: more draw calls when much is in view, finer culling (fewer hidden instances drawn). Larger chunks: few draw calls, coarse culling: a 64 m chunk at the edge of view draws all its instances, and its distance decides the visibility range for every plant in it.
</details>

<details><summary>T7</summary>

Measured on the grass tile: k = 30: 292 samples, 0.0013 uncovered, largest gap 1.10 r; k = 5: 258, 0.0124, 1.27 r; k = 1: 94 samples, 0.53 uncovered, gaps of 2.11 r or more (the reach of `gaps()` in the tile, whose cells are a little narrower than r/√2). At k = 1 an active sample retires at its first miss: 94 samples, and half the tile lies farther than r from every sample. The grass forms clusters with open ground between them, the same pattern every 12 m.
</details>
