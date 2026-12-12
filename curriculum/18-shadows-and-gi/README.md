# Lesson 18. Shadows and global illumination

Lesson scene: `game/scenes/lessons/18_shadows_and_gi.tscn`. Open it and press **Cmd+R** (Run Current Scene; F6 on Windows and Linux). **Cmd+B** (Run Project; F5 on Windows and Linux) runs the newest lesson's scene instead (`run/main_scene`). The scenes of Lessons 00–17 are unchanged; the Lesson 17 scene has no `Lighting` node and keeps one shadow configuration and the sky's ambient light.

## 1. Orientation

Lesson 17 wrote the light that arrives straight from the sun. Two parts of the picture stayed outside `light()`: the shadow, which arrives in `light()` as one number (`ATTENUATION`), and the light that arrives from everything else (the sky, the ground, the rocks), which Godot adds after `light()` as "ambient light". This lesson opens both and puts a price on each option. It answers four questions:

1. How does a shadow map decide that a point is in shadow, and why does the sun's shadow use several maps (cascades)? What do split distances, maximum distance, blending, atlas size and filter quality change?
2. Why does a shadow map need a bias, and what goes wrong with too little (acne) and too much (peter-panning)?
3. What is the rendering equation, which of its terms did Lesson 17 compute, and which term does each global illumination (GI) technique of Godot 4.6 approximate: sky ambient, SSAO, SSIL, SDFGI, VoxelGI, LightmapGI?
4. How is the cost of a rendering feature measured on this machine, when the renderer's GPU timers read zero?

The method: a `LightPreset` Resource holds one configuration (shadow layout, renderer-wide shadow settings, GI terms); fifteen of them are `.tres` files in `game/data/lighting/`. A `LightPresetSwitch` node writes a preset into the scene's sun, its `Environment` and a `VoxelGI` node (F8), and overrides the shadow bias for the acne study (F9). A windowed harness, `tools/light_perf.sh`, draws four fixed views of the scene for every preset, measures frame times and render counters, and reads quality numbers from the images. Its output is the cost-versus-quality table of section 3.8, the result of this lesson.

Goal served (`plan.md`): "beautiful lighting that remains performant ... I want to play with various lighting methods, equations, pipelines, and tradeoffs". The table makes the trade-off a measurement instead of an impression.

Files:

| File | Role |
|---|---|
| `game/src/render/light_preset.gd` | `LightPreset` (Resource): every value the lesson varies, with the Lesson 17 scene's values as defaults; `summary()`, `cascade_ends()`, `cascade_texels()`. |
| `game/src/render/light_preset_switch.gd` | `LightPresetSwitch` (Node): `apply(i)` writes a preset into the `DirectionalLight3D`, the `Environment`, the `VoxelGI` node and two renderer-wide settings; F8 and F9; bakes the `VoxelGI` once; frees the raymarched formations before SDFGI. |
| `game/data/lighting/00_lesson_17.tres` … `14_sdfgi_ssao.tres` | The fifteen presets (section 3.4). |
| `game/src/lessons/shadows_and_gi.gd` | Scene root. Extends `writing_light.gd` (Lesson 17); keys F8 and F9; two lines on `HUD/LightLabel`. |
| `game/scenes/lessons/18_shadows_and_gi.tscn` | The Lesson 17 scene plus two nodes: `VoxelGI` and `Lighting`. |
| `game/project.godot` | Input actions `cycle_light_preset` (F8), `cycle_shadow_bias` (F9); `run/main_scene`. |
| `game/tests/test_18_light_presets.gd` | The presets, the switch and the scene, headless. |
| `tools/light_perf.sh`, `tools/godot/light_perf.gd` | The measurement (section 3.8). |
| `docs/decisions/0018-lighting-presets.md` | Why presets are Resources, why VoxelGI is baked at run time, why SDFGI frees the formations, why LightmapGI is not a preset. |

Controls, in the running game (F5 and F6 act in the game window; the editor's run shortcuts are given at the top): **F8** steps through the fifteen presets; the HUD names the preset in use. **F9** overrides the shadow bias of whatever preset is in use: the preset's own (0.1, 2.0), then (bias 0, normal bias 0), (3, 0), (0.1, 8), then the preset's own again. **F7** (Lesson 17) switches between `HUD/LightLabel` and the labels of earlier lessons. No standard gamepad button is free; F8 and F9 have none. Every key of the Lesson 17 scene still works.

The HUD label (bottom left) keeps the three lines of Lesson 17 and adds two: the preset and its summary; the bias in force, the draw calls and triangles that the shadow pass and the main pass rendered in the last frame, and a smoothed frame time.

Reading:

- Tomas Akenine-Möller et al., *Real-Time Rendering*, 4th ed., chapter 7, "Shadows" (shadow maps, cascades, bias, percentage-closer filtering, PCSS), and chapter 11, "Global Illumination" (the rendering equation, ambient occlusion, voxel and screen-space methods).
- James T. Kajiya, "The Rendering Equation", SIGGRAPH 1986.
- Lance Williams, "Casting Curved Shadows on Curved Surfaces", SIGGRAPH 1978: the shadow map.
- William T. Reeves, David H. Salesin, Robert L. Cook, "Rendering Antialiased Shadows with Depth Maps", SIGGRAPH 1987: percentage-closer filtering.
- Randima Fernando, "Percentage-Closer Soft Shadows", SIGGRAPH 2005 sketch: the blocker search behind `light_angular_distance`.
- Fan Zhang, Hanqiu Sun, Leilei Xu, Lee Kit Lun, "Parallel-Split Shadow Maps for Large-scale Virtual Environments", VRCIA 2006: the split scheme Godot names PSSM.
- Cyril Crassin, Fabrice Neyret, Miguel Sainz, Simon Green, Elmar Eisemann, "Interactive Indirect Illumination Using Voxel Cone Tracing", *Computer Graphics Forum* 30(7), 2011: the family of methods VoxelGI belongs to.
- Keenan Crane, *Discrete Differential Geometry* (`discreteDifferentialGeometry.pdf`): §4.5.2, pp. 66–67, the volume form √det g; §4.7.1, p. 75, integration on a surface with it (P4: the solid angle element of the sphere); Exercise 5.7, p. 95, the area of a spherical triangle (solid angle as area on the unit sphere).
- Godot documentation: "3D lights and shadows"; "Introduction to global illumination", "Using SDFGI", "Using VoxelGI", "Using Lightmap global illumination"; "Environment and post-processing" (SSAO, SSIL); class references `DirectionalLight3D`, `Environment`, `VoxelGI`, `LightmapGI`, `RenderingServer`.

Full entries: `docs/references.md`.

No earlier exercise is solved here. No Lesson 00–17 shader, scene or starter script changes; `test_17_light_scene.gd` hands its `run/main_scene` check to `test_18_light_presets.gd`. The Lesson 18 scene is a copy of the Lesson 17 scene with two nodes added.

## 2. Predict

Notation as in Lesson 17: n the unit normal, l the unit vector toward the light, v toward the camera, θ_l the angle between n and l, ρ the albedo, f the BRDF. L denotes radiance (power per area per solid angle), E irradiance (power per area).

- **P1. Texel size.** A shadow map is a depth image taken from the sun with an orthographic camera. Godot fits each cascade's square map around one slice of the view frustum. A simple model of the fit: the map spans the diameter of the sphere centered on the mean of the slice's eight corners that holds all eight. The harness camera has a vertical field of view of 65°, aspect 16:9, near plane 0.05 m. (a) Show that a corner of the slice at view depth z lies at distance 1.2995 z from the view axis. (b) Compute the sphere diameter for the slice 0.05–12 m (the first cascade of the Lesson 17 preset, PSSM 4 with splits 0.1, 0.2, 0.5 of 120 m) and for 0.05–120 m (the single map of the orthogonal mode). (c) The atlas has 4096 texels on a side; PSSM 4 gives each cascade a quadrant (2048 × 2048), orthogonal gives its map the whole atlas. Compute the texel size in centimeters for both, and for the cascade 24–60 m. (d) A filtered shadow edge is a few texels wide. Which mode draws the sharper edge 7 m from the camera? Which at 40 m? (e) PSSM 2 gives each of its two cascades a half of the atlas, 4096 × 2048 texels, which is not a square. Take the shorter side, 2048, as the model's side, and predict the PSSM 2 edge width at 7 m (first cascade, 0.05–12 m) and at 40 m (second cascade, 12–120 m, `blur_factor` 0.1 from P2). Section 3.8 measures both.
- **P2. The blur of far cascades.** The shader that samples the directional shadow (section 3.1) multiplies the radius of its filter, measured in atlas units, by `blur_factor` = (end of cascade 0) / (end of cascade k) for cascade k, and by 1 when blending between cascades is on. (a) For the Lesson 17 preset, compute the factor for each cascade. (b) Suppose the texel size grows in proportion to the cascade's end distance. What then stays constant from cascade to cascade: the filter radius in texels, or in meters? (c) Predict how blending (`blend_splits`) changes the edge at 40 m.
- **P3. Acne and bias.** A flat surface is lit at angle θ_l. One texel of the shadow map, w wide measured perpendicular to l, covers a patch w / cos θ_l wide on the surface and stores one depth, the depth of the patch's center. (a) Show that across the patch the surface's true depth from the sun varies by w tan θ_l. Explain why, without correction, about half of the patch tests as shadowed by itself, in a pattern of stripes. (b) A depth bias moves the tested point toward the sun by b. How large must b be at θ_l = 0°, 60°, 85°? (c) A normal bias moves the tested point along n, and Godot removes the move's component along l (section 3.1), so that a move of length sin θ_l remains, perpendicular to l. Why does a surface facing the sun need no normal offset? What does a move perpendicular to l do that a move along l would not? (d) A vertical wall stands on flat ground under a sun at elevation e = 27°. A depth bias b (in meters) moves every tested ground point toward the sun. How far from the wall's foot does its shadow begin? This gap is "peter-panning".
- **P4. The rendering equation.** L_o(x, v) = L_e(x, v) + ∫_Ω f(x, l, v) L_i(x, l) cos θ_l dω_l, the integral over the hemisphere Ω above x. (a) Parameterize the unit sphere by p(θ, φ) = (sin θ cos φ, sin θ sin φ, cos θ). Compute the metric g and the volume form √det g dθ ∧ dφ (DDG §4.5.2, pp. 66–67; §4.7.1, p. 75). Show dω = sin θ dθ dφ, and with μ = cos θ, dω = dμ dφ (the substitution of Lesson 17's integrals). (b) The sun is a disc of angular diameter 0.5° and radiance L_s. Compute its solid angle. Show that for a small source the integral becomes f E_s cos θ_l with E_s = L_s · (solid angle): the term `light()` computes. Where in this formula does the shadow enter? (c) A Lambertian surface under a sky of uniform radiance L in every direction: show L_o = ρ L. (d) The sky has radiance L₁ above the horizon and the ground L₂ below. A Lambertian surface is tilted by t from horizontal. Show L_o = ρ [L₁ (1 + cos t)/2 + L₂ (1 − cos t)/2]. (Hint: ∫ cos θ_l dω over a region of the hemisphere equals the area of that region projected onto the tangent plane, a part of the unit disc.) (e) For L₁ = 1, L₂ = 0.2, ρ = 0.5, compute L_o at t = 0°, 45°, 90°, 135°, 180°.
- **P5. Which term?** For each technique, say which part of the integral of P4 it replaces or corrects, and what it assumes: Godot's sky ambient light; SSAO (screen-space ambient occlusion); SSIL (screen-space indirect lighting); SDFGI; VoxelGI; LightmapGI. Which of them can see a surface that is off screen? Which can follow a moving sun?
- **P6. Penumbra.** A sun of angular diameter α casts the shadow of a straight edge onto a surface at distance d along the ray. (a) Show that the penumbra is d tan α wide (perpendicular to the edge, on a surface facing the light). (b) The harness measures the edge 4 m from the climbing face's corner along the ground, in the direction of the shadow; the sun is 27° high. Compute d and the width for α = 0.5°. (c) The harness reports the width between 10 % and 90 % of the step. For a uniform disc, what fraction of the full penumbra is that? (The visible fraction of a disc of radius 1 cut by a chord at distance x from its center is (arccos x − x √(1 − x²))/π.)
- **P7. Cost.** (a) The shadow pass draws each shadow caster once for every cascade whose region it touches. Order orthogonal, PSSM 2, PSSM 4 and PSSM 4 blended by the shadow pass's draw calls. (b) Which presets should change the main pass's draw calls? (c) SSAO and SSIL work on the screen's pixels; SDFGI and VoxelGI keep world-space data. Which cost should grow with the image's pixel count? (d) The climbing face's front looks away from the sun (Lesson 17 O6): N·L = −0.39. Order the presets "sky ambient", SSAO, SSIL, SDFGI, VoxelGI by how bright they make it, and say why.

## 3. Read

### 3.1 Shadow maps in Godot

A shadow map answers one question per pixel: does anything lie between this point and the sun? Before the main pass, the renderer draws the scene from the sun with an orthographic camera and keeps only depth: for each texel, the distance from the sun's image plane to the nearest surface. In the main pass, each pixel's world position is transformed into that camera's space; if its depth exceeds the stored depth, something nearer to the sun covers it. The result, filtered, is the shadow factor that `light()` receives as `ATTENUATION` (Lesson 17, section 3.1).

A single map over the whole view range spreads the same texel size over hundreds of meters. Cascades (parallel-split shadow maps, PSSM) cut the view frustum into slices by depth and give each slice its own map: the near slice, small, gets as many texels as the far slice, large. `DirectionalLight3D` exposes:

| Property | Lesson 17 value | Meaning |
|---|---|---|
| `directional_shadow_mode` | PSSM 4 | `SHADOW_ORTHOGONAL` (one map), `SHADOW_PARALLEL_2_SPLITS`, `SHADOW_PARALLEL_4_SPLITS` |
| `directional_shadow_split_1`, `_2`, `_3` | 0.1, 0.2, 0.5 | ends of the first cascades, as fractions of the maximum distance |
| `directional_shadow_max_distance` | 120 m | beyond this view depth nothing is shadowed |
| `directional_shadow_blend_splits` | off | cross-fade between neighboring cascades |
| `shadow_bias`, `shadow_normal_bias` | 0.1, 2.0 | the two offsets of P3, scaled per cascade by the engine |
| `light_angular_distance` | 0° | the sun's angular diameter; above 0, PCSS (P6) |

Two project settings under `rendering/lights_and_shadows/directional_shadow/` complete it: `size` (the atlas, 4096) and `soft_shadow_filter_quality` (2, "soft low"). They are read at startup; `RenderingServer.directional_shadow_atlas_set_size()` and `directional_soft_shadow_filter_set_quality()` change them in a running game.

The code that samples the map is not in the documentation, but its source is: the Godot binary stores the GLSL of its scene shader as text (Lesson 17 read the Burley code there; `strings` on the executable prints it). Three passages matter here:

- **Bias.** Before the lookup the shader moves the pixel's position: `v.xyz += light_dir * shadow_bias[k]`, where `light_dir` points toward the sun, then adds a normal offset `base_normal_bias * shadow_normal_bias[k]` with `base_normal_bias = geo_normal * (1.0 - max(0.0, dot(light_dir, -geo_normal)))`: the full normal on surfaces that face the sun, shorter on surfaces that face away. Then it removes the offset's component along `light_dir`; on a sunlit surface what remains has length proportional to sin θ_l. The index k is the cascade: the engine turns the one `shadow_bias` value into one value per cascade, larger in meters for a larger cascade (answer O3 measures how much).
- **Filter.** With `light_angular_distance` 0, the shadow is the mean of N depth comparisons on a disc of sample points, turned by a random angle per pixel. The sample offsets (a kernel whose size and count N the filter quality sets) are multiplied by the atlas texel size, the light's `shadow_blur` (1) and `blur_factor`, where `blur_factor` = (end of cascade 0)/(end of cascade k), or 1 when `blend_splits` is on (P2). Quality 0 (hard) takes one comparison through the hardware's comparison sampler.
- **PCSS.** With `light_angular_distance` above 0, the shader first searches a disc for blockers, averages their depth, and scales the filter disc by the depth difference between blocker and receiver, divided by (1 − blocker depth), in the map's depth units: the farther the receiver lies behind its blocker, the wider the penumbra.

Measured: the cascade ends, read from the viewport's debug view `DEBUG_DRAW_PSSM_SPLITS` (each cascade tinted) along a 131 m line of ground, with a scratch harness. The debug view tints only shadowed pixels (its code, in the same shader text, mixes the tint toward white by the shadow factor), so the harness laid a copy of the terrain mesh 1 m above the ground, casting shadow only, to shadow every ground pixel. It also shows how the shader picks a cascade: by the pixel's view-space depth (`-vertex.z`) against `shadow_split_offsets`, the cascade ends in meters. Measured tint changes: 12.0, 24.1 and 60.1 m for the Lesson 17 preset (split × 120 m; the 120 m end lay beyond the ground in view); 12.0 m for PSSM 2; 8.0 m for the 40 m preset (its 4 and 20 m ends were not resolved by the harness's views). In the orthogonal and PSSM 2 layouts the tint fades toward white from about 100 m on: the shadow fades out before the maximum distance, from `directional_shadow_fade_start` (default 0.8, so 96 m) to 120 m.

### 3.2 `light_preset.gd`

Read the class comment first: it names the three files that use the class. Then the exports, in three groups, and compare them with the table of section 3.1. Every default is the Lesson 17 scene's value, so a preset file lists only what it changes; `test_18_light_presets.gd` checks the defaults against the Lesson 17 scene's `Sun`, its `Environment` and the project settings.

`atlas_size` uses `@export_enum("1024:1024", ...)`: the Inspector shows a list, and each entry stores the number after the colon. `filter_quality` is the index into `RenderingServer.ShadowQuality` (0 hard to 5 soft ultra); `FILTER_NAMES` labels it.

The enum `Gi` holds the techniques that exclude each other in this lesson: none, SDFGI, VoxelGI. SSAO and SSIL are separate booleans, because they combine with any of them.

`summary()` builds the HUD line. `cascade_ends()` returns the end of each cascade in meters, split × max distance, the numbers P1 uses; read its comment on why it computes them instead of asking the engine. `cascade_texels()` returns the side of one cascade's map in the atlas under the assumption of P1; its question explains the choice for PSSM 2, whose halves are not squares (P1 e).

### 3.3 The scene and the ambient light it starts with

The `WorldEnvironment` of Lessons 03–17 has `background_mode` sky (a `ProceduralSkyMaterial`), AgX tonemapping, fog, and no setting for ambient light; its default source is the background, so the sky supplies the ambient light. Godot filters the sky's radiance into an octahedral map with one blurred level per roughness; the ambient light of a pixel is the most blurred level read in the direction of its normal (`MAX_ROUGHNESS_LOD` in the scene shader), an approximation of the cosine-weighted integral of P4 c–d. No occlusion enters: a point under the crawl gap's roof receives the same sky light as a point on open ground with the same normal. The sun's shadow removes direct light only.

Read the passage of the scene shader (the binary's text) that composes the indirect light, in this order:

1. `ambient_light` = the sky's irradiance for the normal (or the ambient color, if one is set).
2. If SDFGI or VoxelGI wrote their screen-sized buffers this frame: `ambient_light = mix(ambient_light, buffer_ambient.rgb, buffer_ambient.a)`. The GI result replaces the sky light where it has coverage.
3. With SSAO: `ao = min(ao, ssao)`, then `ambient_light *= ao`.
4. `ambient_light *= albedo`.
5. With SSIL: `ambient_light *= 1.0 - ssil.a; ambient_light += ssil.rgb * albedo`. The alpha of SSIL darkens what was there; its color adds light gathered from neighboring pixels.

Compare each step with your answer to P5.

### 3.4 The fifteen presets

| # | File | Changes from preset 0 |
|---|---|---|
| 0 | `00_lesson_17.tres` | nothing: PSSM 4, splits 0.1/0.2/0.5, 120 m, no blend, bias 0.1, normal bias 2, atlas 4096, soft low, sky ambient |
| 1 | `01_no_sun_shadow.tres` | `shadows_enabled` off (the reference of the edge probe) |
| 2 | `02_orthogonal.tres` | one map |
| 3 | `03_pssm_2.tres` | two cascades |
| 4 | `04_pssm_4_blend.tres` | `blend_splits` on |
| 5 | `05_pssm_4_40m.tres` | `max_distance` 40 m |
| 6 | `06_atlas_2048.tres` | atlas 2048 |
| 7 | `07_hard_filter.tres` | filter 0 (hard) |
| 8 | `08_soft_high.tres` | filter 4 (soft high) |
| 9 | `09_sun_size.tres` | `angular_distance_degrees` 0.5 |
| 10 | `10_ssao.tres` | SSAO on |
| 11 | `11_ssil.tres` | SSIL on |
| 12 | `12_sdfgi.tres` | SDFGI |
| 13 | `13_voxel_gi.tres` | VoxelGI |
| 14 | `14_sdfgi_ssao.tres` | SDFGI and SSAO |

Each preset changes one thing, except the last, so that a difference in the table belongs to one setting. Open two of the files in a text editor: a `.tres` file stores only the properties that differ from the script's defaults.

### 3.5 `light_preset_switch.gd`

Start with the class comment's table "What a preset touches, and where it lives": four owners. `apply(i)` calls four functions in order: `_apply_shadow()`, `_apply_environment()`, `_apply_voxel_gi()`, `_apply_bias()`. They do not map one to one onto the owners: `_apply_shadow()` writes the `Sun` and the `RenderingServer`, and `_apply_bias()` writes the `Sun`'s two bias values.

- `_apply_shadow()` copies the shadow layout into the `Sun` and calls the two `RenderingServer` functions. Read its question: these two settings are renderer-wide. A preset that sets the atlas to 2048 leaves it at 2048 for every viewport until another preset sets it back, and the project file is never written.
- `_apply_environment()` sets three booleans. Before the first SDFGI preset it calls `free_sdfgi_conflicts()`. Read that function's comment and decision 0018: with SDFGI on, Godot 4.6.2 on Metal fails to build its pipelines for the raymarch shader of Lesson 10 (it writes `DEPTH`), and only freeing the formations prevents the errors (measured: six pipeline errors and three "Invalid Task ID" errors with the formations kept, none with them freed). The formations are gone for the rest of the session.
- `_apply_voxel_gi()` shows or hides the `VoxelGI` node and bakes it the first time it is needed. Read the two questions above `bake_voxel_gi()`: why at run time, and why not headless. A `VoxelGI` bake voxelizes every visible `GeometryInstance3D` whose `gi_mode` is static inside the node's box (44 × 18 × 40 m over the play area), on the CPU. Measured: 336–365 ms over four windowed runs of the harness of section 3.8 and of its copy for the tweaks (section 8), once per session.
- `cycle_bias()` and `effective_bias()`: the override index `bias_step` is −1 for the preset's own values, else an index into `bias_steps`. Because `apply()` ends with `_apply_bias()`, an override survives F8.

### 3.6 `shadows_and_gi.gd` and the scene

`18_shadows_and_gi.tscn` is the Lesson 17 scene with the root script `shadows_and_gi.gd`, the name `ShadowsAndGi`, and two nodes before `HUD`: `VoxelGI` (at (0, 5, 41), size 44 × 18 × 40 m, hidden, no data) and `Lighting` (`LightPresetSwitch`, with `sun`, `world_environment`, `voxel_gi`, the fifteen presets and the three formations as `sdfgi_conflicts`).

The root script adds two actions to `_unhandled_input()` and two lines to `_update_hud()`. Read the question above `_update_hud()`: the draw calls and primitives per pass come from `RenderingServer.viewport_get_render_info()`. They are exact counts and cost nothing to read. The frame time on the HUD is smoothed by a one-pole filter (Lesson 14) with coefficient 0.05 per frame; with vsync on it shows the display's interval, not the cost of the frame.

### 3.7 Global illumination in Godot 4.6.2

What exists was probed in this engine (ClassDB and the `Environment` property list, headless), not taken from memory:

| Technique | Where it lives | Probed |
|---|---|---|
| Sky ambient | `Environment.ambient_light_source` (background by default), `ambient_light_energy`, `ambient_light_sky_contribution` | properties present |
| SSAO | `Environment.ssao_enabled`, `ssao_radius`, `ssao_intensity`, `ssao_power`, `ssao_detail`, `ssao_horizon`, `ssao_sharpness`, `ssao_light_affect`, `ssao_ao_channel_affect` | properties present |
| SSIL | `Environment.ssil_enabled`, `ssil_radius`, `ssil_intensity`, `ssil_sharpness`, `ssil_normal_rejection` | properties present |
| SDFGI | `Environment.sdfgi_enabled`, `sdfgi_cascades`, `sdfgi_min_cell_size`, `sdfgi_cascade0_distance`, `sdfgi_max_distance`, `sdfgi_use_occlusion`, `sdfgi_read_sky_light`, `sdfgi_bounce_feedback`, `sdfgi_energy`, `sdfgi_normal_bias`, `sdfgi_probe_bias`, `sdfgi_y_scale` | no class named `SDFGI`: a feature of the `Environment` |
| VoxelGI | node `VoxelGI` with `VoxelGIData`; methods `bake()`, `debug_bake()`, `set_subdiv()`, `set_size()` | `bake()` callable from a script |
| LightmapGI | node `LightmapGI` with `LightmapGIData`; `LightmapperRD` | no `bake()` method: baking runs in the editor |
| ReflectionProbe | node `ReflectionProbe` | present (specular reflections; not used here) |
| SSR | `Environment.ssr_enabled` | present (specular; not used here) |

The rendering equation of P4 has one unknown on both sides: the light L_i arriving at x is the light L_o leaving some other point. Each technique approximates L_i, the incoming radiance, in its own way:

| Technique | Approximates | Assumes |
|---|---|---|
| `light()` + shadow map | the sun's term: f E_s cos θ_l × visibility | the sun is a point direction (or a disc, with PCSS) |
| Sky ambient | ∫ f L_sky cos θ_l dω with L_i = the sky's radiance in every direction | nothing occludes the sky; the lower hemisphere is the sky material's ground color |
| SSAO | multiplies the ambient term by the fraction of nearby directions not blocked | occluders are visible on screen; occluders reflect nothing |
| SSIL | adds light from nearby on-screen pixels, removes the sky light they block | the light comes from what the camera sees |
| SDFGI | L_i from a signed distance field of the scene around the camera, in cascades, with probes; follows lights and the camera at run time | static geometry (meshes with `gi_mode` static), coarse cells (0.2 m at the nearest cascade by default) |
| VoxelGI | L_i by cone tracing a voxelization of a fixed box, baked once; lights stay dynamic | geometry inside the box does not move after the bake |
| LightmapGI | the whole integral, several bounces, computed offline and stored in textures over UV2 | static geometry and (for baked lights) static lights; meshes with a second UV set |

Measured, with a scratch harness (a Lambertian quad, albedo 0.5, no specular term, no lights, under a sky shader of radiance L₁ above the horizon and L₂ below; float `SubViewport`, Linear tonemapping, so that the pixel read back is a linear radiance; the method of Lesson 17, section 3.2):

| Sky L₁ / ground L₂ | t = 0° | 45° | 90° | 135° | 180° |
|---|---|---|---|---|---|
| 1 / 1, expected (P4 c) | 0.5000 | 0.5000 | 0.5000 | 0.5000 | 0.5000 |
| 1 / 1, measured | 0.4995 | 0.4995 | 0.4995 | 0.4995 | 0.4995 |
| 1 / 0.2, expected (P4 d) | 0.5000 | 0.4414 | 0.3000 | 0.1586 | 0.1000 |
| 1 / 0.2, measured | 0.4878 | 0.4326 | 0.3008 | 0.1664 | 0.1113 |
| 1 / 0, expected | 0.5000 | 0.4268 | 0.2500 | 0.0732 | 0.0000 |
| 1 / 0, measured | 0.4849 | 0.4160 | 0.2512 | 0.0832 | 0.0144 |

Under a uniform sky the engine returns ρ L within 0.1 %: its ambient term is the integral of P4 c. With a sharp horizon the measured values follow the formula of P4 d within 0.015 but lean toward the other hemisphere's value: a quad facing straight down under a black ground still receives 0.0144. The ambient light is read from the most blurred level of a filtered radiance map, and that blur is wider than the cosine lobe; light leaks across the horizon by a few percent. This is the size of the error built into "sky ambient" before occlusion is even considered.

### 3.8 Measuring cost: `tools/light_perf.sh`

Read the header of `tools/godot/light_perf.gd` before running it. The renderer has a timing query, `RenderingServer.viewport_set_measure_render_time()` with `viewport_get_measured_render_time_gpu()` and `_cpu()`, built on `RenderingDevice` timestamps. On this machine (Apple Silicon, Metal 3.2) both the GPU query and the GPU timestamps read 0 in Godot 4.6.2 (measured with the query switched on: every value 0.000 ms). The CPU half works: it is the time the CPU spent recording the viewport's commands, 0.2–1 ms here. What remains for the GPU is the frame time with vsync off. A frame takes as long as the slower of CPU and GPU, so the harness makes the GPU the slower one:

1. The scene's scripts and physics stop once the scene is built. Before that, every collision object is set to `DISABLE_MODE_KEEP_ACTIVE`, so the probes' physics rays still hit the ground and the rocks (read `_freeze_scene()`).
2. The views are drawn into an offscreen `SubViewport` of 3840 × 2160 pixels; the window shows that image scaled down.

Measured: at 1280 × 720 and 2560 × 1440 offscreen, the frame times of the cheaper presets spread far from their medians (medians 1.7–5 ms, 95th percentiles up to 17.5 ms), for a reason this lesson did not establish; a GPU that lowers its clock when it has little to do is one candidate. At 3840 × 2160, in the start view (medians 8–22 ms), the 5th and 95th percentiles lie within 0.7 ms of the median for every preset. In the face, far and gap views, where the cheaper presets take 5–8 ms, their spread widens again: 95th percentiles up to 10.5 ms, 5th percentiles up to 1.9 ms below the median. The table therefore compares costs in the start view and uses the other views for the probes. Two runs (300 frames × 3 rounds, and 100 frames × 1 round) gave start-view medians within 0.093 ms of each other for all fifteen presets, and identical face-view probes.

Each measurement waits 90 frames after a preset change (SDFGI builds its data over several frames) and then records 300 frames. Three rounds repeat all 60 measurements (4 views × 15 presets) in turn, so that a slow moment of the machine spreads over all presets. A run takes about 13 minutes (759 s measured).

The quality probes are numbers read from the image at points whose world position is known:

- **face**: mean screen value (0–255, after AgX) of the climbing face's front, which the sun does not reach. It shows the indirect light alone.
- **gap**: the same for the floor under the crawl gap's roof.
- **edge**: the shadow of the climbing face's side edge on the ground, along nine lines 1.5 m long across the edge, 3 to 5 m from the face's corner. Each sample is divided by the same pixel of the preset without sun shadow, which removes the ground's own pattern; the width is the distance over which that ratio climbs from 10 % to 90 % of its step (151 samples, 1 cm apart; median of the nine lines), the contrast 1 − shadowed/lit.

`_face_points()` and `_edge_profile()` have question-and-answer comments: how a pixel is known to show the face (a physics ray must hit the face within 5 cm of the point), and why the ground tolerance is 15 cm. `edge_numbers()` explains how the width and the contrast are read from two profiles.

The result, on Apple Silicon (M1 Pro), Metal 3.2, Godot 4.6.2, 3840 × 2160 offscreen, 300 frames × 3 rounds, medians of the frame time. "start" is the player's start view toward the gallery (the heaviest view), "face" looks at the climbing face from 7 m, "gap" into the crawl gap. Draw calls and triangles of the shadow pass are those of the start view.

| # | Preset | start ms | Δ ms | face ms | gap ms | shadow pass draws / triangles | face | gap | edge 7 m | edge 40 m |
|---|---|---|---|---|---|---|---|---|---|---|
| 0 | Lesson 17 | 9.53 | 0 | 6.26 | 7.63 | 75 / 251 504 | 59.6 | 62.8 | 5 cm | 9 cm |
| 1 | no sun shadow | 8.03 | −1.50 | 5.31 | 7.42 | 0 / 0 | 60.7 | 86.9 | — | — |
| 2 | orthogonal | 9.08 | −0.45 | 5.93 | 7.38 | 49 / 105 596 | 59.7 | 62.8 | 20 cm | 20 cm |
| 3 | PSSM 2 | 9.35 | −0.18 | 6.15 | 7.58 | 69 / 177 432 | 59.6 | 63.2 | 3 cm | 6 cm |
| 4 | PSSM 4 blended | 10.05 | +0.53 | 6.53 | 7.96 | 123 / 324 332 | 59.6 | 62.8 | 5 cm | 21 cm |
| 5 | PSSM 4, 40 m | 9.69 | +0.16 | 6.33 | 7.82 | 100 / 299 708 | 59.6 | 63.3 | 3 cm | no shadow |
| 6 | atlas 2048 | 9.08 | −0.45 | 5.89 | 7.53 | 75 / 251 504 | 59.6 | 62.3 | 10 cm | 16 cm |
| 7 | hard filter | 9.61 | +0.08 | 6.27 | 7.74 | 75 / 251 504 | 59.6 | 63.1 | 2 cm | 6 cm |
| 8 | soft high | 10.63 | +1.11 | 6.78 | 8.10 | 75 / 251 504 | 59.6 | 62.9 | 7 cm | 9 cm |
| 9 | sun 0.5° | 9.90 | +0.37 | 6.43 | 7.95 | 79 / 251 552 | 59.6 | 63.1 | 8 cm | 9 cm |
| 10 | SSAO | 11.50 | +1.97 | 8.14 | 9.15 | 75 / 251 504 | 59.0 | 61.8 | 5 cm | 9 cm |
| 11 | SSIL | 16.97 | +7.44 | 12.52 | 14.08 | 75 / 251 504 | 57.6 | 59.9 | 6 cm | 9 cm |
| 12 | SDFGI | 17.75 | +8.23 | 11.47 | 12.91 | 75 / 251 504 | 48.3 | 41.3 | 6 cm | 9 cm |
| 13 | VoxelGI | 21.80 | +12.27 | 13.88 | 16.83 | 75 / 251 504 | 64.4 | 69.2 | 6 cm | 9 cm |
| 14 | SDFGI + SSAO | 19.94 | +10.42 | 13.55 | 15.15 | 75 / 251 504 | 47.8 | 41.2 | 6 cm | 9 cm |
| — | LightmapGI | not measured: baking needs the editor and UV2 on the generated meshes (E6, E7) | | | | | | | | |

Columns: frame time medians in the start, face and gap views; Δ against preset 0 in the start view; the start view's shadow pass; the probes "face" and "gap" (screen values 0–255); the edge width (10–90 %) in the face view, about 7 m from the camera (6.9–7.7 m for the nine lines), and in the far view, about 40 m away (43.0 m for every line; the third cascade, 24–60 m). The edge contrast is 0.38 in the face view and 0.17 in the far view (where fog and distance lower it) for every preset with a sun shadow; SDFGI lowers it to 0.36 and 0.15. The main pass draws 56 calls and 97 237 triangles in the start view for every preset (the harness frees the formations before the first measurement). The CPU render time lies between 0.2 and 1 ms in the start view for every preset, and it changes from run to run: for one preset, two runs differed by up to 0.7 ms (SDFGI + SSAO: 0.93 ms in the run of the table, 0.25 ms in a run of 100 frames × 1 round). The column does not rank the presets.

Read the table by columns. The shadow layouts span 1 ms (orthogonal 9.08 to blended 10.05 ms), and switching the sun's shadow off saves 1.5 ms; atlas and filter span 1.5 ms (atlas 2048 9.08 to soft high 10.63 ms); the GI techniques add 2 to 12 ms. The quality columns show where each cost goes: the shadow presets change the edges and leave the face and the gap alone; the GI presets change the face and the gap and move the edges by at most 1 cm.

### 3.9 The test

`test_18_light_presets.gd` runs headless. It cannot measure frames or pixels; it checks the data and the logic: the defaults against the Lesson 17 scene; `cascade_ends()` (12, 24, 60, 120 m) and `cascade_texels()` for the three modes; `summary()`; fifteen preset files with distinct titles, preset 0 equal to the defaults, every other preset different from it (the test prints the differing property names); one preset without sun shadow, which the edge probe needs as its reference. In the scene: the wiring, the start state, F8 through all fifteen presets and around with every value checked on the `Sun`, the `Environment` and the `VoxelGI` node after each step, no bake headless, the formations freed by the first SDFGI preset, the atlas project setting untouched, F9 through the bias steps, the override surviving F8, the HUD line, and the input map. (It checked `run/main_scene` until Lesson 19, whose `test_19_day_cycle_scene.gd` took that check over.)

## 4. Run and observe

Open `scenes/lessons/18_shadows_and_gi.tscn` and press Cmd+R. The HUD's last two lines name the preset (1/15, Lesson 17) and the bias. The numbers in the answers come from `tools/light_perf.sh` (section 3.8) and from scratch harnesses with the same views, read from 3840 × 2160 images.

- **O1. Shadow layouts.** Walk to the climbing face (Lesson 15, at (5.5, 47.5)) and stand where its shadow falls on the ground beside you. Press F8 through presets 1–5 and watch the shadow's edge and the ground far away. Which layout draws the sharpest edge near you, and which the blurriest? Where does the shadow end in preset 5? Then walk back toward the start and look at the climbing face from far away (40 m): which layout blurs the edge there?
- **O2. Atlas, filter, sun size.** Presets 6–9 at the same place. Which changes the edge's width most, and what does each cost? Look at the hard filter's edge from close by (preset 7): what does its edge look like? Then compare preset 9 with preset 0, and its width with your answer to P6.
- **O3. Bias.** On preset 0, press F9 once (bias 0, normal bias 0) and look at the sunlit side of the gallery rocks, at the climbing face's back (the side that faces the sun) and at the open ground. Press F9 again (bias 3), and look at the foot of the climbing face and at the boulders' shadows. Then (0.1, 8). What appears in each step, and where?
- **O4. The shaded face.** Stand in front of the climbing face's front (it looks away from the sun) and press F8 to presets 10–14. Which preset brightens the face, which darkens it? Look at the ground in front of the face, which lies in the face's shadow, in the SDFGI preset.
- **O5. The gap.** Crawl into the gap (Lesson 16) or look into it from its entrance, and compare presets 0, 10, 11, 12, 13. Which preset darkens the floor under the roof, and by how much?
- **O6. The HUD counters.** At the start view, watch "shadow pass ... draws" while pressing F8 through presets 0–5 and 9. Compare with your order from P7 a. Which preset changes the main pass's count?
- **O7. The measurement.** Run `tools/light_perf.sh 100 1` (one round of 100 frames, about three minutes; a window appears). Compare its medians with the table of section 3.8. How much do two runs differ?

## 5. Tweak

Restore each change after the observation. Tweaks to a `.tres` file affect every scene that uses it; the presets are used only by the Lesson 18 scene.

- **T1.** In `00_lesson_17.tres`, add `split_1 = 0.03` (or set it in the Inspector). The first cascade now ends at 3.6 m. What happens to the edge 7 m from the camera?
- **T2.** In `08_soft_high.tres`, set `filter_quality = 5` (soft ultra). How much wider is the edge than at 4, and what does it cost?
- **T3.** Select `WorldEnvironment` in the Remote tree while the game runs and set **Ambient Light → Energy** to 0. Then restore it and set **Ambient Light → Source** to Disabled. What becomes of the climbing face's front and the gap in each case? What lit them?
- **T4.** On preset 10 (SSAO), set the environment's **SSAO → Radius** from 1 to 3 m in the Remote tree. Look at the gap's floor and at the foot of the climbing face.
- **T5.** On preset 12 (SDFGI), set **SDFGI → Min Cell Size** from 0.2 to 0.1 m; then restore it and switch **Use Occlusion** on. What changes on the shaded face, and what does each cost?
- **T6.** Select the `VoxelGI` node and set **Subdiv** to 64, then to 256, before the first F8 to preset 13, so that the bake uses it (the bake runs once per session). Compare the bake time (`Lighting.voxel_bake_milliseconds` in the Remote inspector), the face, the gap, and the shadow on the ground beside the face.

## 6. Exercises

- **E1 ★ A preset of your own.** Make a sixteenth preset in `game/data/lighting/` for this place: the look you want for the climb at a cost you accept. Add it to `Lighting.presets`, update the count in `test_18_light_presets.gd`, measure it with `tools/light_perf.sh`, and place it in the table of section 3.8. Write down which row it improves on and at what price.
- **E2 ★ See the cascades.** Add a key that toggles `get_viewport().debug_draw` between `Viewport.DEBUG_DRAW_DISABLED` and `Viewport.DEBUG_DRAW_PSSM_SPLITS` (the keyboard has few free keys: Lesson 19 binds F10, Lesson 22 F12, Lesson 29 F11 and keypad Enter, and Lesson 30 keypad +, so no function key is unbound; the other keypad keys, Pause, and modifier combinations read from the event, such as Shift+F8, remain). Walk around and check the cascade ends of section 3.1 by eye on presets 0, 3 and 5. Where does the first cascade end relative to the player?
- **E3 ★★ A bias harness.** Write a windowed scratch harness that classifies screen points as lit or shadowed by casting a physics ray toward the sun, and compares the classification with the rendered image: the fraction of lit points drawn dark (acne) and of shadowed points drawn bright (peter-panning), as in answer O3. Sweep bias and normal bias and find the smallest pair that shows neither on the gallery rocks and the climbing face. Then repeat on preset 2 (orthogonal): does the pair still work, and why not?
- **E4 ★★ A budget.** Choose a frame budget, for example the Lesson 17 preset + 2 ms at 3840 × 2160. Among combinations of the presets' settings (write them as new presets), find the one with the best quality numbers that fits. Define "best" first, in writing, from the probes, before measuring.
- **E5 ★★ Contact hardening.** With preset 9 (sun 0.5°), measure the edge width along the climbing face's shadow at distances 0.5 to 8 m from its corner (extend `EDGE_OFFSETS` in a copy of the harness). Plot width against distance and compare with the line d tan α of P6. Repeat on preset 0. Where do the two curves cross, and what sets the width of preset 0?
- **E6 ★ A first lightmap.** In a new scene (not a lesson scene): a `DirectionalLight3D`, a floor (`MeshInstance3D` with a `PlaneMesh` 10 × 10 m) and three boxes (`BoxMesh`). In each mesh resource enable **Add UV2** (`PrimitiveMesh.add_uv2`); the `MeshInstance3D`s keep **Global Illumination → Mode** at Static (the default). Set the light's **Bake Mode** to Static. Add a `LightmapGI` node, select it, and press **Bake Lightmaps** in the 3D editor's toolbar; save the `.lmbake` file it asks for under `game/data/lighting/`. Compare the boxes' shaded sides with the light's bake mode Dynamic (direct light at run time, indirect light baked) and with the bake **Quality** at Low and High. Note the bake times. (The button and the file dialog belong to the editor: `LightmapGI` has no `bake()` method in ClassDB, section 3.7.)
- **E7 ★★★ LightmapGI for the Lesson 18 scene.** The terrain and the rocks are generated at run time into internal children, and none of their meshes has a second UV set (decision 0018). Make the scene bakeable: generate UV2 (for example with `ArrayMesh.lightmap_unwrap()`, which exists in ClassDB; test whether it runs in your build), keep the meshes as `.tres` files under `game/data/` so that the editor's bake sees them, bake, and add a LightmapGI row to the table of section 3.8 with the same probes. Record what had to change, in a decision record.
- **E8 ★★★ Shadows from the formations.** The raymarched formations of Lesson 10 cast no shadow: `RaymarchVolume` turns shadow casting off on its proxy box (`raymarch_volume.gd`). Put them into the sun's shadow: for self-shadowing, march a second ray toward the sun inside the raymarch shader; for the shadows they cast on the terrain, let the proxy cast shadows and write the marched depth in the shadow pass. Measure the cost of each part with `tools/raymarch_perf.sh` in the Lesson 10 scene (SDFGI frees the formations in the Lesson 18 scene).

## 7. Reflect

- **R1.** Lesson 19 moves the sun. Which rows of the table survive a moving sun without new work, which must be recomputed every frame, and which are wrong until rebaked? What happens to acne (P3) and to cascade texel use when the sun is 5° above the horizon?
- **R2.** Lesson 20 bends normals in `fragment()`. The shadow lookup uses the geometric normal (`geo_normal` in the shader passage of section 3.1), not the bent one. What would happen to acne if it used the bent normal?
- **R3.** Lesson 26 adds thousands of plants. Which columns of the table grow with the number of shadow casters, and which do not? What does `MultiMeshInstance3D` change in the draw-call column?
- **R4.** The formations of Lesson 10 are distance fields already, and SDFGI builds a distance field of the meshes. Could the formations' fields feed SDFGI without meshes? What would the engine have to expose?
- **R5.** The gap probe is a number for "how enclosed is the place where the player is". Lesson 29 builds reverb zones. Is screen-space occlusion a useful proxy for acoustic enclosure, and what does a physics ray test give that SSAO cannot?

## 8. Answers

<details><summary>P1</summary>

(a) At view depth z the slice's cross-section is a rectangle with half-height z tan 32.5° = 0.6371 z and half-width (16/9) · 0.6371 z = 1.1326 z. Its corners lie at √(0.6371² + 1.1326²) z = 1.2995 z from the axis.

(b) Slice 0.05–12 m: the mean of the eight corners lies on the axis at z = 6.025 m. The far corners lie at √(5.975² + 15.593²) = 16.70 m from it, the near corners at 5.98 m: diameter 33.4 m. Slice 0.05–120 m: center at 60.03 m, far corners at √(59.98² + 155.94²) = 167.1 m: diameter 334 m.

(c) PSSM 4, first cascade: 33.4 m / 2048 = 1.63 cm per texel. Orthogonal: 334 m / 4096 = 8.16 cm, five times coarser. Cascade 24–60 m: center at 42 m, far corners at √(18² + 77.97²) = 80.0 m, diameter 160 m, 7.81 cm per texel.

(d) Near the camera PSSM 4 is sharper by the factor five. At 40 m the third cascade (7.81 cm) and the orthogonal map (8.16 cm) have about the same texel. Measured (table, section 3.8): 7 m from the camera, PSSM 4 draws an edge 5 cm wide (3.1 texels of 1.63 cm), orthogonal 20 cm (2.5 texels of 8.16 cm), PSSM 4 with atlas 2048 10 cm (3.1 texels of 3.26 cm). At 40 m, orthogonal 20 cm, PSSM 4 9 cm, PSSM 4 with atlas 2048 16 cm (about one texel of 15.6 cm). Where `blur_factor` is 1, the measured widths are 2.5 to 3.1 of the model's texels: the model orders the layouts and predicts their ratios. P2 explains why PSSM 4 at 40 m is narrower than three texels.

(e) With the shorter side, 2048: the first cascade is the slice of PSSM 4's first cascade, 1.63 cm per texel, about 5 cm of edge (3.1 texels). The second cascade, 12–120 m: center at 66 m, far corners at √(54² + 155.94²) = 165.0 m, diameter 330 m, 16.1 cm per texel; with `blur_factor` 0.1 the disc spans less than a texel, so the edge is about one texel, 16 cm. Measured: 3 cm at 7 m and 6 cm at 40 m. The prediction fails. With the longer side, 4096, the same model gives 2.5 cm and 8 cm, nearer to both. A script can show the layout: with `Viewport.debug_draw` set to `DEBUG_DRAW_DIRECTIONAL_SHADOW_ATLAS` the atlas is drawn on screen. The two halves are stacked, each 4096 texels wide and 2048 high, and a cascade's square region fills its half, so a texel is half as wide along the atlas's x axis as along its y axis. The width of an edge then depends on the edge's direction relative to the atlas axes; that dependence, and the 6 cm against the 8 cm of the finer prediction, remain open.
</details>

<details><summary>P2</summary>

(a) Cascade ends 12, 24, 60, 120 m: factors 1, 0.5, 0.2, 0.1.

(b) The radius in meters = factor × texel size × a constant number of texels = (12/s_k) × (c s_k) × const: the same in every cascade, the radius of cascade 0. In cascade 2 the disc then spans 0.2 × 3 ≈ 0.6 texels, and the texel itself (7.81 cm) sets the width: measured 9 cm at 40 m. The far edge stays as sharp as its texels allow; it does not get the blur that three texels would give.

(c) With `blend_splits` the factor is 1 in every cascade: the disc spans three texels of cascade 2, about 23 cm. Measured: 21 cm at 40 m, against 9 cm without blending. At 7 m both are 5 cm (cascade 0, factor 1). Blending costs 0.53 ms in the start view, and the shadow pass grows from 75 to 123 draws: to cross-fade, both cascades must hold the casters of the zone between them.
</details>

<details><summary>P3</summary>

(a) In the plane of incidence the surface's tangent t makes the angle θ_l with the map plane: t = −sin θ_l l + cos θ_l u, with u perpendicular to l. A step λ along t moves λ sin θ_l in depth and λ cos θ_l across the map. Per unit of map width the depth therefore changes by tan θ_l, and across one texel by w tan θ_l (per unit of surface width it would be sin θ_l: the patch is w / cos θ_l wide). Every point of the patch is compared with the depth of the patch's center. The half of the patch that lies farther from the sun than the center (by up to (w/2) tan θ_l) tests as behind the stored surface: shadowed by itself. The next texel starts again from its own center, so the shadowed halves repeat once per texel: dark stripes across lit surfaces, "acne".

(b) b ≥ (w/2) tan θ_l: 0 at 0°, 0.87 w at 60°, 5.7 w at 85°. With the filter, the disc reaches about 1.5 texels further, and the bound becomes about 2 w tan θ_l. For the ground 7 m from the camera (θ_l = 63°, the sun 27° high; w = 1.63 cm): 1.6 cm for the half texel, 6.4 cm with the disc. Godot's `shadow_bias` is not in meters: answer O3 measures 1.06 m per unit in the first cascade of the 65° camera, so the bias steps 0.02 and 0.05 are 2.1 and 5.3 cm. Measured acne on the open ground and the face (O3): 9–14 % of lit points at 2.1 cm, 0–0.3 % at 5.3 cm. Between the two estimates.

(c) A surface facing the sun has the same depth across the texel: nothing to correct, and the remaining move, of length proportional to sin θ_l, is 0. A move along l would bring the point nearer to the sun, which is what the depth bias does, with its peter-panning. A move perpendicular to l changes where the map is read, not the depth compared: the lookup slides by s = (normal bias) · sin θ_l toward the side where the stored surface lies farther from the sun, by s tan θ_l. The margin, (normal bias) · sin θ_l tan θ_l, is 0 facing the sun and grows toward grazing light, as the depth slope that causes acne does.

(d) A ground point at distance x behind the wall (along the shadow) lies in shadow when the ray toward the sun meets the wall. The stored depth is that of the wall's sun-facing side; the remaining distance along the ray from that side to the point is (x + thickness)/cos e. The biased point passes the test when this is less than b: the shadow begins at x₀ = b cos e − thickness = 0.89 b − thickness. A thin wall shows the gap b cos e. Measured (answer O3): a 0.3 m wall's shadow begins 0.66, 1.62 and 2.55 m behind it for bias 1, 2, 3 in the first cascade of the 65° camera, slope 0.95 m per unit and intercept −0.29 m: the formula with b in meters = 1.06 × bias. In the third cascade of the same camera the slope is 3.19 m per unit (b = 3.57 m × bias): the meters per unit depend on the cascade (answer O3).
</details>

<details><summary>P4</summary>

(a) p_θ = (cos θ cos φ, cos θ sin φ, −sin θ), p_φ = (−sin θ sin φ, sin θ cos φ, 0). g = [[p_θ·p_θ, p_θ·p_φ], [p_φ·p_θ, p_φ·p_φ]] = [[1, 0], [0, sin² θ]]. √det g = sin θ, so dω = sin θ dθ dφ: a circle of latitude near the pole is short, so equal steps in θ do not give equal areas. With μ = cos θ, dμ = −sin θ dθ, and |dω| = dμ dφ, the element in which Lesson 17's grid had equal cells.

(b) The solid angle of a cap of angular radius r is ∫₀^{2π} ∫₀^{r} sin θ dθ dφ = 2π (1 − cos r). For r = 0.25°: 2π (1 − cos 0.25°) = 5.98 × 10⁻⁵ sr. Over so small a cap f and cos θ_l change by a negligible amount, so ∫ f L_s cos θ_l dω = f cos θ_l L_s Ω = f E_s cos θ_l: the term `light()` computes (Lesson 17, P1). The shadow is a visibility factor V(x, l) inside L_i: L_i = 0 where something lies between x and the disc. The shadow map estimates V; `ATTENUATION` carries it into `light()`. A disc hidden in part gives a fraction of E_s: the penumbra (P6).

(c) ∫ (ρ/π) L cos θ dω = (ρ/π) L · 2π ∫₀¹ μ dμ = ρ L.

(d) ∫ cos θ dω over a region of the hemisphere is the area of the region projected onto the tangent plane (dω cos θ is the projected area element). The horizon plane cuts the hemisphere along a great semicircle tilted by t against the tangent plane; projected, the semicircle becomes half an ellipse with semi-axes 1 and cos t. The sky's part of the hemisphere projects onto half the unit disc plus that half ellipse: π/2 + (π/2) cos t; the ground's part onto the rest: (π/2)(1 − cos t). For t > 90° the half ellipse lies inside the sky's half disc and is removed from it; cos t < 0 gives that sign, so one formula covers both cases (at t = 180° the sky's part is empty). L_o = (ρ/π) [L₁ π (1 + cos t)/2 + L₂ π (1 − cos t)/2].

(e) 0.5000, 0.4414, 0.3000, 0.1586, 0.1000. Measured: section 3.7.
</details>

<details><summary>P5</summary>

Sky ambient replaces L_i by the sky material's radiance in every direction, with no occlusion and with the sky material's ground color as the lower hemisphere. SSAO keeps that term and multiplies it by a visibility estimated from the depth buffer around the pixel; occluders reflect nothing. SSIL takes light from nearby pixels of the last image as L_i from those directions and removes the sky light they block (section 3.3, step 5). SDFGI builds a distance field of the static meshes around the camera and traces it from probes, so L_i comes from the scene's actual surfaces, sky included where rays escape. VoxelGI does the same in a fixed box, from a voxelization baked once. LightmapGI solves the whole integral, with bounces, before the game runs, and stores the result over UV2.

Off screen: sky ambient (it never looks at the scene), SDFGI, VoxelGI, LightmapGI. SSAO and SSIL see only what the depth buffer and the last image hold. A moving sun: the shadow map and sky ambient (if the sky follows); SDFGI relights its probes over a few frames; VoxelGI keeps its voxelized geometry and relights it; LightmapGI is wrong until rebaked, except for lights whose bake mode is Dynamic, which add their direct light at run time.
</details>

<details><summary>P6</summary>

(a) From a receiving point at distance d, the disc has angular diameter α. The edge of full shadow and the edge of full light are the two rays from the occluding edge that graze opposite sides of the disc; they diverge by α, so at distance d they lie d tan α apart, measured perpendicular to the rays. Across the shadow, on the ground, the direction is horizontal and perpendicular to the sun's horizontal direction, hence perpendicular to the rays: no stretch.

(b) The ray from a ground point 4 m along the shadow meets the face's vertical edge at height 4 tan 27° = 2.04 m, after d = 4/cos 27° = 4.49 m. Width: 4.49 × tan 0.5° = 3.9 cm.

(c) The fraction of the disc still visible falls from 90 % to 10 % while the chord moves from x = −0.687 to +0.687 radii (solve (arccos x − x √(1 − x²))/π = 0.1): 1.37 radii, 0.687 of the diameter. Expected 10–90 % width: 0.687 × 3.9 = 2.7 cm. Measured with preset 9: 8 cm (preset 0: 5 cm). Godot's PCSS does not draw the geometric penumbra: it scales a sample disc by its estimate of the blocker distance, and the texel size and the sample disc add their own width (E5).
</details>

<details><summary>P7</summary>

(a) Measured in the start view: orthogonal 49 draws (105 596 triangles), PSSM 2 69 (177 432), PSSM 4 75 (251 504), PSSM 4 blended 123 (324 332).

(b) None. The main pass draws 56 calls and 97 237 triangles for every preset; shadows and GI change how pixels are shaded, not what is drawn.

(c) SSAO and SSIL compute per pixel. SDFGI and VoxelGI keep world-space data but also gather it per pixel into the ambient and reflection buffers that the scene shader reads (section 3.3, step 2). All four should grow with the pixel count. The test compares two runs of the harness, at 2560 × 1440 (an earlier run, not in the table) and 3840 × 2160, 2.25 times the pixels. The whole frame is no test, because preset 0, without any of these techniques, grows too: 4.88 to 9.53 ms in the start view, 1.95 times. Each technique's increment Δ over preset 0 separates its cost from the base frame: SSAO 0.61 to 1.97 ms (3.2 times), SSIL 2.81 to 7.44 ms (2.6 times), SDFGI 4.05 to 8.23 ms (2.0 times), VoxelGI 5.30 to 12.27 ms (2.3 times). All four increments grow by 2.0 to 3.2 times, near the ratio of the pixel counts. The four presets had tight spreads in both runs; preset 0 at 2560 × 1440 did not (95th percentile 7.73 ms against a median of 4.88 ms), so the smallest increment, SSAO's, is the least certain.

(d) Measured (face probe): SDFGI 48.3, SSIL 57.6, SSAO 59.0, sky ambient 59.6, VoxelGI 64.4. The sky term assumes a bright lower hemisphere and no occlusion, so it is the reference; SSAO lowers it by 0.6; SSIL removes more sky light than it adds, because the ground in front of the face lies in the face's own shadow and returns little; SDFGI computes what the face sees, much of it shadowed ground and the face's own knobs, and darkens it by 19 %; VoxelGI raises it by 8 %, consistent with cones that reach the sunlit sand beside the shadow (T6: coarser voxels raise it further).
</details>

<details><summary>O1</summary>

Near the face (about 7 m), the edge widths of the table: PSSM 2 and PSSM 4 40 m 3 cm, PSSM 4 5 cm, orthogonal 20 cm. Orthogonal draws a wide band with a fine grain: the sample disc is turned by a random angle per pixel (section 3.1), and over 8 cm texels the grain shows. In preset 5 the shadow fades out toward 40 m (from 0.8 × 40 = 32 m, `directional_shadow_fade_start`) and is absent beyond: from 40 m away the face casts no shadow (far-view probe: contrast 0). From 40 m: orthogonal 20 cm, blended 21 cm, PSSM 4 9 cm, PSSM 2 6 cm.
</details>

<details><summary>O2</summary>

Near the face: atlas 2048 doubles the width (10 cm against 5), hard 2 cm, soft high 7 cm, sun 0.5° 8 cm. The hard edge is crisp, with small steps where it crosses texel rows. Cost in the start view: atlas 2048 −0.45 ms, hard +0.08 ms (within the spread), soft high +1.11 ms, sun 0.5° +0.37 ms. The sun disc widens the edge from 5 to 8 cm 3–5 m from the face's corner, three times the geometric penumbra of P6; how the width changes along the shadow is E5.
</details>

<details><summary>O3</summary>

A scratch harness classified screen points (every 8th pixel of a 1920 × 1080 image, on surfaces with N·L > 0.1 whose four neighbors 4 cm away agree) as lit or in a cast shadow by a physics ray toward the sun, and compared each with the same pixel without sun shadow. "Acne": lit points drawn below 0.85 of the unshadowed value. "Light leak": shadowed points drawn above 0.92 of it. Views: "front", the face view of section 3.8 (the climbing face's front and the ground around it; 12 890 lit points, 2 004 shadowed); "back", the face's sunlit back and the ground beside it (16 633, 1 195); the boulder pile (21 229, 117); the gallery (15 267, 936).

| bias, normal bias | acne: front, back, pile, gallery | leak: front, back, pile, gallery |
|---|---|---|
| 0.1, 2 (preset 0) | 0.0, 0.0, 0.2, 0.9 % | 0.5, 1.4, 2.6, 2.1 % |
| 0, 0 | 60.1, 61.1, 56.0, 39.6 % | 0.5, 0.4, 1.7, 1.2 % |
| 0.02, 0 | 9.1, 14.0, 0.7, 9.7 % | 0.5, 0.8, 2.6, 1.6 % |
| 0.05, 0 | 0.0, 0.3, 0.3, 1.4 % | 0.5, 1.1, 3.4, 2.0 % |
| 0, 1 | 4.5, 3.1, 6.8, 2.0 % | 0.5, 0.8, 2.6, 1.8 % |
| 0, 2 | 0.0, 0.1, 0.4, 1.3 % | 0.5, 1.4, 2.6, 2.1 % |
| 1, 0 | 0.0, 0.0, 0.1, 0.1 % | 2.2, 4.8, 36.8, 15.7 % |
| 3, 0 | 0.0, 0.0, 0.0, 0.0 % | 19.0, 32.9, 100, 85.8 % |
| 0.1, 8 | 0.0, 0.1, 0.4, 0.3 % | 1.0, 5.8, 10.3, 4.8 % |

F9 once (0, 0): fine stripes cover every sunlit surface, the open ground, the back of the climbing face and the rocks; 40–61 % of lit points are drawn dark. F9 again (3, 0): the stripes are gone and the shadows detach: the climbing face's shadow begins well away from its foot, and the boulders' shadows vanish (100 % of the pile's shadowed points drawn lit). (0.1, 8): no acne, and the light leaks into the small shadows of the rocks (pile 10 %).

The gap at the foot was measured on a plain scene: flat ground, a wall 3 m tall and 0.3 m thick, the same sun, PSSM 4 at 120 m, normal bias 0, a 1920 × 1080 image, and a camera with the harness's vertical field of view of 65°. With the wall 7 m from the camera (first cascade), the shadow begins 0.005 m behind the wall for bias 0 to 0.3 (the 0.3 m thickness absorbs it), 0.66 m for bias 1, 1.62 m for 2, 2.55 m for 3. With the wall 40 m away (third cascade), it begins 0.01 m behind the wall for bias 0.1, and 0.39, 0.67, 1.34, 2.09, 2.94, 3.74, 4.50 m for bias 0.2, 0.3, 0.5, 0.75, 1, 1.25, 1.5. By P3 d the slope is (meters per unit) × cos 27°: 0.95 and 3.19, so the bias is 1.06 m per unit in the first cascade and 3.57 m per unit in the third. The default 0.1 is about 11 cm near the camera and 36 cm at 40 m.

Why is the bias larger in the third cascade? Three further runs change one thing each. With the camera's field of view narrowed to 12° and the wall at 40 m, the third cascade's slice (still 24–60 m) is narrower across the view, so its bounding sphere shrinks from 160 m to 44.2 m in diameter, and the bias falls to 1.28 m per unit (the shadow begins 0.06, 0.85, 2.00 m behind the wall for bias 0.3, 1, 2). With the wall at 7 m and `directional_shadow_pancake_size` (a `DirectionalLight3D` property, default 20 m) set to 40 m and then to 5 m, the bias becomes 1.47 and 0.77 m per unit. All five values fit b ≈ bias × (D + p) / 50, with D the diameter of the cascade's sphere in the model of P1 (33.4 m for the first cascade, 160 m for the third, 44.2 m for the third at 12°) and p the pancake size, both in meters: the formula gives 1.07, 3.60, 1.29, 1.47 and 0.77 m per unit, within 1 % of the measurements. The fit treats D + p as the depth range of the cascade's shadow camera; the engine computes the per-cascade bias in C++, which is not part of the shader text, so the formula is empirical. The bias in meters therefore depends on the split distances, the maximum distance, the pancake size and the camera's field of view. Measured in texels of each cascade (P1) it changes less: the default 0.1 is 6.5 texels of 1.63 cm in the first cascade and 4.6 texels of 7.81 cm in the third. Acne depends on the depth step per texel (P3), so one bias value that grows with the cascade serves every cascade.
</details>

<details><summary>O4</summary>

Face probe: sky ambient 59.6, SSAO 59.0, SSIL 57.6, SDFGI 48.3, VoxelGI 64.4, SDFGI + SSAO 47.8. In the SDFGI image the ground in front of the face, inside its shadow, darkens with the face; in the VoxelGI image the shadowed ground and the face turn warmer and brighter, the color of the sunlit sand around them. Two techniques disagree by a third of the face's value: on this surface the approximation decides the result.
</details>

<details><summary>O5</summary>

Gap probe (floor under the roof): no sun shadow 86.9 (the sun reaches under the roof when nothing casts a shadow), preset 0 62.8, SSAO 61.8, SSIL 59.9, SDFGI 41.3, VoxelGI 69.2. Sky ambient lights the floor under the roof as if the roof were absent; SSAO, with its default radius of 1 m, lowers it by 1.0 (T4 tries 3 m); SDFGI darkens it by 34 %, from 62.8 to 41.3. VoxelGI, which also works from world-space data, brightens it by 10 %: two world-space techniques, opposite answers (T5 and T6 vary their resolution).
</details>

<details><summary>O6</summary>

Start view: 75 shadow draws on preset 0, 0 on preset 1, 49 orthogonal, 69 PSSM 2, 123 blended, 100 for 40 m, 79 for the sun disc. Orthogonal < PSSM 2 < PSSM 4 < blended, as predicted. The 40 m preset draws more than the 120 m preset (100 against 75), and the sun disc adds 4. Which casters each cascade holds is decided by culling code inside the engine; the counter shows the result and not the reason. No preset changes the main pass: 59 draws in the running game at the start, 56 in the harness, which frees the three formations.
</details>

<details><summary>O7</summary>

A second run of 100 frames × 1 round gave start-view medians within 0.093 ms of the table's for all fifteen presets, and identical face-view probes. Differences smaller than about 0.1 ms between presets are therefore not differences.
</details>

The tweaks were measured with a copy of `light_perf.gd` in which each configuration is a preset plus the changed values, in the face and gap views (300 frames × 3 rounds, 3840 × 2160); frame times are medians in the face view.

<details><summary>T1</summary>

The edge 7 m from the camera now lies in the second cascade, 3.6–24 m. Model of P1: center 13.8 m, diameter 65.6 m, 3.2 cm per texel, twice the old texel; `blur_factor` 3.6/24 = 0.15. The disc shrinks more than the texel grows: measured 4 cm, against 5 cm before. Cost: 6.17 ms against 6.14 ms (within the spread); the shadow pass draws 13 calls instead of 14. Everything nearer than 3.6 m now has a cascade of its own: 0.05–3.6 m, a sphere of 10.0 m, 0.49 cm per texel by the same model.
</details>

<details><summary>T2</summary>

Soft ultra: 9 cm, against 7 cm for soft high and 5 cm for soft low. Cost, from the tweak run: 13.91 ms in the face view against 6.14 ms for preset 0 in the same run, +7.8 ms; in the gap view 17.22 against 7.19 ms. (Soft high was not part of the tweak run; in the run of section 3.8 it takes 6.78 ms in the face view, where preset 0 takes 6.26 ms.) More samples per pixel at 8.3 million pixels, for 2 cm of edge width. In the same tweak run VoxelGI at subdiv 128 takes 13.88 ms in the face view (5th–95th percentile 13.48–14.24 ms, against 13.63–14.18 ms for soft ultra): the two are the largest single-setting costs measured in the face view, and the measurement does not separate them.
</details>

<details><summary>T3</summary>

Measured in a 1920 × 1080 image (at this size the face reads 60.3 for preset 0 instead of 59.6). Energy 0: no change, face 60.3, gap 62.8. The class reference of `Environment` states that the energy acts only when `ambient_light_sky_contribution` is below 1, and with the sky as the source the contribution is 1. Source Disabled: face 21.1, gap 40.0; setting the sky contribution to 0, or the source to a black color, gives the same values. Without the sky's ambient light the face falls by 39 and the gap by 23 (screen values after AgX, not proportional to light). What remains is direct sunlight on the probed points it reaches (the no-sun-shadow reference reads 60.7 and 86.9, so some of them see the sun) and a few units of fog (density 0.004 per m over 6 to 7 m). Setting the background energy to 0, which also darkens the sky's specular reflections, gives the same 21.1 and 40.0: the reflections add nothing measurable to these two rough surfaces.
</details>

<details><summary>T4</summary>

Radius 3 m: face 59.0 → 57.8, gap 61.8 → 59.8, against 59.6 and 62.8 without SSAO. Cost: 8.24 against 8.21 ms (within the spread). A larger radius lets SSAO count occluders farther from each pixel (the roof is 0.9 m above the floor), at no measurable cost here.
</details>

<details><summary>T5</summary>

Cell 0.1 m: face 48.3 (unchanged), gap 41.3 → 43.2, cost 12.79 against 11.50 ms (+1.29). Occlusion on: face 48.4, gap 46.9, cost 12.32 ms (+0.82). Neither brings the face near the sky term (59.6) or VoxelGI (64.4): SDFGI's darker face is not an effect of its cell size. Both settings lighten the gap; the lesson does not separate why.
</details>

<details><summary>T6</summary>

| Subdiv | Cell (44 m / subdiv) | Bake | Face | Gap | Edge contrast | Face view |
|---|---|---|---|---|---|---|
| 64 | 0.69 m | 245 ms | 73.1 | 77.5 | 0.33 | 13.26 ms |
| 128 | 0.34 m | 336 ms | 64.4 | 69.2 | 0.38 | 13.88 ms |
| 256 | 0.17 m | 773 ms | 59.9 | 67.2 | 0.44 | 14.40 ms |

The finer the voxels, the darker the face and the shadowed ground (edge contrast 0.33 at 64, 0.44 at 256): with cells of 0.69 m, one cell holds sunlit and shadowed sand together, and the light of the one reaches the other. The bake time more than doubles from 128 to 256; the frame time grows by 0.5 ms per step. At 256 the face is near the sky term (59.6), at 64 it is 23 % brighter: VoxelGI's answer depends on its resolution more than SDFGI's (T5).
</details>
