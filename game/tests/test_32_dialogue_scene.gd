extends SceneTree
## Lesson 32: the Lesson 32 scene, headless.
##   1. Wiring: the root runs dialogue_boxes.gd (which extends Lesson 31's
##      root script); Cairn/Talk is a DialogueTrigger with
##      data/dialogue/cairn_conversation.tres, the runner Dialogue and the
##      Player, its box an internal child; DialogueSound and the box
##      (DialogueLayer, the last node of the scene) know the runner.
##   2. The flag: Climb.state_changed(CLIMBING) sets climbed_face.
##   3. The trigger through physics: the player placed in the box starts
##      the conversation within a few physics frames; no second start while
##      the player stays inside.
##   4. Input while the box is open: Enter and Space reach the box and not
##      the Lesson 23 and 24 readers; with the choices on screen the stick
##      is held (no velocity), the D-pad moves the focus and wraps without
##      toggling the stance, gamepad A picks the focused choice without
##      cycling the Lesson 07 slice view; the stick comes back after the
##      choice; the signal order of the whole conversation.
##   5. The cooldown through physics: a short visit outside does not
##      re-arm the trigger, a visit longer than cooldown_seconds does.
##   6. Sound: on the SuperCollider route the blips leave as /dialogue/blip
##      (one float, a pentatonic step above 440 Hz) and the voiced line as
##      /mix/voice; on the Godot route the blips play in the BlipPlayer.
##   7. HUD/DialogueLabel: top right, three short lines, its left edge in
##      a 1280 px window right of every left-column label in its rows.
##   8. Input map: the bindings of Lessons 15-30 (taken over from
##      test_31_editor_scene.gd); ui_accept is Enter, keypad Enter, Space
##      and gamepad A; the Lesson 31 scene has no Talk, Dialogue or
##      DialogueLayer. (The run/main_scene check moved to
##      test_33_menu_scene.gd.)
##   9. The blip's Godot level: in every lesson scene from 32 on,
##      DialogueSound.blip_volume_db equals voice_gain_db of
##      ir_manifest.json (the voice fader, test_29_mix_scene.gd check 8).
## Run: Godot --headless --path game -s res://tests/test_32_dialogue_scene.gd

const SCENE := "res://scenes/lessons/32_dialogue_boxes.tscn"
const OLD_SCENE := "res://scenes/lessons/31_editor_plugins.tscn"
const SAMPLE := "res://data/dialogue/cairn_conversation.tres"
const MANIFEST := "res://assets/audio/ir/ir_manifest.json"
## A point inside Talk's box, 1.5 m east of the cairn.
const INSIDE_XZ := Vector2(17.5, -34.5)
## Wait after the expected OSC messages, for a surplus one (see _receive).
const SETTLE_MS := 20

var _failures := 0
var _events: Array = []


func _initialize() -> void:
	await _check_scene()
	_check_input_map()
	_check_blip_level()
	print("test_32_dialogue_scene: %s" % ("ok" if _failures == 0 else "%d failure(s)" % _failures))
	quit(0 if _failures == 0 else 1)


func _check_scene() -> void:
	var osc := root.get_node("Osc") as OscSender
	var old_host := osc.host
	var old_port := osc.port
	var listener := PacketPeerUDP.new()
	var out_port := 9620
	while listener.bind(out_port, "127.0.0.1") != OK and out_port < 9680:
		out_port += 1
	osc.set_destination("127.0.0.1", out_port)

	var scene: Node = (load(SCENE) as PackedScene).instantiate()
	root.add_child(scene)
	await process_frame
	await process_frame

	# 1. Wiring.
	_expect((scene.get_script() as Script).resource_path == "res://src/lessons/dialogue_boxes.gd" and scene.get_script().get_base_script().resource_path == "res://src/lessons/editor_plugins.gd", "root: dialogue_boxes.gd, which extends Lesson 31's editor_plugins.gd")
	var runner := scene.get_node("Dialogue") as DialogueRunner
	var talk := scene.get_node("Cairn/Talk") as DialogueTrigger
	var box := scene.get_node("DialogueLayer/DialogueBox") as DialogueBox
	var sound := scene.get_node("DialogueSound") as DialogueSound
	var voice := scene.get_node("Voice") as VoiceLine
	var player := scene.get_node("Player") as CharacterBody3D
	var terrain := scene.get_node("Terrain") as Terrain
	_expect(talk != null and talk.graph != null and talk.graph.resource_path == SAMPLE and talk.runner == runner and talk.player == player, "Cairn/Talk: a DialogueTrigger with cairn_conversation.tres, the runner Dialogue, the Player")
	_expect(talk.collision_layer == 0 and talk.collision_mask == 1 and talk.get_child_count(true) == 1 and talk.get_child_count() == 0, "Talk: layer none, mask 1 (the player's), its box an internal child")
	_expect(box.runner == runner and sound.runner == runner and sound.box == box and sound.voice_line == voice, "DialogueBox and DialogueSound know the runner; DialogueSound plays through Voice")
	var layer := scene.get_node("DialogueLayer") as CanvasLayer
	_expect(layer.layer == 2 and layer.get_index() == scene.get_child_count() - 1, "DialogueLayer: CanvasLayer 2, the last node of the scene (asked first by _unhandled_input)")
	_expect(scene.get("hold_rule") == 1 and not box.visible, "hold_rule DURING_CHOICES; the box hidden at the start")
	runner.line_started.connect(func(id: StringName, _l: DialogueLine) -> void: _events.append("start " + id))
	runner.line_finished.connect(func(id: StringName) -> void: _events.append("finish " + id))
	runner.choice_made.connect(func(id: StringName, i: int, _c: DialogueChoice) -> void: _events.append("choice %s %d" % [id, i]))
	runner.dialogue_ended.connect(func(_g: DialogueGraph, last: StringName) -> void: _events.append("end " + last))

	# 2. The flag from the climb.
	var hold := scene.get("movement_hold") as MovementHold
	var climb := scene.get("_climb") as ClimbController
	climb.state_changed.emit(ClimbController.State.CLIMBING)
	_expect(runner.flag_value(&"climbed_face"), "Climb.state_changed(CLIMBING) sets climbed_face")

	# 3. The trigger through physics.
	var spawn := player.global_position
	var inside := Vector3(INSIDE_XZ.x, terrain.height_at(INSIDE_XZ.x, INSIDE_XZ.y) + 0.05, INSIDE_XZ.y)
	var frames := await _place(player, inside, runner, true)
	_expect(runner.is_running() and runner.current_id == &"look" and talk.fired_count == 1, "player placed inside Talk: 'look' starts after %d physics frames" % frames)
	await process_frame
	_expect(box.is_open() and box.revealing and box.total_characters == 68, "the box shows 'look' (68 characters) and reveals it")

	# 4. Input while the box is open.
	var weathered := scene.get_node("Weathered") as WeatheredRock
	var flow := scene.get_node("SurfaceFlow") as SurfaceFlow
	var queued := weathered.queued.size()
	var view := flow.view
	_press_key(KEY_ENTER)
	_expect(not box.revealing and box.line_id == &"look" and weathered.queued.size() == queued, "Enter during the reveal: the whole line; no flow step queued (Lesson 23)")
	_press_key(KEY_SPACE)
	_expect(box.line_id == &"murmur" and flow.view == view, "Space after the reveal: next line 'murmur'; the flow view unchanged (Lesson 24)")
	for i in 5:
		_press_key(KEY_ENTER)
	var buttons := box.choice_buttons()
	_expect(box.line_id == &"ask" and buttons.size() == 3 and buttons[0].has_focus(), "five Enters: murmur, been_up (flag set), ask; 3 buttons, the first focused")
	_expect(player.stick_response == hold.held_response and player.stick_look_speed == 0.0, "choices on screen: the stick and stick look are held")

	var stick := InputEventJoypadMotion.new()
	stick.device = 0
	stick.axis = JOY_AXIS_LEFT_Y
	stick.axis_value = 0.9
	Input.parse_input_event(stick)
	for i in 30:
		await physics_frame
	var ground_speed := Vector2(player.velocity.x, player.velocity.z).length()
	_expect(player.stick_raw.length() > 0.8 and player.stick_shaped == Vector2.ZERO and ground_speed < 0.01, "stick pushed 0.9 for 30 physics frames: raw %.2f, shaped 0, ground speed %.4f m/s" % [player.stick_raw.length(), ground_speed])
	# Q: Why a second push, to the rim at 4.6 degrees?
	# A: Pushed past the rim, the axes give a vector longer than 1, and
	#    Input.get_vector() divides it by its length in 32-bit floats. In
	#    this direction the result has length 1 + 2^-23 (measured), one
	#    32-bit step above 1: the case a deadzone of 1.0 would let through.
	var rim_angle := deg_to_rad(4.6)
	var stick_x := InputEventJoypadMotion.new()
	stick_x.device = 0
	stick_x.axis = JOY_AXIS_LEFT_X
	stick_x.axis_value = clampf(cos(rim_angle) * 1.5, -1.0, 1.0)
	Input.parse_input_event(stick_x)
	stick = stick.duplicate()
	stick.axis_value = clampf(sin(rim_angle) * 1.5, -1.0, 1.0)
	Input.parse_input_event(stick)
	for i in 30:
		await physics_frame
	ground_speed = Vector2(player.velocity.x, player.velocity.z).length()
	_expect(player.stick_raw.length() > 1.0 and player.stick_shaped == Vector2.ZERO and ground_speed < 0.01, "stick pushed past the rim at 4.6 degrees for 30 physics frames: raw length %.9f, shaped 0, ground speed %.4f m/s" % [player.stick_raw.length(), ground_speed])
	stick_x = stick_x.duplicate()
	stick_x.axis_value = 0.0
	Input.parse_input_event(stick_x)
	stick = stick.duplicate()
	stick.axis_value = 0.0
	Input.parse_input_event(stick)
	await physics_frame
	await process_frame

	buttons[0].grab_focus()
	var stance := scene.get_node("Stance") as StanceController
	var stance_before := stance.stance
	_press_button(JOY_BUTTON_DPAD_DOWN)
	var after_down := buttons[1].has_focus()
	_press_button(JOY_BUTTON_DPAD_UP)
	_press_button(JOY_BUTTON_DPAD_UP)
	_expect(after_down and buttons[2].has_focus() and stance.stance == stance_before, "D-pad down: button 2; up twice: wraps to button 3; the stance unchanged")
	var slice := scene.get_node("Rocks/SliceHorizontal") as SdfSlice
	var slice_view := slice.view
	_press_button(JOY_BUTTON_A)
	_expect(box.line_id == &"stay" and slice.view == slice_view, "gamepad A picks the focused 'Listen a while longer.': line 'stay'; the slice view unchanged (Lesson 07)")
	await process_frame
	_expect(player.stick_response != hold.held_response and player.stick_look_speed > 0.0 and not hold.is_held(), "choices gone: the stick and stick look are back")
	_press_key(KEY_ENTER)
	_press_key(KEY_ENTER)
	var order := ["start look", "finish look", "start murmur", "finish murmur", "start been_up", "finish been_up", "start ask", "choice ask 2", "finish ask", "start stay", "finish stay", "end stay"]
	_expect(_events == order and not runner.is_running() and not box.visible, "signal order: %s; the box closed" % ", ".join(_events))
	_expect(sound.voices_played == 2, "two voiced lines played (murmur, stay); %d blip(s)" % sound.blips_godot)
	for i in 20:
		await physics_frame
	_expect(not runner.is_running() and talk.fired_count == 1 and talk.entries == 1, "player still inside after the end: no second conversation")

	# 5. The cooldown through physics.
	talk.cooldown_seconds = 0.25
	await _place(player, spawn, runner, false)
	frames = await _place(player, inside, runner, true)
	_expect(not runner.is_running() and talk.entries == 2 and talk.fired_count == 1, "out and back in within %d physics frames (< 0.25 s outside): no conversation" % frames)
	await _place(player, spawn, runner, false)
	await create_timer(0.4).timeout
	frames = await _place(player, inside, runner, true)
	_expect(runner.is_running() and talk.entries == 3 and talk.fired_count == 2, "out for 0.4 s, back in: the conversation starts (%d physics frames)" % frames)
	runner.stop()
	await _place(player, spawn, runner, false)

	# 6. Sound.
	_drain(listener)
	voice.route = VoiceLine.Route.SUPERCOLLIDER
	runner.start(talk.graph)
	frames = 0
	while box.revealing and frames < 600:
		await process_frame
		frames += 1
	var blips := _receive(listener, DialogueSound.BLIP_ADDRESS, sound.blips_supercollider).filter(func(m: OscDecoder.Message) -> bool: return m.address == DialogueSound.BLIP_ADDRESS)
	var pitches_ok := blips.size() > 0
	for m: OscDecoder.Message in blips:
		var step := 12.0 * log(m.args[0] / 440.0) / log(2.0)
		pitches_ok = pitches_ok and m.tags == "f" and DialogueSound.SCALE_STEPS.has(roundf(step)) and absf(step - roundf(step)) < 1e-3
	_expect(pitches_ok and blips.size() == sound.blips_supercollider, "SuperCollider route, 'look' revealed in %d frames: %d /dialogue/blip messages, one float each, pentatonic steps above 440 Hz" % [frames, blips.size()])
	_press_key(KEY_ENTER)
	var voiced := _receive(listener, "/mix/voice", 1).filter(func(m: OscDecoder.Message) -> bool: return m.address == "/mix/voice")
	_expect(box.line_id == &"murmur" and voiced.size() == 1 and voiced[0].args[0] == 0, "'murmur' sends /mix/voice 0 (the VoiceSample of F11)")
	runner.stop()
	voice.route = VoiceLine.Route.GODOT
	runner.start(talk.graph)
	frames = 0
	while box.revealing and frames < 600:
		await process_frame
		frames += 1
	_expect(sound.blips_godot > 0 and _drain(listener).filter(func(m: OscDecoder.Message) -> bool: return m.address == DialogueSound.BLIP_ADDRESS).is_empty(), "Godot route: %d blips in the BlipPlayer, none sent" % sound.blips_godot)
	runner.stop()
	voice.route = VoiceLine.Route.AUTO

	# 7. HUD.
	var light_label := scene.get_node("HUD/LightLabel") as Label
	light_label.visible = true
	scene.call("_update_hud")
	var label := scene.get_node("HUD/DialogueLabel") as Label
	_expect(label.visible and label.text.begins_with("dialogue (Lesson 32): idle") and label.text.contains("Talk: outside") and label.text.count("\n") == 2, "HUD/DialogueLabel: three lines (runner, trigger, reveal and sound)")
	# Q: Why compare with the labels at the left instead of a fixed width?
	# A: The left column's labels grow with their text and do not shrink.
	#    DialogueLabel must start right of every one of them that shares its
	#    rows. Its left edge in a 1280 px window is 1280 - 16 - its width
	#    (offset_right -16, growing to the left). LightLabel is anchored to
	#    the bottom and does not share the rows.
	for i in 3:
		await process_frame
	var left := 1280.0 - 16.0 - label.size.x
	var widest := 0.0
	var widest_name := ""
	for child in scene.get_node("HUD").get_children():
		var other := child as Control
		if other == null or other == label or not other.visible or other.anchor_left != 0.0 or other.anchor_top != 0.0:
			continue
		var shares_rows := other.position.y < label.position.y + label.size.y and other.position.y + other.size.y > label.position.y
		if shares_rows and other.position.x + other.size.x > widest:
			widest = other.position.x + other.size.x
			widest_name = other.name
	_expect(label.anchor_left == 1.0 and label.anchor_right == 1.0 and widest > 0.0 and left >= widest, "DialogueLabel at the top right from %.0f px in 1280 px, right of the widest label in its rows (%s, %.0f px)" % [left, widest_name, widest])

	# The last blips end before the players are freed (60 ms each).
	await create_timer(0.2).timeout
	scene.queue_free()
	# Q: Why five frames?
	# A: The audio thread releases the voice's playbacks after the players
	#    leave the tree; quitting sooner reports them as leaked.
	for i in 5:
		await process_frame
	osc.set_destination(old_host, old_port)
	listener.close()


# Moves the player to `target` and waits up to 10 physics frames for the
# runner to reach `running` (or 4 frames when it should not change).
# Returns the number of frames waited.
func _place(player: CharacterBody3D, target: Vector3, runner: DialogueRunner, expect_start: bool) -> int:
	player.global_position = target
	player.velocity = Vector3.ZERO
	var frames := 0
	while frames < 10:
		await physics_frame
		frames += 1
		if expect_start and runner.is_running():
			break
		if not expect_start and frames >= 4:
			break
	return frames


# Q: Why root.push_input() and not Input.parse_input_event()?
# A: push_input() delivers the event at once (GUI first, then
#    _unhandled_input), so the check that follows sees its effect.
#    parse_input_event() queues it for a later frame.
func _press_key(code: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = pressed
		root.push_input(event)


func _press_button(button: JoyButton) -> void:
	for pressed in [true, false]:
		var event := InputEventJoypadButton.new()
		event.device = 0
		event.button_index = button
		event.pressed = pressed
		root.push_input(event)


func _drain(socket: PacketPeerUDP) -> Array:
	var out := []
	while socket.get_available_packet_count() > 0:
		var result := OscDecoder.decode(socket.get_packet())
		out.append_array(result.messages)
	return out


# Q: Why not read the socket right after the last blip or the Enter key?
# A: send() returns once the operating system has the packet, not once
#    the listening socket can read it. The packet arrives some
#    microseconds to milliseconds later, and a read in the same call can
#    miss it. This reads until `count` messages to `address` have come in
#    or `timeout_ms` has passed, then waits SETTLE_MS and reads once more,
#    so that a message beyond the expected ones is counted too.
#    (test_33_settings.gd uses the same wait.)
func _receive(socket: PacketPeerUDP, address: String, count: int, timeout_ms := 500) -> Array:
	var out := _drain(socket)
	var deadline := Time.get_ticks_msec() + timeout_ms
	while _count(out, address) < count and Time.get_ticks_msec() < deadline:
		OS.delay_msec(1)
		out.append_array(_drain(socket))
	OS.delay_msec(SETTLE_MS)
	out.append_array(_drain(socket))
	return out


func _count(messages: Array, address: String) -> int:
	return messages.filter(func(m: OscDecoder.Message) -> bool: return m.address == address).size()


func _check_input_map() -> void:
	_expect(_has_key(&"ui_accept", KEY_ENTER) and _has_key(&"ui_accept", KEY_KP_ENTER) and _has_key(&"ui_accept", KEY_SPACE) and _has_button(&"ui_accept", JOY_BUTTON_A), "Lesson 32: ui_accept is Enter, keypad Enter, Space and gamepad A")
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
	_expect(old.get_node_or_null("Cairn/Talk") == null and old.get_node_or_null("Dialogue") == null and old.get_node_or_null("DialogueLayer") == null, "Lesson 31 scene: no Talk, Dialogue or DialogueLayer")
	old.free()


# Q: Why compare blip_volume_db with the manifest?
# A: On the SuperCollider route a blip passes the voice strip, whose fader
#    comes from mix.families in 29_mix.scd. On the Godot route the
#    BlipPlayer plays at blip_volume_db, a copy of that fader. The copy
#    must follow the manifest that tools/mix_assets.sh writes from
#    mix.families, as the Voice nodes do (test_29_mix_scene.gd).
func _check_blip_level() -> void:
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST))
	var gain := float(manifest["voice_gain_db"])
	var checked: Array[String] = []
	var wrong: Array[String] = []
	for file in DirAccess.get_files_at("res://scenes/lessons"):
		if not file.ends_with(".tscn") or file.left(2).to_int() < 32:
			continue
		var scene: Node = (load("res://scenes/lessons/" + file) as PackedScene).instantiate()
		var sound := scene.get_node_or_null("DialogueSound") as DialogueSound
		if sound != null:
			checked.append(file.left(2))
			if not is_equal_approx(sound.blip_volume_db, gain):
				wrong.append("%s (%.2f)" % [file, sound.blip_volume_db])
		scene.free()
	_expect(checked.size() >= 2 and wrong.is_empty(), "DialogueSound.blip_volume_db %.1f dB, the manifest's voice fader, in scenes %s%s" % [gain, ", ".join(checked), "" if wrong.is_empty() else "; different: " + ", ".join(wrong)])


func _keys(action: StringName) -> Array:
	var codes := []
	for event in InputMap.action_get_events(action):
		if event is InputEventKey:
			codes.append((event as InputEventKey).physical_keycode)
		else:
			codes.append(-1)
	return codes


# Q: Why compare keycode as well as physical_keycode?
# A: Godot's built-in ui_* actions store keycode (the key's label); the
#    project's own actions store physical_keycode (its place).
func _has_key(action: StringName, code: Key) -> bool:
	for event in InputMap.action_get_events(action):
		if event is InputEventKey and ((event as InputEventKey).physical_keycode == code or (event as InputEventKey).keycode == code):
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
