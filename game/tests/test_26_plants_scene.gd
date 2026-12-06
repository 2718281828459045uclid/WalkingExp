extends SceneTree
## Lesson 26: the Lesson 26 scene, headless (no pixels; tools/render_check.sh
## shows the plants, tools/plant_perf.sh measures their frame time).
##   1. Wiring: Plants has the Terrain, SurfaceFlow, Stream, seven rocks,
##      seven keep-clear nodes, three layers (grass, scrub, trees) and the
##      plant material; HUD/PlantLabel.
##   2. The plants wait for the stream, then compute on a worker task.
##   3. Every layer keeps some candidates, and each rule removes some.
##   4. No kept plant stands in the water, inside a rock or in a keep-clear
##      box, and none on a slope steeper than its layer allows.
##   5. Instances: one MultiMeshInstance3D per chunk, variant and level of
##      detail, all internal children; instance counts add up; the meshes
##      carry UV2 and CUSTOM0; visibility ranges follow the layers.
##   6. Keys: Home cycles the six views (plant_view), End the layer sets,
##      Insert the distance culling.
##   7. The same seeds place the same plants again (threaded off).
##   8. The HUD: PlantLabel lists the layers; WaterLabel hidden while
##      Lesson 24's view is off; with that view on, PlantLabel keeps its key
##      line only.
##   9. Input map: Home, End and Insert keyboard only and unshared; the
##      bindings of Lessons 15-25; the Lesson 25 scene has no Plants. The
##      run/main_scene check moved to test_27_wind_scene.gd (Lesson 27).
## Run: Godot --headless --path game -s res://tests/test_26_plants_scene.gd

const SCENE := "res://scenes/lessons/26_plants_from_rules.tscn"
const OLD_SCENE := "res://scenes/lessons/25_flowing_water.tscn"

var _failures := 0


func _initialize() -> void:
	await _check_scene()
	_check_input_map()
	print("test_26_plants_scene: %s" % ("ok" if _failures == 0 else "%d failure(s)" % _failures))
	quit(0 if _failures == 0 else 1)


func _check_scene() -> void:
	var scene: Node = (load(SCENE) as PackedScene).instantiate()
	root.add_child(scene)
	var plants := scene.get_node("Plants") as PlantField
	var stream := scene.get_node("Stream") as StreamSurface

	# 1. Wiring.
	await process_frame
	_expect(plants.terrain == scene.get_node("Terrain") and plants.surface_flow == scene.get_node("SurfaceFlow") and plants.stream == stream, "Plants: Terrain, SurfaceFlow, Stream")
	_expect(plants.rocks.size() == 7 and plants.rocks.has(scene.get_node("StreamStones")) and plants.rocks.has(scene.get_node("Weathered")) and plants.keep_clear.size() == 7 and plants.keep_clear.has(scene.get_node("CrawlGap")) and plants.keep_clear.has(scene.get_node("Slab")), "seven rocks, seven keep-clear nodes (ClimbFace, CrawlGap, Slab, ...)")
	var titles := []
	for layer in plants.layers:
		titles.append(layer.title)
	_expect(titles == ["grass", "scrub", "trees"] and plants.layers[1].model is LSystemPlant and plants.layers[2].model is ColonizedPlant and plants.layers[0].model is GrassClump, "layers grass (GrassClump), scrub (LSystemPlant), trees (ColonizedPlant)")
	_expect(plants.material != null and plants.plant_material != plants.material and scene.get_node("HUD/PlantLabel") is Label, "a copy of the plant material; HUD/PlantLabel")

	# 2. Waits for the stream, then a worker task.
	var frames := 0
	var busy_frames := 0
	var early := false
	while frames < 8000 and not plants.is_ready():
		await process_frame
		frames += 1
		if plants.busy:
			busy_frames += 1
			early = early or not stream.is_ready()
	_expect(plants.is_ready() and not early and busy_frames > 0, "plants placed after the stream, on a worker task for %d frames" % busy_frames)
	if not plants.is_ready():
		scene.queue_free()
		return

	# 3. Counts per rule.
	for result in plants.results:
		var r := result.reasons
		var sum := 0
		for v in r:
			sum += v
		_expect(sum == result.candidates and r[PlantLayer.Reason.KEPT] == result.count() and result.count() > 0, "%s: %d of %d candidates kept; reasons add up" % [result.layer.title, result.count(), result.candidates])
		_expect(r[PlantLayer.Reason.PATH] > 0 and r[PlantLayer.Reason.WATER] > 0 and r[PlantLayer.Reason.ROCK] > 0 and r[PlantLayer.Reason.SLOPE] > 0, "%s: path %d, water %d, rock %d, slope %d removed" % [result.layer.title, r[1], r[2], r[3], r[4]])

	# 4. No plant in the water, in a rock, on a path or too steep. The
	#    world's exact queries answer for each kept plant's ground point.
	var world := plants.world
	var to_terrain := plants.terrain.global_transform.affine_inverse()
	for result in plants.results:
		var layer := result.layer
		var bad := 0
		for k in result.count():
			var local := to_terrain * result.positions[k]
			var p := Vector2(local.x, local.z)
			var h := world.field.height(p)
			var on_path := false
			for box in world.clear_boxes:
				on_path = on_path or box.has_point(p)
			if world.water_distance_exact(p) < layer.water_clearance or world.rock_distance_exact(p, h) < layer.rock_clearance or on_path or result.slopes[k] > layer.max_slope_degrees:
				bad += 1
		_expect(bad == 0, "%s: no plant within water_clearance of the water, rock_clearance of a rock, in a keep-clear box, or above max_slope_degrees (%d bad)" % [layer.title, bad])
	var player_start := (scene.get_node("Player") as Node3D).global_position
	var nearest := INF
	for result in plants.results:
		for p in result.positions:
			nearest = minf(nearest, Vector2(p.x, p.z).distance_to(Vector2(player_start.x, player_start.z)))
	_expect(nearest > 0.3, "no plant on the player's starting point (nearest %.2f m)" % nearest)

	# 5. Instances.
	var counted := 0
	var all_internal := true
	var ranges_ok := true
	for result in plants.results:
		var layer := result.layer
		_expect(result.holder != null and result.holder.get_parent() == plants and plants.get_children().find(result.holder) < 0, "%s: holder is an internal child (never saved into the scene)" % layer.title)
		for mmi in result.instances:
			all_internal = all_internal and mmi.get_parent() == result.holder and result.holder.get_children().find(mmi) < 0
			var lod: int = mmi.get_meta(&"lod")
			if lod == 0:
				counted += mmi.multimesh.instance_count
				var end := layer.lod_distance if layer.lod_distance > 0.0 else layer.visibility_end
				ranges_ok = ranges_ok and is_zero_approx(mmi.visibility_range_begin) and is_equal_approx(mmi.visibility_range_end, end)
			else:
				ranges_ok = ranges_ok and is_equal_approx(mmi.visibility_range_begin, layer.lod_distance) and is_equal_approx(mmi.visibility_range_end, layer.visibility_end)
			ranges_ok = ranges_ok and mmi.multimesh.use_colors and mmi.multimesh.use_custom_data and mmi.material_override == plants.plant_material
	_expect(all_internal, "every MultiMeshInstance3D is an internal child of its layer's holder")
	_expect(counted == plants.total_instances(), "near-level MultiMeshes hold %d instances, the kept plants" % counted)
	_expect(ranges_ok, "visibility ranges: near level 0 .. lod_distance (or visibility_end), far level lod_distance .. visibility_end; colors and custom data on")
	var mesh := plants.results[1].meshes[0][0] as ArrayMesh
	var format := mesh.surface_get_format(0)
	_expect((format & Mesh.ARRAY_FORMAT_TEX_UV2) != 0 and (format & Mesh.ARRAY_FORMAT_CUSTOM0) != 0 and (format & Mesh.ARRAY_FORMAT_COLOR) != 0, "scrub mesh: COLOR, UV2 and CUSTOM0 (the encoding for Lesson 27)")
	var moist_ok := true
	for result in plants.results:
		for m in result.moistures:
			moist_ok = moist_ok and m >= 0.0 and m <= 1.0
	_expect(moist_ok, "instance moisture in [0, 1]")

	# 6. Keys.
	var mat := plants.plant_material
	scene._unhandled_input(_key(KEY_HOME))
	_expect(int(mat.get_shader_parameter("plant_view")) == 1, "Home: view 1 (root weight)")
	for n in 5:
		scene._unhandled_input(_key(KEY_HOME))
	_expect(int(mat.get_shader_parameter("plant_view")) == 0, "six views cycle back to lit")
	scene._unhandled_input(_key(KEY_END))
	_expect(plants.results[0].holder.visible and not plants.results[1].holder.visible and not plants.results[2].holder.visible, "End: grass alone")
	for n in 3:
		scene._unhandled_input(_key(KEY_END))
	var none := true
	for result in plants.results:
		none = none and not result.holder.visible
	_expect(none, "End four times: none")
	scene._unhandled_input(_key(KEY_END))
	var far := plants.results[1].instances.filter(func(m: MultiMeshInstance3D) -> bool: return m.get_meta(&"lod") == 1)
	scene._unhandled_input(_key(KEY_INSERT))
	var off_ok := not plants.culling
	for mmi in plants.results[1].instances:
		var lod: int = mmi.get_meta(&"lod")
		off_ok = off_ok and is_zero_approx(mmi.visibility_range_end) and mmi.visible == (lod == 0)
	_expect(off_ok and far.size() > 0, "Insert: culling off; near level drawn at every distance, far level hidden")
	scene._unhandled_input(_key(KEY_INSERT))
	_expect(plants.culling and (far[0] as MultiMeshInstance3D).visible, "Insert again: culling on, far level back")

	# 7. Determinism: place the scrub again on the main thread.
	var again := plants.place(plants.layers[1])
	_expect(again.positions == plants.results[1].positions and again.variants == plants.results[1].variants, "the same seeds place the same %d scrub plants again" % again.count())

	# 8. HUD.
	(scene as Node3D).call("_update_hud")
	var label := scene.get_node("HUD/PlantLabel") as Label
	_expect(label.visible and label.text.contains("plants (Lesson 26)") and label.text.contains("grass:") and label.text.contains("trees:"), "HUD/PlantLabel shows the layers")
	var water_label := scene.get_node("HUD/WaterLabel") as Label
	_expect(not water_label.visible, "WaterLabel hidden while Lesson 24's view is off")
	# With Lesson 24's view on, WaterLabel returns and PlantLabel keeps its
	# key line only, so that it stays above LightLabel.
	var flow := scene.get("_surface_flow") as SurfaceFlow
	flow.cycle_view()
	(scene as Node3D).call("_update_hud")
	_expect(water_label.visible and label.text.contains("plants (Lesson 26)") and not label.text.contains("grass:") and label.text.count("\n") == 0, "Space: WaterLabel back, PlantLabel shows its key line only")
	while flow.view != SurfaceFlow.View.OFF:
		flow.cycle_view()
	(scene as Node3D).call("_update_hud")
	_expect(not water_label.visible and label.text.contains("grass:"), "Lesson 24's view off again: the plant counts return")
	scene.queue_free()
	await process_frame


func _check_input_map() -> void:
	_expect(_keys(&"cycle_plant_view") == [KEY_HOME] and _keys(&"cycle_plant_layers") == [KEY_END] and _keys(&"toggle_plant_culling") == [KEY_INSERT], "Home, End, Insert bound to cycle_plant_view, cycle_plant_layers, toggle_plant_culling, keyboard only")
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
	for code in [KEY_HOME, KEY_END, KEY_INSERT]:
		var taken := []
		for action in InputMap.get_actions():
			if String(action).begins_with("ui_"):
				continue
			if _has_key(action, code):
				taken.append(action)
		_expect(taken.size() == 1, "%s carries one action: %s" % [OS.get_keycode_string(code), taken])
	var old: Node = (load(OLD_SCENE) as PackedScene).instantiate()
	_expect(old.get_node_or_null("Plants") == null and old.get_node_or_null("HUD/PlantLabel") == null, "Lesson 25 scene: no Plants, no PlantLabel")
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


func _key(code: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = true
	return event


func _expect(condition: bool, message: String) -> void:
	if condition:
		print("  ok   ", message)
	else:
		_failures += 1
		print("  FAIL ", message)
