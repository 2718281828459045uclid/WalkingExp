extends SceneTree
## Lesson 28: the Lesson 28 scene, headless, with a local UDP socket in
## place of SuperCollider.
##   1. Wiring: Score (ScoreMapper with score_mapping.tres and its seven
##      inputs, sending through the "Osc" autoload), MusicIn (OscReceiver,
##      port 9000), Beat (BeatFollower reading MusicIn), HUD/ScoreLabel,
##      HUD/BeatPulse.
##   2. The start: nothing is sent while the player falls onto the
##      terrain; on landing, /music/traversal walk once, register and mode
##      at the plain levels of the altitude and the sun elevation.
##   3. /music/controls about 10 times per second, tags fffiii, the values
##      the mapper holds, every control in its range.
##   4. The return channel: MusicIn moved to a free port with listen(); a
##      bundle of /music/beat and /music/bar sent over UDP with a time tag
##      0.15 s ahead waits in Beat and pulses at its tag; chord and mode
##      reach the HUD.
##   5. Once the stream exists, the water distance is finite and the
##      density target includes it.
##   6. HUD: ScoreLabel below WindLabel with the score's lines and the
##      return channel's; StreamLabel and PlantLabel cut to their key lines;
##      with Lesson 24's view on, ScoreLabel's first line only.
##   7. Input map: the bindings of Lessons 15-27 (Lesson 28 adds none);
##      the Lesson 27 scene has no Score, MusicIn or Beat. The
##      run/main_scene check moved to test_29_mix_scene.gd (Lesson 29).
## Run: Godot --headless --path game -s res://tests/test_28_score_scene.gd

const SCENE := "res://scenes/lessons/28_generative_score.tscn"
const OLD_SCENE := "res://scenes/lessons/27_wind.tscn"

var _failures := 0


func _initialize() -> void:
	await _check_scene()
	_check_input_map()
	print("test_28_score_scene: %s" % ("ok" if _failures == 0 else "%d failure(s)" % _failures))
	quit(0 if _failures == 0 else 1)


func _check_scene() -> void:
	# Q: Why redirect the "Osc" autoload before the scene starts?
	# A: ScoreMapper sends /music/traversal on its first tick. With the
	#    autoload pointed at a local socket, the test reads every packet the
	#    scene sends, as sclang would.
	var osc := root.get_node("Osc") as OscSender
	var old_host := osc.host
	var old_port := osc.port
	var listener := PacketPeerUDP.new()
	var out_port := 9350
	while listener.bind(out_port, "127.0.0.1") != OK and out_port < 9400:
		out_port += 1
	osc.set_destination("127.0.0.1", out_port)

	var scene: Node = (load(SCENE) as PackedScene).instantiate()
	root.add_child(scene)
	var score := scene.get_node("Score") as ScoreMapper
	var music_in := scene.get_node("MusicIn") as OscReceiver
	var beat := scene.get_node("Beat") as BeatFollower
	var label := scene.get_node("HUD/ScoreLabel") as Label
	var pulse := scene.get_node("HUD/BeatPulse") as BeatPulse

	# 1. Wiring.
	await process_frame
	_expect(score != null and score.mapping != null and score.mapping.resource_path.ends_with("score_mapping.tres"), "Score: a ScoreMapper with score_mapping.tres")
	_expect(score.player == scene.get_node("Player") and score.climb == scene.get_node("Climb") and score.posture == scene.get_node("Stance") and score.monitor == scene.get_node("BalanceMonitor") and score.day_cycle == scene.get_node("DayCycle") and score.wind == scene.get_node("Wind") and score.stream == scene.get_node("Stream"), "Score reads Player, Climb, Stance, BalanceMonitor, DayCycle, Wind, Stream")
	_expect(score.sender == osc and score.process_physics_priority > score.monitor.process_physics_priority, "Score sends through the Osc autoload and runs after BalanceMonitor")
	_expect(music_in != null and music_in.port == 9000 and music_in.listen_on_ready and (music_in.bound or not music_in.last_error.is_empty()), "MusicIn: an OscReceiver on port 9000 (%s)" % ("bound" if music_in.bound else music_in.last_error))
	_expect(beat != null and beat.receiver == music_in and label != null and pulse != null and pulse.follower == beat, "Beat reads MusicIn; HUD/ScoreLabel; HUD/BeatPulse shows Beat")

	# 2. The start: the first tick with ground under the player.
	var ticks := 0
	while score.traversal_sends == 0 and ticks < 300:
		await physics_frame
		ticks += 1
	var sun := rad_to_deg(score.day_cycle.sun_elevation)
	_expect(score.mode_level == HysteresisLevels.plain_level(sun, score.mapping.mode_thresholds) and score.register_level == HysteresisLevels.plain_level(score.altitude, score.mapping.register_thresholds), "start: sun %.1f° -> %s, feet at %.2f m -> register %s" % [sun, ScoreMapper.MODE_NAMES[score.mode_level], score.altitude, ScoreMapper.REGISTER_NAMES[score.register_level]])
	_expect(score.traversal_sends == 1 and score.traversal == ScoreMapper.Traversal.WALK and score.sends <= 1, "the score starts after %d ticks, when the player lands: /music/traversal walk, no /music/controls before it" % ticks)

	# 3. /music/controls.
	_drain(listener)
	var sends := score.sends
	for f in 120:
		await physics_frame
	var rate := (score.sends - sends) / 2.0
	var messages := _drain(listener)
	var controls: Array = messages.filter(func(m: OscDecoder.Message) -> bool: return m.address == ScoreMapper.CONTROLS_ADDRESS)
	_expect(rate >= 9.0 and rate <= 11.0 and controls.size() >= 18, "/music/controls at %.1f per second; %d packets read" % [rate, controls.size()])
	if not controls.is_empty():
		var last: OscDecoder.Message = controls[-1]
		var a: Array = last.args
		var ranges_ok: bool = last.tags == "fffiii" and a[0] >= 0.0 and a[0] <= 1.0 and a[1] >= 0.0 and a[1] <= 1.0 and a[2] >= 0.0 and a[2] <= 1.0 and a[3] in [-1, 0, 1] and a[4] in [0, 1, 2] and a[5] >= 0 and a[5] <= 5
		_expect(ranges_ok and a[3] == score.register_value() and a[4] == score.mode_level and a[5] == int(score.traversal), "last /music/controls %s: tags fffiii, ranges, the mapper's levels" % [a])

	# 4. The return channel.
	var port := 9400
	while not music_in.listen(port) and port < 9450:
		port += 1
	_expect(music_in.bound and music_in.port == port, "MusicIn moved to port %d with listen()" % port)
	var sender := OscSender.new()
	sender.set_destination("127.0.0.1", port)
	var tag := Time.get_unix_time_from_system() + 0.15
	sender.send_bundle(tag, [["/music/beat", [5, 0, 4, 90.0, 0.15]], ["/music/bar", [5, "V", "dorian"]]])
	var frames := 0
	while beat.beats_received == 0 and frames < 60:
		await process_frame
		frames += 1
	var arrived_early := beat.beats_received == 1 and beat.pulses == 0 and beat.pending_count() == 1
	while beat.pulses == 0 and frames < 300:
		await process_frame
		frames += 1
	var shown_at := Time.get_unix_time_from_system()
	_expect(arrived_early and beat.late == 0, "the beat bundle arrived and waits for its tag")
	_expect(beat.pulses == 1 and absf(beat.pulse_time - tag) < 1e-6 and shown_at >= tag, "it pulsed at its tag (shown %.1f ms after the tag, within a frame)" % ((shown_at - tag) * 1000.0))
	_expect(beat.bar == 5 and beat.chord == "V" and beat.mode_name == "dorian" and beat.latencies.size() == 1, "bar 5, chord V dorian, one latency sample (%.2f ms)" % (beat.latencies[0] * 1000.0 if beat.latencies.size() > 0 else NAN))
	sender.free()

	# 5. Water.
	var waited := 0
	while waited < 8000 and not is_finite(score.water_distance):
		await physics_frame
		waited += 1
	var water := exp(-score.water_distance / score.mapping.water_distance)
	_expect(is_finite(score.water_distance) and score.density_goal >= score.mapping.density_base + score.mapping.water_weight * water - 1e-6, "water %.1f m away after %d ticks; density target %.3f includes 0.3 exp(-d / 6 m) = %.3f" % [score.water_distance, waited, score.density_goal, score.mapping.water_weight * water])

	# 6. HUD.
	(scene as Node3D).call("_update_hud")
	var wind_label := scene.get_node("HUD/WindLabel") as Label
	var stream_label := scene.get_node("HUD/StreamLabel") as Label
	var plant_label := scene.get_node("HUD/PlantLabel") as Label
	_expect(label.visible and pulse.visible and label.text.contains("score (Lesson 28)") and label.text.contains("from SuperCollider (port %d)" % port) and label.text.contains("chord V dorian"), "HUD/ScoreLabel: the controls, the inputs, the return channel")
	_expect(label.position.y > wind_label.position.y and label.position.y + label.size.y <= 720.0 and pulse.position.x > label.position.x + label.size.x, "ScoreLabel below WindLabel, inside 720 px; BeatPulse to its right")
	_expect(not stream_label.text.contains("\n") and not plant_label.text.contains("\n"), "StreamLabel and PlantLabel cut to their key lines")
	var flow := scene.get_node("SurfaceFlow") as SurfaceFlow
	flow.cycle_view()
	(scene as Node3D).call("_update_hud")
	_expect(label.text.contains("score (Lesson 28)") and label.text.count("\n") == 0, "with Lesson 24's view on, ScoreLabel keeps its first line only")
	while flow.view != SurfaceFlow.View.OFF:
		flow.cycle_view()

	scene.queue_free()
	await process_frame
	osc.set_destination(old_host, old_port)
	listener.close()


## Reads every waiting packet on the socket and returns its messages.
func _drain(socket: PacketPeerUDP) -> Array:
	var out := []
	while socket.get_available_packet_count() > 0:
		var result := OscDecoder.decode(socket.get_packet())
		out.append_array(result.messages)
	return out


func _check_input_map() -> void:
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
	_expect(old.get_node_or_null("Score") == null and old.get_node_or_null("MusicIn") == null and old.get_node_or_null("Beat") == null and old.get_node_or_null("HUD/ScoreLabel") == null, "Lesson 27 scene: no Score, MusicIn, Beat or ScoreLabel")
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
		print("  ok   ", message)
	else:
		_failures += 1
		print("  FAIL ", message)
