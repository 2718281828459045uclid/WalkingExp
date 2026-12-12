extends SceneTree
## Lesson 33: the Lesson 33 scene, headless.
##   1. Wiring: the root runs minimal_ui.gd (which extends Lesson 32's root
##      script); Player is a SettingsPlayer; Settings knows the player,
##      the stance, the box and MusicIn; PauseLayer is CanvasLayer 3 with
##      process_mode ALWAYS and the last node of the scene.
##   2. The theme: data/ui/walkingexp_theme.tres loads, equals
##      UiThemeBuilder.build() item by item; the menu, the dialogue box
##      and every HUD label carry it; the labels have no overrides left and
##      resolve their box from the variation HudLabel; buttons resolve the
##      theme's focus box; the dialogue panel the theme's DialoguePanel.
##   3. Copies: the stick and trigger responses are copies of the Lesson
##      02 and 14 files, the trigger curve too; the files keep their values.
##   4. Settings apply: stick values reach the radial and the axial copy,
##      trigger values and the start slope the stance's response, look
##      values the player, the text speed the box, audio offsets the
##      Master, Voice and Reverb_ buses from their base volumes (the
##      Reverb_ buses take voice + reverb; voice at -40 mutes them); during
##      a MovementHold (Lesson 32) the stick values reach the saved
##      response and are in force after the release.
##   5. Pause: Escape opens the menu, pauses the tree, asks for a visible
##      mouse and sends /game/pause 1; the menu processes (Down moves the
##      focus) while the player, the day cycle and the reporters stand;
##      Escape closes it and sends /game/pause 0; gamepad Back opens and
##      closes it without cycling the terrain's debug view and gives the
##      focus back to the control that held it before; Enter on Resume
##      closes it without a flow step (Lesson 23).
##   6. The settings page: one row per setting, the first slider focused;
##      the focus chain visits every control once and wraps (by neighbors
##      and by ui_down / ui_up events); Right moves a slider one step and
##      the player's response follows; Left and Right keep the focus on a
##      check button and move it only between Reset and Back; the left
##      stick does not move the
##      focus but reaches the plot; the plot's curve follows the settings;
##      Reset; Escape saves and returns to the main page with Settings
##      focused; the file holds the values; with the menu closed the plot
##      does not poll the stick.
##   7. Input map: the bindings of Lessons 15-30 and ui_accept (taken over
##      from test_32_dialogue_scene.gd); toggle_pause_menu is Escape and
##      gamepad Back; ui_cancel Escape and gamepad B; release_mouse and
##      cycle_debug_view keep their keys; run/main_scene is the Lesson 33
##      scene; the Lesson 32 scene has no Settings or PauseLayer.
## File: user://lesson33_scene_test.cfg, removed at the end.
## Run: Godot --headless --path game -s res://tests/test_33_menu_scene.gd

const SCENE := "res://scenes/lessons/33_minimal_ui.tscn"
const OLD_SCENE := "res://scenes/lessons/32_dialogue_boxes.tscn"
const THEME_PATH := "res://data/ui/walkingexp_theme.tres"
const SETTINGS_PATH := "user://lesson33_scene_test.cfg"
## Wait after the expected OSC messages, for a surplus one (see _receive).
const SETTLE_MS := 20

var _failures := 0


func _initialize() -> void:
	await _check_scene()
	_check_input_map()
	if FileAccess.file_exists(SETTINGS_PATH):
		DirAccess.remove_absolute(SETTINGS_PATH)
	_expect(not FileAccess.file_exists(SETTINGS_PATH) and not paused, "test file removed; the tree runs")
	print("test_33_menu_scene: %s" % ("ok" if _failures == 0 else "%d failure(s)" % _failures))
	quit(0 if _failures == 0 else 1)


func _check_scene() -> void:
	var osc := root.get_node("Osc") as OscSender
	var old_host := osc.host
	var old_port := osc.port
	var listener := PacketPeerUDP.new()
	var port := 9770
	while listener.bind(port, "127.0.0.1") != OK and port < 9830:
		port += 1
	osc.set_destination("127.0.0.1", port)
	if FileAccess.file_exists(SETTINGS_PATH):
		DirAccess.remove_absolute(SETTINGS_PATH)

	var scene: Node = (load(SCENE) as PackedScene).instantiate()
	var settings := scene.get_node("Settings") as GameSettings
	settings.settings_path = SETTINGS_PATH
	root.add_child(scene)
	await process_frame
	await process_frame

	# 1. Wiring.
	var player := scene.get_node("Player") as SettingsPlayer
	var stance := scene.get_node("Stance") as StanceController
	var box := scene.get_node("DialogueLayer/DialogueBox") as DialogueBox
	var layer := scene.get_node("PauseLayer") as CanvasLayer
	var menu := scene.get_node("PauseLayer/PauseMenu") as PauseMenu
	_expect((scene.get_script() as Script).resource_path == "res://src/lessons/minimal_ui.gd" and scene.get_script().get_base_script().resource_path == "res://src/lessons/dialogue_boxes.gd", "root: minimal_ui.gd, which extends Lesson 32's dialogue_boxes.gd")
	_expect(player != null and settings.player == player and settings.stance == stance and settings.box == box and settings.receiver == scene.get_node("MusicIn"), "Player is a SettingsPlayer; Settings knows the player, the stance, the box, MusicIn")
	_expect(layer.layer == 3 and layer.process_mode == Node.PROCESS_MODE_ALWAYS and layer.get_index() == scene.get_child_count() - 1 and menu.settings == settings, "PauseLayer: CanvasLayer 3, process_mode ALWAYS, the last node; the menu knows Settings")
	_expect(settings.started and settings.store.status == SettingsStore.Status.MISSING and not menu.visible and not paused, "settings started from the defaults (no file); menu hidden; tree running")

	# 2. The theme.
	var theme := load(THEME_PATH) as Theme
	_expect(theme != null and _theme_differences(theme, UiThemeBuilder.build()).is_empty(), "walkingexp_theme.tres equals UiThemeBuilder.build() in every item (differences: %s)" % [_theme_differences(theme, UiThemeBuilder.build())])
	_expect(theme.get_type_variation_base(&"HudLabelSmall") == &"HudLabel" and theme.get_type_variation_base(&"HudLabel") == &"Label", "variations stack: HudLabelSmall -> HudLabel -> Label")
	_expect(menu.theme == theme and box.theme == theme, "the menu and the dialogue box carry the theme")
	var labels := 0
	var clean := true
	for child in scene.get_node("HUD").get_children():
		var label := child as Label
		if label == null:
			continue
		labels += 1
		var variation_ok := label.theme_type_variation == &"HudLabel" or label.theme_type_variation == &"HudLabelSmall"
		if label.theme != theme or not variation_ok or label.has_theme_stylebox_override(&"normal") or label.has_theme_color_override(&"font_outline_color") or label.get_theme_stylebox(&"normal") != theme.get_stylebox(&"normal", &"HudLabel"):
			clean = false
	_expect(labels == 15 and clean, "15 HUD labels: the theme, a HudLabel variation, no overrides, their box the theme's HudLabel box")
	var dialogue_label := scene.get_node("HUD/DialogueLabel") as Label
	_expect(dialogue_label.get_theme_font_size(&"font_size") == UiThemeBuilder.SMALL_FONT_SIZE and (scene.get_node("HUD/Label") as Label).get_theme_font_size(&"font_size") == UiThemeBuilder.FONT_SIZE, "DialogueLabel 14 px through HudLabelSmall; Label 16 px")
	_expect(box.panel().get_theme_stylebox(&"panel") == theme.get_stylebox(&"panel", &"DialoguePanel") and not box.panel().has_theme_stylebox_override(&"panel"), "dialogue panel: the theme's DialoguePanel box, no override")
	_expect(menu.buttons()[0].get_theme_stylebox(&"focus") == theme.get_stylebox(&"focus", &"Button"), "menu buttons: the theme's focus box")

	# 3. Copies of the Lesson 14 responses.
	var file_radial := load("res://data/input/walk_stick_response.tres") as StickResponse
	var file_axial := load("res://data/input/walk_stick_axial.tres") as StickResponse
	var file_trigger := load("res://data/input/trigger_response.tres") as TriggerResponse
	var radial := player.stick_response
	var axial := scene.get("axial_stick_response") as StickResponse
	var trigger := stance.trigger_response
	_expect(radial != file_radial and axial != file_axial and trigger != file_trigger and trigger.curve != file_trigger.curve, "player, key-8 and stance responses are copies; the trigger curve too")
	_expect(radial.exponent == file_radial.exponent and axial is AxialStickResponse and trigger.inner_deadzone == file_trigger.inner_deadzone and settings.stick_responses == ([radial, axial] as Array[StickResponse]) and settings.trigger_response == trigger, "copies hold the files' values; GameSettings edits these copies")

	# 4. Settings apply.
	settings.set_value(&"stick", &"exponent", 2.4)
	settings.set_value(&"stick", &"inner_deadzone", 0.2)
	_expect(radial.exponent == 2.4 and axial.exponent == 2.4 and radial.inner_deadzone == 0.2 and file_radial.exponent == 1.6, "stick: exponent 2.4, inner 0.2 in both copies; walk_stick_response.tres keeps 1.6")
	settings.set_value(&"trigger", &"start_slope", 1.2)
	_expect(is_equal_approx(TriggerCurve.start_slope(trigger.curve), 1.2) and TriggerCurve.start_slope(file_trigger.curve) == 0.5, "trigger: start slope 1.2 on the copy; trigger_curve.tres keeps 0.5")
	settings.set_value(&"look", &"sensitivity", 2.0)
	settings.set_value(&"look", &"invert_y", true)
	_expect(player.look_sensitivity == 2.0 and player.invert_look_y and not player.invert_look_x, "look: sensitivity 2, vertical inverted")
	var pivot := player.get_node("CameraPivot") as Node3D
	var pitch := pivot.rotation.x
	player._rotate_camera(0.0, -0.05)
	_expect(is_equal_approx(pivot.rotation.x - pitch, 0.1), "_rotate_camera(0, -0.05) with sensitivity 2 and inversion: pitch +0.10 rad")
	pivot.rotation.x = pitch
	settings.set_value(&"dialogue", &"characters_per_second", 60.0)
	_expect(box.characters_per_second == 60.0, "dialogue: the box reveals 60 characters per second")
	var reverb := AudioServer.get_bus_index("Reverb_open_field")
	var reverb_base: float = settings.bus_base_db["Reverb_open_field"]
	settings.set_value(&"audio", &"reverb_db", -5.0)
	var reverb_alone := AudioServer.get_bus_volume_db(reverb)
	settings.set_value(&"audio", &"voice_db", -12.0)
	var reverb_with_voice := AudioServer.get_bus_volume_db(reverb)
	var unmuted := not AudioServer.is_bus_mute(reverb)
	settings.set_value(&"audio", &"voice_db", -40.0)
	_expect(is_equal_approx(reverb_alone, reverb_base - 5.0) and is_equal_approx(reverb_with_voice, reverb_base - 17.0) and unmuted, "audio: Reverb_open_field at its base %.2f dB - 5 (reverb), then - 17 (reverb - 5, voice - 12)" % reverb_base)
	_expect(AudioServer.is_bus_mute(AudioServer.get_bus_index("Voice")) and AudioServer.is_bus_mute(reverb), "audio: voice at -40 mutes Voice and Reverb_open_field (the voice's wet copies)")
	var hold := scene.get("movement_hold") as MovementHold
	hold.hold(player)
	settings.set_value(&"stick", &"outer_deadzone", 0.8)
	settings.set_value(&"look", &"sensitivity", 1.5)
	_expect(player.stick_response == hold.held_response and hold.saved["stick_response"] == radial and radial.outer_deadzone == 0.8 and player.stick_look_speed == 0.0, "during a hold: the held response stays, the saved copy takes outer 0.8, stick look stays 0")
	hold.release()
	_expect(player.stick_response == radial and radial.outer_deadzone == 0.8 and player.look_sensitivity == 1.5 and player.stick_look_speed > 0.0, "after the release: the copy with outer 0.8 in force; sensitivity 1.5")
	settings.reset()
	_expect(settings.store.is_default() and radial.exponent == 1.6 and player.look_sensitivity == 1.0 and not AudioServer.is_bus_mute(AudioServer.get_bus_index("Voice")) and not AudioServer.is_bus_mute(reverb) and is_equal_approx(AudioServer.get_bus_volume_db(reverb), reverb_base), "reset(): defaults back in the objects and the buses")

	# 5. Pause.
	await process_frame
	_drain(listener)
	var day := scene.get_node("DayCycle") as DayCycle
	var terrain_material := (scene.get_node("Terrain") as Terrain).material as ShaderMaterial
	var debug_view: Variant = terrain_material.get_shader_parameter("debug_view")
	_press_key(KEY_ESCAPE)
	_expect(menu.is_open() and menu.visible and paused and menu.page == PauseMenu.Page.MAIN and menu.requested_mouse_mode == Input.MOUSE_MODE_VISIBLE, "Escape: menu open on the main page, tree paused, visible mouse requested")
	_expect(menu.buttons()[0].has_focus(), "Resume has the focus")
	var feet := player.global_position
	var hour := day.hour
	var sent := osc.messages_sent
	for i in 20:
		await process_frame
	_press_key(KEY_DOWN)
	_expect(menu.buttons()[1].has_focus(), "while paused: Down moves the focus to Settings (the menu processes)")
	_expect(player.global_position == feet and day.hour == hour and osc.messages_sent == sent, "20 frames paused: the player, the day cycle (%.4f h) and every OSC reporter stand" % hour)
	_press_key(KEY_ESCAPE)
	var pauses := _addresses(_receive(listener, PauseMenu.PAUSE_ADDRESS, 2), PauseMenu.PAUSE_ADDRESS)
	_expect(not menu.is_open() and not paused and pauses == [1, 0] and menu.requested_mouse_mode == menu.mouse_mode_before, "Escape again: closed, tree running, /game/pause 1 then 0, the mouse mode from before restored")
	var outside := Button.new()
	scene.get_node("HUD").add_child(outside)
	outside.grab_focus()
	_press_button(JOY_BUTTON_BACK)
	_expect(menu.is_open() and paused and menu.buttons()[0].has_focus(), "gamepad Back opens the menu; Resume takes the focus")
	_press_button(JOY_BUTTON_BACK)
	_expect(not menu.is_open() and terrain_material.get_shader_parameter("debug_view") == debug_view, "gamepad Back closes it; the terrain's debug view unchanged (Back is handled before Lesson 01 reads it)")
	_expect(outside.has_focus(), "the control focused before the menu opened has the focus again")
	outside.free()
	var weathered := scene.get_node("Weathered") as WeatheredRock
	var queued := weathered.queued.size()
	_press_key(KEY_ESCAPE)
	_press_key(KEY_ENTER)
	_expect(not menu.is_open() and not paused and weathered.queued.size() == queued, "Enter on Resume: closed, no flow step queued (Lesson 23's Enter)")

	# 6. The settings page.
	_press_key(KEY_ESCAPE)
	_press_key(KEY_DOWN)
	_press_key(KEY_ENTER)
	var page := menu.settings_page()
	_expect(menu.page == PauseMenu.Page.SETTINGS and page.visible and page.rows.size() == settings.store.specs().size() and page.focus_controls.size() == settings.store.specs().size() + 2, "Settings: the page with %d rows; %d focusable controls (rows, Reset, Back)" % [page.rows.size(), page.focus_controls.size()])
	var first := page.focus_controls[0]
	_expect(first == page.control_for(&"stick", &"inner_deadzone") and first.has_focus(), "the first slider (stick inner deadzone) has the focus")
	var count := page.focus_controls.size()
	var walked := FocusChain.walk(first, count)
	var unique := {}
	for control in walked.slice(0, count):
		unique[control] = true
	_expect(walked.size() == count + 1 and unique.size() == count and walked[count] == first, "neighbors: %d steps down visit every control once and return to the first" % count)
	var order_ok := true
	for i in count:
		_press_key(KEY_DOWN)
		if root.gui_get_focus_owner() != page.focus_controls[(i + 1) % count]:
			order_ok = false
	_expect(order_ok and first.has_focus(), "ui_down events: the focus follows the list and wraps to the first")
	_press_key(KEY_UP)
	_expect(page.focus_controls[count - 1].has_focus(), "ui_up from the first: Back")
	_press_key(KEY_DOWN)
	_press_key(KEY_RIGHT)
	_expect(is_equal_approx(settings.value(&"stick", &"inner_deadzone"), 0.13) and is_equal_approx(radial.inner_deadzone, 0.13), "Right on the inner-deadzone slider: 0.12 -> 0.13, in the player's response")
	var stick := InputEventJoypadMotion.new()
	stick.device = 0
	stick.axis = JOY_AXIS_LEFT_Y
	stick.axis_value = 0.9
	var swallowed := page.swallowed_stick_events
	Input.parse_input_event(stick)
	Input.flush_buffered_events()
	var plot := page.get_node("%StickPlot") as ResponsePlot
	var live: float = plot.live_input.call()
	_expect(first.has_focus() and page.swallowed_stick_events == swallowed + 1 and absf(live - 0.9) < 0.01, "left stick 0.9: the focus stays, the event swallowed, the plot reads %.2f" % live)
	stick = stick.duplicate() as InputEventJoypadMotion
	stick.axis_value = 0.0
	Input.parse_input_event(stick)
	Input.flush_buffered_events()
	settings.set_value(&"stick", &"exponent", 3.0)
	var samples := plot.samples()
	var worst := 0.0
	for point in samples:
		worst = maxf(worst, absf(point.y - radial.shape(point.x)))
	# Vector2 holds 32-bit floats, so a sample matches shape() to about 1e-7.
	_expect(samples.size() == plot.segments + 1 and worst < 1e-6 and is_equal_approx(samples[plot.segments / 2].y, radial.shape(0.5)), "stick plot: %d points on the response with exponent 3 (largest difference %s)" % [samples.size(), String.num_scientific(worst)])
	# Left and Right where no slider takes them.
	var sensitivity_before: float = settings.value(&"look", &"sensitivity")
	var checks_stay := true
	for key in [&"invert_x", &"invert_y"]:
		var check := page.control_for(&"look", key)
		for code in [KEY_LEFT, KEY_RIGHT, KEY_RIGHT]:
			check.grab_focus()
			_press_key(code)
			if not check.has_focus():
				checks_stay = false
	_expect(checks_stay and settings.value(&"look", &"sensitivity") == sensitivity_before and settings.value(&"look", &"invert_x") == false, "Left and Right on the two check buttons: the focus stays; sensitivity and inversion unchanged")
	var reset_button := page.focus_controls[count - 2] as Button
	var back_button := page.focus_controls[count - 1] as Button
	reset_button.grab_focus()
	_press_key(KEY_LEFT)
	var reset_left_stays := reset_button.has_focus()
	_press_key(KEY_RIGHT)
	var reset_right_back := back_button.has_focus()
	_press_key(KEY_RIGHT)
	var back_right_stays := back_button.has_focus()
	_press_key(KEY_LEFT)
	_expect(reset_left_stays and reset_right_back and back_right_stays and reset_button.has_focus(), "Reset and Back: Right on Reset goes to Back, Left on Back to Reset; Left on Reset and Right on Back stay")
	_press_key(KEY_ENTER)
	_expect(settings.store.is_default() and radial.exponent == 1.6 and (page.control_for(&"stick", &"exponent") as HSlider).value == 1.6, "Reset: defaults in the store, the response and the slider")
	settings.set_value(&"look", &"invert_x", true)
	_press_key(KEY_ESCAPE)
	_expect(menu.page == PauseMenu.Page.MAIN and menu.buttons()[1].has_focus() and paused and FileAccess.file_exists(SETTINGS_PATH), "Escape on the settings page: main page, Settings focused, still paused, file written")
	var config := ConfigFile.new()
	_expect(config.load(SETTINGS_PATH) == OK and config.get_sections() == PackedStringArray(["meta", "stick", "trigger", "look", "audio", "dialogue"]) and config.get_value("look", "invert_x") == true and config.get_value("stick", "exponent") == 1.6, "settings.cfg: sections meta, stick, trigger, look, audio, dialogue; invert_x true")
	_press_key(KEY_ESCAPE)
	_expect(not menu.is_open() and not paused, "Escape: closed")
	var live_before: float = plot.get("_last_live")
	stick = stick.duplicate() as InputEventJoypadMotion
	stick.axis_value = 0.6
	Input.parse_input_event(stick)
	Input.flush_buffered_events()
	await process_frame
	await process_frame
	var live_closed: float = plot.get("_last_live")
	stick = stick.duplicate() as InputEventJoypadMotion
	stick.axis_value = 0.0
	Input.parse_input_event(stick)
	Input.flush_buffered_events()
	_expect(not plot.is_visible_in_tree() and live_closed == live_before, "menu closed, stick at 0.6: the hidden plot does not poll it (last reading %.2f)" % live_closed)
	settings.reset()

	# The scene freed with the menu open leaves the tree running.
	_press_key(KEY_ESCAPE)
	_expect(paused, "menu open before the scene is freed")
	scene.queue_free()
	await process_frame
	osc.set_destination(old_host, old_port)
	listener.close()


func _check_input_map() -> void:
	_expect(_has_key(&"toggle_pause_menu", KEY_ESCAPE) and _has_button(&"toggle_pause_menu", JOY_BUTTON_BACK) and InputMap.action_get_events(&"toggle_pause_menu").size() == 2, "Lesson 33: toggle_pause_menu is Escape and gamepad Back")
	_expect(_has_key(&"ui_cancel", KEY_ESCAPE) and _has_button(&"ui_cancel", JOY_BUTTON_B), "Lesson 33: ui_cancel is Escape and gamepad B")
	_expect(_keys(&"release_mouse") == [KEY_ESCAPE] and _has_key(&"cycle_debug_view", KEY_TAB) and _has_button(&"cycle_debug_view", JOY_BUTTON_BACK), "release_mouse keeps Escape; cycle_debug_view keeps Tab and Back")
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
	_expect(ProjectSettings.get_setting("application/run/main_scene") == SCENE, "run/main_scene is the Lesson 33 scene")
	var old: Node = (load(OLD_SCENE) as PackedScene).instantiate()
	_expect(old.get_node_or_null("Settings") == null and old.get_node_or_null("PauseLayer") == null and old.get_node("Player").get_script() != SettingsPlayer, "Lesson 32 scene: no Settings, no PauseLayer, its own player")
	old.free()


## Item-by-item comparison of two themes: names of differing items.
func _theme_differences(a: Theme, b: Theme) -> PackedStringArray:
	var out := PackedStringArray()
	if a.default_font_size != b.default_font_size or not _same_font(a.default_font, b.default_font):
		out.append("default font")
	var types := a.get_type_list()
	types.sort()
	var other_types := b.get_type_list()
	other_types.sort()
	if types != other_types:
		out.append("type list")
		return out
	for type in types:
		if a.get_type_variation_base(type) != b.get_type_variation_base(type):
			out.append("%s base" % type)
		for data_type in Theme.DATA_TYPE_MAX:
			# The lists come back in storage order, which a save can change.
			var names := a.get_theme_item_list(data_type, type)
			names.sort()
			var other_names := b.get_theme_item_list(data_type, type)
			other_names.sort()
			if names != other_names:
				out.append("%s items of kind %d" % [type, data_type])
				continue
			for item in names:
				var x: Variant = a.get_theme_item(data_type, item, type)
				var y: Variant = b.get_theme_item(data_type, item, type)
				var same := false
				if x is StyleBox:
					same = _same_properties(x, y)
				elif x is Font:
					same = _same_font(x, y)
				else:
					same = x == y
				if not same:
					out.append("%s/%s" % [type, item])
	return out


func _same_font(x: Font, y: Font) -> bool:
	if x == null or y == null:
		return x == y
	if x.get_class() != y.get_class():
		return false
	if x is SystemFont:
		return (x as SystemFont).font_names == (y as SystemFont).font_names
	if x is FontVariation:
		return (x as FontVariation).variation_embolden == (y as FontVariation).variation_embolden and _same_font((x as FontVariation).base_font, (y as FontVariation).base_font)
	return true


func _same_properties(x: Object, y: Object) -> bool:
	if x.get_class() != y.get_class():
		return false
	for property in x.get_property_list():
		if property["usage"] & PROPERTY_USAGE_STORAGE and property["name"] != "resource_path" and property["name"] != "resource_name":
			if x.get(property["name"]) != y.get(property["name"]):
				return false
	return true


func _addresses(messages: Array, address: String) -> Array:
	var out := []
	for message in messages:
		if message.address == address:
			out.append(message.args[0])
	return out


# Key and button events go through root.push_input(): delivered at once,
# GUI first, then _unhandled_input() (Lesson 32's test).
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
	while _addresses(out, address).size() < count and Time.get_ticks_msec() < deadline:
		OS.delay_msec(1)
		out.append_array(_drain(socket))
	OS.delay_msec(SETTLE_MS)
	out.append_array(_drain(socket))
	return out


func _keys(action: StringName) -> Array:
	var codes := []
	for event in InputMap.action_get_events(action):
		if event is InputEventKey:
			codes.append((event as InputEventKey).physical_keycode)
		else:
			codes.append(-1)
	return codes


# Godot's built-in ui_* actions store keycode (the key's label); the
# project's own actions store physical_keycode (its place).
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
