extends SceneTree
## Lesson 19: DayCycle and the Lesson 19 scene, headless (no pixels;
## tools/sky_perf.sh and the screenshot measurements in the README cover
## the image).
##   1. Wiring: DayCycle drives the Sun, the atmosphere material is the sky,
##      the Atmosphere's parameters are in the material; HollowFog uses the
##      fog shader; the Environment's fog settings.
##   2. Start: the Sun points where the Lesson 18 Sun points (within 0.5
##      degrees), colored by the CPU transmittance, sRGB-encoded (Godot
##      decodes a light's color from sRGB).
##   3. The clock: advance() at each time scale, the time-scale key, scrub()
##      and the scrub keys held for some frames, wrap at midnight.
##   4. A day in 3.75-minute steps: the light points at the body it shows,
##      sun while its disc is up and moon after, with the CPU color and
##      energy; the light's brightness changes by less than 0.01 at the
##      switch; it is dark (linear luminance below 1e-3) only within 0.1 h
##      of sunrise and sunset; the sky uniforms follow.
##   5. Keys: F10 through the three skies and back; ; toggles volumetric
##      fog.
##   6. Lesson 18 presets under the moving sun: F8 applies a preset after
##      the clock has moved, the clock leaves the preset's shadow settings
##      alone, and apply() leaves the light's direction alone.
##   7. HUD; input map (the new keys, F8, F9, the Lesson 15-17 bindings);
##      the Lesson 18 scene keeps its own sky and sun. (The run/main_scene
##      check moved to test_20_detail_scene.gd.)
## Run: Godot --headless --path game -s res://tests/test_19_day_cycle_scene.gd

const SCENE := "res://scenes/lessons/19_sky_and_time_of_day.tscn"
const OLD_SCENE := "res://scenes/lessons/18_shadows_and_gi.tscn"

var _failures := 0


func _initialize() -> void:
	await _check_scene()
	_check_input_map()
	print("test_19_day_cycle_scene: %s" % ("ok" if _failures == 0 else "%d failure(s)" % _failures))
	quit(0 if _failures == 0 else 1)


func _check_scene() -> void:
	var scene: Node = (load(SCENE) as PackedScene).instantiate()
	root.add_child(scene)
	for k in 5:
		await process_frame
	var day := scene.get_node("DayCycle") as DayCycle
	var sun := scene.get_node("Sun") as DirectionalLight3D
	var environment := (scene.get_node("WorldEnvironment") as WorldEnvironment).environment
	var sky_material := day.sky_material
	var fog := scene.get_node("HollowFog") as FogVolume

	# 1. Wiring.
	_expect(day.light == sun and environment.sky.sky_material == sky_material and sky_material.shader.resource_path.ends_with("atmosphere.gdshader"), "DayCycle drives Sun; the atmosphere material is the sky")
	var parameters := day.atmosphere.shader_parameters()
	var copied := true
	for key in parameters:
		copied = copied and sky_material.get_shader_parameter(key) == parameters[key]
	_expect(copied, "the Atmosphere's %d parameters are in the sky material" % parameters.size())
	_expect((fog.material as ShaderMaterial).shader.resource_path.ends_with("hollow_fog.gdshader") and fog.shape == RenderingServer.FOG_VOLUME_SHAPE_BOX, "HollowFog: a box FogVolume with hollow_fog.gdshader")
	_expect(environment.fog_enabled and environment.fog_aerial_perspective == 1.0 and environment.fog_height_density > 0.0 and environment.volumetric_fog_enabled and environment.volumetric_fog_density == 0.0, "Environment: fog with aerial perspective and height fog; volumetric fog on, no global density")

	# 2. Start.
	var old: Node = (load(OLD_SCENE) as PackedScene).instantiate()
	var old_direction := (old.get_node("Sun") as DirectionalLight3D).transform.basis.z.normalized()
	old.free()
	var angle := rad_to_deg(sun.global_basis.z.angle_to(old_direction))
	var expected_color := day.atmosphere.transmittance_toward(day.sun_elevation, day.transmittance_steps) * DayCycle.disc_fraction(day.sun_elevation, deg_to_rad(day.disc_radius_degrees))
	_expect(angle < 0.5 and day.key_body == DayCycle.Body.SUN, "start: the Sun %.2f deg from the Lesson 18 Sun" % angle)
	_expect(_close(sun.light_color, _encoded(expected_color), 1e-5) and sun.light_energy == day.sun_energy, "start: light color %s = CPU transmittance x sun color %s, sRGB-encoded" % [sun.light_color, expected_color])

	# 3. The clock.
	day.time_scale_index = 0
	var h := day.hour
	day.advance(10.0)
	_expect(day.hour == h, "time scale 0: the clock stands")
	day.time_scale_index = 1
	day.advance(60.0)
	_expect(absf(day.hour - h - 1.0) < 1e-9, "time scale 60: 60 real seconds = 1 hour (%.4f -> %.4f)" % [h, day.hour])
	scene._unhandled_input(_key(KEY_SLASH))
	_expect(day.time_scale_index == 2 and day.time_scale() == 600.0, "/ steps the time scale to 600")
	scene._unhandled_input(_key(KEY_SLASH))
	scene._unhandled_input(_key(KEY_SLASH))
	scene._unhandled_input(_key(KEY_SLASH))
	_expect(day.time_scale_index == 1, "/ wraps around the four time scales")
	day.time_scale_index = 0
	day.set_hour(23.5)
	day.scrub(1.0, 0.5)
	_expect(absf(day.hour - 0.5) < 1e-9, "scrub forward 0.5 s at 2 h/s from 23:30 wraps to 00:30 (%.4f)" % day.hour)
	day.scrub(-1.0, 0.5)
	_expect(absf(day.hour - 23.5) < 1e-9, "scrub backward returns to 23:30")
	day.set_hour(12.0)
	Input.action_press("scrub_time_forward")
	for k in 10:
		await process_frame
	Input.action_release("scrub_time_forward")
	var forward := day.hour
	Input.action_press("scrub_time_back")
	for k in 10:
		await process_frame
	Input.action_release("scrub_time_back")
	_expect(forward > 12.0 and day.hour < forward, "holding . runs the clock forward (12:00 -> %.3f h), holding , backward (-> %.3f h)" % [forward, day.hour])

	# 4. A day in 3.75-minute steps.
	var radius := deg_to_rad(day.disc_radius_degrees)
	var pointed := true
	var bodies := true
	var colored := true
	var dark_hours := []
	var uniforms := true
	var previous_body := -1
	var switches := 0
	var switch_hours := []
	for k in 96 * 4:
		day.set_hour(k * 0.0625)
		var body := DayCycle.Body.SUN if day.sun_elevation > -radius else DayCycle.Body.MOON
		bodies = bodies and day.key_body == body
		var toward := day.sun_direction if body == DayCycle.Body.SUN else day.moon_direction
		pointed = pointed and sun.global_basis.z.angle_to(toward) < 1e-4
		var elevation := day.sun_elevation if body == DayCycle.Body.SUN else day.moon_elevation
		var t := day.atmosphere.transmittance_toward(elevation, day.transmittance_steps) * DayCycle.disc_fraction(elevation, radius)
		var c := day.sun_color if body == DayCycle.Body.SUN else day.moon_color
		colored = colored and _close(sun.light_color, _encoded(Vector3(c.r * t.x, c.g * t.y, c.b * t.z)), 1e-5) and is_equal_approx(sun.light_energy, day.sun_energy if body == DayCycle.Body.SUN else day.moon_energy)
		if _luminance(sun) < 1e-3:
			dark_hours.append(day.hour)
		uniforms = uniforms and sky_material.get_shader_parameter("sun_direction") == day.sun_direction and sky_material.get_shader_parameter("moon_direction") == day.moon_direction
		if previous_body >= 0 and previous_body != body:
			switches += 1
			switch_hours.append([(k - 1) * 0.0625, k * 0.0625])
		previous_body = body
	_expect(bodies and switches == 2, "the light shows the sun while its disc is up, the moon after (%d switches in a day)" % switches)
	_expect(pointed, "the light's +z points at the body it shows, at every step")
	_expect(colored, "light color = CPU transmittance x body color (sRGB-encoded), energy = the body's, at every step")
	# Q: How large is the jump at the switch itself?
	# A: Bisect each 3.75-minute step that contains a switch down to 1e-7 h
	#    and compare the light's luminance on the two sides.
	var biggest_jump := 0.0
	var switch_darkness := []
	for bracket in switch_hours:
		var a: float = bracket[0]
		var b: float = bracket[1]
		day.set_hour(a)
		var body_a := day.key_body
		for k in 40:
			var m := 0.5 * (a + b)
			day.set_hour(m)
			if day.key_body == body_a:
				a = m
			else:
				b = m
		day.set_hour(a)
		var before := _luminance(sun)
		day.set_hour(b)
		biggest_jump = maxf(biggest_jump, absf(_luminance(sun) - before))
		switch_darkness.append(minf(before, _luminance(sun)))
	_expect(biggest_jump < 0.01, "at the sun-moon switch the light's luminance jumps by %.4f (< 0.01)" % biggest_jump)
	# Q: Does the light ever go dark?
	# A: Yes, for a minute or two: below the horizon the sun's transmittance
	#    is 0 (its ray meets the ground), and the light shows the sun until
	#    the whole disc has set. Elsewhere the moon (energy > 0) lights it.
	var near_switch := dark_hours.all(func(x: float) -> bool: return absf(x - day.sunrise_hour()) < 0.1 or absf(x - day.sunset_hour()) < 0.1)
	var dark_at_switch := switch_darkness.all(func(x: float) -> bool: return x < 1e-3)
	_expect(near_switch and dark_at_switch and day.moon_energy > 0.0, "the light is dark (linear luminance < 1e-3) at the two switches %s and at no step farther than 0.1 h from sunrise or sunset %s" % [switch_darkness, dark_hours])
	_expect(uniforms, "the sky material's sun and moon directions follow the clock")
	day.set_hour(0.0)
	_expect(day.key_body == DayCycle.Body.MOON and day.moon_elevation > 0.5 and is_equal_approx(sun.light_energy, day.moon_energy), "midnight: the moon %.1f deg high is the key light" % rad_to_deg(day.moon_elevation))

	# 5. Keys.
	var skies: Array = scene.sky_materials
	var cycled := true
	for k in range(1, skies.size() + 1):
		scene._unhandled_input(_key(KEY_F10))
		cycled = cycled and environment.sky.sky_material == skies[k % skies.size()]
	_expect(skies.size() == 3 and skies[1] is PhysicalSkyMaterial and skies[2] is ProceduralSkyMaterial and cycled and scene.sky_index == 0, "F10 steps atmosphere, PhysicalSkyMaterial, ProceduralSkyMaterial, back to atmosphere")
	scene._unhandled_input(_key(KEY_SEMICOLON))
	var off := not environment.volumetric_fog_enabled
	scene._unhandled_input(_key(KEY_SEMICOLON))
	_expect(off and environment.volumetric_fog_enabled, "; switches volumetric fog off and on")

	# 6. Lesson 18 presets under the moving sun.
	var lighting := scene.get_node("Lighting") as LightPresetSwitch
	day.set_hour(9.0)
	var direction := sun.global_basis.z
	scene._unhandled_input(_key(KEY_F8))
	_expect(lighting.index == 1 and not sun.shadow_enabled and sun.global_basis.z.is_equal_approx(direction), "F8 at 09:00 applies preset 2 (no sun shadow); the light's direction is unchanged")
	scene._unhandled_input(_key(KEY_F8))
	var mode := sun.directional_shadow_mode
	day.set_hour(17.0)
	day.set_hour(22.0)
	_expect(sun.shadow_enabled and sun.directional_shadow_mode == mode and mode == DirectionalLight3D.SHADOW_ORTHOGONAL and lighting.index == 2, "the clock (17:00, 22:00) leaves preset 3's shadow settings in place")
	for k in lighting.presets.size() - 2:
		scene._unhandled_input(_key(KEY_F8))
	_expect(lighting.index == 0, "F8 back to preset 1")

	# 7. HUD.
	day.set_hour(15.56)
	await process_frame
	var label := scene.get_node("HUD/LightLabel") as Label
	_expect(label.text.contains("time 15:34") and label.text.contains("sunrise 06:11") and label.text.contains("[F10]") and label.text.contains("preset 1/15"), "HUD/LightLabel: time, sunrise, sky key, and the Lesson 18 lines")
	print("      DayCycle.update(): %d us" % day.update_microseconds)
	scene.queue_free()
	await process_frame


func _check_input_map() -> void:
	_expect(_keys(&"cycle_time_scale") == [KEY_SLASH] and _keys(&"scrub_time_back") == [KEY_COMMA] and _keys(&"scrub_time_forward") == [KEY_PERIOD], "/ , . bound, keyboard only")
	_expect(_keys(&"cycle_sky_model") == [KEY_F10] and _keys(&"toggle_volumetric_fog") == [KEY_SEMICOLON], "F10 and ; bound, keyboard only")
	_expect(_keys(&"cycle_light_preset") == [KEY_F8] and _keys(&"cycle_shadow_bias") == [KEY_F9], "Lesson 18 keys F8, F9")
	_expect(_keys(&"cycle_shading_model") == [KEY_F5] and _keys(&"cycle_light_term") == [KEY_F6] and _keys(&"toggle_lesson_hud") == [KEY_F7], "Lesson 17 keys F5, F6, F7")
	_expect(_has_key(&"toggle_crawl", KEY_F3) and _has_button(&"toggle_crawl", JOY_BUTTON_GUIDE) and _has_key(&"toggle_crawl_debug", KEY_F4), "Lesson 16 keys F3 (and Guide), F4")
	_expect(_has_key(&"toggle_climb", KEY_0) and _has_button(&"toggle_climb", JOY_BUTTON_START) and _keys(&"toggle_climb_debug") == [KEY_F1] and _keys(&"cycle_arm_solver") == [KEY_F2], "Lesson 15 keys 0 (and Start), F1, F2")
	var guide_actions := InputMap.get_actions().filter(func(a: StringName) -> bool: return _has_button(a, JOY_BUTTON_GUIDE))
	_expect(guide_actions == [&"toggle_crawl"], "Guide carries one action: %s" % [guide_actions])
	_expect(_has_key(&"cycle_tick_rate", KEY_T) and _has_button(&"cycle_tick_rate", JOY_BUTTON_DPAD_UP), "cycle_tick_rate on T and D-pad up (Lesson 02)")
	_expect(_has_key(&"cycle_stance_tick_rate", KEY_9) and not _has_key(&"cycle_tick_rate", KEY_9), "cycle_stance_tick_rate on 9 (Lesson 14)")
	var taken := []
	for action in InputMap.get_actions():
		if String(action).begins_with("ui_"):
			continue
		for code in [KEY_SLASH, KEY_COMMA, KEY_PERIOD, KEY_F10, KEY_SEMICOLON]:
			if _has_key(action, code):
				taken.append(action)
	_expect(taken.size() == 5, "each new key carries one action: %s" % [taken])
	var old: Node = (load(OLD_SCENE) as PackedScene).instantiate()
	var old_sky := (old.get_node("WorldEnvironment") as WorldEnvironment).environment.sky.sky_material
	_expect(old.get_node_or_null("DayCycle") == null and old.get_node_or_null("HollowFog") == null and old_sky is ProceduralSkyMaterial, "Lesson 18 scene has no DayCycle or HollowFog and keeps its ProceduralSkyMaterial")
	old.free()


## Luminance of the light's linear color (the renderer decodes light_color
## from sRGB) times its energy.
func _luminance(light: DirectionalLight3D) -> float:
	var c := light.light_color.srgb_to_linear()
	return light.light_energy * (0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b)


## The linear color v as the light receives it: sRGB-encoded.
func _encoded(v: Vector3) -> Vector3:
	var c := Color(v.x, v.y, v.z).linear_to_srgb()
	return Vector3(c.r, c.g, c.b)


func _close(color: Color, v: Vector3, tolerance: float) -> bool:
	return absf(color.r - v.x) < tolerance and absf(color.g - v.y) < tolerance and absf(color.b - v.z) < tolerance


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
	if not condition:
		_failures += 1
		printerr("FAIL: " + message)
	else:
		print("ok    " + message)
