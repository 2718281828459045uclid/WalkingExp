extends SceneTree
## Lesson 30: FileWatcher, AssetFiles, AssetManifest and AssetRegistry,
## on files written under user://lesson30_test/ and removed at the end.
## No test sleeps: the watcher's and the registry's clock is a number the
## test advances.
##   1. FileWatcher: an untouched file is never reported; a rewritten file
##      is reported once, one poll after it stops changing; two writes
##      within the debounce give one report; a rewrite within the same
##      second and with the same size is found by the MD5; a file that
##      returns to its reported bytes is not reported; a deleted file is
##      reported; a file watched with report_existing is reported once.
##   2. AssetFiles: the import target of an imported asset lies in
##      .godot/imported, a text resource has none; the override listing
##      maps names to files and prefers .tres over .png; compatibility.
##   3. AssetManifest: names sorted, path_of, problems.
##   4. AssetRegistry: resolution, the missing-name report (once per name);
##      a rewritten .tres reloaded with CACHE_MODE_REPLACE: the same object
##      with the new content, asset_reloaded once per change, never
##      asset_replaced; an override .tres shadows the entry, asset_replaced
##      once, the binding writes it into its holder; removing it restores
##      the original with the contents its file has then (an edit made
##      during the override included); a .png for a material is rejected; a
##      stray file is reported; a .wav override for a sound loads with the
##      runtime loader.
## Run: Godot --headless --path game -s res://tests/test_30_asset_registry.gd

const DIR := "user://lesson30_test"
const DATA := "user://lesson30_test/data"
const OVERRIDES := "user://lesson30_test/overrides"

var _failures := 0


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(DATA)
	DirAccess.make_dir_recursive_absolute(OVERRIDES)
	_check_watcher()
	_check_files()
	_check_manifest()
	await _check_registry()
	_remove_tree(DIR)
	_expect(not DirAccess.dir_exists_absolute(DIR), "user://lesson30_test removed")
	print("test_30_asset_registry: %s" % ("ok" if _failures == 0 else "%d failure(s)" % _failures))
	quit(0 if _failures == 0 else 1)


func _check_watcher() -> void:
	var a := DATA.path_join("a.txt")
	var b := DATA.path_join("b.txt")
	_write(a, "first")
	_write(b, "untouched")
	var w := FileWatcher.new()
	w.debounce_seconds = 0.2
	w.watch(a)
	w.watch(b)
	_expect(w.poll(0.0).is_empty() and w.poll(0.25).is_empty(), "no change, no report")
	_write(a, "second")
	var p1 := w.poll(0.5)
	var waiting := w.pending()
	var p2 := w.poll(0.75)
	var p3 := w.poll(1.0)
	_expect(p1.is_empty() and waiting == PackedStringArray([a]), "rewrite seen at the next poll, pending (debounce)")
	_expect(p2 == PackedStringArray([a]) and p3.is_empty(), "reported once, one poll later, not again")
	_write(a, "third")
	var q1 := w.poll(1.25)
	_write(a, "fourth")
	var q2 := w.poll(1.35)
	var q3 := w.poll(1.5)
	var q4 := w.poll(1.6)
	_expect(q1.is_empty() and q2.is_empty() and q3.is_empty() and q4 == PackedStringArray([a]), "two writes 0.1 s apart: one report, 0.2 s after the last")
	# Same length, same second: only the MD5 differs.
	_write(a, "fifth!")
	w.poll(2.0)
	var before := FileWatcher.signature(a)
	w.poll(2.25)
	_write(a, "sixth!")
	var after := FileWatcher.signature(a)
	var r1 := w.poll(2.5)
	var r2 := w.poll(2.75)
	_expect(before.get_slice(":", 1) == after.get_slice(":", 1) and before != after and r2 == PackedStringArray([a]) and r1.is_empty(), "same size rewrite found by the MD5 (%s -> %s)" % [before.get_slice(":", 2).left(6), after.get_slice(":", 2).left(6)])
	# Changed and changed back before the report: nothing to report.
	_write(a, "seventh")
	w.poll(3.0)
	_write(a, "sixth!")
	_expect(w.poll(3.05).is_empty() and w.poll(3.3).is_empty() and w.pending().is_empty(), "a file back on its reported bytes is not reported")
	DirAccess.remove_absolute(a)
	w.poll(4.0)
	_expect(w.poll(4.25) == PackedStringArray([a]), "a deleted file is reported")
	_expect(w.reports == 5 and w.is_watching(b), "five reports in all; the untouched file never")
	var c := DATA.path_join("c.txt")
	_write(c, "new")
	w.watch(c, true)
	_expect(w.poll(5.0).is_empty() and w.poll(5.25) == PackedStringArray([c]) and w.poll(5.5).is_empty(), "watch(report_existing): reported once after it settles")
	w.unwatch(c)
	_expect(not w.is_watching(c) and w.paths().size() == 2, "unwatch")


func _check_files() -> void:
	var wav := "res://assets/audio/samples/vo_murmur_01.wav"
	var target := AssetFiles.import_target(wav)
	_expect(target.begins_with("res://.godot/imported/vo_murmur_01.wav-") and target.ends_with(".sample") and FileAccess.file_exists(target), "import target of the .wav: %s" % target.get_file())
	_expect(AssetFiles.import_target("res://data/terrain/painted_terrain_material.tres") == "" and not AssetFiles.is_imported("res://data/terrain/painted_terrain_material.tres"), "a .tres has no import target")
	_write(OVERRIDES.path_join("thing.png"), "x")
	_write(OVERRIDES.path_join("thing.tres"), "x")
	_write(OVERRIDES.path_join("notes.txt"), "x")
	var found := AssetFiles.list_overrides(OVERRIDES)
	_expect(found.size() == 1 and str(found.get(&"thing", "")).ends_with("thing.tres"), "override listing: one name, .tres before .png, .txt ignored")
	for f in ["thing.png", "thing.tres", "notes.txt"]:
		DirAccess.remove_absolute(OVERRIDES.path_join(f))
	_expect(AssetFiles.list_overrides("user://no_such_folder_l30").is_empty(), "a missing folder lists nothing")
	var tex := ImageTexture.create_from_image(Image.create(2, 2, false, Image.FORMAT_RGB8))
	_expect(AssetFiles.compatible(load("res://assets/textures/tex_water_ripple_normal.png"), tex), "ImageTexture may replace a CompressedTexture2D")
	_expect(not AssetFiles.compatible(StandardMaterial3D.new(), tex) and AssetFiles.compatible(StandardMaterial3D.new(), StandardMaterial3D.new()) and not AssetFiles.compatible(StandardMaterial3D.new(), ShaderMaterial.new()), "a texture may not replace a material; materials of other classes neither")


func _check_manifest() -> void:
	var m := AssetManifest.new()
	m.entries[&"b_thing"] = load("res://data/terrain/painted_terrain_material.tres")
	m.entries[&"a_thing"] = StandardMaterial3D.new()
	m.entries[&"c_empty"] = null
	_expect(m.names() == [&"a_thing", &"b_thing", &"c_empty"], "names sorted")
	_expect(m.path_of(&"b_thing") == "res://data/terrain/painted_terrain_material.tres" and m.path_of(&"a_thing") == "" and m.path_of(&"zzz") == "", "path_of: file, none for a resource without file or an unknown name")
	_expect(m.problems().size() == 2, "problems: the empty entry and the resource without file")
	var scene_manifest := load("res://data/assets/asset_manifest.tres") as AssetManifest
	_expect(scene_manifest != null and scene_manifest.names().size() == 7 and scene_manifest.problems().is_empty(), "data/assets/asset_manifest.tres: 7 names, each with a file")


func _check_registry() -> void:
	var field_path := DATA.path_join("field.tres")
	var material_path := DATA.path_join("material.tres")
	_write(field_path, _field_text(1.0))
	_write(material_path, _material_text(0.1))
	var manifest := AssetManifest.new()
	manifest.entries[&"field"] = ResourceLoader.load(field_path, "", ResourceLoader.CACHE_MODE_REPLACE)
	manifest.entries[&"material"] = ResourceLoader.load(material_path, "", ResourceLoader.CACHE_MODE_REPLACE)
	manifest.entries[&"vo_murmur_01"] = load("res://assets/audio/samples/vo_murmur_01.wav")
	var field := manifest.entries[&"field"] as HeightField
	var material := manifest.entries[&"material"] as StandardMaterial3D

	var holder := MeshInstance3D.new()
	holder.name = "Holder"
	holder.material_override = material
	var registry := AssetRegistry.new()
	registry.name = "Assets"
	registry.manifest = manifest
	registry.override_folder = OVERRIDES
	registry.hot_reload = false
	registry.bindings = [AssetBinding.new(&"material", NodePath("../Holder:material_override")), AssetBinding.new(&"nothing_here", NodePath("../Holder:material_override"))]
	var parent := Node.new()
	parent.add_child(holder)
	parent.add_child(registry)
	root.add_child(parent)
	await process_frame
	var reloaded := []
	var replaced := []
	registry.asset_reloaded.connect(func(n: StringName, _r: Resource) -> void: reloaded.append(n))
	registry.asset_replaced.connect(func(n: StringName, _r: Resource) -> void: replaced.append(n))
	var field_changes := [0]
	field.changed.connect(func() -> void: field_changes[0] += 1)

	_expect(registry.resolve(&"field") == field and registry.resolve(&"material") == material, "resolve: the manifest's objects")
	_expect(registry.watched_files().size() == 4, "watched: two .tres, the .wav's import result and its source (%d)" % registry.watched_files().size())
	registry.resolve(&"nope")
	registry.resolve(&"nope")
	_expect(registry.resolve(&"nope") == null and registry.missing == [&"nothing_here", &"nope"], "missing names reported once each: %s (the binding's name first)" % [registry.missing])

	# A rewritten text resource: reloaded in place.
	var t := 100.0
	registry.poll(t)
	_write(field_path, _field_text(5.0))
	registry.poll(t + 0.25)
	_expect(reloaded.is_empty() and field.mound_height == 1.0, "first poll after the write: waiting (debounce)")
	registry.poll(t + 0.5)
	_expect(registry.resolve(&"field") == field and field.mound_height == 5.0, "CACHE_MODE_REPLACE: the same object, the new content (mound_height %.1f)" % field.mound_height)
	_expect(reloaded == [&"field"] and replaced.is_empty() and registry.reload_count == 1 and registry.last_kind == "in place", "asset_reloaded once, asset_replaced never")
	_expect(field_changes[0] == 2, "HeightField emitted changed once per property in the file (%d)" % field_changes[0])
	registry.poll(t + 0.75)
	registry.poll(t + 1.0)
	_expect(reloaded.size() == 1, "no further report without a further change")

	# An override shadows the entry; the binding updates the holder.
	reloaded.clear()
	var override_path := OVERRIDES.path_join("material.tres")
	_write(override_path, _material_text(0.9))
	registry.poll(t + 2.0)
	_expect(registry.resolve(&"material") == material, "new override file: not applied before it settles")
	registry.poll(t + 2.25)
	var shadow := registry.resolve(&"material") as StandardMaterial3D
	_expect(shadow != null and shadow != material and is_equal_approx(shadow.albedo_color.r, 0.9) and registry.override_path(&"material") == override_path and registry.overrides() == [&"material"], "override shadows the entry (albedo r %.1f)" % (shadow.albedo_color.r if shadow else -1.0))
	_expect(replaced == [&"material"] and reloaded == [&"material"] and holder.material_override == shadow, "asset_replaced once; the binding wrote the override into the holder")
	_expect(registry.watched_files().size() == 4 and registry.watched_files().has(override_path) and not registry.watched_files().has(material_path), "the override file is watched in place of the original")
	# The override itself rewritten: refreshed in place.
	replaced.clear()
	_write(override_path, _material_text(0.5))
	registry.poll(t + 2.5)
	registry.poll(t + 2.75)
	_expect(registry.resolve(&"material") == shadow and is_equal_approx(shadow.albedo_color.r, 0.5) and replaced.is_empty(), "rewritten override .tres: same object, new content")
	# The project file edited while the override shadows it: not watched now,
	# and the removal must bring back the file's contents.
	_write(material_path, _material_text(0.7))
	registry.poll(t + 2.9)
	_expect(is_equal_approx(material.albedo_color.r, 0.1) and not registry.watched_files().has(material_path), "project file edited under the override: not watched, not reloaded yet")
	reloaded.clear()
	DirAccess.remove_absolute(override_path)
	registry.poll(t + 3.0)
	_expect(registry.resolve(&"material") == material and holder.material_override == material and registry.overrides().is_empty() and replaced == [&"material"], "override removed: the original is back in the holder at the next poll")
	_expect(is_equal_approx(material.albedo_color.r, 0.7) and reloaded == [&"material"] and registry.watched_files().has(material_path), "the original holds the file's values (albedo r %.1f), asset_reloaded once, the file watched again" % material.albedo_color.r)

	# Wrong type, stray file, runtime loader.
	var image := Image.create(4, 4, false, Image.FORMAT_RGB8)
	image.save_png(OVERRIDES.path_join("material.png"))
	_write(OVERRIDES.path_join("unknown_thing.tres"), _material_text(0.3))
	registry.poll(t + 4.0)
	registry.poll(t + 4.25)
	_expect(registry.rejected.has(&"material") and registry.resolve(&"material") == material, "a .png for a material: rejected (%s)" % registry.rejected.get(&"material", ""))
	_expect(registry.stray_overrides == PackedStringArray(["unknown_thing.tres"]), "stray override reported: %s" % [registry.stray_overrides])
	var sound := AudioStreamWAV.new()
	sound.format = AudioStreamWAV.FORMAT_16_BITS
	sound.mix_rate = 48000
	var bytes := PackedByteArray()
	bytes.resize(9600)
	sound.data = bytes
	sound.save_to_wav(ProjectSettings.globalize_path(OVERRIDES.path_join("vo_murmur_01.wav")))
	registry.poll(t + 5.0)
	registry.poll(t + 5.25)
	var voice := registry.resolve(&"vo_murmur_01") as AudioStreamWAV
	_expect(voice != null and voice != manifest.entries[&"vo_murmur_01"] and is_equal_approx(voice.get_length(), 0.1), "a .wav override loaded by AudioStreamWAV.load_from_file (%.2f s)" % (voice.get_length() if voice else -1.0))
	_expect(registry.describe().contains("overrides: vo_murmur_01") and registry.describe().contains("stray: unknown_thing.tres"), "describe(): overrides, stray file")

	parent.queue_free()
	await process_frame


func _field_text(height: float) -> String:
	return "[gd_resource type=\"Resource\" script_class=\"HeightField\" format=3]\n\n[ext_resource type=\"Script\" path=\"res://src/terrain/height_field.gd\" id=\"1\"]\n\n[resource]\nscript = ExtResource(\"1\")\nmound_height = %.1f\nmound_radius = 20.0\n" % height


func _material_text(red: float) -> String:
	return "[gd_resource type=\"StandardMaterial3D\" format=3]\n\n[resource]\nalbedo_color = Color(%.2f, 0.5, 0.5, 1)\n" % red


func _write(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func _remove_tree(path: String) -> void:
	if not DirAccess.dir_exists_absolute(path):
		return
	for d in DirAccess.get_directories_at(path):
		_remove_tree(path.path_join(d))
	for f in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(f))
	DirAccess.remove_absolute(path)


func _expect(condition: bool, message: String) -> void:
	if condition:
		print("  ok   ", message)
	else:
		print("  FAIL ", message)
		_failures += 1
