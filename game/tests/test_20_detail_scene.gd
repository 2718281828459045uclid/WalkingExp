extends SceneTree
## Lesson 20: the Lesson 20 scene, headless (no pixels;
## test_20_normal_map_pixels.gd and the screenshot measurements in the
## README cover the image).
##   1. Wiring: Boulders, ClimbFace, the gallery's rocks and the triplanar
##      swatch draw with detail_rock_material.tres; Lesson 17's switch has
##      it as an original; DetailSwitch reaches the material, its lit copy
##      and the five gallery copies; the two UV swatches use
##      normal_map_swatch.gdshader with green as stored and flipped.
##   2. Light: DayCycle stopped at 17:30 on day 172; the sun about 18.8°
##      high; it reaches the climbing face's front (N.L > 0), which it
##      never does on the Lesson 19 day.
##   3. Swatches: three spheres resting on the terrain.
##   4. Keys: [ ] ' \ cycle source, blend, view and filter on every
##      material, also after F5 has switched the rocks to a lit copy; the
##      shown material follows; HUD line.
##   5. Input map (the new keys keyboard only and unshared, and the
##      bindings of Lessons 15-19); the Lesson 19 scene keeps the
##      weathered material and has no DetailSwitch. (The run/main_scene
##      check moved to test_21_halfedge_scene.gd with Lesson 21.)
## Run: Godot --headless --path game -s res://tests/test_20_detail_scene.gd

const SCENE := "res://scenes/lessons/20_detail_normals.tscn"
const OLD_SCENE := "res://scenes/lessons/19_sky_and_time_of_day.tscn"

var _failures := 0


func _initialize() -> void:
	await _check_scene()
	_check_input_map()
	print("test_20_detail_scene: %s" % ("ok" if _failures == 0 else "%d failure(s)" % _failures))
	quit(0 if _failures == 0 else 1)


func _check_scene() -> void:
	var scene: Node = (load(SCENE) as PackedScene).instantiate()
	root.add_child(scene)
	for k in 5:
		await process_frame
	var switch := scene.get_node("DetailSwitch") as DetailNormalSwitch
	var shading := scene.get_node("Shading") as ShadingSwitch
	var gallery := scene.get_node("Gallery") as ShadingGallery
	var boulders := scene.get_node("Rocks/Boulders") as CurvatureMesher
	var face := scene.get_node("ClimbFace") as ClimbableRock
	var detail := switch.material

	# 1. Wiring.
	_expect(detail != null and detail.shader.resource_path.ends_with("rock_detail.gdshader"), "DetailSwitch.material uses rock_detail.gdshader")
	_expect(boulders.material == detail and face.material == detail and gallery.rock_material == detail, "Boulders, ClimbFace and the gallery's rock_material are the detail material")
	_expect(shading.originals.get(boulders) == detail and shading.lit_materials.has(detail), "Lesson 17's switch holds it as an original and made a lit copy")
	var materials := switch.materials()
	_expect(materials.size() == 7, "DetailSwitch reaches 7 materials (original, lit copy, 5 gallery columns): %d" % materials.size())
	var swatch_uv := (scene.get_node("Swatches/NormalMap") as MeshInstance3D).get_surface_override_material(0) as ShaderMaterial
	var swatch_flipped := (scene.get_node("Swatches/NormalMapFlipped") as MeshInstance3D).get_surface_override_material(0) as ShaderMaterial
	var swatch_tri := (scene.get_node("Swatches/Triplanar") as MeshInstance3D).get_surface_override_material(0)
	_expect(swatch_uv.shader.resource_path.ends_with("normal_map_swatch.gdshader") and swatch_uv.get_shader_parameter("flip_green") == false and swatch_flipped.get_shader_parameter("flip_green") == true and swatch_uv.get_shader_parameter("normal_texture") != null, "UV swatches: NORMAL_MAP shader, green as stored and flipped, a texture")
	_expect(swatch_tri == detail, "triplanar swatch shares the detail material")
	_expect(detail.get_shader_parameter("detail_normal_texture") is Texture2D, "the baked map is assigned to detail_normal_texture")

	# 2. Light.
	var day := scene.get_node("DayCycle") as DayCycle
	var sun := scene.get_node("Sun") as DirectionalLight3D
	var to_sun := sun.global_transform.basis.z
	var n_dot_l := face.face_normal_world().dot(to_sun)
	_expect(day.day_of_year == 172 and is_equal_approx(day.hour, 17.5) and day.time_scale() == 0.0, "DayCycle stopped at 17:30 on day 172")
	_expect(absf(rad_to_deg(day.sun_elevation) - 18.8) < 0.1 and day.key_body == DayCycle.Body.SUN, "sun %.2f° above the horizon" % rad_to_deg(day.sun_elevation))
	_expect(n_dot_l > 0.2, "the sun reaches the climbing face's front: N.L = %.2f" % n_dot_l)

	# 3. Swatches.
	var terrain := scene.get_node("Terrain") as Terrain
	var resting := true
	for name in ["NormalMap", "NormalMapFlipped", "Triplanar"]:
		var sphere := scene.get_node("Swatches/" + name) as MeshInstance3D
		var p := sphere.global_position
		resting = resting and absf(p.y - terrain.height_at(p.x, p.z) - (sphere.mesh as SphereMesh).radius) < 1e-3
	_expect(resting, "the three swatches rest on the terrain")

	# 4. Keys.
	_expect(_all(materials, "detail_source", 1) and _all(materials, "detail_blend", 2) and _all(materials, "detail_view", 0) and _all(materials, "detail_filter", true), "start: procedural analytic, whiteout, lit, filter on, on all materials")
	scene._unhandled_input(_key(KEY_BRACKETLEFT))
	_expect(switch.source == DetailNormalSwitch.Source.FINITE and _all(materials, "detail_source", 2), "[ -> finite differences on all materials")
	scene._unhandled_input(_key(KEY_BRACKETRIGHT))
	_expect(switch.blend == NormalDetail.Blend.REORIENTED and _all(materials, "detail_blend", 3), "] -> reoriented")
	scene._unhandled_input(_key(KEY_APOSTROPHE))
	_expect(switch.view == DetailNormalSwitch.View.NORMAL and _all(materials, "detail_view", 1), "' -> detail-normal view")
	scene._unhandled_input(_key(KEY_BACKSLASH))
	_expect(not switch.filter and _all(materials, "detail_filter", false), "\\ -> filter off")
	scene._unhandled_input(_key(KEY_F5))
	var shown := boulders.material as ShaderMaterial
	_expect(shown == shading.lit_materials[detail] and shown.get_shader_parameter("detail_source") == 2, "F5: the lit copy is shown and carries the settings")
	scene._unhandled_input(_key(KEY_BRACKETLEFT))
	_expect(shown.get_shader_parameter("detail_source") == 3 and detail.get_shader_parameter("detail_source") == 3, "[ while lit: the shown copy and the original change together (baked texture)")
	for k in 2:
		scene._unhandled_input(_key(KEY_BRACKETLEFT))
	_expect(switch.source == DetailNormalSwitch.Source.ANALYTIC, "[ wraps through none back to analytic")
	for k in 6:
		scene._unhandled_input(_key(KEY_APOSTROPHE))
	_expect(switch.view == DetailNormalSwitch.View.LIT, "' wraps through seven views")
	(scene as Node3D).call("_update_hud")
	var label := scene.get_node("HUD/LightLabel") as Label
	_expect(label.text.contains("detail: procedural, analytic") and label.text.contains("blend: reoriented") and label.text.contains("time 17:30"), "HUD/LightLabel: the detail line and the Lesson 19 lines")
	scene.queue_free()
	await process_frame


func _all(materials: Array[ShaderMaterial], uniform: String, value: Variant) -> bool:
	for m in materials:
		if m.get_shader_parameter(uniform) != value:
			return false
	return true


func _check_input_map() -> void:
	_expect(_keys(&"cycle_detail_source") == [KEY_BRACKETLEFT] and _keys(&"cycle_detail_blend") == [KEY_BRACKETRIGHT] and _keys(&"cycle_detail_view") == [KEY_APOSTROPHE] and _keys(&"toggle_detail_filter") == [KEY_BACKSLASH], "[ ] ' \\ bound, keyboard only")
	_expect(_keys(&"cycle_time_scale") == [KEY_SLASH] and _keys(&"scrub_time_back") == [KEY_COMMA] and _keys(&"scrub_time_forward") == [KEY_PERIOD] and _keys(&"cycle_sky_model") == [KEY_F10] and _keys(&"toggle_volumetric_fog") == [KEY_SEMICOLON], "Lesson 19 keys / , . F10 ;")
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
		for code in [KEY_BRACKETLEFT, KEY_BRACKETRIGHT, KEY_APOSTROPHE, KEY_BACKSLASH]:
			if _has_key(action, code):
				taken.append(action)
	_expect(taken.size() == 4, "each new key carries one action: %s" % [taken])
	var old: Node = (load(OLD_SCENE) as PackedScene).instantiate()
	var old_material := (old.get_node("Rocks/Boulders") as CurvatureMesher).material as ShaderMaterial
	_expect(old.get_node_or_null("DetailSwitch") == null and old.get_node_or_null("Swatches") == null and old_material.shader.resource_path.ends_with("rock_weathering.gdshader"), "Lesson 19 scene has no DetailSwitch or Swatches and keeps the weathered material")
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
	if not condition:
		_failures += 1
		printerr("FAIL: " + message)
	else:
		print("ok    " + message)
