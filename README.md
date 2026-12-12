# This is whence?

O Robot God, make me a Course of Obstacles, all Fun and Games, to walk, to crawl, to listen and see — 
Speak in your infernal Tongue if you must, and fell Trees in Forests invisible,
for learn I must so that I may yield something someone somewhere will play,
the Game of Geometry, differential yet chunk'd, which is to say, Music by yet another Name.

December 5, 2026 — most of a first pass of 33 "lessons" have been barfed by AI on a big man's dime.  One, I, will read and appraise them, then perhaps tuck them away and get to work, for real.

## Directory map

```
WalkingExp/
├── plan.md                 Goals and teaching mode (source of intent)
├── ROADMAP.md              Phases, lessons, milestones
├── CLAUDE.md               Instructions for AI assistants working in this repository
├── discreteDifferentialGeometry.pdf   Crane, DDG notes; chapters cited by lessons
│
├── game/                   The Godot project. Godot sees nothing outside this folder.
│   ├── project.godot       Engine settings, input map, main scene
│   ├── src/                GDScript code
│   ├── shaders/            .gdshader files
│   ├── scenes/             .tscn scene files (node trees); scenes/lessons/ holds one per lesson
│   ├── data/               .tres Resources: parameters and asset references read by code
│   ├── tests/              Headless test scripts run by tools/check.sh
│   ├── addons/             Editor plugin (Lesson 31); the game does not load it
│   └── assets/             Exported art and audio (written by tools in art-source/)
│
├── audio/supercollider/    .scd files. Runs as a separate process; talks to game/ over OSC.
├── art-source/             Working files: Procreate, Ableton Live, Blender. Exports go to game/assets/.
├── curriculum/             Lessons, one folder each
├── docs/
│   ├── architecture.md     Module map: what each part provides and which lesson introduced it
│   ├── decisions/          Architecture decision records 0001–0033, one per architectural choice
│   └── references.md       Books, papers, articles, mapped to lessons
└── tools/                  check.sh, render_check.sh, measurement and NRT tools; godot/ and sc/
                            hold their harnesses; list in tools/README.md
```

How the parts interrelate:

- `game/scenes/sandbox.tscn` (Lessons 00–01) contains a `Terrain` node and an instance of `scenes/player.tscn`. Each later lesson has its own scene in `game/scenes/lessons/`, built from the same parts; the newest one is the main scene (`run/main_scene` in `project.godot`).
- `Terrain` (`src/terrain/terrain.gd`) samples a `HeightField` (`src/terrain/height_field.gd`) whose values are stored in a `.tres` file that the scene assigns: `data/terrain/sandbox_height_field.tres` in `sandbox.tscn`, `data/terrain/steep_height_field.tres` in the Lesson 02 scene. It colors the result with `data/terrain/terrain_material.tres`, which wraps `shaders/terrain.gdshader`.
- `Player` (`src/player/player.gd`) walks on the terrain's collision shape and reads the input actions defined in `project.godot`.
- Lesson 02: the scene's root script `src/lessons/walking_on_a_surface.gd` extends `src/sandbox.gd`; `Player` shapes the stick with a `StickResponse` Resource (`src/input/stick_response.gd`, values in `data/input/walk_stick_response.tres`) when the scene assigns one; test geometry built from boxes derives from `BoxCourse` (`src/world/`). Module map per lesson: `docs/architecture.md`.
- Lesson 03: the scene's root script `src/lessons/painting_the_ground.gd` extends `src/sandbox.gd`. `Terrain` and a `RampTower` use `data/terrain/painted_terrain_material.tres`, which wraps `shaders/terrain_painted.gdshader` and samples the noise texture `data/terrain/ground_noise.tres`. The root script writes the material's `paint_view` and `show_contours` uniforms and the scene's `Environment` (tonemapper, fog).
- From Lesson 04 onward, `game/src/audio/` sends OSC to the patches in `audio/supercollider/` (decision 0003).
- Lesson 05: `Footsteps` (`FootstepReporter`, `src/audio/footstep_reporter.gd`) counts walked distance with a `GaitClock`, weights the surface under the feet with `SurfaceClassifier`, and sends each strike as a time-tagged `/foot/step` bundle to `audio/supercollider/05_footsteps.scd` (decision 0006).
- Lesson 06: `SpatialReporter` (`SpatialAudioReporter`, `src/audio/spatial_audio_reporter.gd`) turns the `SoundEmitter` children of `Emitters` into listener-relative azimuth, elevation and distance (`ListenerMath`) and sends `/emitter/kind`, `/emitter/pos` and `/wind` to `audio/supercollider/06_spatial_audio.scd`, which pans them (decision 0007).
- From Lesson 07 onward, `game/src/sdf/` holds signed distance functions as trees of Resources; boulders are `.tres` files in `game/data/rocks/`, drawn as plane cuts by `SdfSlice` nodes (decision 0008). Lesson 08 meshes them (`SdfMesher`, decision 0009); Lesson 09 adds field normals and curvature per vertex (`CurvatureMesher`, decision 0010). Lesson 10 draws them without a mesh by sphere tracing in a fragment shader whose `sdf_map()` is generated from the same `.tres` tree (`RaymarchVolume`, `SdfGlsl`, decision 0011).
- From Lesson 11 onward, `game/src/body/` holds the procedural body: a `Skeleton3D` built in code from `BodyProportions` (`game/data/body/`), drawn with capsules on `BoneAttachment3D` nodes, posed by a placeholder `WalkCycle` and following the Lesson 00 capsule (`BodyPlayer`, decision 0002 stage 2).
- Lesson 12: `FootRig` (a `BodyRig` subclass in `scenes/grounded_player.tscn`) places the feet with one ray per swinging foot and bends the legs with a hand-written two-bone IK solver (`TwoBoneIk`), or with Godot's `TwoBoneIK3D` for comparison; the pelvis height follows from the feet. Each plant emits `foot_planted`, and `PlantFootstepReporter` (a `FootstepReporter` subclass) sends `/foot/step` from it (decision 0002 stage 3, decision 0012).
- Lesson 13: `BalanceMonitor` (`src/body/balance_monitor.gd`, a node of the Lesson 13 scene that ticks before the player) reads the player's `FootRig`, computes the center of mass from the bone poses and the `SegmentMasses` table (`data/body/winter_segment_masses.tres`, `CenterOfMass`), builds the convex hull of the soles in contact (`SupportPolygon`), and sends the signed distance between them as `/body/balance` and `/body/balance/state` to `audio/supercollider/13_balance.scd`; `SwayPendulum` turns a push into a sway of the rig (decision 0013).
- Lesson 14: `StanceController` (`src/body/stance_controller.gd`, a node of the Lesson 14 scene placed after `BalanceMonitor` at the same priority, so that it ticks after the monitor and before the player) reads the two trigger actions, shapes them with a `TriggerResponse` (`src/input/trigger_response.gd`, values in `data/input/trigger_response.tres`), adds a forward lean from the player's shaped stick, smooths the shift and the crouch with `OnePoleFilter` or `CriticalSpring` (`src/input/`), and adds both to the rig's position after `BalanceMonitor` has reset it to rest plus sway; `FootRig` then bends the legs under the planted feet. `AxialStickResponse` (a `StickResponse` subclass, `data/input/walk_stick_axial.tres`) is the axial alternative to the radial walk response, swapped in by key 8 (decision 0014).
- Lesson 15: `ClimbFace` (`ClimbableRock`, a `CurvatureMesher` subclass in `src/climb/climbable_rock.gd`) meshes `data/rocks/climbing_face.tres` and finds holds from the field's curvature with `HoldFinder`. `Climb` (`ClimbController`, after `Player`) moves one limb at a time toward a hold chosen with the stick and a trigger, solves the pelvis from the reach balls of the holding limbs (`ReachSolver`), and bends the arms with `Fabrik` or `TwoBoneIk`. The player comes from `scenes/climbing_player.tscn` (`ClimbingPlayer`), and `BalanceMonitor` becomes a `ClimbBalanceMonitor` that counts held contacts (decision 0015).
- Lesson 16: the player comes from `scenes/crawling_player.tscn` (`CrawlingPlayer`, three collision shapes). `Stance` becomes a `PostureController` (a `StanceController` subclass: standing, crouched, crawling, scrambling). `Crawl` (`CrawlController`, `src/crawl/crawl_controller.gd`) moves hands, knees and feet in a static four-point gait. `BalanceMonitor` becomes a `CrawlBalanceMonitor` that builds the support polygon from the planted limbs while crawling or scrambling. `CrawlGap` (`src/world/crawl_gap.gd`, a `BoxCourse`) and `Slab` (a `RampTower` at 48°) are the test geometry (decision 0016).
- Lesson 17: `Shading` (`ShadingSwitch`, `src/render/shading_switch.gd`) switches the terrain, the boulders and the climbing face between Godot's built-in light and four custom `light()` models. `LitShader` builds lit copies of the unchanged Lesson 03 and Lesson 09 shaders at run time by appending `shaders/lighting/custom_light.gdshaderinc` (with `brdf.gdshaderinc`). `Brdf` (`src/render/brdf.gd`) is the CPU reference of the same formulas. `Gallery` (`ShadingGallery`) shows one column per mode, and F7 switches between `HUD/LightLabel` and the labels of Lessons 01–16 (decision 0017).
- Lesson 18: `Lighting` (`LightPresetSwitch`, `src/render/light_preset_switch.gd`) applies one of 15 `LightPreset` Resources from `data/lighting/` (shadow layout, filter, GI) to the `Sun`, the `WorldEnvironment` and the `VoxelGI` node. `tools/light_perf.sh` measures each preset (decision 0018).
- Lesson 19: `DayCycle` (`src/sky/day_cycle.gd`) advances a clock and computes the sun's position with `SolarPosition`. It puts the sun or the moon on the `Sun` light and writes the uniforms of `shaders/sky/atmosphere.gdshader` (single scattering; parameters in an `Atmosphere` Resource). `HollowFog` is a `FogVolume` with `shaders/sky/hollow_fog.gdshader` (decision 0019).
- Lesson 20: the boulders, the climbing face and the gallery rocks use `data/rocks/detail_rock_material.tres`. It wraps `shaders/detail/rock_detail.gdshader`: Lesson 09's color rules plus procedural normal detail by triplanar projection (`detail_noise.gdshaderinc`, `triplanar_normals.gdshaderinc`). `DetailSwitch` (`DetailNormalSwitch`) selects source, blend and view. `NormalDetail` and `TangentFrame` (`src/render/`) are CPU references, and `tools/bake_normal_map.py` bakes the same noise into a normal map (decision 0020).
- Lesson 21: `Halfedges` (`HalfedgeInspector`, `src/mesh/halfedge_inspector.gd`) builds a `HalfedgeMesh` (`src/mesh/halfedge_mesh.gd`, parallel integer arrays) from the welded triangles (`IndexedTriangles`, `MeshWeld`) of the Terrain, the boulders or the climbing face. It draws the star, closure and link of the vertex under the crosshair. Lessons 22–24 read `HalfedgeMesh` and do not change it (decision 0021).
- Lesson 22: `Curvature` (`CurvatureMap`, `src/mesh/curvature_map.gd`) takes the halfedge meshes of Lesson 21's inspector and computes K, H, k1 and k2 with `DiscreteCurvature` (angle defect, cotan weights, vertex areas). It colors the rocks through an overlay mesh with `Colormap`, by these values, by Lesson 09's implicit values, or by their difference (decision 0022).
- Lesson 23: `Weathered` (`WeatheredRock`, `src/mesh/weathered_rock.gd`) copies the boulder pile and rounds it by implicit mean curvature flow (`MeanCurvatureFlow`). `CotanLaplacian` assembles L and M from Lesson 22's weights and areas into a `SparseMatrix`, and `ConjugateGradient` solves each step on a `WorkerThreadPool` task. The copy has trimesh collision of the flowed triangles (decision 0023).
- Lesson 24: `SurfaceFlow` (`src/water/surface_flow.gd`) works on a worker thread. It samples Lesson 01's height field into a `HalfedgeMesh` (`HeightFieldMesh`) and traces water along −∇h on the terrain and the rocks (`StreamlineTracer`, `FlowAccumulation`, `CriticalPoints`). It designs a wind field from five arrows (`FieldDesign`), splits it with `HodgeDecomposition`, and writes the terrain's flow as a byte flow map (`FlowMap`) for Lesson 25 (decision 0024).
- Lesson 25: the Terrain uses `data/terrain/valley_height_field.tres` (`ValleyHeightField`, a `HeightField` subclass with a meandering valley). `Stream` (`StreamSurface`, `src/water/stream_surface.gd`) builds a level channel (`StreamChannel`) and its mesh along a Lesson 24 water path. It draws the water with `shaders/water/stream_water.gdshader` (two-phase flow mapping, `FlowPhases`) and carries foam by semi-Lagrangian steps (`FoamField`, `Advection`). `WaterAudio` (`WaterAudioReporter`) sends `/env/water` to `audio/supercollider/25_water.scd` (decision 0025).
- Lesson 26: `Plants` (`PlantField`, `src/plants/plant_field.gd`) places three `PlantLayer` Resources (`data/plants/grass_layer.tres`, `scrub_layer.tres`, `tree_layer.tres`) on Poisson-disk candidates (`PoissonDisk`). The terrain rules of `PlantWorld` decide: slope, curvature, wetness index, water distance and rock distance. Each layer's `PlantModel` (`LSystemPlant`, `ColonizedPlant`, `GrassClump`) builds its meshes through `PlantMesher`. `MultiMeshInstance3D` chunks draw them with `shaders/plants/plant.gdshader` (decision 0026).
- Lesson 27: `Wind` (`WindDriver`, `src/wind/wind_driver.gd`) evaluates one `WindField` (`data/wind/valley_wind.tres`: eight travelling waves on Lesson 24's designed wind). It sends the field as global shader parameters, which `shaders/wind/wind_field.gdshaderinc` reads in `plant_wind.gdshader`. `Plants` becomes a `SwayingPlantField` with one `StemResponse` per layer. `SpatialReporter` becomes a `FieldWindReporter` (`/wind` from the field), and `WindAudio` (`WindAudioReporter`) sends `/env/wind` to `audio/supercollider/27_wind.scd` (decision 0027).
- Lesson 28: `Score` (`ScoreMapper`, `src/music/score_mapper.gd`, ticking after `BalanceMonitor`) reads the player, `Climb`, `Stance`, `BalanceMonitor`, `DayCycle`, `Wind` and `Stream`. It filters them with `data/music/score_mapping.tres` (`ScoreMapping`, `HysteresisLevels`) and sends `/music/controls` and `/music/traversal` to `audio/supercollider/28_score.scd`. The patch sends time-tagged `/music/beat` and `/music/bar` back to UDP port 9000. There `MusicIn` (`OscReceiver`, `OscDecoder`) receives them and `Beat` (`BeatFollower`) drives `HUD/BeatPulse` (decision 0028).
- Lesson 29: four `ReverbZone` boxes (`src/mix/reverb_zone.gd`) cover the open field, the crawl gap, the hollow and the climbing face. `ZoneAudio` (`ZoneReporter`) sends their shares at the player as `/env/zone`. `audio/supercollider/29_mix.scd` routes the synths of Lessons 05, 06, 25, 27 and 28 through strips, a voice-keyed duck, convolution reverbs and a limiter. `Voice` (`VoiceLine`) plays the sampled line through SuperCollider (`/mix/voice`) while `/mix/ready` arrives. Otherwise it plays through Godot's buses (`data/audio/mix_bus_layout.tres`, `MixBusLayout`) (decision 0029).
- Lesson 30: `Assets` (`AssetRegistry`, `src/assets/asset_registry.gd`) loads the names of `data/assets/asset_manifest.tres` (`AssetManifest`) and polls their files (`FileWatcher`). It reloads changed Resources in place with `CACHE_MODE_REPLACE` and applies overrides from `user://asset_overrides/` through `AssetBinding`s (terrain material, voice stream, water ripple normal). `Voice` becomes a `SwappableVoiceLine` (decision 0030).
- Lesson 31: the editor plugin `game/addons/walkingexp_tools/` adds handles for SDF rocks and the terrain, Inspector controls and an "Assets" dock. It is enabled in `project.godot`, and the game does not load it. The math sits in plain classes under `src/authoring/` (`HandleMath`, `RockHandles`, `TerrainHandles`, `HeightFieldPreview`, `SdfSummary`, `AssetDockModel`). `Cairn` (`data/rocks/cairn.tres`) is the rock the handles are tried on (decision 0031).
- Lesson 32: `Cairn/Talk` (`DialogueTrigger`) starts `data/dialogue/cairn_conversation.tres` (a `DialogueGraph` of `DialogueLine`, `DialogueChoice` and `DialogueCondition` Resources) in `Dialogue` (`DialogueRunner`). The runner signals `DialogueBox` (`scenes/ui/dialogue_box.tscn`, in `DialogueLayer`) and `DialogueSound`. `DialogueSound` plays a line's `VoiceSample` through Lesson 29's `Voice`; for a line without one it makes blips as the text appears, sent as `/dialogue/blip` to `audio/supercollider/32_dialogue.scd` while `/mix/ready` arrives and played on Godot's `Voice` bus otherwise. `MovementHold` holds the stick during choices (decision 0032).
- Lesson 33, the last lesson: `scenes/lessons/33_minimal_ui.tscn` is the integrated world of the course (every lesson's nodes, built by addition from the Lesson 32 scene) with one `Theme` (`data/ui/walkingexp_theme.tres`, written by `tools/ui_theme.sh`), a pause menu, and a settings screen for the analog response curves, the look and the audio levels, saved in `user://settings.cfg` (decision 0033).

## Running

Requires Godot 4.6.2 (`/Applications/Godot.app`).

1. Open Godot, choose **Import**, select `game/project.godot`.
2. Press **Cmd+B** (Run Project; F5 on Windows and Linux) to run the main scene (the newest lesson's scene), or open a lesson's scene and press **Cmd+R** (Run Current Scene; F6 on Windows and Linux). Lessons 00–01 use `scenes/sandbox.tscn`; later lessons use `scenes/lessons/NN_slug.tscn`.

Regression check (every lesson scene and test, headless), from the repository root:

```bash
tools/check.sh
```

Windowed check with screenshots, for visual changes:

```bash
tools/render_check.sh
```

## Controls

| Action | Keyboard / mouse | Gamepad |
|---|---|---|
| Move | W A S D | Left stick (analog) |
| Look | Mouse, arrow keys | Right stick |
| Cycle terrain view (lit / normals / slope) | Tab | Select / Back |
| Cycle normal method | N | Y (north button) |
| Release mouse | Esc (click to recapture) | — |
| Pause menu (Lesson 33 scene, where Esc and Back no longer release the mouse or cycle the terrain view) | Esc | Back / Select; in the menu B goes back |
| Cycle physics tick rate 30 / 60 / 144 Hz (Lesson 02 scene) | T | D-pad up |
| Switch blend rule exponential / linear (Lesson 02 scene) | B | D-pad down |
| Cycle paint view (Lesson 03 scene and scenes built on it) | V | D-pad left |
| Toggle contour lines (Lesson 03 scene and scenes built on it) | C | D-pad right |
| Cycle tonemapper (Lesson 03 scene and scenes built on it) | M | Left shoulder |
| Toggle fog (Lesson 03 scene and scenes built on it) | F | Right shoulder |
| Cycle OSC state rate off / 10 / 30 / 60 Hz (Lesson 04 scene and scenes built on it) | O | X (west) |

The keys of the Lesson 05–33 scenes are listed in `docs/architecture.md`, section "Input actions".


