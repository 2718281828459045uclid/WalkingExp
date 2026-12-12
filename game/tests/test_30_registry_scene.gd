extends SceneTree
## Lesson 30: the Lesson 30 scene, headless. The registry's override folder
## is moved to user://lesson30_scene_test/ before the scene enters the tree,
## so files in the real override folder do not change the result; the
## folder is removed at the end. Polling is off (hot_reload = false) until
## the key checks: the test passes its own clock to poll(now).
##   1. Wiring: Assets (AssetRegistry) with data/assets/asset_manifest.tres;
##      the manifest's objects are the ones the scene's nodes hold (Terrain
##      material, Voice sample and its stream, the ripple normal in the
##      Stream's material copy, ScoreMapper's mapping); three bindings, all
##      resolved; Voice is a SwappableVoiceLine; nine files watched (seven
##      reload files, two imported sources); no override, nothing missing.
##   2. An override .wav dropped into the folder: applied one poll after it
##      settles, written into Voice.sample.stream by the binding; F11 (Godot
##      route) hands it to the five players once; removing the file restores
##      the project's sample. A reload of voice_line in place (whose file
##      names the project's .wav) does not undo the override, nor does an
##      override of voice_line that comes and goes (its removal loads the
##      project file into the VoiceSample the Voice holds).
##   3. Keys: keypad + reloads all seven names in place; Shift+keypad +
##      pauses and resumes polling.
##   4. HUD: AssetLabel shown with LightLabel, below MixLabel, above
##      LightLabel's top in 720 px; with Lesson 24's view on, its first line,
##      still between MixLabel and LightLabel's top.
##   5. Input map: keypad + for reload_assets; the bindings of Lessons 15-29;
##      the Lesson 29 scene has no Assets and no AssetLabel, and a plain
##      VoiceLine. (The run/main_scene check moved to
##      test_31_editor_scene.gd with Lesson 31.)
## Run: Godot --headless --path game -s res://tests/test_30_registry_scene.gd

const SCENE := "res://scenes/lessons/30_asset_registry.tscn"
const OLD_SCENE := "res://scenes/lessons/29_mix_and_space.tscn"
const FOLDER := "user://lesson30_scene_test"

var _failures := 0


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(FOLDER)
	await _check_scene()
	_check_input_map()
	for f in DirAccess.get_files_at(FOLDER):
		DirAccess.remove_absolute(FOLDER.path_join(f))
	DirAccess.remove_absolute(FOLDER)
	_expect(not DirAccess.dir_exists_absolute(FOLDER), "user://lesson30_scene_test removed")
	print("test_30_registry_scene: %s" % ("ok" if _failures == 0 else "%d failure(s)" % _failures))
	quit(0 if _failures == 0 else 1)


func _check_scene() -> void:
	var osc := root.get_node("Osc") as OscSender
	var old_host := osc.host
	var old_port := osc.port
	osc.set_destination("127.0.0.1", 9599)

	var scene: Node = (load(SCENE) as PackedScene).instantiate()
	var assets := scene.get_node("Assets") as AssetRegistry
	assets.override_folder = FOLDER
	# The test drives the registry's clock; _process() must not poll on the
	# system clock in between. Section 3 turns polling on for the keys.
	assets.hot_reload = false
	root.add_child(scene)
	await process_frame

	# 1. Wiring.
	var manifest := assets.manifest
	var voice := scene.get_node("Voice") as SwappableVoiceLine
	var stream := scene.get_node("Stream") as StreamSurface
	var terrain := scene.get_node("Terrain") as Terrain
	var score := scene.get_node("Score") as ScoreMapper
	_expect(manifest != null and manifest.resource_path == "res://data/assets/asset_manifest.tres" and manifest.names().size() == 7, "Assets: the manifest of data/assets/, seven names")
	_expect(voice != null, "Voice is a SwappableVoiceLine")
	_expect(assets.resolve(&"terrain_material") == terrain.material and assets.resolve(&"terrain_field") == terrain.field, "terrain_material, terrain_field: the Terrain's objects")
	_expect(assets.resolve(&"voice_line") == voice.sample and assets.resolve(&"vo_murmur_01") == voice.sample.stream and voice.players()[0].stream == voice.sample.stream, "voice_line, vo_murmur_01: the Voice's sample and stream")
	_expect(assets.resolve(&"tex_water_ripple_normal") == stream.water_material.get_shader_parameter("ripple_normal") and assets.resolve(&"water_material") == stream.material and stream.water_material != stream.material, "ripple normal shared by the Stream's copy; water_material is the original, not the copy")
	_expect(assets.resolve(&"score_mapping") == score.mapping, "score_mapping: the ScoreMapper's mapping")
	_expect(assets.bindings.size() == 3 and assets.unresolved_bindings.is_empty(), "three bindings, all resolved")
	_expect(assets.watched_files().size() == 9 and assets.overrides().is_empty() and assets.missing.is_empty() and not assets.exported_build, "nine files watched, no override, nothing missing (%d)" % assets.watched_files().size())

	# 2. An override .wav.
	var original := voice.sample.stream
	var sound := AudioStreamWAV.new()
	sound.format = AudioStreamWAV.FORMAT_16_BITS
	sound.mix_rate = 48000
	var bytes := PackedByteArray()
	bytes.resize(19200)
	sound.data = bytes
	sound.save_to_wav(ProjectSettings.globalize_path(FOLDER.path_join("vo_murmur_01.wav")))
	var t := 1000.0
	assets.poll(t)
	_expect(voice.sample.stream == original, "first poll: the new file waits")
	assets.poll(t + 0.25)
	var swapped := voice.sample.stream as AudioStreamWAV
	_expect(swapped != original and is_equal_approx(swapped.get_length(), 0.2) and assets.overrides() == [&"vo_murmur_01"], "second poll: the override in Voice.sample.stream (%.2f s)" % swapped.get_length())
	_expect(voice.players()[0].stream == original, "the players still hold the old stream (copied in _ready)")
	voice.route = VoiceLine.Route.GODOT
	scene._unhandled_input(_key(KEY_F11, false))
	var all_new := true
	for p in voice.players():
		all_new = all_new and p.stream == swapped
	_expect(all_new and voice.stream_swaps == 1, "F11: the five players receive the new stream, one swap")
	scene._unhandled_input(_key(KEY_F11, false))
	_expect(voice.stream_swaps == 1, "F11 again: no second swap")
	assets.reload(&"voice_line")
	_expect(voice.sample.stream != original and voice.sample.stream == assets.resolve(&"vo_murmur_01"), "voice_line reloaded in place (its file names the project's .wav): the binding writes the override back")
	for p in voice.players():
		p.stop()
	# An override of voice_line: a new VoiceSample that no binding writes,
	# so the Voice keeps the manifest's VoiceSample and the .wav override.
	var sample := voice.sample
	var sample_file := FileAccess.open(FOLDER.path_join("voice_line.tres"), FileAccess.WRITE)
	sample_file.store_string(FileAccess.get_file_as_string("res://data/audio/vo_murmur_01.tres"))
	sample_file.close()
	assets.poll(t + 0.5)
	assets.poll(t + 0.75)
	_expect(assets.overrides() == [&"vo_murmur_01", &"voice_line"] and assets.resolve(&"voice_line") != sample and voice.sample == sample and voice.sample.stream == swapped, "voice_line override applied: the Voice keeps its VoiceSample and the .wav override")
	# Its removal loads data/audio/vo_murmur_01.tres into the VoiceSample,
	# which sets stream to the project's .wav; the binding writes it back.
	var replaced_before := assets.replace_count
	DirAccess.remove_absolute(FOLDER.path_join("voice_line.tres"))
	assets.poll(t + 1.0)
	_expect(assets.overrides() == [&"vo_murmur_01"] and assets.resolve(&"voice_line") == sample and assets.replace_count - replaced_before == 1 and assets.last_name == &"voice_line", "voice_line override removed: the manifest's VoiceSample back, one replacement")
	_expect(voice.sample.stream == swapped and assets.unresolved_bindings.is_empty(), "after that removal the .wav override is still in Voice.sample.stream")
	DirAccess.remove_absolute(FOLDER.path_join("vo_murmur_01.wav"))
	assets.poll(t + 1.25)
	_expect(voice.sample.stream == original and assets.overrides().is_empty(), "file removed: the project's sample is back")
	voice.route = VoiceLine.Route.AUTO

	# 3. Keys.
	assets.hot_reload = true
	var before := assets.reload_count
	scene._unhandled_input(_key(KEY_KP_ADD, false))
	_expect(assets.reload_count - before == 7 and assets.resolve(&"terrain_material") == terrain.material, "keypad +: seven names reloaded in place")
	scene._unhandled_input(_key(KEY_KP_ADD, true))
	_expect(not assets.hot_reload, "Shift+keypad +: polling paused")
	scene._unhandled_input(_key(KEY_KP_ADD, true))
	_expect(assets.hot_reload, "Shift+keypad + again: polling resumed")

	# 4. HUD.
	(scene as Node3D).call("_update_hud")
	var label := scene.get_node("HUD/AssetLabel") as Label
	var mix_label := scene.get_node("HUD/MixLabel") as Label
	var light_label := scene.get_node("HUD/LightLabel") as Label
	_expect(label.visible == light_label.visible and label.text.contains("assets (Lesson 30)") and label.text.contains("7 names") and label.text.count("\n") == 2, "AssetLabel: three lines, shown with LightLabel")
	var light_top := 720.0 - 16.0 - light_label.size.y
	_expect(label.position.y >= mix_label.position.y + mix_label.size.y and label.position.y + label.size.y <= light_top, "AssetLabel below MixLabel (%.0f px), above LightLabel's top in 720 px (%.0f px)" % [label.position.y, light_top])
	var flow := scene.get_node("SurfaceFlow") as SurfaceFlow
	flow.cycle_view()
	(scene as Node3D).call("_update_hud")
	_expect(label.text.contains("assets (Lesson 30)") and label.text.count("\n") == 0, "with Lesson 24's view on, the first line only")
	light_top = 720.0 - 16.0 - light_label.size.y
	_expect(label.position.y >= mix_label.position.y + mix_label.size.y and label.position.y + label.size.y <= light_top, "with Lesson 24's view on (WaterLabel cut by Lesson 29): AssetLabel below MixLabel (%.0f px), above LightLabel's top in 720 px (%.0f px)" % [label.position.y, light_top])
	while flow.view != SurfaceFlow.View.OFF:
		flow.cycle_view()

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
	var old_voice := old.get_node("Voice")
	_expect(old.get_node_or_null("Assets") == null and old.get_node_or_null("HUD/AssetLabel") == null and old_voice is VoiceLine and not (old_voice is SwappableVoiceLine), "Lesson 29 scene: no Assets, no AssetLabel, a plain VoiceLine")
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
		print("  FAIL ", message)
		_failures += 1
