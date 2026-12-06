extends SceneTree
## Lesson 31: the Lesson 31 scene, headless. The lesson changes the editor;
## in the running game it adds one rock.
##   1. Wiring: the root runs editor_plugins.gd (which extends Lesson 30's
##      root script); Cairn is a CurvatureMesher with data/rocks/cairn.tres,
##      the detail rock material and cell size 0.08 m, 6 m west of the
##      player's start; Plants lists it among its eight rocks; its mesh is
##      built in an internal child (not saved into the .tscn).
##   2. Plants: once placed, the plant world holds a rock named Cairn, and
##      no kept plant stands within its layer's rock_clearance of the
##      cairn's surface (the cairn's SDF evaluated at the plant's ground
##      point).
##   3. Input map: the bindings of Lessons 15-30 (taken over from
##      test_30_registry_scene.gd); the Lesson 30 scene has no Cairn and its
##      Plants list seven rocks. The run/main_scene check moved to
##      test_32_dialogue_scene.gd, with Lesson 32's scene.
## Run: Godot --headless --path game -s res://tests/test_31_editor_scene.gd

const SCENE := "res://scenes/lessons/31_editor_plugins.tscn"
const OLD_SCENE := "res://scenes/lessons/30_asset_registry.tscn"

var _failures := 0


func _initialize() -> void:
	await _check_scene()
	_check_input_map()
	print("test_31_editor_scene: %s" % ("ok" if _failures == 0 else "%d failure(s)" % _failures))
	quit(0 if _failures == 0 else 1)


func _check_scene() -> void:
	var osc := root.get_node("Osc") as OscSender
	var old_host := osc.host
	var old_port := osc.port
	osc.set_destination("127.0.0.1", 9599)

	var scene: Node = (load(SCENE) as PackedScene).instantiate()
	root.add_child(scene)
	await process_frame

	# 1. Wiring.
	_expect((scene.get_script() as Script).resource_path == "res://src/lessons/editor_plugins.gd" and scene.get_script().get_base_script().resource_path == "res://src/lessons/asset_registry.gd", "root: editor_plugins.gd, which extends Lesson 30's asset_registry.gd")
	var cairn := scene.get_node("Cairn") as CurvatureMesher
	_expect(cairn != null and cairn.shape != null and cairn.shape.resource_path == "res://data/rocks/cairn.tres", "Cairn: a CurvatureMesher with data/rocks/cairn.tres")
	_expect(cairn.material != null and cairn.material.resource_path == "res://data/rocks/detail_rock_material.tres" and is_equal_approx(cairn.cell_size, 0.08), "Cairn: detail_rock_material.tres, cell size 0.08 m")
	var player := scene.get_node("Player") as Node3D
	var offset := cairn.global_position - player.global_position
	_expect(is_equal_approx(offset.x, -6.0) and absf(offset.z) < 1.0, "Cairn 6 m west of the player's start (offset %s)" % offset)
	var plants := scene.get_node("Plants") as PlantField
	_expect(plants.rocks.size() == 8 and plants.rocks.has(cairn), "Plants: eight rocks, Cairn among them")
	var internal := cairn.get_child_count(true) - cairn.get_child_count(false)
	_expect(internal >= 1 and cairn.get_child_count(false) == 0, "Cairn's mesh lives in %d internal child node(s), none saved" % internal)

	# 2. Plants keep clear of the cairn.
	var frames := 0
	while frames < 8000 and not plants.is_ready():
		await process_frame
		frames += 1
	_expect(plants.is_ready(), "plants placed after %d frames" % frames)
	if plants.is_ready():
		var names := []
		for rock in plants.world.rocks:
			names.append(rock.name)
		_expect(names.has("Cairn"), "the plant world holds a rock named Cairn (%d rocks)" % names.size())
		var to_cairn := cairn.global_transform.affine_inverse()
		var nearest := INF
		var bad := 0
		for result in plants.results:
			for k in result.count():
				var p: Vector3 = result.positions[k]
				var d := cairn.shape.evaluate(to_cairn * p)
				nearest = minf(nearest, d)
				if d < result.layer.rock_clearance:
					bad += 1
		_expect(bad == 0, "no plant within rock_clearance of the cairn's surface (nearest plant %.2f m from it)" % nearest)

	scene.queue_free()
	for i in 3:
		await process_frame
	osc.set_destination(old_host, old_port)


func _check_input_map() -> void:
	_expect(_keys(&"reload_assets") == [KEY_KP_ADD], "Lesson 30 key keypad +")
	_expect(_keys(&"play_voice_line") == [KEY_F11, KEY_KP_ENTER], "Lesson 29 keys F11 and keypad Enter")
	_expect(_keys(&"cycle_wind_strength") == [KEY_DELETE], "Lesson 27 key Delete")
	_expect(_keys(&"cycle_plant_view") == [KEY_HOME] and _keys(&"cycle_plant_layers") == [KEY_END] and _keys(&"toggle_plant_culling") == [KEY_INSERT], "Lesson 26 keys Home, End, Insert")
	_expect(_keys(&"cycle_water_view") == [KEY_PAGEUP] and _keys(&"cycle_water_technique") == [KEY_PAGEDOWN], "Lesson 25 keys PageUp and PageDown")
	_expect(_keys(&"cycle_flow_view") == [KEY_SPACE], "Lesson 24 key Space")
	_expect(_keys(&"step_flow") == [KEY_ENTER] and _keys(&"reset_flow") == [KEY_BACKSPACE], "Lesson 23 keys Return and Backspace")
	_expect(_keys(&"cycle_curvature_map") == [KEY_QUOTELEFT] and _keys(&"cycle_curvature_source") == [KEY_F12], "Lesson 22 keys ` and F12")
	_expect(_keys(&"cycle_halfedge_view") == [KEY_MINUS] and _keys(&"toggle_halfedge_pin") == [KEY_EQUAL], "Lesson 21 keys - and =")
	_expect(_keys(&"cycle_detail_source") == [KEY_BRACKETLEFT] and _keys(&"cycle_detail_blend") == [KEY_BRACKETRIGHT] and _keys(&"cycle_detail_view") == [KEY_APOSTROPHE] and _keys(&"toggle_detail_filter") == [KEY_BACKSLASH], "Lesson 20 keys [ ] ' \\")
	_expect(_keys(&"cycle_time_scale") == [KEY_SLASH] and _keys(&"scrub_time_back") == [KEY_COMMA] and _keys(&"scrub_time_forward") == [KEY_PERIOD] and _keys(&"cycle_sky_model") == [KEY_F10] and _keys(&"toggle_volumetric_fog") == [KEY_SEMICOLON], "Lesson 19 keys / , . F10 ;")
	_expect(_keys(&"cycle_light_preset") == [KEY_F8] and _keys(&"cycle_shadow_bias") == [KEY_F9], "Lesson 18 keys F8, F9")
	_expect(_keys(&"cycle_shading_model") == [KEY_F5] and _keys(&"cycle_light_term") == [KEY_F6] and _keys(&"toggle_lesson_hud") == [KEY_F7], "Lesson 17 keys F5, F6, F7")
	_expect(_has_key(&"toggle_crawl", KEY_F3) and _has_button(&"toggle_crawl", JOY_BUTTON_GUIDE) and _has_key(&"toggle_crawl_debug", KEY_F4), "Lesson 16 keys F3 (and Guide), F4")
	_expect(_has_key(&"toggle_climb", KEY_0) and _has_button(&"toggle_climb", JOY_BUTTON_START) and _keys(&"toggle_climb_debug") == [KEY_F1] and _keys(&"cycle_arm_solver") == [KEY_F2], "Lesson 15 keys 0 (and Start), F1, F2")
	var old: Node = (load(OLD_SCENE) as PackedScene).instantiate()
	var old_plants := old.get_node("Plants") as PlantField
	_expect(old.get_node_or_null("Cairn") == null and old_plants.rocks.size() == 7, "Lesson 30 scene: no Cairn, seven rocks in Plants")
	old.free()


func _keys(action: StringName) -> Array:
	var codes := []
	for event in InputMap.action_get_events(action):
		if event is InputEventKey:
			codes.append((event as InputEventKey).physical_keycode)
		else:
			codes.append(-1)
	return codes


func _has_key(action: StringName, code: Key) -> bool:
	for event in InputMap.action_get_events(action):
		if event is InputEventKey and (event as InputEventKey).physical_keycode == code:
			return true
	return false


func _has_button(action: StringName, button: JoyButton) -> bool:
	for event in InputMap.action_get_events(action):
		if event is InputEventJoypadButton and (event as InputEventJoypadButton).button_index == button:
			return true
	return false


func _expect(condition: bool, message: String) -> void:
	if condition:
		print("  ok    " + message)
	else:
		print("  FAIL  " + message)
		_failures += 1
