# Lesson 31. Editor plugins

Lesson scene: `game/scenes/lessons/31_editor_plugins.tscn`. Open it and press **Cmd+R** (Run Current Scene; F6 on Windows and Linux). **Cmd+B** (Run Project; F5 on Windows and Linux) runs the newest lesson's scene instead (`run/main_scene`). The scenes of Lessons 00–30 are unchanged.

This lesson works in the editor more than in the running game. Most observations happen with the scene open in the editor's 3D view, the plugin switched on (it is on in the repository: Project → Project Settings → Plugins lists "WalkingExp tools" as enabled), and `Cairn` selected.

## 1. Orientation

Rocks are trees of SDF Resources (Lesson 07, decision 0008); the terrain is a `HeightField` Resource (Lesson 01). Until now both were edited as numbers: a radius typed into the Inspector, a mound height typed into a `.tres` file. This lesson makes them editable by hand in the 3D view, with handles that a mouse drags, and adds two panels that report on what is being edited. It asks five questions:

1. Which code runs in the editor, and what does the editor do with scripts that are not written for it? (`@tool`, `Engine.is_editor_hint()`, placeholder instances; P1)
2. A mouse position names a ray, not a point. How does a drag become a radius, a center, a mound height? (closest points, ray–plane intersection, frames; P2–P4)
3. How is a drag undone, and what is one undo step? (`EditorUndoRedoManager`, histories, live writes against a preview; P5, P6)
4. What does an edit cost, and which edits reach which objects? (re-meshing, shared leaves, 32-bit rays and 64-bit properties; P6–P8)
5. What can the editor report about files that the game cannot? (`EditorFileSystem` signals, saves, reimports; P9, P10)

The method: an `EditorPlugin`, `game/addons/walkingexp_tools/walkingexp_tools.gd`, registers four parts. A rock gizmo puts handles on the primitives of every `SdfMesher`'s shape: centers, radii, half extents. A terrain gizmo puts handles on the `HeightField` of every `Terrain`: mound height and radius, and on Lesson 25's `ValleyHeightField` the valley's center and half width. An Inspector plugin shows a top view and statistics above a `HeightField`, the tree's counts above an `SdfShape`, and a timed re-mesh button above an `SdfMesher`. A dock lists Lesson 30's asset names with their kind, override, bindings, and the last write or reimport. Every edit is one undoable action. The geometry lives in plain classes under `game/src/authoring/`, which the tests call without the editor; the editor scripts hold widgets, callbacks and undo actions.

The scene is the Lesson 30 scene plus `Cairn`, a stack of five primitives on the stream's south bank, 6 m west of the player's start, built to be edited: three ellipsoids, a sphere, a leaning box.

Goal served (`plan.md`): "a robust editing interface that separates code and assets and lets me swap out assets as I create them."

Files:

| File | Role |
|---|---|
| `game/addons/walkingexp_tools/plugin.cfg` | Names the plugin and its script. The editor loads plugins listed in the project setting `editor_plugins/enabled`. |
| `game/addons/walkingexp_tools/walkingexp_tools.gd` | `EditorPlugin`: creates and removes the four parts; prints a report line for `tools/editor_check.sh`. |
| `game/addons/walkingexp_tools/rock_gizmo_plugin.gd` | `EditorNode3DGizmoPlugin` for `SdfMesher` nodes: outlines, handles, a preview during the drag, one undo action at mouse-up. |
| `game/addons/walkingexp_tools/terrain_gizmo_plugin.gd` | `EditorNode3DGizmoPlugin` for `Terrain` nodes: guide lines, handles, live writes, one undo action per drag. |
| `game/addons/walkingexp_tools/resource_inspector_plugin.gd` | `EditorInspectorPlugin`: field preview, SDF summary, "Re-mesh now". |
| `game/addons/walkingexp_tools/asset_dock.gd` | The "Assets" dock: a table of manifest names, refreshed by `EditorFileSystem` signals and a timer; "Scan now". |
| `game/src/authoring/handle_math.gd` | `HandleMath` (static): nearest point of a line to a ray, ray–plane intersection, rays in a frame, 1 mm snapping. |
| `game/src/authoring/rock_handles.gd` | `RockHandles` (static): the leaves of an SDF tree with their frames, the handles of each primitive kind, the value a ray asks for. |
| `game/src/authoring/terrain_handles.gd` | `TerrainHandles` (static): the same for a height field; `mound_height_for()`. |
| `game/src/authoring/height_field_preview.gd`, `sdf_summary.gd`, `asset_dock_model.gd` | What the Inspector and the dock show, computed without the editor. |
| `game/data/rocks/cairn.tres` | The cairn's SDF tree. |
| `game/src/lessons/editor_plugins.gd` | Scene root. Extends Lesson 30's root; adds no key. |
| `game/scenes/lessons/31_editor_plugins.tscn` | The Lesson 30 scene plus `Cairn`, listed in `Plants.rocks`. |
| `game/project.godot` | `run/main_scene`; `editor_plugins/enabled`. |
| `tools/editor_check.sh` | Opens a copy of the project in the headless editor and checks that the plugin loads. `tools/check.sh` calls it. |
| `game/tests/test_31_handle_math.gd`, `test_31_editor_tools.gd`, `test_31_editor_scene.gd` | Tests (section 3.9). |
| `docs/decisions/0031-editor-plugins.md` | Why two layers, preview against live writes, the node as undo context, snapping. |

Controls: none in the running game; every key of the Lesson 30 scene still works. In the editor: select a node in the Scene dock or the 3D view, drag a handle with the left mouse button, cancel a drag with the editor's cancel gesture (not checked for this lesson; the checklist in section 3.9 asks you to find it), undo with Cmd+Z (Ctrl+Z on Linux and Windows), redo with Shift+Cmd+Z.

Reading:

- Godot documentation, manual pages "Running code in the editor", "Making plugins", "3D gizmo plugins", "Inspector plugins".
- Godot documentation, class reference `EditorPlugin`, `EditorNode3DGizmoPlugin`, `EditorNode3DGizmo`, `EditorInspectorPlugin`, `EditorUndoRedoManager`, `EditorInterface`, `EditorFileSystem`, `Camera3D` (`project_ray_origin()`, `project_ray_normal()`, `unproject_position()`).
- Christer Ericson, *Real-Time Collision Detection*, chapter 5 "Basic Primitive Tests" (closest points of two lines, a ray against a plane), for P2 and P3.

Full entries: `docs/references.md`, section "Software architecture". This lesson has no surface geometry; there is no DDG reading.

No earlier exercise is solved here. No earlier script changed: the classes the editor must call (`HeightField`, `ValleyHeightField`, `Terrain`, the SDF Resources, `SdfMesher`, `CurvatureMesher`) were written as `@tool` scripts in their own lessons. Among earlier tests, `test_30_registry_scene.gd` alone changed: it hands its `run/main_scene` check to `test_31_editor_scene.gd`, and Lesson 30's section 3.11 says so.

Earlier questions that point here: Lesson 30 R1 (which parts belong in the editor) and Lesson 30 section 3.9 (a plugin can call `EditorFileSystem.scan()`). Lesson 30's exercise E6, an in-game asset browser, stays open; the dock of this lesson lives in the editor and does not solve it. Reread Lesson 07 section 3 (the SDF tree), Lesson 01 P6 (the mound's σ) and Lesson 25's `valley_weight()` before section 3.

## 2. Predict

Work these on paper before reading the code. Values used below: the valley field `data/terrain/valley_height_field.tres` (mound height 12 m, σ = mound_radius 22 m, valley center z = −42 m, half width 12 m); the cairn as listed in `game/data/README.md`. Timings were measured in the headless editor on a copy of the project, where the SDF mesher runs on the CPU (headless runs have no `RenderingDevice`); a windowed editor with a GPU meshes faster.

- **P1. Code in the editor.** For a script attached to a node of the edited scene, or to a Resource the scene loads, the editor runs the script's code only if the script begins with `@tool`; for any other such script it keeps a placeholder that holds the exported values and runs nothing. (a) Open the scene in the editor. Which of these appear in the 3D view: the terrain, the cairn, the boulder pile, the water surface, the plants? Use `grep -l '^@tool' game/src -r`. (b) Code in the plugin calls `terrain.field.height(p)`, `cairn.shape.bounds()`, `assets.bindings[0].node_from(assets)` (an `AssetBinding` saved in the scene), and `AssetBinding.new(&"x", path).node_from(assets)`. Which calls return a value, and what happens in the others? (c) The cairn's mesh is generated in the editor. Why must it go into an internal child (`add_child(node, false, Node.INTERNAL_MODE_FRONT)`, Lesson 01) and not an ordinary child?
- **P2. A line and a ray.** A radius handle moves along a line A + s û (û a unit vector: the axis of the radius). The mouse gives a ray B + t v. (a) Write the squared distance between a point of the line and a point of the ray, set its derivatives in s and t to zero, and solve for s. With a = û·û = 1, b = û·v, c = v·v, d = û·(A − B), e = v·(A − B), show s = (b e − c d)/(a c − b²). (b) When is the denominator zero, and what does the hand do in that case? (c) Line: the x axis. Ray: from (3, 5, 2) along (0, −1, 0). Find s and the distance between the line and the ray. (d) The radius belongs to a leaf inside an `SdfTransform` of scale 0.5. The line is given in the leaf's frame; the ray's origin and direction are carried into that frame with the inverse transform, and the carried direction has length 2. A drag of 0.1 m in the world along the axis changes s by how much, and is that what the radius should change by? Replace v by k v in (a): does s change if the carried direction is normalized first?
- **P3. A ray and a plane.** A center handle moves in a plane through its current position. (a) Derive t for the point B + t v on the plane n · (X − P) = 0. (b) Which normal n keeps the handle under the cursor: the world's up, the leaf's z axis, or the camera's view direction? What goes wrong with the horizontal plane when the camera looks along the horizon? (c) When is t negative, and what should the gizmo do then?
- **P4. The mound height handle.** The handle sits at the peak (0, h(0, 0), 0) and moves up and down. In Lesson 01's field h(0, 0) = mound_height + (terms that vanish at the origin). In Lesson 25's field h = (1 − w) b + w f, with b Lesson 01's height, f the valley floor and w = (1 − d²)³ for |d| < 1, d = (z − c(x))/half width. (a) Show that ∂h(0, 0)/∂mound_height = 1 − w(0). (b) In the project's valley (center −42 m) what is w(0)? (c) Move the valley's center to z = 6 m. What are w(0) and 1 − w(0)? The handle is dragged up 1 m: by how much must mound_height change? (d) Why is one Newton step m' = m + (y − h(0))/(1 − w(0)) exact here?
- **P5. One undo step.** A drag has a mouse-down, about 60 motion events per second, and a mouse-up. (a) If each motion event created an undo action, how many Cmd+Z presses would undo a two-second drag? (b) Read the virtual methods `_get_handle_value()`, `_set_handle()`, `_commit_handle(…, restore, cancel)` in the class reference of `EditorNode3DGizmoPlugin`. Where does the value to restore come from? (c) A click on a handle without motion, and a cancelled drag: should either create an undo step? (d) The rock gizmo edits a leaf inside `cairn.tres`, a Resource saved in its own file, not the node. `EditorUndoRedoManager` keeps a history per edited scene and a global history. Which one receives an action that touches only that Resource?
- **P6. Live writes or a preview.** Writing a leaf's property emits `changed` up the tree; the `SdfMesher` re-meshes once per frame in which it changed. Measured: cairn re-mesh 600–608 ms, boulder pile 1894–1953 ms; `Terrain.rebuild()` of the valley 48 ms. (a) If every mouse motion wrote the property, what frame rate would the editor show while a cairn handle moves? While a terrain handle moves? (b) Which policy fits each: write on every motion and show the result, or draw a preview and write once at mouse-up? (c) With live writes, what must happen on cancel, and why does the action at mouse-up then use `commit_action(false)`?
- **P7. Handles and shared leaves.** The rock gizmo gives an ellipsoid or a box four handles (center and one size per axis), a sphere two, a capsule three (end a, end b, radius), a torus three (center, major, minor). (a) How many handles does the cairn have? (b) The boulder pile is a union of three `SdfTransform`s over `tor_boulder.tres` (three ellipsoids), `split_boulder.tres` (two ellipsoids and a box) and `tor_boulder.tres` again. How many primitive instances, how many distinct leaf objects, how many handles? (c) A handle of one tor boulder's ellipsoid is dragged in the pile. What else changes in the pile, and in the Lesson 31 scene (`StreamStones` uses `tor_boulder.tres` three times)?
- **P8. 32-bit rays, 64-bit properties.** `Vector3` holds 32-bit floats; `float` properties hold 64 bits. (a) The spacing of 32-bit floats between 8 and 16 is 2⁻²⁰. How large is that in meters? (b) A drag aimed at a mound height of 14 m ends with a value computed from 32-bit ray points. What digits do you expect in the saved `.tres`? (c) Propose a rule that keeps saved files readable without losing precision a hand can produce.
- **P9. What the editor tells a dock.** Ctrl+S (Cmd+S) on the scene after a terrain drag writes `valley_height_field.tres`. (a) Which `EditorPlugin` signals fire: `scene_saved`, `resource_saved` for the `.tres`, both? (b) Which `EditorFileSystem` signal follows? (c) `assets/audio/samples/vo_murmur_01.wav` has a newer modification time than its import result in `.godot/imported/`. Is it waiting for an import? What does the editor compare before it reimports? Look at the `.md5` file next to the import result.
- **P10. The Inspector.** (a) The Inspector asks `_can_handle(object)` for the selected node and for every Resource it opens inside it. Selecting `Terrain` and opening its `Field`: how many objects are asked, and which of them does this lesson's plugin take? (b) The preview samples the field on a 96 × 96 grid over 128 m: how many calls of `height()` and of `normal()`? `HeightFieldPreview.stats()` adds one `height()` and one `gradient()` per sample. Estimate the cost from P6's `Terrain.rebuild()` time (48 ms for the valley's 129 × 129 = 16 641 vertices), or measure it in O2.

## 3. Read

### 3.1 The plugin and its switch: `plugin.cfg`, `walkingexp_tools.gd`

`plugin.cfg` names the plugin and its script. The editor loads every plugin whose `plugin.cfg` is listed in the project setting `editor_plugins/enabled`; the Plugins tab of Project Settings writes that list. The repository's `project.godot` has the line, written through `ProjectSettings` by a script (not by hand), so the plugin is on when the project opens.

`walkingexp_tools.gd` extends `EditorPlugin`. `_enter_tree()` creates the two gizmo plugins (`add_node_3d_gizmo_plugin()`), the Inspector plugin (`add_inspector_plugin()`) and the dock (`add_control_to_dock(DOCK_SLOT_RIGHT_UL, dock)`, a tab beside the Inspector), hands the gizmos the editor's `EditorUndoRedoManager` (`get_undo_redo()`), and connects `scene_changed` and `scene_saved` to the dock. `_exit_tree()` removes all of them in reverse order. The editor calls `_exit_tree()` when the plugin is switched off and before it reloads the plugin's scripts; a part left registered would refer to a script that no longer exists.

The four parts are preloaded by path and have no `class_name`. A `class_name` enters the global class list of every run, the exported game included, and these scripts extend classes that exist only in the editor. The game never refers to `addons/`; `test_31_editor_tools.gd` checks every file under `src/` and `scenes/`.

`_report()` runs only when the editor was started with `-- --walkingexp-editor-check`. It waits for the edited scene, counts the nodes each gizmo accepts, refreshes the dock, and prints one line beginning `walkingexp_tools:`. `tools/editor_check.sh` reads that line (section 3.9).

### 3.2 Code that runs in the editor: `@tool`, `Engine.is_editor_hint()`, placeholders

A script that begins with `@tool` runs in the editor: its `_ready()`, its setters, its methods. A script without it, attached to a node of the edited scene or to a saved Resource, becomes a placeholder: the editor keeps its exported values, answers `is` checks with the script's class, and runs none of its code. The probe of this lesson called `node_from()` on an `AssetBinding` saved in the scene and got "Attempt to call a method on a placeholder instance. Check if the script is in tool mode." The same class created with `AssetBinding.new()` from the plugin's code was a real instance, and its method ran.

The placeholder rule concerns scripts attached to objects that the editor loads with a scene or a Resource. Code that a tool script calls is not loaded that way: a static function of a class without `@tool`, or an object that tool code creates with `new()`, runs as written. That is why the classes under `src/authoring/` have no `@tool` and still run in the editor: the gizmos call `RockHandles.handles()`, and the dock's rows in the report of `tools/editor_check.sh` come from `AssetDockModel.rows()`.

`Engine.is_editor_hint()` is true in the editor. Earlier lessons use it to skip work that belongs to the game: `Terrain` and `SdfMesher` build no collision in the editor (`terrain.gd`, `_ready()`; `sdf_mesher.gd`, `_ready()`). This lesson's `asset_dock.gd` uses it in `_ready()` as well: the dock connects to `EditorFileSystem` only when it is true, so that a test can create the dock without the editor.

Which earlier classes the plugin needs, and why nothing earlier changed:

| Class | `@tool` since | What the plugin calls |
|---|---|---|
| `HeightField`, `ValleyHeightField` | Lessons 01, 25 | `height()`, `normal()`, `gradient()`, `axis_z()`, `valley_weight()`, the setters |
| `Terrain` | Lesson 01 | `size_meters`, rebuild on the field's `changed` |
| `SdfShape` and every leaf and operator | Lesson 07 | the exported properties, `bounds()`, `lipschitz_bound()`, `changed` |
| `SdfMesher`, `CurvatureMesher` | Lessons 08, 09 | `rebuild()`, `vertex_count()`, `triangle_count()`, timings |
| `AssetManifest` | Lesson 30 | `names()`, `path_of()`, `resource_of()` |
| `AssetRegistry`, `AssetBinding` | not `@tool` | exported values only: `manifest`, `override_folder`, `bindings`, `asset`, `target` |

The additive rule of this repository (`CLAUDE.md`) says a lesson adds files and leaves the code an earlier lesson explains. Had a class needed editor behavior it lacked, the choice would have been a `@tool` subclass or an editor-only node, and if an earlier script had to change, its lesson's text would change with it. None was needed. Where an earlier class is not `@tool`, the plugin reads exported values and computes the rest itself: `AssetDockModel.binding_targets()` resolves each binding's NodePath instead of calling `node_from()`.

Two further rules from earlier lessons hold in the editor. Generated geometry lives in internal children without an owner, which the editor never writes into the `.tscn` (`terrain.gd`, `_ready()`; P1(c)). And nothing that runs in `_ready()` of a non-tool node exists in the editor: `StreamSurface.water_material`, a copy made in `_ready()`, is absent, which is why the dock marks Lesson 30's third binding "no value here".

Read the Q/A comment in `walkingexp_tools.gd` on `_exit_tree()` and the header of `asset_dock.gd`.

### 3.3 From a mouse position to a parameter: `handle_math.gd`

The editor calls `_set_handle(gizmo, id, secondary, camera, screen_pos)` on every mouse motion during a drag. `camera.project_ray_origin(screen_pos)` and `project_ray_normal(screen_pos)` give the ray of points under the cursor, in world coordinates. Every handle of this lesson constrains the drag to a line or a plane:

- `closest_on_line(ray_origin, ray_direction, line_origin, line_direction)` returns s, the position of the line's point nearest to the ray (P2). It returns NAN when the two are parallel; the tolerance is relative to c = v · v, because the direction may be unnormalized. It ignores the sign of t: the nearest point of the infinite line is what the hand means even when it lies behind the near plane.
- `ray_plane(ray_origin, ray_direction, plane_point, plane_normal)` returns the crossing (P3), or a NAN vector when the ray runs parallel to the plane or meets it behind its origin.
- `ray_in_frame(to_frame, origin, direction)` carries the ray into another frame. The origin is a point (the whole transform applies); the direction is a difference of points (the basis alone applies). s from `closest_on_line()` then counts the frame's units along the line, because the line (its origin and unit direction) and the ray are written in the same frame. The length of the carried direction does not enter: s is unchanged when v is replaced by k v (P2(d)), so the direction need not be normalized.
- `snap(v)` rounds a float, or each component of a `Vector3`, to `SNAP` = 0.001 m (P8).

Read the derivation in the Q/A comment of `closest_on_line()` against your answer to P2.

### 3.4 Rock handles: `rock_handles.gd`, `rock_gizmo_plugin.gd`

`RockHandles.collect(root)` walks the tree depth first. A leaf (sphere, ellipsoid, box, capsule, torus) is recorded with its frame: the transform from the leaf's own coordinates to the root's. Only `SdfTransform` changes the frame; its forward transform is rebuilt from the exported values with the same expression as `SdfTransform._update_transform()`, `Transform3D(Basis.from_euler(rotation · π/180).scaled(scale), translation)`, and the child's frame is `frame * forward`. Every other operator keeps its children's coordinates. A Resource reached twice appears twice, with two frames and one object. `SdfRepeat` contributes its first copy only.

`handles(root)` lists, for each leaf, the handles of `specs_of()` in a fixed order (P7). The editor identifies a handle by its index in this list from mouse-down to mouse-up, so the same tree must give the same list twice; the test checks that. For each handle, `handle_point()` gives its position in the leaf's frame, `size_line()` the line a size handle moves on (from the center along the ellipsoid's rotated axis, or the box's unrotated axis), and `value_from_ray()` the new property value: a center moves in the plane through it perpendicular to the view direction; a size is the distance s along its line, as a magnitude, at least `MIN_SIZE` (0.02), snapped.

`rock_gizmo_plugin.gd` connects this to the editor. `_has_gizmo()` accepts `SdfMesher` and its subclasses (`CurvatureMesher`, `ClimbableRock`). `_redraw()` draws each primitive's outline (three ellipses for an ellipsoid or sphere, twelve edges for a box) and its handles, each transformed by the leaf's frame; the node's own transform places them in the world. `drag_value()` carries the camera ray into the leaf's frame with `(node.global_transform * primitive.frame).affine_inverse()`.

The policy (P6): during the drag `_set_handle()` stores the value as pending and redraws. `_redraw()` draws a copy of the leaf with the pending value, in the preview color, at every instance of the same leaf object, since a shared leaf changes everywhere at mouse-up. `_commit_handle()` creates one action and the leaf's setter emits `changed`, so the mesher re-meshes once. The terrain gizmo (section 3.5) writes on every motion instead. The two policies differ in what the hand sees during the drag (an outline against the surface), in what a cancel must undo (nothing against the restored value), and in how the action is registered (`commit_action()` executes the "do" operations; `commit_action(false)` records them without executing, because the value is already in place). Tweak T2 makes the rock gizmo write live.

`accepts()` and `drag_value()` are static. Outside the editor `EditorNode3DGizmoPlugin` cannot be instantiated ("Class 'EditorNode3DGizmoPlugin' can only be instantiated by editor", measured), so the tests call the static functions on the loaded script with their own `Camera3D`.

### 3.5 Terrain handles: `terrain_handles.gd`, `terrain_gizmo_plugin.gd`

The `Terrain` draws the vertex (x, h(x, z), z) at local (x, ·, z), so the field's frame is the node's frame. `TerrainHandles.ids_of(field)` gives two handles for a `HeightField` and four for a `ValleyHeightField`. Mound height: on the vertical line through the peak; the new height of the ground at the origin y is turned into a mound height by `mound_height_for(field, y)`, one exact Newton step with slope `mound_coefficient()` = 1 − w(0) (P4). Mound radius: in the horizontal plane through its handle at (σ, h(σ, 0), 0); the radius is the horizontal distance from the y axis, clamped to the export range 1–200. Valley center and half width: on a line along +z through the axis at x = 0; the half width keeps 1 m so that its handle never lands on the center handle (0 would switch the valley off).

`guide_lines()` draws the ring of radius σ where the mound's slope is steepest (Lesson 01 P6), a tick at the peak, and for a valley its axis and both rims across the terrain, 0.15 m above the ground.

`terrain_gizmo_plugin.gd` writes live: `_set_handle()` calls `field.set(property, value)`; the field emits `changed` and `Terrain` rebuilds once, deferred (Lesson 01's `_queue_rebuild()`). On cancel `_commit_handle()` writes the value from mouse-down back. Otherwise it records an action whose "do" is the current value and whose "undo" is the value from mouse-down, with `commit_action(false)`. A value equal to the one from mouse-down records nothing.

### 3.6 Undo: `EditorUndoRedoManager`

`create_action(name, merge_mode, custom_context)` opens an action; `add_do_property(object, property, value)`, `add_undo_property()`, `add_do_method()` and `add_undo_method()` fill it; `commit_action(execute)` closes it. The manager keeps one history per open scene and a global history (`GLOBAL_HISTORY`, id 0). It chooses the history from the first object the action touches (class reference): a node sends it to its scene's history, a Resource stored inside a scene's file to that scene's, and an object that belongs to no scene, such as a Resource saved in its own `.tres`, to the global history; `custom_context` overrides the choice. `get_object_history_id()` reports the choice: measured, 0 for a leaf of `cairn.tres` and for `valley_height_field.tres`, the scene's id for the `Cairn` node. Both gizmos pass the edited node as `custom_context`, so their actions land in the scene's history (measured: the scene's history grew by one, the global by none). The edit then belongs to the scene where it was made: it is listed with that scene and closed with it. A global action is not tied to any scene and can be undone while another scene is open.

An action belongs to one history. Without `custom_context` the first object fixes it, and each later operation on an object of another history prints `UndoRedo history mismatch: expected <the action's history>, got <the object's history>` (T3). With `custom_context` the history comes from the context before any operation is added (class reference), and the later objects are not checked against it: the gizmos' actions touch a leaf (global history) and the node (scene history) and print no error (measured).

Both gizmos also add `update_gizmos` on the node to the "do" and "undo" lists, so the handles move back with an undo. A click without motion and a cancelled drag record nothing (P5(c)).

Godot's History dock (a tab beside the Inspector) lists both histories. Read the Q/A comments in `_commit_handle()` of both gizmos and the header of `terrain_gizmo_plugin.gd`.

### 3.7 The Inspector: `resource_inspector_plugin.gd`, `height_field_preview.gd`, `sdf_summary.gd`

The Inspector asks every registered `EditorInspectorPlugin` `_can_handle(object)` for each object it shows: the selected node, and each Resource opened inside it. For every plugin that answers true it calls `_parse_begin(object)`, where `add_custom_control()` puts a `Control` above the object's properties. `_can_handle()` returns `handles(object)`, a static function, for the reason given in 3.4. It accepts `HeightField` (and `ValleyHeightField`), `SdfShape` (every leaf and operator) and `SdfMesher`; a `Terrain` node is not taken, but its `Field` sub-inspector is.

- `HeightField`: `FieldPreview`, a 96 × 96 top view and a label of two lines: the statistics, then the orientation and the time in milliseconds. `HeightFieldPreview.render()` samples the field over the terrain's 128 m and mixes height (dark low, light high) with a hillshade, the Lambert term n · l (Lesson 17) for a light from the north-west. Orientation follows the editor's Top view: +x right, +z down. The control connects to the field's `changed` and redraws once per frame of changes; it disconnects in `_exit_tree()`, because the Inspector frees its controls on every selection change while the field lives on.
- `SdfShape`: `SdfSummary.text()`, three or four lines: node counts by class, primitive instances, distinct leaves and shared leaves, the Lipschitz bound and the bounds, the external files inside the tree.
- `SdfMesher`: the mesh's size, the last build's step times, and "Re-mesh now", which times `rebuild()`.

### 3.8 The dock: `asset_dock.gd`, `asset_dock_model.gd`

The dock finds its names in the first `AssetRegistry` of the edited scene: its manifest, override folder and bindings. A scene without one shows "no AssetRegistry in the edited scene" and no rows. A fallback would need the manifest's path in the dock's code, and code in this project holds no asset paths (decision 0004). `AssetDockModel.rows()` builds one row per name: kind (text, imported, sub-resource, empty), the override file in effect, a state ("override", "awaiting import", "no file"), the last event, the binding targets; then one row per stray file in the override folder.

Refreshes come from `EditorFileSystem.filesystem_changed` and `resources_reimported`, from the plugin's `scene_changed` and `scene_saved`, and from a one-second timer. Each refresh clears the table and builds it again. The file, the override and each binding are child rows, visible when a row is opened. `refresh_rows()` notes the opened rows and the selected row before it clears the table and restores both afterwards; without that step the timer would fold an opened row within a second. `test_31_editor_tools.gd` checks this on the dock without the editor.

Two measured facts shaped the events:

- Ctrl+S on a scene writes the external Resources the scene's edits changed, and the editor emits `scene_saved` for the scene and no `resource_saved` for those files. `record_writes()` compares each manifest file's modification time with the last one seen and records "written".
- A source rewritten with the same bytes has a newer modification time than its import result, and the editor does not reimport it: before importing, it compares the source's MD5 with `source_md5` in the `.md5` file next to the import result. `awaiting_import()` makes the same comparison. `vo_murmur_01.wav` was in that state when this lesson was written: a time comparison reported "awaiting import" for it, the MD5 comparison does not.

"Scan now" calls `EditorFileSystem.scan()`; "Scan every second" calls it on the timer. That makes the editor reimport a changed PNG while the game has focus, the step Lesson 30's "awaiting import" waits for (Lesson 30 R1). The dock cannot see the running game: the game's registry is another process. A row shows what the game will pick up at its next poll.

### 3.9 The scene, the tests, the tools, and what only a hand can check

`src/lessons/editor_plugins.gd` extends Lesson 30's root and adds nothing. The scene is the Lesson 30 scene with the root renamed `EditorPluginsLesson`, its script replaced, `Cairn` inserted before `Stream`, and `NodePath("../Cairn")` appended to `Plants.rocks`. The cairn stands 3 m from the valley's axis on ground 0.41 m high with a slope of 19° (the banks farther out reach 36–48°).

`test_31_handle_math.gd`: `HandleMath` on cases worked by hand; rock round trips (parameter → handle point → camera ray → parameter) for every primitive kind inside a rotated, scaled `SdfTransform` under a moved node, 128 handles, every round trip landing on the expected millimeter (largest difference 8.4 × 10⁻⁸ after both values are snapped to 1 mm, the float32 storage of grid values); rays along a size line or parallel to a drag plane give null; handle counts of the cairn, the pile and the climbing face; `mound_height_for()` without a ray on the field with the valley through the origin (32 targets, largest error 3.6 × 10⁻¹⁵ m); terrain round trips on three fields, 80 drags, compared after both values are snapped to 1 mm; clamping. `test_31_editor_tools.gd`: `plugin.cfg` and the project setting; the five addon scripts load as `@tool` scripts with the expected base classes and no `class_name`; nothing under `src/` or `scenes/` refers to `addons/`; `handles()` accepts and rejects the listed types; the gizmos' `accepts()`; `drag_value()` through a real `Camera3D`; the preview's orientation and the valley's statistics; `SdfSummary`; `AssetDockModel` on the Lesson 30 manifest, on a rewritten file and on a fake import in `user://`; the dock without the editor (no scene, no rows; the Lesson 31 scene's seven names; an opened row and a selected detail row survive a refresh). `test_31_editor_scene.gd`: `Cairn`'s wiring, eight rocks in `Plants`, no plant within its layer's clearance of the cairn's surface (nearest 0.26 m), the input map of Lessons 15–30. (It checked `run/main_scene` until Lesson 32 moved that check to `test_32_dialogue_scene.gd`.)

`tools/editor_check.sh` copies `game/` to a temporary folder, deletes the copy's saved editor layout (otherwise the editor reopens the scenes that were open when the developer last closed it), runs `godot --headless --editor --path <copy> --quit-after 300 res://scenes/lessons/31_editor_plugins.tscn -- --walkingexp-editor-check`, and fails on a script error, a parse error, an `ERROR:` line, a `Failed to load script` line, a missing report line, or a nonzero exit code. The plugin reports at editor frame 42–55; one run takes 12–18 s. A deliberate syntax error in `asset_dock.gd` made it fail with the parse errors of the preload chain. `tools/check.sh` calls it after the scenes and tests.

What the tests and the headless check cannot see: drawing, picking, the feel of a drag, the editor's shortcuts, the dock's layout. Check these by hand after any change to the plugin:

- [ ] Project Settings → Plugins lists "WalkingExp tools", enabled. Switching it off removes the dock and the handles; switching it on brings them back, with no error in the Output panel.
- [ ] Selecting `Cairn` shows orange outlines of five primitives and 18 handles; selecting `Rocks/Boulders` shows 36; `Terrain` shows the σ ring, the peak tick, the valley's axis and rims, and four handles.
- [ ] Hovering a handle and dragging it shows the handle's name (for example "SdfEllipsoid radii.x"); a cyan outline follows the mouse; the mesh changes once at release.
- [ ] Find the editor's gesture that cancels a handle drag (try a right click, then Escape, while the left button is held) and record it in `notes.md`. On a cancel the rock's outline returns to its old place and the rock is unchanged, the terrain returns to its value from mouse-down, and the History dock gains no entry. A click on a handle without motion adds no entry.
- [ ] Cmd+Z in the 3D view undoes the last drag; Shift+Cmd+Z redoes it; the handles follow.
- [ ] Dragging the terrain's mound height moves the ground during the drag.
- [ ] The Inspector shows the field preview above `Terrain` → Field, the summary above `Cairn` → Shape, "Re-mesh now" above `Cairn`.
- [ ] The "Assets" tab beside the Inspector lists seven names. A row opened to show its file, override and bindings stays open, and a selected row stays selected, for several seconds (the timer refreshes every second). After a terrain drag and Cmd+S, `terrain_field` reads "written".
- [ ] Editing a plugin script and saving it: the editor reloads `@tool` scripts on save; for changes to `_enter_tree()` switch the plugin off and on.

## 4. Run and observe

Open `scenes/lessons/31_editor_plugins.tscn` in the editor. Every observation that changes a file can be undone; before closing, revert with Cmd+Z or discard the changes (Scene → Reload Saved Scene), or restore the files with your version control.

- **O1. The switch.** Open Project → Project Settings → Plugins and switch "WalkingExp tools" off, then on. Watch the right dock and the 3D view. Open `game/project.godot` in a text editor and find the `[editor_plugins]` section.
- **O2. Rock handles.** Select `Cairn`. Count the handles and compare with P7(a). Drag the base ellipsoid's x radius outward by about 0.2 m. Watch the outline during the drag and the mesh after release. Select `Rocks/Boulders` and count again (P7(b)).
- **O3. Re-mesh costs.** With `Cairn` selected, press "Re-mesh now" in the Inspector three times and read the times. Do the same for `Rocks/Boulders`. Compare with P6, where the times came from the CPU mesher, and decide whether a live policy would work for rocks on your machine.
- **O4. Undo.** After O2, press Cmd+Z with the mouse over the 3D view. Open the History dock and read the entry. Then drag a handle of one tor boulder in `Rocks/Boulders` (P7(c)) and watch the pile and `StreamStones`. Undo.
- **O5. Terrain handles.** Select `Terrain`. Drag the mound height handle up about 2 m and watch the ground during the drag. Release, press Cmd+S, and read the line `mound_height = …` in `game/data/terrain/valley_height_field.tres` in a text editor (P8). Undo and save again.
- **O6. Saving and the dock.** Open the "Assets" tab. Repeat O5's drag and Cmd+S, and read the row `terrain_field`. Then drag a cairn handle and save: which file is written, and why does the dock show nothing for it?
- **O7. A reimport from the editor.** Run the game (Cmd+R) and click into its window so that the editor loses focus. In a terminal, rewrite the ripple normal with the command of Lesson 30's O6 (three times the height) and watch the game's `AssetLabel` and the water for ten seconds. Restore the original texture, click the editor, tick "Scan every second" in the dock, click the game again, and repeat the write. Restore the texture and untick the box.
- **O8. In the game.** Press Cmd+R. Walk 6 m west from the start and look at the cairn. Where do the plants stop around it? Compare an edit made in O2 (saved) with the cairn in the game.

## 5. Tweak

Plugin scripts reload when saved; if a change does not take effect, switch the plugin off and on (O1). Restore each change after the observation.

- **T1. A coarser snap.** In `handle_math.gd`, set `SNAP` to 0.05. Drag a cairn radius a few centimeters at a time. What does the outline do? Which handles feel worse, and why does the terrain's mound height still look continuous?
- **T2. Live rock writes.** In `rock_gizmo_plugin.gd`, `_set_handle()`, replace the line that stores `_pending[...]` with `handle.primitive.shape.set(RockHandles.property_of(handle.primitive.shape, handle.kind), value)` (keep the `update_gizmos()` call). Drag a cairn radius, then a boulder pile radius. Predict the frame rate from O3 first. What does cancel do now, and what does Cmd+Z undo? Read `_commit_handle()` before you answer. Then put the `_pending[...]` line back above the new line, so that both run, and drag again: what does mouse-up record now, what does it cost, and which two changes in `_commit_handle()` would make it match the terrain gizmo?
- **T3. No context.** In `_commit_handle()` of the rock gizmo, remove the third argument (`node`) of `create_action()`. Drag a cairn handle and read the Output panel and the History dock. Press Cmd+Z in the 3D view. Explain with section 3.6: which history does the action belong to, which object makes the editor print an error, and why does `custom_context` prevent that error?
- **T4. A finer preview.** In `resource_inspector_plugin.gd`, `FieldPreview._refresh()`, pass 192 pixels to `HeightFieldPreview.render()` and `stats()`. Predict the cost from O2's label (P10(b)), then select `Terrain` → Field and read it.
- **T5. A valley switched off by hand.** In `terrain_handles.gd`, set `HALF_WIDTH_RANGE` to `Vector2(0.0, 64.0)`. Drag the half-width handle onto the axis. What happens to the valley and to the two handles? Read `valley_weight()` (Lesson 25).

## 6. Exercises

- **E1 ★ Meander handles.** Add handles for the valley's `meander_amplitude` and `meander_phase` to `TerrainHandles`: the amplitude at a crest of the axis, moving across the valley; the phase moving along it. Derive the mapping from the handle's position to each value, and extend `test_31_handle_math.gd` with round trips.
- **E2 ★ Snapping by key.** Hold Shift during a drag to snap sizes to 0.05 m and centers to a 0.1 m grid in the leaf's frame. Which object tells a gizmo plugin that a key is held, and where in the call order must the check go?
- **E3 ★★ Moving a sub-tree.** `SdfTransform` has no handles. Add a translation handle (a center in the parent's frame) and a scale handle, both drawn at the transform's origin. What frame does each handle live in, and how does `collect()` have to change to give you the parent's frame of a transform node?
- **E4 ★★ A slice in the Inspector.** Above an `SdfShape`, draw a 128 × 128 image of the field's values on a plane through the shape's center (Lesson 07's slice colors), with a slider for the plane's height. Measure its cost on the boulder pile and decide whether it must run on a thread.
- **E5 ★★ Placing rocks with the mouse.** Implement `_handles_3d()` and `_forward_3d_gui_input()` in the `EditorPlugin`: with a `Terrain` selected and a key held, a click adds an `SdfMesher` with a chosen `.tres` at the point where the mouse ray meets the terrain (Lesson 01's height field, solved along the ray). Record the new node with `add_do_method(parent, &"add_child", node)`, `add_do_reference(node)`, its owner set to the edited scene root, and the matching undo. Why does the node need an owner, and what does `add_do_reference()` keep alive?
- **E6 ★★ A warning for shared leaves.** Before a drag on a leaf that more than one primitive instance uses (`SdfSummary.describe()`'s `shared`), show the number of instances in the handle's name, and offer an Inspector button that makes the leaf local to the rock (`duplicate()` written into its parent). Make the button undoable.
- **E7 ★★★ A height brush.** Write a `HeightField` subclass that adds a detail `Image` (a height offset per texel over the terrain's square) and a brush in the editor that raises or lowers it under the mouse, one undo action per stroke. Store the image as an external `.res`. Measure the rebuild per stroke and decide how to rebuild only the touched region.
- **E8 ★★★ An editor test harness.** The tests of this lesson cover the math and the parts that run without the editor. Write a scratch harness (outside the repository) that starts the headless editor on a copy of `game/`, enables a probe plugin, opens the scene, and drags a handle through `_set_handle()` and `_commit_handle()` with a `Camera3D` of its own; check the history count, the leaf's value, the value after an undo, and the saved file. Which checks are stable from run to run, and which depend on timing?

## 7. Reflect

- **R1.** The rock gizmo previews and the terrain gizmo writes live. Where is the boundary in cost per edit below which live writes are better, and which other lesson's data (the plant field, the flow, the stream) would fall on which side?
- **R2.** Lesson 32 builds dialogue boxes from dialogue Resources. What would an Inspector plugin or a dock for dialogue Resources show, and which parts of this lesson (two layers, static entry points for tests, undo context) carry over?
- **R3.** Lesson 33 adds a settings screen for analog response curves (Lesson 02's `StickResponse`, Lesson 14's `TriggerResponse`). An Inspector plugin could draw a curve with handles in the editor; a settings screen draws one in the game. Who uses each, and which code could they share?
- **R4.** The editor and the game are separate processes. Lesson 30's registry learns of an edit by polling the file after a save. How could the editor tell the running game about an edit at once, without a save, and what would the game have to trust?
- **R5.** A shared leaf changes every rock that uses it. When is that what an author wants, and how would you make the choice visible before the drag instead of after?

## 8. Answers

<details><summary>P1</summary>

(a) The terrain, the cairn and the boulder pile appear: `Terrain`, `SdfMesher` and `CurvatureMesher` are `@tool`, and their `_ready()` builds the mesh in the editor. The water and the plants do not: `StreamSurface`, `PlantField` and `SurfaceFlow` are not `@tool`, and they compute their meshes at run time. The probe of this lesson found the gizmo on four rock nodes (`Rocks/Boulders`, `ClimbFace`, `StreamStones`, `Cairn`) and one terrain.

(b) `terrain.field.height(p)` and `cairn.shape.bounds()` return values: `HeightField` and the SDF Resources are `@tool`. `assets.bindings[0].node_from(assets)` fails with "Attempt to call a method on a placeholder instance. Check if the script is in tool mode." (`AssetBinding` is not `@tool`, and the object was loaded with the scene). `AssetBinding.new(…).node_from(assets)` returned the `Terrain` node: an object the plugin creates is a real instance.

(c) The editor writes the nodes whose owner is the scene root. A child with an owner would be written into the `.tscn` on every save, mesh and all, and loaded again next to the one `_ready()` builds. An ordinary child without an owner is not saved either: in a headless harness `PackedScene.pack()` kept an owned child and dropped an ownerless one. The internal mode adds a second protection. Methods such as `get_children()` skip internal children unless asked to include them (class reference of `Node.add_child()`; measured: `get_children()` listed the two ordinary children, `get_children(true)` the internal one as well). The Scene dock does not show them, and code that walks the children, for example to set owners, never reaches them, so the generated mesh is not saved or edited by accident. The owner decides the saving: an internal child given an owner was packed in the same harness. Lesson 01's comment that internal children are never saved holds because `terrain.gd` gives its generated children no owner.
</details>

<details><summary>P2</summary>

(a) |P(s) − Q(t)|² with P(s) = A + s u, Q(t) = B + t v, w = A − B. The derivatives vanish where u · (w + s u − t v) = 0 and v · (w + s u − t v) = 0, which is a s − b t = −d and b s − c t = −e. Cramer's rule gives s = (b e − c d)/(a c − b²).

(b) a c − b² = |u|²|v|² − (u · v)² = |u × v|², zero when the ray runs parallel to the line. The two camera kinds differ. With an orthographic camera every ray has the view direction; a line along it projects to a single point, and no position on the screen defines a value. With a perspective camera (the editor's default) the line projects to a half-line that ends at its vanishing point. Only the ray through that point is parallel to the line, and s grows without bound as the cursor approaches it. `closest_on_line()` returns NAN in the parallel case and the gizmo keeps the last value; close to it a small mouse motion moves the value far.

(c) A = 0, u = (1, 0, 0), B = (3, 5, 2), v = (0, −1, 0): w = (−3, −5, −2), b = 0, c = 1, d = −3, e = 5, s = (0 − (−3))/1 = 3. The nearest points are (3, 0, 0) and (3, 0, 2); the distance is 2. `test_31_handle_math.gd` checks this case.

(d) The inverse of a scale of 0.5 multiplies lengths by 2: 0.1 m in the world is 0.2 leaf units, and s changes by 0.2. That is the radius change in the leaf's units, which the leaf stores; the world radius changes by 0.1 m, as the hand dragged. Normalizing changes nothing. With v replaced by k v, b becomes k b, c becomes k² c, e becomes k e, and a and d stay; the numerator b e − c d and the denominator a c − b² both gain the factor k², and s is unchanged. The leaf units come from the frame in which the line and the ray are written, not from the length of the direction. `test_31_handle_math.gd` compares s for the carried direction and for its normalized copy; they agree to within 10⁻⁵, the rounding of 32-bit vectors.
</details>

<details><summary>P3</summary>

(a) n · (B + t v − P) = 0, so t = n · (P − B)/(n · v).

(b) The view direction. The crossing B + t v lies on the cursor's ray for every plane, so any plane keeps the point under the cursor while the crossing exists; the planes differ in conditioning. With n along the view direction and v a unit ray direction, n · v is the cosine of the angle between the ray and the view axis. For every ray in the frustum that angle is at most half the diagonal field of view, so n · v stays well away from 0 and a small screen motion moves the point a bounded distance. A horizontal plane seen along the horizon has n · v equal to the sine of the ray's elevation, near 0 for rays close to the horizon: a small mouse motion moves the point far, and at n · v = 0 there is no point at all.

(c) When the plane lies behind the ray's origin. `ray_plane()` returns a NAN vector and the gizmo keeps the last value.
</details>

<details><summary>P4</summary>

(a) At the origin the ripple term R sin(0) cos(0) and the tilt term vanish, so b(0) = m. h = (1 − w) b + w f, and w and f do not depend on m: ∂h/∂m = (1 − w(0)) · ∂b/∂m = 1 − w(0).

(b) The axis at x = 0 is at c(0) = −42 + 5 sin(0) = −42 m. d = 42/12 = 3.5, |d| ≥ 1, w(0) = 0, and the slope is 1.

(c) d = (0 − 6)/12 = −0.5, w(0) = (1 − 0.25)³ = 0.421875, 1 − w(0) = 0.578125 (`test_31_handle_math.gd` prints 0.5781). One meter up asks for 1/0.578125 = 1.730 m more mound height.

(d) h(0) is linear in m with the slope found in (a), so the tangent line is the function itself, and the step lands on the root. `test_31_handle_math.gd` checks the step without a ray: for 32 target mound heights on the field with the valley through the origin, `mound_height_for()` of the target's peak height returned the target to within 3.6 × 10⁻¹⁵ m, 64-bit rounding. A drag adds the error of the 32-bit camera ray: in a scratch harness, 50 mound-height drags on the same field, unsnapped, came within 7.5 × 10⁻⁵ m of their targets. The terrain round trips of the test compare values after snapping both to 1 mm (P8); they show only that this error stays below half a millimeter.
</details>

<details><summary>P5</summary>

(a) About 120, one per motion event.

(b) The editor calls `_get_handle_value()` at mouse-down and passes that value back as `restore` to `_commit_handle()`.

(c) Neither. A click without motion calls `_commit_handle()` with no `_set_handle()` in between; a cancel passes `cancel = true`. The probe's history count grew by one for a drag and by none for a cancel or a click.

(d) The global history: `get_object_history_id()` returned 0 for a leaf of `cairn.tres` and for `valley_height_field.tres`. With the node as `custom_context` the action went to the scene's history.
</details>

<details><summary>P6</summary>

(a) Cairn: one frame per re-mesh, about 1.6 frames per second in the headless measurement; the boulder pile about 0.5. Terrain: about 20 frames per second; the probe's terrain drag frames took 47–51 ms.

(b) Rocks: preview and write once. Terrain: live.

(c) The value has already been written, so cancel must write the value from mouse-down back. The action's "do" value is already in place; `commit_action()` would execute it again and rebuild the terrain once more for nothing. `commit_action(false)` records it.
</details>

<details><summary>P7</summary>

(a) Three ellipsoids × 4 + sphere 2 + box 4 = 18.

(b) Nine instances (3 + 3 + 3) of six leaf objects (the tor boulder's three ellipsoids are reached twice); handles: tor 3 × 4, split 2 × 4 + 4, tor 3 × 4, giving 36. `SdfSummary` reports "9 primitive instances, 6 distinct leaves, 3 shared by several instances".

(c) In the pile: the same ellipsoid in the pile's other tor boulder (one object, two instances); the gizmo draws the preview on both. In the Lesson 31 scene every node whose tree contains `tor_boulder.tres` changes at mouse-up: `Rocks/Boulders` (both tors), `StreamStones` (three tors), `Formations/PileNear` and `Formations/PileFar` (`RaymarchVolume`s on `boulder_pile.tres`), `Formations/TorField` (a `RaymarchVolume` on `distant_tors.tres`) and, in `Gallery` (`gallery_rock.tres`), the rock of the first column only. The meshers and the raymarch volumes are `@tool` and connect to the shape's `changed`: the meshers re-mesh and the raymarch volumes rebuild. `ShadingGallery` (Lesson 17) meshes its rock once, with a `CurvatureMesher` in column 0 (built-in); columns 1–4 are `MeshInstance3D`s that hold the mesh of the gallery's last `rebuild()`, and the gallery does not connect to `rock_shape.changed`. After the drag, column 0 shows the edited rock and columns 1–4 the old one, until the gallery rebuilds (a change to one of its exported properties) or the scene is reloaded. The commit costs the sum of these rebuilds; the sum was not measured.
</details>

<details><summary>P8</summary>

(a) 2⁻²⁰ m = 9.5 × 10⁻⁷ m, about a micrometer.

(b) Digits at the micrometer: before snapping, the probe's saved file read `mound_height = 14.000000909654464`, and a cairn radius aimed at 1.05 came out 1.049998.

(c) Round to a step far below what a hand places and far above the error: 1 mm (`HandleMath.SNAP`). After snapping the probe saved `mound_height = 14.0` and the radius read 1.05.
</details>

<details><summary>P9</summary>

(a) `scene_saved` alone. The probe connected both signals; `resource_saved` did not fire for `cairn.tres` or `valley_height_field.tres`, though both files were written.

(b) `filesystem_changed` comes when the editor next scans its files (on focus, at a `scan()`, or after its own saves); it was not timed after a save here. The dock does not wait for it: `scene_saved` triggers a refresh, and `record_writes()` compares times.

(c) No. Its MD5 equals `source_md5` in `.godot/imported/vo_murmur_01.wav-….md5`; the file was rewritten with the same bytes. The editor compares the MD5 and does not reimport.
</details>

<details><summary>P10</summary>

(a) Two: the `Terrain` node (rejected) and its `HeightField` (taken, with the preview above its properties).

(b) 9216 `height()` and 9216 `normal()` calls for the image; 9216 more `height()` and 9216 `gradient()` for the statistics. Estimate: P6's 48 ms over 16 641 vertices is about 2.9 µs per vertex, mesh assembly included, so each pass over 9216 samples takes about 27 ms. Measured: render 24.6 ms and statistics 22.3 ms in a headless run; the label in the editor read 46–48 ms for both.
</details>

<details><summary>O1</summary>

Off: the "Assets" tab disappears and selected rocks lose their outlines and handles. On: both return. `project.godot` contains `[editor_plugins]` with `enabled=PackedStringArray("res://addons/walkingexp_tools/plugin.cfg")`; switching the plugin off in the dialog removes the path from that list when the project settings are saved.
</details>

<details><summary>O2</summary>

18 handles on `Cairn`, 36 on `Rocks/Boulders`. During the drag the cyan outline moves and the mesh stays; at release the mesh changes. In the headless probe the drag aimed at radius 1.05 m set `radii` to (1.05, 0.42, 0.7), and the cairn's mesh went from 1972 to 2146 vertices (4288 triangles).
</details>

<details><summary>O3</summary>

Headless editor (CPU mesher): the cairn's label read "SdfMesher steps 447–452 ms (sampling 152–153 ms) / re-meshed in 604–609 ms"; `rebuild()` of `Rocks/Boulders` took 1894–1953 ms. A windowed editor uses the compute shader of Lesson 08 when a `RenderingDevice` exists; record your times in `notes.md`. If they stay above about 50 ms, a live policy stutters.
</details>

<details><summary>O4</summary>

The History dock lists the action under the scene, named after the handle ("Drag SdfEllipsoid radii.x"). Cmd+Z restores the radius and the handles. The tor boulder drag changes the same ellipsoid in the pile's second tor, the three tors of `StreamStones`, the raymarched `Formations/PileNear`, `PileFar` and `TorField`, and the rock in the first column of `Gallery` (P7(c)). Each of these meshers and raymarch volumes rebuilds once at mouse-up. The gallery's columns 1–4 keep the old rock until the gallery rebuilds or the scene is reloaded.
</details>

<details><summary>O5</summary>

The ground follows the handle during the drag; the probe measured 47–51 ms per motion frame and 48 ms per `Terrain.rebuild()`. A 2 m drag from 12 m gave `mound_height = 14.0` in the saved file. Undo returned 12.0.
</details>

<details><summary>O6</summary>

`terrain_field` reads "written 0.0 s ago" right after the save and counts up. The cairn drag writes `data/rocks/cairn.tres`, which is not in Lesson 30's manifest, so no row exists for it.
</details>

<details><summary>O7</summary>

Without the box, the game's `AssetLabel` lists the texture as awaiting import until the editor regains focus (Lesson 30 O6). With the box ticked, the timer's `scan()` is expected to make the editor reimport within about a second, and the game to reload the texture at its next poll. This sequence was not measured end to end for this lesson; its parts were: `scan()` to `filesystem_changed` 59 ms on an unchanged project (this lesson's probe), `scan()` to `resources_reimported` 71–78 ms for a 64 × 64 PNG (Lesson 30 section 3.9). Record your times in `notes.md`.
</details>

<details><summary>O8</summary>

Plants keep their layer's `rock_clearance` from the cairn's surface; the nearest kept plant in the test stood 0.26 m from it. A saved edit appears in the game at the next run: the game loads `cairn.tres` from disk. Lesson 30's registry does not reload it while the game runs, because the manifest does not list it.
</details>

<details><summary>T1</summary>

The outline moves in steps of 5 cm. On the cairn's sphere cap (radius 0.15 m) that is a third of the radius per step, and the size handles of small primitives jump. The mound height also moves in 5 cm steps, against a 12 m mound drawn on a mesh with 1 m spacing; a step of 0.4 % of the height is hard to see. This answer follows from the numbers; the feel was not recorded.
</details>

<details><summary>T2</summary>

Each motion writes the leaf, and the mesher re-meshes once per frame with a change: frames of about 0.6 s on the cairn and 1.9 s on the pile, if the editor's mesher is as slow as the headless CPU measurement (O3 gives your machine's numbers).

Nothing fills `_pending` any more. `_commit_handle()` finds it empty and returns before `create_action()`, at mouse-up and on a cancel alike. No action is recorded: in the headless probe the scene history and the global history each grew by 0, and the radius stayed at the dragged value. The History dock gains nothing, and Cmd+Z undoes the action before the drag (or nothing, if there is none). The drag can be taken back only by dragging again or by reloading the saved scene. A cancel restores nothing either: the rock keeps the last dragged value.

With the `_pending` line back, mouse-up records the action (probe: scene history +1), and an undo restores the value from mouse-down. `commit_action()` executes the "do" again: the setter of `radii` emits `changed` for the equal value (`sdf_ellipsoid.gd`), and the cairn re-meshes once more after the commit (probe: one `changed`, one re-mesh). A cancel still restores nothing (probe: the radius stayed at 1.05 with 0.85 at mouse-down). The terrain gizmo shows the two changes: on cancel, write `restore` back; at mouse-up, `commit_action(false)`.
</details>

<details><summary>T3</summary>

The action goes to the global history (section 3.6), where `get_object_history_id()` places a Resource saved in its own file (measured: id 0), and the History dock lists it there. It is no longer tied to the scene: it stays undoable after the scene is closed, and from another scene.

Each drag also prints two errors (headless probe):

```
ERROR: UndoRedo history mismatch: expected 0, got 1.
ERROR: UndoRedo history mismatch: expected 0, got 1.
```

The first operation, `add_do_property()` on the leaf of `cairn.tres`, fixes the action's history at 0, the global history. `add_do_method()` and `add_undo_method()` then name the `Cairn` node, which belongs to the scene's history 1, and an action can belong to one history only: one error each. The probe's undo still restored the radius. With the node as `custom_context` the manager takes the history from the node before any operation is added and checks no later object against it, so the unmodified gizmo prints no error although its action touches objects of both histories.

Which action Cmd+Z in the 3D view reaches first when both histories hold actions was not measured; record what you see.
</details>

<details><summary>T4</summary>

Four times the samples, four times the cost: at 192 px the image took 96.5–97.0 ms and the statistics 87.3–87.5 ms in a headless run, against 24.3–24.5 ms and 21.8–22.2 ms at 96 px (three runs each). The label in the editor shows the sum.
</details>

<details><summary>T5</summary>

At 0 the valley vanishes: `valley_weight()` returns 0 when `valley_half_width <= 0`, and the terrain shows Lesson 01's field. The half-width handle sits on the center handle (`point()` adds 0 to the axis), so a click there can grab either; which one the editor picks was not recorded. The clamp at 1 m keeps the two apart.
</details>
