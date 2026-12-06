extends SceneTree
## Lesson 33: the settings classes without the lesson scene.
##   1. SettingsStore: defaults, clamping, refused types, `changed` only on
##      a change, reset; a round trip through a ConfigFile under user://
##      (sections, keys, [meta] version); defaults with a missing file, a
##      file Godot cannot parse, a file of random bytes, a file of another
##      version; a file with wrong types and out-of-range values (clamped,
##      refused, the rest read).
##   2. TriggerCurve: the parabola equals Curve.sample() for start slopes
##      0 to 2; Lesson 14's trigger_curve.tres has start slope 0.5; a
##      three-point curve and a two-point cubic (tangents not adding up
##      to 2) have no start slope (NAN); set_start_slope() turns either
##      into the parabola.
##   3. FocusChain: down from the last control reaches the first, up from
##      the first the last; Tab order the same; without wrap the ends stay;
##      left and right point at each control itself.
##   4. GameSettings with stand-alone objects: defaults read from the
##      responses; stick values reach both responses, trigger values and
##      the start slope reach the TriggerResponse; the Master bus volume
##      and mute; /mix/level messages (name, dB, -120 when muted) and
##      their resend on /mix/ready; save and load under user://.
## Files: user://lesson33_settings_test.cfg and its variants, removed at
## the end.
## Run: Godot --headless --path game -s res://tests/test_33_settings.gd

const PATH := "user://lesson33_settings_test.cfg"
const OTHER_PATH := "user://lesson33_settings_test_other.cfg"
## Wait after the expected OSC messages, for a surplus one (see _receive).
const SETTLE_MS := 20

var _failures := 0


func _initialize() -> void:
	_check_store()
	_check_trigger_curve()
	_check_focus_chain()
	await _check_game_settings()
	for path in [PATH, OTHER_PATH]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	_expect(not FileAccess.file_exists(PATH) and not FileAccess.file_exists(OTHER_PATH), "test files removed from user://")
	print("test_33_settings: %s" % ("ok" if _failures == 0 else "%d failure(s)" % _failures))
	quit(0 if _failures == 0 else 1)


func _make_store() -> SettingsStore:
	var store := SettingsStore.new()
	store.define(&"stick", &"inner_deadzone", "Inner", 0.12, 0.0, 0.5, 0.01)
	store.define(&"stick", &"exponent", "Exponent", 1.6, 0.25, 4.0, 0.05)
	store.define_bool(&"look", &"invert_y", "Invert", false)
	store.define(&"audio", &"master_db", "Master", 0.0, -40.0, 6.0, 1.0)
	return store


func _check_store() -> void:
	var store := _make_store()
	var heard: Array = []
	store.changed.connect(func(s: StringName, k: StringName, v: Variant) -> void: heard.append("%s/%s=%s" % [s, k, v]))
	_expect(store.value(&"stick", &"exponent") == 1.6 and store.status == SettingsStore.Status.DEFAULTS and store.is_default(), "defaults as defined (exponent 1.6), status DEFAULTS")
	_expect(store.sections() == ([&"stick", &"look", &"audio"] as Array[StringName]), "sections in the order of definition")
	store.set_value(&"stick", &"exponent", 9.0)
	store.set_value(&"audio", &"master_db", -100)
	_expect(store.value(&"stick", &"exponent") == 4.0 and store.value(&"audio", &"master_db") == -40.0, "out-of-range values clamped: exponent 9 -> 4, master -100 (int) -> -40")
	_expect(not store.set_value(&"stick", &"exponent", "steep") and not store.set_value(&"look", &"invert_y", 1) and not store.set_value(&"stick", &"nope", 1.0), "refused: a string for a float, an int for a bool, an unknown key")
	heard.clear()
	store.set_value(&"stick", &"exponent", 4.0)
	_expect(heard.is_empty(), "no `changed` when the value stays")
	store.set_value(&"look", &"invert_y", true)
	_expect(heard == ["look/invert_y=true"], "one `changed` per change")
	store.reset()
	_expect(store.is_default() and store.value(&"stick", &"exponent") == 1.6, "reset(): every value back to its default")

	# Round trip.
	store.set_value(&"stick", &"inner_deadzone", 0.2)
	store.set_value(&"look", &"invert_y", true)
	_expect(store.save(PATH) == OK, "save() to %s" % PATH)
	var config := ConfigFile.new()
	_expect(config.load(PATH) == OK and config.get_sections() == PackedStringArray(["meta", "stick", "look", "audio"]) and config.get_value("meta", "version") == SettingsStore.VERSION and config.get_section_keys("stick") == PackedStringArray(["inner_deadzone", "exponent"]), "file: sections meta, stick, look, audio; [meta] version 1; keys by name")
	var copy := _make_store()
	_expect(copy.load(PATH) == OK and copy.status == SettingsStore.Status.LOADED and copy.value(&"stick", &"inner_deadzone") == 0.2 and copy.value(&"look", &"invert_y") == true and copy.value(&"stick", &"exponent") == 1.6 and copy.rejected.is_empty(), "load(): the saved values back, status LOADED, nothing refused")

	# Missing and broken files.
	_expect(copy.load("user://lesson33_settings_test_missing.cfg") == ERR_FILE_NOT_FOUND and copy.status == SettingsStore.Status.MISSING and copy.is_default(), "missing file: ERR_FILE_NOT_FOUND, status MISSING, defaults")
	copy.set_value(&"stick", &"exponent", 3.0)
	_write(OTHER_PATH, "[stick\ninner_deadzone = ???")
	# Q: Why turn the error messages off?
	# A: Godot prints a parse error for this file, and tools/check.sh fails
	#    a run whose output contains "ERROR:". The store's answer is what
	#    is tested here.
	Engine.print_error_messages = false
	var parse_error := copy.load(OTHER_PATH)
	Engine.print_error_messages = true
	_expect(parse_error == ERR_PARSE_ERROR and copy.status == SettingsStore.Status.CORRUPT and copy.is_default(), "unparsable file: ERR_PARSE_ERROR, status CORRUPT, defaults (the 3.0 set before is gone)")
	var bytes := FileAccess.open(OTHER_PATH, FileAccess.WRITE)
	bytes.store_buffer(PackedByteArray([0, 1, 2, 255, 37, 37, 10, 91]))
	bytes.close()
	_expect(copy.load(OTHER_PATH) == ERR_FILE_UNRECOGNIZED and copy.status == SettingsStore.Status.CORRUPT and copy.is_default(), "random bytes (parsed by ConfigFile as an empty file): ERR_FILE_UNRECOGNIZED, defaults")
	_write(OTHER_PATH, "[meta]\nversion=2\n[stick]\nexponent=2.0\n")
	_expect(copy.load(OTHER_PATH) == ERR_FILE_UNRECOGNIZED and copy.value(&"stick", &"exponent") == 1.6, "another version: not read, defaults")
	_write(OTHER_PATH, "[meta]\nversion=1\n[stick]\ninner_deadzone=\"wide\"\nexponent=40.0\n[look]\ninvert_y=true\n[audio]\nmaster_db=-3\nunknown=1\n")
	_expect(copy.load(OTHER_PATH) == OK and copy.value(&"stick", &"inner_deadzone") == 0.12 and copy.value(&"stick", &"exponent") == 4.0 and copy.value(&"look", &"invert_y") == true and copy.value(&"audio", &"master_db") == -3.0 and copy.rejected == PackedStringArray(["stick/inner_deadzone"]), "mixed file: the string refused (default kept), 40 clamped to 4, the bool and the int read, an unknown key ignored")


func _check_trigger_curve() -> void:
	var worst := 0.0
	for k in 9:
		var k0 := k * 0.25
		var curve := Curve.new()
		TriggerCurve.set_start_slope(curve, k0)
		for i in 101:
			var t := i / 100.0
			worst = maxf(worst, absf(curve.sample(t) - TriggerCurve.value(k0, t)))
		if k % 4 == 0:
			_expect(curve.point_count == 2 and is_equal_approx(TriggerCurve.start_slope(curve), k0) and is_equal_approx(curve.get_point_left_tangent(1), 2.0 - k0), "start slope %.2f: two points, end slope %.2f" % [k0, 2.0 - k0])
	_expect(worst < 1e-6, "Curve.sample() = k0 t + (1 - k0) t^2 for k0 = 0, 0.25 .. 2 (largest difference %s, the curve stores 32-bit floats)" % String.num_scientific(worst))
	var lesson14 := load("res://data/input/trigger_curve.tres") as Curve
	_expect(TriggerCurve.start_slope(lesson14) == 0.5 and TriggerCurve.is_parabola(lesson14), "Lesson 14's trigger_curve.tres: start slope 0.5, the parabola")
	var three := Curve.new()
	three.add_point(Vector2.ZERO)
	three.add_point(Vector2(0.5, 0.3))
	three.add_point(Vector2.ONE)
	_expect(is_nan(TriggerCurve.start_slope(three)) and TriggerCurve.start_slope(null) == 1.0, "start_slope(): NAN for a three-point curve, 1 for none")
	TriggerCurve.set_start_slope(three, 0.8)
	_expect(three.point_count == 2 and is_equal_approx(TriggerCurve.start_slope(three), 0.8), "set_start_slope() replaces a three-point curve by the two-point form")
	var cubic := Curve.new()
	cubic.add_point(Vector2.ZERO, 0.0, 0.5)
	cubic.add_point(Vector2.ONE, 0.5, 0.0)
	_expect(TriggerCurve.is_two_point(cubic) and not TriggerCurve.is_parabola(cubic) and is_nan(TriggerCurve.start_slope(cubic)), "start_slope(): NAN for two points with tangents 0.5 and 0.5 (a cubic, not the parabola)")
	TriggerCurve.set_start_slope(cubic, 0.5)
	_expect(TriggerCurve.is_parabola(cubic) and is_equal_approx(cubic.get_point_left_tangent(1), 1.5) and is_equal_approx(TriggerCurve.start_slope(cubic), 0.5), "set_start_slope(0.5) on the cubic: end tangent 1.5, the parabola")


func _check_focus_chain() -> void:
	var box := VBoxContainer.new()
	root.add_child(box)
	var controls: Array[Control] = []
	for i in 4:
		var button := Button.new()
		button.text = str(i)
		box.add_child(button)
		controls.append(button)
	FocusChain.link(controls)
	var walked := FocusChain.walk(controls[0], 4)
	_expect(walked == ([controls[0], controls[1], controls[2], controls[3], controls[0]] as Array[Control]), "wrap: four steps down from the first come back to it")
	_expect(controls[0].get_node(controls[0].focus_neighbor_top) == controls[3] and controls[3].get_node(controls[3].focus_next) == controls[0] and controls[0].get_node(controls[0].focus_previous) == controls[3], "up from the first: the last; Tab after the last: the first")
	FocusChain.link(controls, false)
	_expect(controls[3].get_node(controls[3].focus_neighbor_bottom) == controls[3] and controls[0].get_node(controls[0].focus_neighbor_top) == controls[0], "no wrap: the ends point at themselves")
	var sides_ok := true
	for control in controls:
		if control.get_node(control.focus_neighbor_left) != control or control.get_node(control.focus_neighbor_right) != control:
			sides_ok = false
	_expect(sides_ok, "left and right neighbors: each control itself")
	box.free()


func _check_game_settings() -> void:
	var osc := root.get_node("Osc") as OscSender
	var old_host := osc.host
	var old_port := osc.port
	var listener := PacketPeerUDP.new()
	var port := 9700
	while listener.bind(port, "127.0.0.1") != OK and port < 9760:
		port += 1
	osc.set_destination("127.0.0.1", port)

	if FileAccess.file_exists(PATH):
		DirAccess.remove_absolute(PATH)
	var radial := StickResponse.new()
	radial.inner_deadzone = 0.12
	radial.outer_deadzone = 0.95
	radial.exponent = 1.6
	var axial := AxialStickResponse.new()
	var trigger := (load("res://data/input/trigger_response.tres") as TriggerResponse).duplicate() as TriggerResponse
	trigger.curve = trigger.curve.duplicate() as Curve
	var receiver := OscReceiver.new()
	receiver.listen_on_ready = false
	var settings := GameSettings.new()
	settings.settings_path = PATH
	settings.receiver = receiver
	root.add_child(receiver)
	root.add_child(settings)
	await process_frame
	settings.start([radial, axial] as Array[StickResponse], trigger)
	var store := settings.store
	_expect(store.status == SettingsStore.Status.MISSING and settings.started and store.specs().size() == 14, "start() without a file: status MISSING, 14 settings")
	_expect(store.value(&"stick", &"exponent") == 1.6 and store.value(&"stick", &"inner_deadzone") == 0.12 and store.value(&"trigger", &"outer_deadzone") == 0.95 and store.value(&"trigger", &"start_slope") == 0.5 and store.value(&"look", &"sensitivity") == 1.0 and store.value(&"dialogue", &"characters_per_second") == 30.0, "defaults read from the objects: stick 0.12 / 1.6, trigger 0.95, start slope 0.5; sensitivity 1; text speed 30 without a box")
	_expect(axial.exponent == 1.6 and axial.inner_deadzone == 0.12, "apply_all() at start: the axial response takes the stick values")
	# start() sent one /mix/level per SuperCollider level; they are read
	# here so that none of them arrives in the next read.
	_receive(listener, GameSettings.LEVEL_ADDRESS, GameSettings.SUPERCOLLIDER_LEVELS.size())

	settings.set_value(&"stick", &"exponent", 2.5)
	settings.set_value(&"stick", &"outer_deadzone", 0.9)
	_expect(radial.exponent == 2.5 and axial.exponent == 2.5 and axial.outer_deadzone == 0.9, "stick values reach both responses")
	settings.set_value(&"trigger", &"inner_deadzone", 0.1)
	settings.set_value(&"trigger", &"start_slope", 1.5)
	var raw := 0.6
	var t := (raw - 0.1) / (0.95 - 0.1)
	_expect(trigger.inner_deadzone == 0.1 and absf(trigger.apply(raw) - TriggerCurve.value(1.5, t)) < 1e-6, "trigger: deadzone 0.1, start slope 1.5: apply(0.6) = %.4f = k0 t + (1 - k0) t^2" % trigger.apply(raw))
	var linear := TriggerResponse.new()
	settings.trigger_response = linear
	settings.set_value(&"trigger", &"start_slope", 0.0)
	_expect(linear.curve != null and TriggerCurve.start_slope(linear.curve) == 0.0 and is_equal_approx(linear.apply(0.5), pow(inverse_lerp(0.05, 0.95, 0.5), 2.0)), "a response without a curve gets a two-point curve (start slope 0: t^2)")
	settings.trigger_response = trigger
	settings.set_value(&"trigger", &"start_slope", 1.5)

	var master := AudioServer.get_bus_index("Master")
	settings.set_value(&"audio", &"master_db", -6.0)
	_expect(is_equal_approx(AudioServer.get_bus_volume_db(master), -6.0) and not AudioServer.is_bus_mute(master), "master -6 dB: Master bus at -6 dB")
	settings.set_value(&"audio", &"master_db", GameSettings.AUDIO_MIN_DB)
	_expect(AudioServer.is_bus_mute(master), "master at the lowest value: Master muted")
	settings.set_value(&"audio", &"music_db", -12.0)
	var messages := _receive(listener, GameSettings.LEVEL_ADDRESS, 3)
	var levels: Array = []
	for message in messages:
		if message.address == GameSettings.LEVEL_ADDRESS:
			levels.append([String(message.args[0]), snappedf(message.args[1], 0.01)])
	_expect(levels == [["master", -6.0], ["master", -120.0], ["music", -12.0]], "/mix/level s f: master -6, master -120 (muted), music -12 (got %s)" % [levels])
	var ready := OscDecoder.Message.new()
	ready.address = GameSettings.READY_ADDRESS
	receiver.dispatch(ready)
	messages = _receive(listener, GameSettings.LEVEL_ADDRESS, 3)
	_expect(messages.size() == 3 and messages.all(func(m: OscDecoder.Message) -> bool: return m.address == GameSettings.LEVEL_ADDRESS), "/mix/ready from SuperCollider: the three levels sent again")

	_expect(settings.save() == OK, "save() to %s" % PATH)
	settings.reset()
	_expect(radial.exponent == 1.6 and TriggerCurve.start_slope(trigger.curve) == 0.5 and not AudioServer.is_bus_mute(master) and is_equal_approx(AudioServer.get_bus_volume_db(master), 0.0), "reset(): defaults applied (exponent 1.6, start slope 0.5, Master 0 dB, not muted)")
	_expect(settings.load_file() == OK and radial.exponent == 2.5 and TriggerCurve.start_slope(trigger.curve) == 1.5 and AudioServer.is_bus_mute(master), "load_file(): the saved values applied again")
	settings.reset()
	_expect(settings.describe() == "settings: loaded from file", "describe(): 'settings: loaded from file'")

	settings.free()
	receiver.free()
	osc.set_destination(old_host, old_port)
	listener.close()


func _write(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _drain(socket: PacketPeerUDP) -> Array:
	var out := []
	while socket.get_available_packet_count() > 0:
		var result := OscDecoder.decode(socket.get_packet())
		out.append_array(result.messages)
	return out


# Q: Why not read the socket right after the sends?
# A: send() returns once the operating system has the packet, not once
#    the listening socket can read it. Under load a packet arrives some
#    milliseconds later, and a read in the same call misses it. This
#    reads until `count` messages to `address` have come in or
#    `timeout_ms` has passed, then waits SETTLE_MS and reads once more,
#    so that a message beyond the expected ones is counted too.
#    (test_04_osc_sender.gd waits 20 ms before its read.)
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


func _expect(condition: bool, message: String) -> void:
	if condition:
		print("  ok    " + message)
	else:
		print("  FAIL  " + message)
		_failures += 1
