extends SceneTree
## Lesson 22: the Lesson 22 scene, headless (no pixels; tools/render_check.sh
## shows the colors).
##   1. Wiring: Curvature (CurvatureMap) with the inspector and the two rock
##      targets, start quantity K; Halfedges starts off; HUD/CurvatureLabel,
##      HUD/CurvatureBar.
##   2. Overlays: one per rock, shown, with the rock's vertex count and
##      transform and one color per vertex; the rock's own mesh instance
##      hidden; an overlay follows its rock when the rock is hidden.
##      Colors: the end colors beyond the range, the neutral color at zero,
##      the no-value color on the pile's cut (boundary) vertices.
##   3. Gauss-Bonnet on the real meshes: ClimbFace 4π, Boulders 2π · (-8),
##      and 2πχ on each of the pile's three components.
##   4. Pick with the halfedge view off: the crosshair's vertex on the
##      ClimbFace; the HUD lists the discrete value and Lesson 09's
##      implicit value at that vertex (the CurvatureMesher's own number).
##   5. Keys: ` steps K, H, k1, k2, off (off restores the rocks' own mesh
##      instances and hides the label); F12 steps discrete, implicit,
##      difference; a change of area_rule recomputes; with - (halfedge
##      view) on, the curvature HUD moves below MeshLabel.
##   6. Input map (the new keys keyboard only and unshared, the bindings of
##      Lessons 15-21); the Lesson 21 scene has no
##      Curvature node.
## Run: Godot --headless --path game -s res://tests/test_22_curvature_scene.gd

const SCENE := "res://scenes/lessons/22_discrete_curvature.tscn"
const OLD_SCENE := "res://scenes/lessons/21_halfedge_mesh.tscn"

var _failures := 0


func _initialize() -> void:
	await _check_scene()
	_check_input_map()
	print("test_22_curvature_scene: %s" % ("ok" if _failures == 0 else "%d failure(s)" % _failures))
	quit(0 if _failures == 0 else 1)


func _check_scene() -> void:
	var scene: Node = (load(SCENE) as PackedScene).instantiate()
	root.add_child(scene)
	for k in 10:
		await physics_frame
	await process_frame
	var map := scene.get_node("Curvature") as CurvatureMap
	var inspector := scene.get_node("Halfedges") as HalfedgeInspector
	var boulders := scene.get_node("Rocks/Boulders") as CurvatureMesher
	var face := scene.get_node("ClimbFace") as ClimbableRock

	# 1. Wiring.
	_expect(map != null and map.inspector == inspector and map.targets == [boulders, face], "Curvature: inspector Halfedges, targets Boulders and ClimbFace")
	_expect(map.start_quantity == CurvatureMap.Quantity.GAUSSIAN and map.quantity == CurvatureMap.Quantity.GAUSSIAN and map.source == CurvatureMap.Source.DISCRETE, "start: K, discrete")
	_expect(inspector.start_view == HalfedgeInspector.View.OFF and inspector.view == HalfedgeInspector.View.OFF, "Halfedges starts off (Lesson 21 scene: star view)")
	_expect(scene.get_node("HUD/CurvatureLabel") is Label and scene.get_node("HUD/CurvatureBar") is TextureRect, "HUD/CurvatureLabel and HUD/CurvatureBar")

	# 2. Overlays.
	for rock: CurvatureMesher in [boulders, face]:
		var overlay := map.overlay_for(rock)
		var instance := HalfedgeInspector.mesh_instance_of(rock)
		var ok := overlay != null and overlay.visible and not instance.visible
		ok = ok and overlay.mesh.surface_get_array_len(0) == rock.vertex_count()
		ok = ok and (overlay.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR] as PackedColorArray).size() == rock.vertex_count()
		ok = ok and overlay.global_transform.is_equal_approx(instance.global_transform)
		_expect(ok, "%s: overlay shown with %d vertices and colors at the rock's transform; the rock's mesh instance hidden" % [rock.name, rock.vertex_count()])
		_expect(not overlay.get_parent() == rock and map.get_children(true).has(overlay) and not map.get_children(false).has(overlay), "%s: overlay is an internal child of Curvature" % rock.name)
	boulders.visible = false
	await process_frame
	_expect(not map.overlay_for(boulders).visible and map.overlay_for(face).visible, "Boulders hidden (Lesson 08 R: slices only): its overlay hidden too")
	boulders.visible = true
	await process_frame
	var pile_entry := map.entry_for(boulders)
	var face_entry := map.entry_for(face)
	_expect(_close(map.color_of(face_entry, 0.0), Colormap.NEUTRAL) and _close(map.color_of(face_entry, 10.0 * face_entry.limits[1]), Colormap.WARM) and _close(map.color_of(face_entry, -10.0 * face_entry.limits[1]), Colormap.COOL) and map.color_of(face_entry, NAN) == map.no_value_color, "colors: 0 neutral, beyond ±limit the end colors, NAN the no-value color")
	var pile := pile_entry.halfedges
	var pile_colors := map.overlay_for(boulders).mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR] as PackedColorArray
	# The mesh stores colors as 8 bits per channel, so they are compared
	# within 2/255.
	var boundary_gray := true
	var boundary_count := 0
	for v in boulders.vertex_count():
		if pile.is_boundary_vertex(v):
			boundary_count += 1
			boundary_gray = boundary_gray and _close(pile_colors[v], map.no_value_color)
	_expect(boundary_count > 0 and boundary_gray, "Boulders: the %d boundary vertices of the cut carry the no-value color" % boundary_count)
	var own := face_entry.limits[1] != pile_entry.limits[1]
	_expect(own and face_entry.limits[1] > 0.0 and pile_entry.limits[1] > 0.0, "ranges per rock (95 %% quantile of |K|): ClimbFace ±%.1f /m², Boulders ±%.2f /m²" % [face_entry.limits[1], pile_entry.limits[1]])
	map.shared_range = true
	await process_frame
	_expect(face_entry.limits[1] == pile_entry.limits[1] and face_entry.limits[1] > 0.0, "shared_range: one range for both rocks, ±%.1f /m²" % face_entry.limits[1])
	map.shared_range = false
	await process_frame

	# 3. Gauss-Bonnet on the scene's meshes.
	var c_face := map.curvature_for(face)
	var c_pile := map.curvature_for(boulders)
	_expect(c_face.mesh == inspector.mesh_for(face) and c_pile.mesh == pile, "the map reads the inspector's cached halfedge meshes")
	_expect(absf(c_face.total_angle_defect - 4.0 * PI) < 1e-9, "ClimbFace: Σ defect = 4π (error %s)" % _sci(c_face.gauss_bonnet_error()))
	_expect(pile.euler_characteristic() == -8 and absf(c_pile.total_angle_defect + 16.0 * PI) < 1e-9, "Boulders: Σ defect = 2π · (-8) (error %s)" % _sci(c_pile.gauss_bonnet_error()))
	var per := true
	for k in pile.component_count():
		per = per and absf(c_pile.component_angle_defect(k) - TAU * pile.components[k].euler_characteristic) < 1e-9
	_expect(pile.component_count() == 3 and per, "Boulders: 2πχ on each of the 3 components (χ 2, -5, -5)")
	print("      obtuse faces: ClimbFace %d of %d, Boulders %d of %d; negative weights %d, %d" % [c_face.obtuse_faces, face.triangle_count(), c_pile.obtuse_faces, boulders.triangle_count(), c_face.negative_weights, c_pile.negative_weights])

	# 4. Pick and HUD.
	_expect(inspector.target == face and inspector.vertex >= 0, "pick with the halfedge view off: ClimbFace vertex %d" % inspector.vertex)
	var entry := map.entry_for(face)
	var v := inspector.vertex
	_expect(map.implicit_value(entry, CurvatureMap.Quantity.MEAN, v) == float(face.mean_curvatures[v]) and map.implicit_value(entry, CurvatureMap.Quantity.GAUSSIAN, v) == float(face.gaussian_curvatures[v]), "implicit value = the CurvatureMesher's Lesson 09 number at the same vertex")
	_expect(map.discrete_value(entry, CurvatureMap.Quantity.GAUSSIAN, v) == c_face.gaussian[v], "discrete value = DiscreteCurvature.gaussian at the vertex")
	(scene as Node3D).call("_update_hud")
	var label := scene.get_node("HUD/CurvatureLabel") as Label
	var bar := scene.get_node("HUD/CurvatureBar") as TextureRect
	var crosshair := scene.get_node("HUD/Crosshair") as Control
	_expect(label.visible and bar.visible and bar.texture != null and crosshair.visible, "HUD: label, color bar and crosshair shown")
	_expect(label.text.contains("ClimbFace vertex %d" % v) and label.text.contains("discrete") and label.text.contains("implicit") and label.text.contains("2πχ (χ 2)") and label.text.contains("2πχ (χ -8)"), "HUD: the vertex, both numbers, Gauss-Bonnet per rock")
	_expect(is_equal_approx(bar.position.y, 16.0) and is_equal_approx(label.position.y, 36.0), "HUD in the top right corner while MeshLabel is hidden")

	# 5. Keys.
	var order := [CurvatureMap.Quantity.MEAN, CurvatureMap.Quantity.MAX_PRINCIPAL, CurvatureMap.Quantity.MIN_PRINCIPAL, CurvatureMap.Quantity.OFF, CurvatureMap.Quantity.GAUSSIAN]
	var stepped := true
	var meshes := []
	for q in order:
		scene._unhandled_input(_key(KEY_QUOTELEFT))
		await process_frame
		stepped = stepped and map.quantity == q
		meshes.append(map.overlay_for(face).mesh)
		if q == CurvatureMap.Quantity.OFF:
			(scene as Node3D).call("_update_hud")
			var restored := HalfedgeInspector.mesh_instance_of(face).visible and HalfedgeInspector.mesh_instance_of(boulders).visible
			restored = restored and not map.overlay_for(face).visible and not map.overlay_for(boulders).visible
			_expect(restored and not label.visible and not bar.visible and not crosshair.visible, "` to off: the rocks' own meshes back, overlays, label, bar and crosshair hidden")
	_expect(stepped, "` steps K -> H -> k1 -> k2 -> off -> K")
	_expect(meshes[0] != meshes[1] and meshes[1] != meshes[2], "each quantity rebuilds the overlay's colors")
	var legend_before := map.legend_image().get_pixel(0, 0)
	for s in [CurvatureMap.Source.IMPLICIT, CurvatureMap.Source.DIFFERENCE, CurvatureMap.Source.DISCRETE]:
		scene._unhandled_input(_key(KEY_F12))
		await process_frame
		_expect(map.source == s, "F12 -> %s" % CurvatureMap.SOURCE_NAMES[s])
		if s == CurvatureMap.Source.DIFFERENCE:
			_expect(_close(map.legend_image().get_pixel(0, 0), Colormap.sequential(0.0)) and _close(map.color_of(map.entry_for(face), 0.0), Colormap.sequential(0.0)), "difference: sequential map, 0 at its dark end")
	_expect(_close(legend_before, Colormap.COOL), "discrete: the legend starts at the cool end")
	var before := map.curvature_for(face)
	map.area_rule = DiscreteCurvature.AreaRule.BARYCENTRIC
	await process_frame
	var after := map.curvature_for(face)
	_expect(after != before and after.area_rule == DiscreteCurvature.AreaRule.BARYCENTRIC and absf(after.total_angle_defect - before.total_angle_defect) < 1e-9, "area_rule BARYCENTRIC: recomputed; the defects do not depend on the area")
	map.area_rule = DiscreteCurvature.AreaRule.MIXED
	await process_frame
	scene._unhandled_input(_key(KEY_MINUS))
	await physics_frame
	(scene as Node3D).call("_update_hud")
	var mesh_label := scene.get_node("HUD/MeshLabel") as Label
	_expect(mesh_label.visible and bar.position.y >= mesh_label.position.y + mesh_label.size.y, "with - on, the curvature HUD sits below MeshLabel")
	scene.queue_free()
	await process_frame


func _check_input_map() -> void:
	_expect(_keys(&"cycle_curvature_map") == [KEY_QUOTELEFT] and _keys(&"cycle_curvature_source") == [KEY_F12], "` and F12 bound, keyboard only")
	_expect(_keys(&"cycle_halfedge_view") == [KEY_MINUS] and _keys(&"toggle_halfedge_pin") == [KEY_EQUAL], "Lesson 21 keys - and =")
	_expect(_keys(&"cycle_detail_source") == [KEY_BRACKETLEFT] and _keys(&"cycle_detail_blend") == [KEY_BRACKETRIGHT] and _keys(&"cycle_detail_view") == [KEY_APOSTROPHE] and _keys(&"toggle_detail_filter") == [KEY_BACKSLASH], "Lesson 20 keys [ ] ' \\")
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
		for code in [KEY_QUOTELEFT, KEY_F12]:
			if _has_key(action, code):
				taken.append(action)
	_expect(taken.size() == 2, "each new key carries one action: %s" % [taken])
	# The run/main_scene check moved to test_23_flow_scene.gd (Lesson 23).
	var old: Node = (load(OLD_SCENE) as PackedScene).instantiate()
	_expect(old.get_node_or_null("Curvature") == null and old.get_node_or_null("HUD/CurvatureLabel") == null, "Lesson 21 scene has no Curvature node and no CurvatureLabel")
	_expect((old.get_node("Halfedges") as HalfedgeInspector).start_view == HalfedgeInspector.View.STAR, "Lesson 21 scene still starts in the star view")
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


func _close(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) < 2.0 / 255.0 and absf(a.g - b.g) < 2.0 / 255.0 and absf(a.b - b.b) < 2.0 / 255.0


## x as "m.me±k" (GDScript's % operator has no %e).
func _sci(x: float) -> String:
	if x == 0.0 or not is_finite(x):
		return str(x)
	var exponent := floori(log(absf(x)) / log(10.0))
	return "%.1fe%d" % [x / pow(10.0, exponent), exponent]


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("FAIL: " + message)
	else:
		print("ok    " + message)
