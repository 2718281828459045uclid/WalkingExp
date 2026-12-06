extends SceneTree
## Lesson 31: the editor plugin's parts that can be checked without the
## editor. The game binary on this machine is an editor build, so the
## editor classes (EditorPlugin, EditorNode3DGizmoPlugin, ...) exist in a
## headless run, but they cannot be instantiated outside the editor
## ("can only be instantiated by editor"): the test calls the plugins'
## static functions on their loaded scripts. EditorInterface does not
## exist here, and nothing calls it.
##   1. Plugin files: plugin.cfg names walkingexp_tools.gd; the project
##      setting editor_plugins/enabled lists the plugin; the five addon
##      scripts load as @tool scripts with the expected base classes; no
##      file under src/ or scenes/ refers to addons/.
##   2. Inspector plugin: handles(), the static function behind
##      _can_handle(), accepts HeightField, ValleyHeightField, SdfShape
##      leaves and operators, SdfMesher and CurvatureMesher; it rejects
##      Resource, ShaderMaterial, Node3D, Terrain, AssetManifest and null.
##   3. Gizmo plugins: accepts(), the static function behind _has_gizmo(),
##      picks SdfMesher nodes and Terrain nodes; drag_value() with a real
##      Camera3D: a screen point projected from a target value gives that
##      value back (terrain and rock).
##   4. HeightFieldPreview: image size and orientation (+x right, +z down);
##      stats() of the project valley field.
##   5. SdfSummary: counts of cairn.tres and boulder_pile.tres.
##   6. AssetDockModel: rows of the Lesson 30 manifest, overrides and a
##      stray file, record() for a write and a reimport, record_writes()
##      after a file is written again, awaiting_import() by MD5 on the
##      project's imports and on a fake import in user://,
##      binding_targets() on the Lesson 31 scene's registry (not in the
##      tree, as in the editor).
##   7. AssetDock without the editor: no scene, no rows; with the Lesson 31
##      scene as scene_root, the registry's seven names; an opened row and
##      a selected detail row survive a refresh.
## Run: Godot --headless --path game -s res://tests/test_31_editor_tools.gd

const ADDON := "res://addons/walkingexp_tools/"
const SCENE := "res://scenes/lessons/31_editor_plugins.tscn"
const FOLDER := "user://lesson31_tools_test"

var _failures := 0


func _initialize() -> void:
	_check_plugin_files()
	_check_inspector()
	await _check_gizmos()
	_check_preview()
	_check_summary()
	_check_dock_model()
	_check_dock()
	print("test_31_editor_tools: %s" % ("ok" if _failures == 0 else "%d failure(s)" % _failures))
	quit(0 if _failures == 0 else 1)


# 1. Plugin files.
func _check_plugin_files() -> void:
	var config := ConfigFile.new()
	_expect(config.load(ADDON + "plugin.cfg") == OK, "plugin.cfg parses")
	_expect(config.get_value("plugin", "name", "") == "WalkingExp tools" and config.get_value("plugin", "script", "") == "walkingexp_tools.gd", "plugin.cfg: name \"WalkingExp tools\", script walkingexp_tools.gd")
	var enabled: PackedStringArray = ProjectSettings.get_setting("editor_plugins/enabled", PackedStringArray())
	_expect(enabled.has(ADDON + "plugin.cfg"), "editor_plugins/enabled lists %splugin.cfg" % ADDON)
	var bases := {
		"walkingexp_tools.gd": &"EditorPlugin",
		"rock_gizmo_plugin.gd": &"EditorNode3DGizmoPlugin",
		"terrain_gizmo_plugin.gd": &"EditorNode3DGizmoPlugin",
		"resource_inspector_plugin.gd": &"EditorInspectorPlugin",
		"asset_dock.gd": &"VBoxContainer",
	}
	for file in bases:
		var script := load(ADDON + file) as Script
		var ok: bool = script != null and script.can_instantiate() and script.is_tool() and script.get_instance_base_type() == bases[file]
		_expect(ok, "%s loads: @tool, extends %s" % [file, bases[file]])
		_expect(script != null and script.get_global_name() == &"", "%s has no class_name (stays out of the game's class list)" % file)
	var offenders := PackedStringArray()
	for path in _files_under("res://src") + _files_under("res://scenes"):
		if FileAccess.get_file_as_string(path).contains("res://addons/"):
			offenders.append(path)
	_expect(offenders.is_empty(), "no file under src/ or scenes/ refers to res://addons/ %s" % (offenders if not offenders.is_empty() else ""))


# 2. Inspector plugin.
func _check_inspector() -> void:
	# The plugin classes cannot be instantiated outside the editor; their
	# static functions are called on the loaded scripts.
	var inspector := load(ADDON + "resource_inspector_plugin.gd")
	var mesher := SdfMesher.new()
	var curvature := CurvatureMesher.new()
	var node := Node3D.new()
	var terrain := Terrain.new()
	var accepted := {
		"HeightField": HeightField.new(),
		"ValleyHeightField": ValleyHeightField.new(),
		"SdfSphere": SdfSphere.new(),
		"SdfUnion": SdfUnion.new(),
		"cairn.tres (SdfDisplace)": load("res://data/rocks/cairn.tres"),
		"SdfMesher": mesher,
		"CurvatureMesher": curvature,
	}
	var rejected := {
		"Resource": Resource.new(),
		"ShaderMaterial": ShaderMaterial.new(),
		"Node3D": node,
		"Terrain": terrain,
		"AssetManifest": AssetManifest.new(),
		"null": null,
	}
	for label in accepted:
		_expect(inspector.handles(accepted[label]), "_can_handle accepts %s" % label)
	for label in rejected:
		_expect(not inspector.handles(rejected[label]), "_can_handle rejects %s" % label)
	for n: Node in [mesher, curvature, node, terrain]:
		n.free()


# 3. Gizmo plugins.
func _check_gizmos() -> void:
	var rock_plugin := load(ADDON + "rock_gizmo_plugin.gd")
	var terrain_plugin := load(ADDON + "terrain_gizmo_plugin.gd")
	var mesher := SdfMesher.new()
	var curvature := CurvatureMesher.new()
	var node := Node3D.new()
	var terrain := Terrain.new()
	# Nodes added during _initialize() enter the tree on the first frame.
	await process_frame
	_expect(rock_plugin.accepts(mesher) and rock_plugin.accepts(curvature) and not rock_plugin.accepts(terrain) and not rock_plugin.accepts(node), "rock gizmo: SdfMesher and CurvatureMesher, not Terrain or Node3D")
	_expect(terrain_plugin.accepts(terrain) and not terrain_plugin.accepts(mesher) and not terrain_plugin.accepts(node), "terrain gizmo: Terrain only")
	curvature.free()
	node.free()

	# drag_value() turns a screen point into a value through a real camera.
	var camera := Camera3D.new()
	root.add_child(camera)
	terrain.field = load("res://data/terrain/valley_height_field.tres").duplicate()
	terrain.position = Vector3(3, -1, 2)
	terrain.rotation = Vector3(0, 0.4, 0)
	root.add_child(terrain)
	await process_frame
	var field := terrain.field
	var peak_world := terrain.global_transform * TerrainHandles.point(field, TerrainHandles.Id.MOUND_HEIGHT)
	camera.look_at_from_position(peak_world + Vector3(25, 12, 30), peak_world)
	var target := terrain.global_transform * (TerrainHandles.point(field, TerrainHandles.Id.MOUND_HEIGHT) + Vector3(0, 2, 0))
	var value: Variant = terrain_plugin.drag_value(terrain, TerrainHandles.Id.MOUND_HEIGHT, camera, camera.unproject_position(target))
	_expect(value != null and absf(value - (field.mound_height + 2.0)) < 0.02, "terrain drag_value: the peak dragged 2 m up on screen gives mound height %.3f (expected %.1f within a pixel)" % [value if value != null else NAN, field.mound_height + 2.0])

	var sphere := SdfSphere.new()
	sphere.radius = 0.5
	mesher.shape = sphere
	mesher.position = Vector3(-2, 1, 0)
	root.add_child(mesher)
	await process_frame
	var handle := RockHandles.handles(sphere)[1]
	camera.look_at_from_position(mesher.position + Vector3(0.5, 1.0, 3.0), mesher.position)
	var line := RockHandles.size_line(sphere, handle.kind, handle.axis)
	var edge: Vector3 = mesher.global_transform * (line[0] + line[1] * 0.8)
	var radius: Variant = rock_plugin.drag_value(mesher, handle, camera, camera.unproject_position(edge))
	_expect(radius != null and absf(radius - 0.8) < 0.01, "rock drag_value: the radius handle dragged to 0.8 m on screen gives %.3f" % [radius if radius != null else NAN])
	for n: Node in [camera, terrain, mesher]:
		n.queue_free()
	await process_frame


# 4. HeightFieldPreview.
func _check_preview() -> void:
	var tilted := HeightField.new()
	tilted.mound_height = 0.0
	tilted.ripple_amplitude = 0.0
	tilted.tilt = Vector2(0.2, 0.0)
	var image := HeightFieldPreview.render(tilted, 64.0, 32)
	_expect(image.get_width() == 32 and image.get_height() == 32 and image.get_format() == Image.FORMAT_RGB8, "render: 32 × 32 RGB8")
	_expect(image.get_pixel(31, 16).r > image.get_pixel(0, 16).r + 0.3, "height rising with x: the right edge is brighter (+x right)")
	tilted.tilt = Vector2(0.0, 0.2)
	image = HeightFieldPreview.render(tilted, 64.0, 32)
	_expect(image.get_pixel(16, 31).r > image.get_pixel(16, 0).r + 0.3, "height rising with z: the bottom edge is brighter (+z down)")
	_expect(HeightFieldPreview.sample_point(0, 0, 128.0, 96).is_equal_approx(Vector2(-64 + 128.0 / 192.0, -64 + 128.0 / 192.0)), "sample_point: pixel (0, 0) is the center of the north-west cell")
	var stats := HeightFieldPreview.stats(load("res://data/terrain/valley_height_field.tres"))
	_expect(absf(stats["min"] + 5.11) < 0.01 and absf(stats["max"] - 13.23) < 0.01 and absf(stats["mean"] - 1.98) < 0.01 and absf(stats["max_slope_degrees"] - 48.06) < 0.05,
		"valley field on 96 × 96 over 128 m: min %.2f, max %.2f, mean %.2f, steepest %.2f°" % [stats["min"], stats["max"], stats["mean"], stats["max_slope_degrees"]])


# 5. SdfSummary.
func _check_summary() -> void:
	var cairn := SdfSummary.describe(load("res://data/rocks/cairn.tres"))
	_expect(cairn["nodes"] == 8 and cairn["depth"] == 3 and cairn["primitives"] == 5 and cairn["distinct"] == 5 and cairn["shared"] == 0, "cairn: 8 nodes, depth 3, 5 primitives, none shared")
	_expect(absf(cairn["lipschitz"] - 1.063) < 0.001, "cairn: Lipschitz bound %.3f (1 + amplitude × noise slope per frequency × frequency, SdfDisplace)" % cairn["lipschitz"])
	var pile_shape := load("res://data/rocks/boulder_pile.tres") as SdfShape
	var pile := SdfSummary.describe(pile_shape)
	_expect(pile["nodes"] == 21 and pile["depth"] == 5 and pile["primitives"] == 9 and pile["distinct"] == 6 and pile["shared"] == 3, "boulder pile: 21 nodes, depth 5, 9 instances of 6 leaves, 3 shared")
	var files: PackedStringArray = pile["files"]
	_expect(files.has("res://data/rocks/tor_boulder.tres") and files.has("res://data/rocks/split_boulder.tres"), "boulder pile refers to tor_boulder.tres and split_boulder.tres")
	var text := SdfSummary.text(pile_shape)
	_expect(text.contains("9 primitive instances, 6 distinct leaves, 3 shared by several instances") and text.count("\n") >= 2, "text(): the counts line, three or more lines")


# 6. AssetDockModel.
func _check_dock_model() -> void:
	var manifest := load("res://data/assets/asset_manifest.tres") as AssetManifest
	var rows := AssetDockModel.rows(manifest, {}, {}, 10.0)
	var names := rows.map(func(r: Dictionary) -> String: return String(r["name"]))
	_expect(names == ["score_mapping", "terrain_field", "terrain_material", "tex_water_ripple_normal", "vo_murmur_01", "voice_line", "water_material"], "rows: the seven Lesson 30 names, sorted")
	var kinds := rows.map(func(r: Dictionary) -> String: return r["kind"])
	_expect(kinds.count("text") == 5 and kinds.count("imported") == 2 and rows.all(func(r: Dictionary) -> bool: return r["state"] == ""), "five text files, two imported, no state to report")

	var overrides := {&"vo_murmur_01": "user://asset_overrides/vo_murmur_01.wav", &"zz_unknown": "user://asset_overrides/zz_unknown.png"}
	rows = AssetDockModel.rows(manifest, overrides, {}, 10.0)
	_expect(rows.size() == 8 and rows[4]["state"] == "override" and rows[4]["override"].ends_with("vo_murmur_01.wav"), "an override file: its row reads \"override\"")
	_expect(rows[7]["name"] == &"zz_unknown" and rows[7]["kind"] == "stray" and rows[7]["state"] == "stray override", "a file with no manifest name: a stray row at the end")

	var events := {}
	var touched := AssetDockModel.record(events, manifest, PackedStringArray(["res://data/terrain/valley_height_field.tres"]), AssetDockModel.WRITTEN, 4.0)
	_expect(touched == [&"terrain_field"] and AssetDockModel.describe_event(events[&"terrain_field"], 6.5) == "written 2.5 s ago", "record(): a written file marks its name; \"written 2.5 s ago\"")
	var target := AssetFiles.import_target("res://assets/textures/tex_water_ripple_normal.png")
	touched = AssetDockModel.record(events, manifest, PackedStringArray([target]), AssetDockModel.REIMPORTED, 5.0)
	_expect(touched == [&"tex_water_ripple_normal"], "record(): a reimport, reported by its import result %s, marks the PNG's name" % target)
	_expect(not AssetDockModel.awaiting_import("res://assets/textures/tex_water_ripple_normal.png") and not AssetDockModel.awaiting_import("res://assets/audio/samples/vo_murmur_01.wav"), "the project PNG and WAV are not awaiting import (source MD5 = source_md5 of the last import)")
	_expect(not AssetDockModel.awaiting_import("res://data/terrain/valley_height_field.tres"), "a text resource is never awaiting import")

	# record_writes() on a manifest whose one file lies in user://.
	DirAccess.make_dir_recursive_absolute(FOLDER)
	var path := FOLDER.path_join("probe.tres")
	var probe := Resource.new()
	ResourceSaver.save(probe, path)
	var own := AssetManifest.new()
	own.entries = {&"probe": load(path)}
	var mtimes := {}
	var writes := {}
	_expect(AssetDockModel.record_writes(writes, own, mtimes, 1.0).is_empty() and mtimes.size() == 1, "record_writes(): the first look stores the time, records nothing")
	_expect(AssetDockModel.record_writes(writes, own, mtimes, 1.5).is_empty(), "record_writes(): unchanged file, nothing")
	# File times have whole seconds: wait past the next second.
	OS.delay_msec(1100)
	ResourceSaver.save(probe, path)
	_expect(AssetDockModel.record_writes(writes, own, mtimes, 3.0) == [&"probe"] and writes[&"probe"]["kind"] == AssetDockModel.WRITTEN, "record_writes(): the file saved again 1.1 s later is \"written\"")

	# awaiting_import() on a fake import in user://: a source, its .import
	# file, an import result and the .md5 record next to it.
	var source := FOLDER.path_join("fake.png")
	_write(source, "first bytes")
	_write(source + ".import", "[remap]\npath=\"%s\"\n" % FOLDER.path_join("fake.ctex"))
	_write(FOLDER.path_join("fake.ctex"), "result")
	_write(FOLDER.path_join("fake.md5"), "source_md5=\"%s\"\n" % FileAccess.get_md5(source))
	_expect(not AssetDockModel.awaiting_import(source), "fake import, source MD5 as recorded: not awaiting import")
	_write(source, "second bytes")
	_expect(AssetDockModel.awaiting_import(source), "source rewritten with other bytes: awaiting import")
	_write(source, "first bytes")
	_expect(not AssetDockModel.awaiting_import(source), "source rewritten with its first bytes (newer time, same MD5): not awaiting import")
	for file in DirAccess.get_files_at(FOLDER):
		DirAccess.remove_absolute(FOLDER.path_join(file))
	DirAccess.remove_absolute(FOLDER)
	_expect(not DirAccess.dir_exists_absolute(FOLDER), "%s removed" % FOLDER)

	# binding_targets() on the scene's registry outside the tree. As in the
	# editor, no _ready() has run: the Stream's material copy does not exist.
	var scene: Node = (load(SCENE) as PackedScene).instantiate()
	var bindings := AssetDockModel.binding_targets(scene.get_node("Assets") as AssetRegistry)
	_expect(bindings.size() == 3, "binding_targets(): three names with bindings")
	_expect(str(bindings.get(&"terrain_material", [])).contains("(resolved)") and str(bindings.get(&"vo_murmur_01", [])).contains("(resolved)"), "Terrain:material and Voice:sample:stream resolved")
	_expect(str(bindings.get(&"tex_water_ripple_normal", [])).contains("(no value here)"), "Stream:water_material:… has no value before _ready() (README section 3.2)")
	_expect(AssetDockModel.binding_targets(null).is_empty() and AssetDockModel.rows(null, {}, {}, 0.0).is_empty(), "no registry, no manifest: empty results")
	scene.free()


# 7. AssetDock without the editor.
func _check_dock() -> void:
	var dock: VBoxContainer = load(ADDON + "asset_dock.gd").new()
	dock.refresh_rows()
	_expect(dock.rows_text() == "", "AssetDock.refresh_rows() with no scene: no rows (the dock holds no manifest path of its own)")
	var scene: Node = (load(SCENE) as PackedScene).instantiate()
	dock.scene_root = scene
	dock.refresh_rows()
	var text: String = dock.rows_text()
	_expect(text.count("\n") == 6 and text.begins_with("score_mapping | text"), "AssetDock.refresh_rows() on the Lesson 31 scene's registry: seven rows")

	# Q: Does a refresh keep what the user opened and selected?
	# A: The dock's timer refreshes every second. Open terrain_material,
	#    select its second detail row (the binding), refresh, and look again.
	var tree: Tree = dock.get_children().filter(func(n: Node) -> bool: return n is Tree)[0]
	var row := tree.get_root().get_child(2)
	row.collapsed = false
	row.get_child(1).select(0)
	dock.refresh_rows()
	row = tree.get_root().get_child(2)
	_expect(row.get_text(0) == "terrain_material" and not row.collapsed and tree.get_root().get_child(1).collapsed, "after a refresh the opened row (terrain_material) stays open and the others stay folded")
	var selected := tree.get_selected()
	_expect(selected != null and selected.get_parent() == row and selected.get_index() == 1 and selected.get_text(0).begins_with("binding "), "after a refresh the selected detail row (the binding) stays selected")
	_expect(dock.name == &"Assets" and dock.refreshes == 3 and dock.scans_started == 0, "dock named Assets; three refreshes, no scan started")
	dock.free()
	scene.free()


func _write(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _files_under(folder: String) -> PackedStringArray:
	var out := PackedStringArray()
	for file in DirAccess.get_files_at(folder):
		if file.get_extension() in ["gd", "tscn", "tres", "gdshader"]:
			out.append(folder.path_join(file))
	for sub in DirAccess.get_directories_at(folder):
		out.append_array(_files_under(folder.path_join(sub)))
	return out


func _expect(condition: bool, message: String) -> void:
	if condition:
		print("  ok    " + message)
	else:
		print("  FAIL  " + message)
		_failures += 1
