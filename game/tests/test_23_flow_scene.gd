extends SceneTree
## Lesson 23: the Lesson 23 scene, headless (no pixels; tools/render_check.sh
## shows the two piles).
##   1. Wiring: Weathered (WeatheredRock) with source Rocks/Boulders, the
##      Halfedges inspector and the Boulders' material; on the terrain;
##      Curvature starts off; HUD/FlowLabel.
##   2. The start steps run on a worker thread while frames go on, one task
##      at a time (the λmax estimate first), and end with 5 implicit steps
##      (t = 0.05 m²) and the explicit bound. The node is in the group
##      computes_after_start; is_ready() is false before the steps and
##      true after them.
##   3. The copy: one vertex per halfedge vertex, CUSTOM0 present, moved
##      from the source; volume and lowest vertex restored; area smaller;
##      the source Boulders mesh and its HalfedgeMesh unchanged.
##   4. Collision from the flowed triangles: the trimesh's faces are the
##      flowed corners, and a ray down onto the copy stops at the flowed
##      surface. The climbing face keeps its holds from its SDF.
##   5. Keys: Return steps; Shift+Return takes an explicit step, which
##      throws vertices out, and a second one, which moves a vertex more than
##      1 m and is undone; Backspace
##      resets.
##   6. Input map (Return and Backspace keyboard only and unshared, the
##      bindings of Lessons 15-22); the Lesson 22 scene has no Weathered
##      node. The run/main_scene check moved to test_24_flow_scene.gd.
## Run: Godot --headless --path game -s res://tests/test_23_flow_scene.gd

const SCENE := "res://scenes/lessons/23_laplacian_and_flow.tscn"
const OLD_SCENE := "res://scenes/lessons/22_discrete_curvature.tscn"

var _failures := 0


func _initialize() -> void:
	await _check_scene()
	_check_input_map()
	print("test_23_flow_scene: %s" % ("ok" if _failures == 0 else "%d failure(s)" % _failures))
	quit(0 if _failures == 0 else 1)


func _check_scene() -> void:
	var scene: Node = (load(SCENE) as PackedScene).instantiate()
	root.add_child(scene)
	var weathered := scene.get_node("Weathered") as WeatheredRock
	var boulders := scene.get_node("Rocks/Boulders") as CurvatureMesher
	var inspector := scene.get_node("Halfedges") as HalfedgeInspector
	var terrain := scene.get_node("Terrain") as Terrain

	# 1. Wiring.
	await process_frame
	_expect(weathered != null and weathered.source == boulders and weathered.inspector == inspector and weathered.material == boulders.material, "Weathered: source Boulders, inspector Halfedges, the Boulders' material")
	var p := weathered.global_position
	_expect(absf(p.y - terrain.height_at(p.x, p.z)) < 1e-4, "Weathered stands on the terrain at (%.1f, %.1f)" % [p.x, p.z])
	_expect((scene.get_node("Curvature") as CurvatureMap).quantity == CurvatureMap.Quantity.OFF, "Curvature starts off (Lesson 22 scene: K)")
	_expect(scene.get_node("HUD/FlowLabel") is Label, "HUD/FlowLabel")

	# 2. The start steps on a worker thread.
	var frames := 0
	var busy_frames := 0
	var bound_first := true
	var ready_at_start := weathered.is_ready()
	while frames < 3000 and not (weathered.is_idle() and weathered.reports.size() >= weathered.start_steps and weathered.explicit_bound > 0.0):
		await process_frame
		frames += 1
		if weathered.busy:
			busy_frames += 1
		if weathered.reports.size() > 0 and weathered.explicit_bound == 0.0:
			bound_first = false
	_expect(weathered.threaded and busy_frames > 20, "the steps ran on a worker thread while %d frames went on" % busy_frames)
	_expect(bound_first, "one task at a time: the λmax estimate ended before the first step")
	var flow := weathered.flow
	_expect(flow.steps == 5 and absf(flow.time - 0.05) < 1e-12 and weathered.undone_steps == 0, "5 implicit steps of 0.01 m²: t = %s m²" % flow.time)
	_expect(weathered.is_in_group(WeatheredRock.COMPUTES_AFTER_START) and not ready_at_start and weathered.is_ready(), "group computes_after_start: is_ready() false at the start, true after the start steps (tools/render_check.sh waits for it)")
	var all_converged := true
	for r in weathered.reports:
		all_converged = all_converged and r.converged and r.iterations.size() == 3
	_expect(all_converged, "every CG solve converged (iterations of the last step %s)" % weathered.last_report.iterations)
	_expect(weathered.explicit_bound > 1e-6 and weathered.explicit_bound < 1e-4, "explicit bound 2/λmax = %s m², far below h = 0.01" % _sci(weathered.explicit_bound))

	# 3. The copy.
	var halfedges := inspector.mesh_for(boulders)
	var instance := weathered.mesh_instance()
	var mesh := instance.mesh as ArrayMesh
	var arrays := mesh.surface_get_arrays(0)
	var drawn: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	_expect(flow.source == halfedges and drawn.size() == halfedges.vertex_count() and drawn == flow.positions(), "the copy draws the flow's %d vertices (split copies included)" % drawn.size())
	_expect(mesh.surface_get_format(0) & (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) != 0 and (arrays[Mesh.ARRAY_CUSTOM0] as PackedFloat32Array).size() == 4 * drawn.size(), "CUSTOM0 (H, K, k1, k2) carried over for the rock shader")
	var largest := 0.0
	for v in drawn.size():
		largest = maxf(largest, drawn[v].distance_to(halfedges.positions[v]))
	_expect(largest > 0.05, "vertices moved up to %.3f m" % largest)
	_expect(absf(flow.enclosed_volume() / flow.initial_volume - 1.0) < 1e-9 and absf(flow.lowest() - flow.initial_lowest) < 1e-9, "volume %.4f m³ and lowest vertex %.4f m restored" % [flow.initial_volume, flow.initial_lowest])
	_expect(weathered.area < weathered.initial_area - 2.0, "area %.2f -> %.2f m²" % [weathered.initial_area, weathered.area])
	var source_arrays := HalfedgeInspector.mesh_instance_of(boulders).mesh.surface_get_arrays(0)
	var source_positions: PackedVector3Array = source_arrays[Mesh.ARRAY_VERTEX]
	var same := true
	for v in source_positions.size():
		same = same and source_positions[v] == halfedges.positions[v]
	_expect(same, "the Boulders mesh and its cached HalfedgeMesh keep their positions")

	# 4. Collision.
	var shape := weathered.collision_shape() as ConcavePolygonShape3D
	var faces := shape.get_faces() if shape != null else PackedVector3Array()
	var corners_match := faces.size() == 3 * flow.mesh.face_count()
	for f in [0, 1000, flow.mesh.face_count() - 1]:
		var h := flow.mesh.face_halfedge[f]
		for c in 3:
			corners_match = corners_match and faces.size() > 3 * f + c and faces[3 * f + c].distance_to(drawn[flow.mesh.origin[h + c]]) < 1e-4
	_expect(corners_match, "trimesh of the flowed triangles (%d corners, each within 0.1 mm of the drawn corner)" % faces.size())
	var top := 0
	for v in drawn.size():
		if drawn[v].y > drawn[top].y:
			top = v
	await physics_frame
	var world_top := weathered.to_global(drawn[top])
	var query := PhysicsRayQueryParameters3D.create(world_top + Vector3(0.0, 2.0, 0.0), world_top - Vector3(0.0, 1.0, 0.0))
	var hit := (scene as Node3D).get_world_3d().direct_space_state.intersect_ray(query)
	var original_top := weathered.to_global(halfedges.positions[top])
	_expect(not hit.is_empty() and absf(hit.position.y - world_top.y) < 0.01 and absf(original_top.y - world_top.y) > 0.005, "a ray down at the copy's top stops at the flowed surface (y %.3f, flowed %.3f, unflowed %.3f)" % [hit.get("position", Vector3.ZERO).y, world_top.y, original_top.y])
	var face := scene.get_node("ClimbFace") as ClimbableRock
	_expect(face.local_holds.size() > 0 and (scene.get_node("Climb") as ClimbController).rock == face, "the climbing face keeps its %d holds from the SDF (Lesson 15)" % face.local_holds.size())

	# 5. Keys.
	scene._unhandled_input(_key(KEY_ENTER, false))
	await _until_idle(weathered)
	_expect(flow.steps == 6 and absf(flow.time - 0.06) < 1e-12, "Return: one more implicit step (t = %s)" % flow.time)
	var implicit_move := weathered.last_report.max_displacement
	scene._unhandled_input(_key(KEY_ENTER, true))
	await _until_idle(weathered)
	var spiky := weathered.last_report.scheme == MeanCurvatureFlow.Scheme.EXPLICIT and weathered.last_report.finite
	_expect(spiky and flow.steps == 7 and weathered.last_report.max_displacement > 5.0 * implicit_move, "Shift+Return: an explicit step of 0.01 m² moves a vertex %.3f m (the implicit step: %.3f m)" % [weathered.last_report.max_displacement, implicit_move])
	var before := flow.positions()
	scene._unhandled_input(_key(KEY_ENTER, true))
	await _until_idle(weathered)
	var undone := not weathered.last_report.finite and flow.steps == 7 and flow.positions() == before and weathered.undone_steps == 1
	_expect(undone, "a second explicit step would move a vertex %.2f m > divergence_limit 1 m: undone" % weathered.last_report.max_displacement)
	scene._unhandled_input(_key(KEY_BACKSPACE, false))
	await _until_idle(weathered)
	_expect(flow.steps == 0 and flow.positions() == halfedges.positions and (weathered.mesh_instance().mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array) == halfedges.positions, "Backspace: back to the unflowed mesh")
	(scene as Node3D).call("_update_hud")
	var label := scene.get_node("HUD/FlowLabel") as Label
	_expect(label.visible and label.text.contains("0 steps") and label.text.contains("[Return]"), "HUD/FlowLabel shows the flow")
	scene.queue_free()
	await process_frame


func _until_idle(weathered: WeatheredRock) -> void:
	await process_frame
	var frames := 0
	while frames < 2000 and not weathered.is_idle():
		await process_frame
		frames += 1


func _check_input_map() -> void:
	_expect(_keys(&"step_flow") == [KEY_ENTER] and _keys(&"reset_flow") == [KEY_BACKSPACE], "Return and Backspace bound, keyboard only")
	_expect(_keys(&"cycle_curvature_map") == [KEY_QUOTELEFT] and _keys(&"cycle_curvature_source") == [KEY_F12], "Lesson 22 keys ` and F12")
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
		for code in [KEY_ENTER, KEY_BACKSPACE]:
			if _has_key(action, code):
				taken.append(action)
	_expect(taken.size() == 2, "each new key carries one action: %s" % [taken])
	var old: Node = (load(OLD_SCENE) as PackedScene).instantiate()
	_expect(old.get_node_or_null("Weathered") == null and old.get_node_or_null("HUD/FlowLabel") == null, "Lesson 22 scene has no Weathered node and no FlowLabel")
	_expect((old.get_node("Curvature") as CurvatureMap).start_quantity == CurvatureMap.Quantity.GAUSSIAN, "Lesson 22 scene still starts on K")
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
