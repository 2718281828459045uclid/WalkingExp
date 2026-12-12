extends SceneTree
## Lesson 29: the Lesson 29 scene, headless, with a local UDP socket in
## place of SuperCollider.
##   1. The bus layout: the root assigns data/audio/mix_bus_layout.tres and
##      the AudioServer holds it: Master with a hard limiter at -1 dB, Voice,
##      Reverb_<zone> for the four zones of ir_manifest.json, each with an
##      AudioEffectReverb (dry 0, wet 1, no predelay feedback, the zone's
##      predelay), each sending to Master.
##   2. Wiring: four ReverbZones on physics layer 20 with ids 0-3 in
##      ZoneAudio's order and the manifest's names, the open field the
##      default; their collision boxes at the 0.5 contour of each axis;
##      Voice (VoiceLine) with the VoiceSample, ZoneAudio and MusicIn;
##      HUD/MixLabel.
##   3. Zone shares at points of the world, after the scene has set the
##      crawl gap and the climbing face onto the terrain: 1 at the crawl
##      gap's and the hollow's centers, in front of the climbing face, and
##      in the open field at the spawn; along a walk from the hollow's
##      center to the face, shares that sum to 1 and a face share that
##      never falls.
##   4. /env/zone over UDP: bundles of four messages, tags ifs, ids 0-3,
##      shares that sum to 1, 10 bundles in 60 physics ticks.
##   5. The voice: no /mix/ready, so "auto" plays in Godot (the dry player
##      plays, the wet volumes follow the shares); /mix/ready sent to
##      MusicIn over UDP, so "auto" sends /mix/voice 0; F11 plays,
##      Shift+F11 cycles the route.
##   6. HUD: MixLabel shown with LightLabel, below ScoreLabel and above
##      LightLabel; with Lesson 24's view on, its first line only, WaterLabel
##      cut to its key line, and MixLabel still above LightLabel.
##   7. Input map: F11 and keypad Enter for play_voice_line; the bindings of
##      Lessons 15-27 (Lesson 28 adds none); the Lesson 28 scene has no
##      zones, ZoneAudio, Voice or MixLabel. (The run/main_scene check moved
##      to test_30_registry_scene.gd with Lesson 30.)
##   8. The Godot copies of the voice fader and send: VoiceLine's defaults
##      and, in every lesson scene from 29 on, Voice.volume_db and
##      Voice.send_db equal voice_gain_db and voice_send_db of
##      ir_manifest.json.
## Run: Godot --headless --path game -s res://tests/test_29_mix_scene.gd

const SCENE := "res://scenes/lessons/29_mix_and_space.tscn"
const OLD_SCENE := "res://scenes/lessons/28_generative_score.tscn"
const MANIFEST := "res://assets/audio/ir/ir_manifest.json"

var _failures := 0


func _initialize() -> void:
	await _check_scene()
	_check_input_map()
	_check_voice_copies()
	print("test_29_mix_scene: %s" % ("ok" if _failures == 0 else "%d failure(s)" % _failures))
	quit(0 if _failures == 0 else 1)


func _check_scene() -> void:
	var osc := root.get_node("Osc") as OscSender
	var old_host := osc.host
	var old_port := osc.port
	var listener := PacketPeerUDP.new()
	var out_port := 9450
	while listener.bind(out_port, "127.0.0.1") != OK and out_port < 9500:
		out_port += 1
	osc.set_destination("127.0.0.1", out_port)

	var scene: Node = (load(SCENE) as PackedScene).instantiate()
	root.add_child(scene)
	# The root window enters the tree with the main loop: _ready runs then.
	await process_frame
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST))
	var zones_table: Array = manifest["zones"]

	# 1. The bus layout.
	_expect(scene.get("bus_layout") is AudioBusLayout, "the root assigns an AudioBusLayout")
	var limiter := AudioServer.get_bus_effect(0, 0) as AudioEffectHardLimiter if AudioServer.get_bus_effect_count(0) > 0 else null
	_expect(limiter != null and is_equal_approx(limiter.ceiling_db, -1.0), "Master: AudioEffectHardLimiter, ceiling -1 dB")
	_expect(AudioServer.bus_count == 2 + zones_table.size() and AudioServer.get_bus_index(MixBusLayout.VOICE) == 1 and AudioServer.get_bus_send(1) == &"Master", "%d buses: Master, Voice, one reverb per zone" % AudioServer.bus_count)
	var reverbs_ok := true
	for zone: Dictionary in zones_table:
		var bus_name := ReverbZone.bus_name_for(StringName(zone["name"]))
		var index := AudioServer.get_bus_index(bus_name)
		var reverb := MixBusLayout.reverb_on(bus_name)
		reverbs_ok = reverbs_ok and index > 1 and reverb != null and AudioServer.get_bus_send(index) == &"Master" \
			and reverb.dry == 0.0 and reverb.wet == 1.0 and reverb.predelay_feedback == 0.0 \
			and is_equal_approx(reverb.predelay_msec, 1000.0 * float(zone["predelay"]))
	_expect(reverbs_ok, "Reverb_<zone> per manifest zone: AudioEffectReverb dry 0, wet 1, predelay of the zone, no feedback, to Master")

	# 2. Wiring.
	var zone_audio := scene.get_node("ZoneAudio") as ZoneReporter
	var voice := scene.get_node("Voice") as VoiceLine
	var music_in := scene.get_node("MusicIn") as OscReceiver
	var label := scene.get_node("HUD/MixLabel") as Label
	var player := scene.get_node("Player") as Node3D
	var zones_ok := zone_audio != null and zone_audio.zones.size() == zones_table.size() and zone_audio.player == player
	if zones_ok:
		for i in zone_audio.zones.size():
			var z := zone_audio.zones[i]
			var shape := z.get_child(0, true) as CollisionShape3D
			zones_ok = zones_ok and z.zone_id == i and String(z.zone_name) == str(zones_table[i]["name"]) \
				and z.collision_layer == ReverbZone.AUDIO_LAYER and z.collision_mask == 0 and z.is_default == (i == 0) \
				and shape != null and (shape.shape as BoxShape3D).size.is_equal_approx(2.0 * z.shape_half_extents())
	_expect(zones_ok, "ZoneAudio: four ReverbZones, ids 0-3, the manifest's names, layer 20, boxes at the 0.5 contour of each axis, the open field default")
	_expect(scene.get_node_or_null("CrawlGap/ReverbZone") == zone_audio.zones[1] and scene.get_node_or_null("HollowFog/ReverbZone") == zone_audio.zones[2] and scene.get_node_or_null("ClimbFace/ReverbZone") == zone_audio.zones[3], "the zones are children of the crawl gap, the hollow's fog and the climbing face")
	_expect(voice != null and voice.sample is VoiceSample and voice.sample.stream is AudioStreamWAV and voice.sample.sample_index == 0 and voice.zone_reporter == zone_audio and voice.receiver == music_in and voice.players().size() == 1 + zones_table.size(), "Voice: VoiceLine with the VoiceSample (an AudioStreamWAV, index 0), ZoneAudio, MusicIn; one dry and %d wet players" % zones_table.size())
	_expect(label != null, "HUD/MixLabel")

	# 3. Shares at points. The crawl gap and the face sit on the terrain
	#    after the first frames (Lessons 15 and 16 set their heights).
	for i in 10:
		await physics_frame
	var gap := zone_audio.zones[1]
	var hollow := zone_audio.zones[2]
	var face := zone_audio.zones[3]
	_expect(_close(zone_audio.shares_at(gap.global_position), [0.0, 1.0, 0.0, 0.0]), "crawl gap center: crawl gap 1 (%s)" % [zone_audio.shares_at(gap.global_position)])
	_expect(_close(zone_audio.shares_at(hollow.global_position), [0.0, 0.0, 1.0, 0.0]), "hollow center: hollow 1")
	_expect(_close(zone_audio.shares_at(face.global_position), [0.0, 0.0, 0.0, 1.0]), "in front of the climbing face: face 1 over the hollow")
	_expect(_close(zone_audio.shares_at(player.global_position), [1.0, 0.0, 0.0, 0.0]), "spawn: open field 1")
	var walk_ok := true
	var last_face := -1.0
	for k in 21:
		var p := hollow.global_position.lerp(face.global_position, k / 20.0)
		var s := zone_audio.shares_at(p)
		walk_ok = walk_ok and absf(s[0] + s[1] + s[2] + s[3] - 1.0) < 1e-9 and s[3] >= last_face - 1e-12
		last_face = s[3]
	_expect(walk_ok, "hollow center to face: shares sum to 1, the face's share never falls")

	# 4. /env/zone over UDP.
	_drain(listener)
	for i in 60:
		await physics_frame
	var messages := _drain(listener).filter(func(m: OscDecoder.Message) -> bool: return m.address == "/env/zone")
	var bundles := messages.size() / 4
	var env_ok := messages.size() >= 4 and messages.size() % 4 == 0
	if env_ok:
		var last := messages.slice(messages.size() - 4)
		var total := 0.0
		for i in 4:
			var m: OscDecoder.Message = last[i]
			env_ok = env_ok and m.tags == "ifs" and m.args[0] == i and m.args[2] == String(zone_audio.zones[i].zone_name)
			total += float(m.args[1])
		env_ok = env_ok and absf(total - 1.0) < 1e-6
	_expect(env_ok and absi(bundles - 10) <= 1, "/env/zone: %d bundles in 60 ticks, four messages each, tags ifs, shares summing to 1" % bundles)

	# 5. The voice.
	_expect(not voice.supercollider_ready() and voice.engine_now() == VoiceLine.Route.GODOT, "no /mix/ready: auto plays in Godot")
	scene._unhandled_input(_key(KEY_F11, false))
	await process_frame
	var dry := voice.players()[0]
	var wet_open := voice.players()[1]
	var wet_gap := voice.players()[2]
	_expect(voice.plays_godot == 1 and dry.playing and dry.bus == MixBusLayout.VOICE and is_equal_approx(dry.volume_db, voice.volume_db), "F11: the dry player plays on Voice at the fader")
	_expect(wet_open.bus == &"Reverb_open_field" and is_equal_approx(wet_open.volume_db, voice.volume_db + voice.send_db) and wet_gap.volume_db == VoiceLine.SILENT_DB, "wet players: open field at fader + send (share 1), crawl gap silent")
	var port := 9500
	while not music_in.listen(port) and port < 9550:
		port += 1
	var sender := OscSender.new()
	sender.set_destination("127.0.0.1", port)
	sender.send("/mix/ready", [4, 1])
	var frames := 0
	while not voice.supercollider_ready() and frames < 60:
		await process_frame
		frames += 1
	_expect(voice.supercollider_ready() and voice.engine_now() == VoiceLine.Route.SUPERCOLLIDER, "/mix/ready over UDP: auto plays in SuperCollider")
	_drain(listener)
	scene._unhandled_input(_key(KEY_F11, false))
	await process_frame
	var played := _drain(listener).filter(func(m: OscDecoder.Message) -> bool: return m.address == "/mix/voice")
	_expect(played.size() == 1 and played[0].tags == "i" and played[0].args[0] == 0 and voice.plays_supercollider == 1, "F11: /mix/voice 0 (tags i)")
	scene._unhandled_input(_key(KEY_F11, true))
	_expect(voice.route == VoiceLine.Route.SUPERCOLLIDER, "Shift+F11: route auto -> SuperCollider")
	scene._unhandled_input(_key(KEY_F11, true))
	scene._unhandled_input(_key(KEY_F11, true))
	_expect(voice.route == VoiceLine.Route.AUTO, "Shift+F11 twice more: Godot, auto")
	sender.free()

	# 6. HUD.
	(scene as Node3D).call("_update_hud")
	var light_label := scene.get_node("HUD/LightLabel") as Label
	_expect(label.visible == light_label.visible and label.text.contains("mix (Lesson 29)") and label.text.contains("open_field 1.00") and label.text.contains("voice [F11]"), "HUD/MixLabel: zones, bundles, the voice's route")
	var score_label := scene.get_node("HUD/ScoreLabel") as Label
	# The headless window is not 1280 x 720; LightLabel's top in such a
	# window is 720 - 16 (its bottom margin) - its height.
	var light_top := 720.0 - 16.0 - light_label.size.y
	_expect(label.position.y >= score_label.position.y + score_label.size.y and label.position.y + label.size.y <= light_top, "MixLabel below ScoreLabel (%.0f px), above LightLabel's top in 720 px (%.0f px)" % [label.position.y, light_top])
	var flow := scene.get_node("SurfaceFlow") as SurfaceFlow
	flow.cycle_view()
	(scene as Node3D).call("_update_hud")
	_expect(label.text.contains("mix (Lesson 29)") and label.text.count("\n") == 0, "with Lesson 24's view on, MixLabel keeps its first line only")
	var water_label := scene.get_node("HUD/WaterLabel") as Label
	light_top = 720.0 - 16.0 - light_label.size.y
	_expect(water_label.visible and water_label.text.begins_with("water (Lesson 24)") and water_label.text.count("\n") == 0 and label.position.y >= score_label.position.y + score_label.size.y and label.position.y + label.size.y <= light_top, "with Lesson 24's view on, WaterLabel keeps its key line; MixLabel below ScoreLabel (%.0f px), above LightLabel's top in 720 px (%.0f px)" % [label.position.y, light_top])
	while flow.view != SurfaceFlow.View.OFF:
		flow.cycle_view()

	scene.queue_free()
	# Q: Why three frames?
	# A: The audio thread releases the voice's playbacks after the players
	#    leave the tree; quitting sooner reports them as leaked.
	for i in 3:
		await process_frame
	osc.set_destination(old_host, old_port)
	listener.close()


func _drain(socket: PacketPeerUDP) -> Array:
	var out := []
	while socket.get_available_packet_count() > 0:
		var result := OscDecoder.decode(socket.get_packet())
		out.append_array(result.messages)
	return out


func _check_input_map() -> void:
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
	_expect(old.get_node_or_null("ZoneAudio") == null and old.get_node_or_null("Voice") == null and old.get_node_or_null("Zones") == null and old.get_node_or_null("CrawlGap/ReverbZone") == null and old.get_node_or_null("HUD/MixLabel") == null and old.get("bus_layout") == null, "Lesson 28 scene: no zones, ZoneAudio, Voice, MixLabel or bus layout")
	old.free()


# Q: Why compare the scenes with the manifest?
# A: The voice fader and send have one source, mix.families in
#    29_mix.scd. tools/mix_assets.sh copies them into ir_manifest.json, and
#    the scenes' Voice nodes hold copies that no tool rewrites. After a
#    change to mix.families and a rerun of mix_assets.sh, this check fails
#    until every copy follows, so the Godot route cannot keep an old level
#    while SuperCollider plays the new one.
func _check_voice_copies() -> void:
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST))
	var gain := float(manifest["voice_gain_db"])
	var send := float(manifest["voice_send_db"])
	var checked: Array[String] = ["defaults"]
	var wrong: Array[String] = []
	var plain := VoiceLine.new()
	if not (is_equal_approx(plain.volume_db, gain) and is_equal_approx(plain.send_db, send)):
		wrong.append("VoiceLine defaults (%.2f, %.2f)" % [plain.volume_db, plain.send_db])
	plain.free()
	for file in DirAccess.get_files_at("res://scenes/lessons"):
		if not file.ends_with(".tscn") or file.left(2).to_int() < 29:
			continue
		var scene: Node = (load("res://scenes/lessons/" + file) as PackedScene).instantiate()
		var voice := scene.get_node_or_null("Voice") as VoiceLine
		if voice != null:
			checked.append(file.left(2))
			if not (is_equal_approx(voice.volume_db, gain) and is_equal_approx(voice.send_db, send)):
				wrong.append("%s (%.2f, %.2f)" % [file, voice.volume_db, voice.send_db])
		scene.free()
	_expect(checked.size() >= 6 and wrong.is_empty(), "Voice fader %.1f dB and send %.1f dB of the manifest: VoiceLine %s%s" % [gain, send, ", ".join(checked), "" if wrong.is_empty() else "; different: " + ", ".join(wrong)])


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


func _close(values: PackedFloat64Array, expected: Array) -> bool:
	if values.size() != expected.size():
		return false
	for i in values.size():
		if absf(values[i] - float(expected[i])) > 1e-6:
			return false
	return true


func _expect(condition: bool, message: String) -> void:
	if condition:
		print("  ok   ", message)
	else:
		print("  FAIL ", message)
		_failures += 1
