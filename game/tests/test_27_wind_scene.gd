extends SceneTree
## Lesson 27: the Lesson 27 scene, headless (no pixels: the dummy renderer
## keeps the list of global shader parameters but not their values;
## tools/wind_gpu.sh reads the values back from the GPU).
##   1. Wiring: Wind (WindDriver, process priority −1, before Plants),
##      Plants (SwayingPlantField, the wind material, one StemResponse per
##      layer), SpatialReporter (FieldWindReporter), WindAudio
##      (WindAudioReporter), HUD/WindLabel.
##   2. Global shader parameters: every name of WindMath.GLOBAL_NAMES is
##      registered with its type after setup; WindDriver keeps the values it
##      sends; the phases move from frame to frame.
##   3. Lesson 24's design: the map is built once SurfaceFlow is ready, on
##      the design mesh's vertices, equal to the design's horizontal
##      vectors; its weight fades to field.design_weight.
##   4. Plants: every MultiMeshInstance3D carries its layer's wind_plant and
##      wind_branch and an extra cull margin; every plant's phase is kept;
##      one sample plant per layer, the nearest to the player; started on
##      the steady state, the integrated oscillator stays near the shader's
##      formula.
##   5. /wind follows the field at the listener: strength |w| / full_speed,
##      azimuth of −w; calm gives strength 0.
##   6. /env/wind: the mean speed |U| and the gust factor g of the field at
##      the listener, foliage and edge in [0, 1], 0 far from plants and
##      rocks; about 10 per second.
##   7. Keys: Delete cycles the four strengths, Shift+Delete the four wind
##      views of the plant material.
##   8. HUD: WindLabel below PlantLabel, with the wind at the player and
##      the audio values at the listener; with Lesson 24's view on, its key
##      line only.
##   9. Input map: Delete keyboard only and unshared; the bindings of
##      Lessons 15-26; the Lesson 26 scene has no wind. The run/main_scene
##      check moved to test_28_score_scene.gd (Lesson 28).
## Run: Godot --headless --path game -s res://tests/test_27_wind_scene.gd

const SCENE := "res://scenes/lessons/27_wind.tscn"
const OLD_SCENE := "res://scenes/lessons/26_plants_from_rules.tscn"
const GLOBAL_TYPES := {
	"vec4": RenderingServer.GLOBAL_VAR_TYPE_VEC4,
	"float": RenderingServer.GLOBAL_VAR_TYPE_FLOAT,
	"sampler2D": RenderingServer.GLOBAL_VAR_TYPE_SAMPLER2D,
}

var _failures := 0


func _initialize() -> void:
	await _check_scene()
	_check_input_map()
	print("test_27_wind_scene: %s" % ("ok" if _failures == 0 else "%d failure(s)" % _failures))
	quit(0 if _failures == 0 else 1)


func _check_scene() -> void:
	var scene: Node = (load(SCENE) as PackedScene).instantiate()
	root.add_child(scene)
	var wind := scene.get_node("Wind") as WindDriver
	var plants := scene.get_node("Plants") as SwayingPlantField
	var spatial := scene.get_node("SpatialReporter") as FieldWindReporter
	var audio := scene.get_node("WindAudio") as WindAudioReporter
	var camera := scene.get_node("Player/CameraPivot/SpringArm3D/Camera3D") as Camera3D

	# 1. Wiring.
	await process_frame
	_expect(wind != null and wind.field != null and wind.field.resource_path.ends_with("valley_wind.tres") and wind.surface_flow == scene.get_node("SurfaceFlow") and wind.process_priority < plants.process_priority and wind.get_index() < plants.get_index(), "Wind: a WindDriver with valley_wind.tres and SurfaceFlow, processed before Plants")
	_expect(plants != null and plants.material.shader.resource_path.ends_with("plant_wind.gdshader") and plants.plant_material.shader == plants.material.shader and plants.wind == wind and plants.sample_near == scene.get_node("Player"), "Plants: a SwayingPlantField drawing with a copy of the wind material; wind and sample_near wired")
	var names := ["grass_sway.tres", "scrub_sway.tres", "tree_sway.tres"]
	var responses_ok := plants.responses.size() == plants.layers.size()
	for k in plants.responses.size():
		responses_ok = responses_ok and plants.responses[k].resource_path.get_file() == names[k]
	_expect(responses_ok, "one StemResponse per layer: grass_sway, scrub_sway, tree_sway")
	_expect(spatial != null and spatial.wind == wind and spatial.listener == camera, "SpatialReporter: a FieldWindReporter reading Wind at the camera")
	_expect(audio != null and audio.wind == wind and audio.listener == camera and audio.plants == plants and scene.get_node("HUD/WindLabel") is Label, "WindAudio: a WindAudioReporter (Wind, camera, Plants); HUD/WindLabel")

	# 2. Globals.
	var registered := RenderingServer.global_shader_parameter_get_list()
	var types_ok := true
	for global_name in WindMath.GLOBAL_NAMES:
		var declared: Dictionary = ProjectSettings.get_setting("shader_globals/" + String(global_name))
		types_ok = types_ok and registered.has(global_name) and RenderingServer.global_shader_parameter_get_type(global_name) == GLOBAL_TYPES[declared["type"]]
	_expect(types_ok, "all %d globals registered with the RenderingServer, with their declared types" % WindMath.GLOBAL_NAMES.size())
	var packed_ok := wind.globals.size() == WindMath.GLOBAL_NAMES.size() - 1 and wind.map_texture != null
	for global_name in WindMath.GLOBAL_NAMES:
		packed_ok = packed_ok and (global_name == &"wind_map" or wind.globals.has(global_name))
	var phase_before: Vector4 = wind.globals[&"wind_phase_a"]
	await process_frame
	await process_frame
	var phase_after: Vector4 = wind.globals[&"wind_phase_a"]
	_expect(packed_ok and phase_after != phase_before, "WindDriver keeps every value it sends (and the map texture); the phases move between frames")

	# Wait for the plants (they wait for the stream, which waits for
	# Lesson 24's design).
	var frames := 0
	while frames < 8000 and not (plants.is_ready() and wind.is_ready()):
		await process_frame
		frames += 1
	_expect(plants.is_ready() and wind.is_ready(), "the design and the plants are ready after %d frames" % frames)
	if not plants.is_ready():
		scene.queue_free()
		return

	# 3. The designed map.
	var flow := wind.surface_flow
	var n := flow.design_mesh.vertices_per_side
	var to_world := flow.terrain.global_transform
	var origin := to_world * flow.design_mesh.halfedges.positions[0]
	var map_ok := wind.design_map.size() == n * n and wind.map_rect.is_equal_approx(Vector4(origin.x, origin.z, flow.design_mesh.spacing, n))
	var worst := 0.0
	for i in n * n:
		var v := to_world.basis * flow.design.field.vectors[i]
		worst = maxf(worst, wind.design_map[i].distance_to(Vector2(v.x, v.z)))
	_expect(map_ok and worst < 1e-5 and wind.map_texture.get_width() == n, "map: %d × %d nodes from (%.0f, %.0f), %.0f m apart, equal to the design's (x, z) vectors" % [n, n, wind.map_rect.x, wind.map_rect.y, wind.map_rect.z])
	var waited := 0
	while waited < 600 and wind.design_weight < wind.field.design_weight:
		await process_frame
		waited += 1
	_expect(is_equal_approx(wind.design_weight, wind.field.design_weight), "the design's weight faded to %.2f" % wind.design_weight)
	var node := Vector2(wind.map_rect.x + 10 * wind.map_rect.z, wind.map_rect.y + 20 * wind.map_rect.z)
	var sample := wind.sample(Vector3(node.x, 0.0, node.y))
	_expect(sample.mean.is_equal_approx(wind.strength() * wind.design_map[10 + 20 * n]) and is_equal_approx(sample.speed(), (sample.mean * (1.0 + sample.gust)).length()), "at a map node with β = 1: U = s M; w = U (1 + g)")

	# 4. Plants.
	var params_ok := true
	var margins_ok := true
	var phases_ok := true
	for k in plants.results.size():
		var values := plants.responses[k].instance_parameters()
		for mmi in plants.results[k].instances:
			for key in values:
				params_ok = params_ok and mmi.get_instance_shader_parameter(key) == values[key]
			margins_ok = margins_ok and mmi.extra_cull_margin > 0.0
		for i in plants.results[k].count():
			var phase := plants.plant_phase(k, i)
			phases_ok = phases_ok and phase >= 0.0 and phase < 1.0
		phases_ok = phases_ok and plants.plant_phase(k, plants.results[k].count() - 1) != plants.plant_phase(k, 0)
	_expect(params_ok, "every MultiMeshInstance3D carries its layer's wind_plant and wind_branch")
	_expect(margins_ok, "every MultiMeshInstance3D has an extra cull margin (grass %.2f m, trees %.2f m)" % [plants.results[0].instances[0].extra_cull_margin, plants.results[2].instances[0].extra_cull_margin])
	_expect(phases_ok, "every plant's phase kept, in [0, 1)")
	var player := scene.get_node("Player") as Node3D
	var nearest_ok := plants.samples.size() == 3
	for s in plants.samples:
		var here := Vector2(player.global_position.x, player.global_position.z)
		var d := Vector2(s.position.x, s.position.z).distance_to(here)
		for p in plants.results[s.layer].positions:
			nearest_ok = nearest_ok and Vector2(p.x, p.z).distance_to(here) >= d - 1e-4
	_expect(nearest_ok, "three sample plants, each the nearest of its layer to the player")
	# Restart the samples on the steady state now that the design has faded
	# in, then let the integrators run.
	plants._pick_samples()
	var tracking := 0.0
	var largest := 0.0
	for f in 120:
		await process_frame
		for s in plants.samples:
			if absf(s.analytic) < plants.max_bend():
				tracking = maxf(tracking, absf(s.oscillator.position - s.analytic))
			largest = maxf(largest, absf(s.analytic))
	_expect(largest > 0.0 and tracking < 0.02 * largest, "integrated sample plants follow the shader's formula over 120 frames (largest difference %.6f rad, bends up to %.3f rad)" % [tracking, largest])

	# 5. /wind from the field.
	wind.time_scale = 0.0
	await _settle()
	var at_listener := wind.sample(camera.global_position)
	var expected_azimuth := ListenerMath.direction_azimuth(camera.global_transform, -Vector3(at_listener.velocity.x, 0.0, at_listener.velocity.y))
	_expect(spatial.field_velocity.is_equal_approx(at_listener.velocity) and is_equal_approx(spatial.wind_strength, FieldWindReporter.strength_of(at_listener.speed(), spatial.full_speed)), "/wind strength %.3f = |w| %.2f m/s / %.0f m/s at the listener" % [spatial.wind_strength, at_listener.speed(), spatial.full_speed])
	_expect(absf(angle_difference(spatial.wind_azimuth, expected_azimuth)) < 1e-3, "/wind azimuth %.3f rad: the direction the field comes from, seen from the listener" % expected_azimuth)

	# 6. /env/wind.
	var state := audio.last_state
	_expect(not state.is_empty() and is_equal_approx(state["speed"], at_listener.mean.length()) and is_equal_approx(state["gust"], at_listener.gust), "/env/wind speed %.2f m/s (the mean |U|) and gust %+.3f: the field at the listener" % [state.get("speed", 0.0), state.get("gust", 0.0)])
	_expect(is_equal_approx(float(state["speed"]) * (1.0 + float(state["gust"])), at_listener.speed()), "/env/wind speed (1 + gust) = |w| %.2f m/s, the u of 27_wind.scd" % at_listener.speed())
	var message := WindAudioReporter.message_for(state)
	_expect(message[0] == "/env/wind" and (message[1] as Array).size() == 4 and float(state["foliage"]) >= 0.0 and float(state["foliage"]) <= 1.0 and float(state["edge"]) >= 0.0 and float(state["edge"]) <= 1.0, "/env/wind ffff; foliage %.2f and edge %.2f in [0, 1]" % [state.get("foliage", 0.0), state.get("edge", 0.0)])
	var far := Vector3(1000.0, 0.0, 1000.0)
	var dense := 0.0
	for p in plants.results[0].positions:
		dense = maxf(dense, audio.foliage_at(p))
	_expect(audio.foliage_at(far) == 0.0 and audio.edge_at(far) == 0.0 and dense > 0.3, "far from everything: foliage 0, edge 0; on a grass plant: foliage up to %.2f" % dense)
	var sends := audio.sends
	for f in 120:
		await physics_frame
	var rate := (audio.sends - sends) / 2.0
	_expect(audio.sender == null or (rate >= 8.0 and rate <= 12.0), "/env/wind at %.1f per second" % rate)

	# 7. Keys. Start: windy (index 2).
	var strengths := []
	for f in 4:
		strengths.append(wind.strength())
		scene._unhandled_input(_key(KEY_DELETE, false))
	_expect(strengths == [2.0, 3.0, 0.0, 1.0] and wind.strength() == 2.0, "Delete: windy, gale, calm, as designed, and around (%s)" % [strengths])
	scene._unhandled_input(_key(KEY_DELETE, false))
	scene._unhandled_input(_key(KEY_DELETE, false))
	await _settle()
	_expect(wind.strength() == 0.0 and spatial.wind_strength == 0.0 and is_zero_approx(float(audio.last_state["speed"])), "calm: /wind strength 0, /env/wind speed 0")
	scene._unhandled_input(_key(KEY_DELETE, false))
	scene._unhandled_input(_key(KEY_DELETE, false))
	var mat := plants.plant_material
	scene._unhandled_input(_key(KEY_DELETE, true))
	_expect(plants.wind_view == SwayingPlantField.WindView.GUST and int(mat.get_shader_parameter("wind_view")) == 1 and wind.strength() == 2.0, "Shift+Delete: wind view 1 (gust factor); the strength stays")
	for f in 3:
		scene._unhandled_input(_key(KEY_DELETE, true))
	_expect(int(mat.get_shader_parameter("wind_view")) == 0, "four wind views cycle back to off")

	# 8. HUD.
	(scene as Node3D).call("_update_hud")
	var label := scene.get_node("HUD/WindLabel") as Label
	var plant_label := scene.get_node("HUD/PlantLabel") as Label
	_expect(label.visible and label.text.contains("wind (Lesson 27)") and label.text.contains("at the player") and label.text.contains("at the camera (listener)") and label.text.contains("sample plants") and label.position.y > plant_label.position.y, "HUD/WindLabel below PlantLabel: keys, the wind at the player, the audio values at the listener, the sample plants")
	flow.cycle_view()
	(scene as Node3D).call("_update_hud")
	_expect(label.text.contains("wind (Lesson 27)") and label.text.count("\n") == 0, "with Lesson 24's view on, WindLabel keeps its key line only")
	while flow.view != SurfaceFlow.View.OFF:
		flow.cycle_view()
	scene.queue_free()
	await process_frame


func _check_input_map() -> void:
	_expect(_keys(&"cycle_wind_strength") == [KEY_DELETE], "Delete bound to cycle_wind_strength, keyboard only")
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
	var taken := []
	for action in InputMap.get_actions():
		if String(action).begins_with("ui_"):
			continue
		if _has_key(action, KEY_DELETE):
			taken.append(action)
	_expect(taken.size() == 1, "Delete carries one action: %s" % [taken])
	var old: Node = (load(OLD_SCENE) as PackedScene).instantiate()
	var old_plants := old.get_node("Plants")
	_expect(old.get_node_or_null("Wind") == null and old.get_node_or_null("WindAudio") == null and old.get_node_or_null("HUD/WindLabel") == null and not (old_plants is SwayingPlantField) and old_plants is PlantField and not (old.get_node("SpatialReporter") is FieldWindReporter), "Lesson 26 scene: no Wind, WindAudio or WindLabel; Plants a plain PlantField; SpatialReporter Lesson 06's")
	old.free()


## Waits until a change of the wind reaches WindAudioReporter.last_state.
##
## Q: Why one process frame and then eight physics ticks?
## A: WindDriver applies a change (a strength, time_scale) in its
##    _process(). The reporter computes last_state only when a message is
##    due, 10 times per second, which is every 6 physics ticks at 60 Hz.
##    Under load several physics ticks can run before the next process
##    frame, so a state computed in them still holds the old wind. After
##    the process frame, eight ticks contain at least one due tick.
func _settle() -> void:
	await process_frame
	for f in 8:
		await physics_frame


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


func _key(code: Key, shift: bool) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.shift_pressed = shift
	event.pressed = true
	return event


func _expect(condition: bool, message: String) -> void:
	if condition:
		print("  ok   ", message)
	else:
		_failures += 1
		print("  FAIL ", message)
