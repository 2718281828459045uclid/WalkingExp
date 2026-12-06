extends SceneTree
## Lesson 24: the Lesson 24 scene, headless (no pixels; tools/render_check.sh
## and the README's screenshots show the water paths).
##   1. Wiring: SurfaceFlow with the Terrain, Rocks/Boulders and ClimbFace,
##      the Halfedges inspector; HUD/WaterLabel; Lesson 23's FlowLabel
##      hidden; the first view is the water paths.
##   2. The computation runs on a worker thread while frames go on.
##   3. The terrain mesh has the Terrain's own vertices; its gradient agrees
##      with Lesson 01's analytic gradient (mean below 0.05, largest below
##      0.1 at 1 m spacing).
##   4. Census: 1024 seeds, each ending in a sink or at the boundary; every
##      sink is a minimum of the height; the accumulation's sinks are the
##      minima; the basins and outlets hold the whole area.
##   5. Water paths: one per spring; terrain pieces lie on the terrain;
##      rock springs start on their rock and go on over the terrain.
##   6. Rocks: on every closed component the indices add up to χ = 2.
##   7. Flow map: 128² RGBA8, a texture, decoding to Lesson 01's −∇h.
##   8. The wind field: constrained, decomposed into orthogonal parts.
##   9. Display and keys: ribbons and arrows exist; Space cycles six views;
##      Shift+Space drops water at the crosshair; the HUD.
##  10. Input map (Space keyboard only and unshared, the bindings of
##      Lessons 15-23); the Lesson 23 scene has no SurfaceFlow.
##      (The run/main_scene check moved to test_25_water_scene.gd with Lesson 25.)
## Run: Godot --headless --path game -s res://tests/test_24_flow_scene.gd

const SCENE := "res://scenes/lessons/24_flow_on_surfaces.tscn"
const OLD_SCENE := "res://scenes/lessons/23_laplacian_and_flow.tscn"

var _failures := 0


func _initialize() -> void:
	await _check_scene()
	_check_input_map()
	print("test_24_flow_scene: %s" % ("ok" if _failures == 0 else "%d failure(s)" % _failures))
	quit(0 if _failures == 0 else 1)


func _check_scene() -> void:
	var scene: Node = (load(SCENE) as PackedScene).instantiate()
	root.add_child(scene)
	var flow := scene.get_node("SurfaceFlow") as SurfaceFlow
	var terrain := scene.get_node("Terrain") as Terrain
	var boulders := scene.get_node("Rocks/Boulders") as Node3D
	var face := scene.get_node("ClimbFace") as Node3D

	# 1. Wiring.
	await process_frame
	_expect(flow.terrain == terrain and flow.rocks == [boulders, face] and flow.inspector == scene.get_node("Halfedges"), "SurfaceFlow: Terrain, rocks [Boulders, ClimbFace], inspector Halfedges")
	_expect(scene.get_node("HUD/WaterLabel") is Label and flow.view == SurfaceFlow.View.PATHS, "HUD/WaterLabel; first view: water paths")

	# 2. The worker thread.
	var frames := 0
	var busy_frames := 0
	while frames < 4000 and not flow.is_ready():
		await process_frame
		frames += 1
		if flow.busy:
			busy_frames += 1
	_expect(flow.is_ready() and flow.threaded and busy_frames > 5, "computed on a worker thread in %d ms while %d frames went on" % [roundi(flow.compute_milliseconds), busy_frames])

	# 3. Terrain mesh and gradient.
	var drawn: PackedVector3Array = HalfedgeInspector.mesh_instance_of(terrain).mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var same := drawn.size() == flow.terrain_mesh.halfedges.vertex_count()
	for v in range(0, drawn.size(), 97):
		same = same and drawn[v].distance_to(flow.terrain_mesh.halfedges.positions[v]) < 1e-5
	_expect(same, "the water mesh has the Terrain's %d vertices" % drawn.size())
	var e: Array = flow.gradient_error
	_expect(e[0] < 0.05 and e[1] < 0.1, "mesh −∇h against Lesson 01: mean %.4f, largest %.4f (m per m)" % [e[0], e[1]])

	# 4. Census.
	var reasons := 0
	for r in flow.reason_counts:
		reasons += r
	var only_sink_or_boundary := flow.reason_counts[StreamlineTracer.Reason.SINK] + flow.reason_counts[StreamlineTracer.Reason.BOUNDARY] == flow.seed_lines.size()
	_expect(flow.seed_lines.size() == 1024 and reasons == 1024 and only_sink_or_boundary, "1024 seeds, each ending in a sink (%d) or at the boundary (%d)" % [flow.reason_counts[0], flow.reason_counts[1]])
	var minima := {}
	for v in flow.terrain_census.minima:
		minima[v] = true
	var all_minima := true
	for v in flow.sink_counts:
		all_minima = all_minima and minima.has(v)
	_expect(all_minima and flow.sink_counts.size() <= minima.size(), "every one of the %d sinks reached is one of the %d minima" % [flow.sink_counts.size(), minima.size()])
	var acc := flow.accumulation
	var same_set := acc.sinks.size() == minima.size()
	for v in acc.sinks:
		same_set = same_set and minima.has(v)
	var held := 0.0
	for v in acc.sinks:
		held += acc.upstream[v]
	for v in acc.outlets:
		held += acc.upstream[v]
	_expect(same_set and absf(held - flow.terrain_geometry.total_area) < 1e-6 * held, "accumulation: its %d sinks are the minima; basins and %d outlets hold the whole %.0f m²" % [acc.sinks.size(), acc.outlets.size(), held])

	# 5. Water paths.
	_expect(flow.water_paths.size() == flow.springs.size() + flow.rock_springs.size(), "%d water paths, one per spring" % flow.water_paths.size())
	var on_ground := true
	var ends_ok := true
	for path in flow.water_paths:
		for k in path.pieces.size():
			if path.surfaces[k] == "Terrain":
				for p in path.pieces[k]:
					on_ground = on_ground and absf(p.y - terrain.height_at(p.x, p.z)) < 0.05
		ends_ok = ends_ok and path.endings[path.endings.size() - 1] in ["sink", "boundary"]
	_expect(on_ground and ends_ok, "terrain pieces lie on the terrain (within 5 cm of Lesson 01's h); every path ends in a sink or at the boundary")
	var rock_ok := true
	for k in flow.rock_springs.size():
		var path: SurfaceFlow.WaterPath = flow.water_paths[flow.springs.size() + k]
		rock_ok = rock_ok and path.surfaces.size() == 2 and path.surfaces[0] != "Terrain" and path.surfaces[1] == "Terrain" and path.endings[0] in ["ground", "drips"]
	_expect(rock_ok, "rock springs: the water leaves the rock (ground or drips) and goes on over the terrain")

	# 6. Rocks.
	var chi_ok := true
	for entry in flow.rock_entries:
		var m := entry.halfedges
		for c in m.component_count():
			if not m.components[c].is_closed():
				continue
			var total := 0
			for v in m.vertex_count():
				if m.vertex_component[v] == c:
					total += entry.census.index[v]
			chi_ok = chi_ok and total == m.components[c].euler_characteristic
	var climb: SurfaceFlow.RockEntry = flow.rock_entries[1]
	_expect(chi_ok and climb.census.index_sum == 2, "on every closed rock component the indices of the height add up to χ (ClimbFace: %d minima, %d maxima, %d saddles)" % [climb.census.minima.size(), climb.census.maxima.size(), climb.census.saddles.size()])

	# 7. Flow map.
	var image := flow.flow_map
	_expect(image != null and image.get_width() == 128 and image.get_format() == Image.FORMAT_RGBA8 and flow.flow_map_texture is ImageTexture, "flow map 128² RGBA8 with an ImageTexture")
	var error := 0.0
	for j in range(0, 128, 9):
		for i in range(0, 128, 7):
			var exact := -terrain.field.gradient(Vector2(-64.0 + i + 0.5, -64.0 + j + 0.5))
			error += FlowMap.velocity_at(image, i, j, flow.max_slope).distance_to(exact)
	error /= 15 * 19
	_expect(error < 0.04 and image.get_pixel(5, 5).a == 1.0, "the flow map decodes to Lesson 01's −∇h (mean difference %.4f); alpha 1" % error)

	# 8. Wind.
	var hodge := flow.hodge
	var s := hodge.shares()
	_expect(flow.design.converged and flow.design.constrained.size() > flow.wind_points.size(), "wind: %d arrows fix %d vertices" % [flow.wind_points.size(), flow.design.constrained.size()])
	_expect(absf(s.x + s.y + s.z - 1.0) < 1e-6 and hodge.largest_overlap() < 1e-8 and s.x > 0.1 and s.y > 0.1 and s.z < 0.01, "Hodge: exact %.3f, co-exact %.3f, remainder %.4f, overlap %s" % [s.x, s.y, s.z, _sci(hodge.largest_overlap())])

	# 9. Display and keys.
	var ribbons := (flow.display_node("paths") as MeshInstance3D).mesh
	var arrows := (flow.display_node("terrain_arrows") as MultiMeshInstance3D).multimesh
	_expect(ribbons.get_surface_count() == 1 and arrows.instance_count == 4096 and flow.display_node("paths").visible and not flow.display_node("terrain_arrows").visible, "ribbons drawn and shown; 4096 terrain arrows hidden in the first view")
	var seen := []
	for k in 6:
		scene._unhandled_input(_key(KEY_SPACE, false))
		seen.append(flow.view)
	_expect(seen == [1, 2, 3, 4, 5, 0] and flow.display_node("paths").visible, "Space cycles the six views and returns to the water paths")
	scene._unhandled_input(_key(KEY_SPACE, false))
	_expect(flow.display_node("terrain_arrows").visible and flow.display_node("rock_arrows").visible, "view 1 shows the terrain and rock arrows")
	scene._unhandled_input(_key(KEY_SPACE, false))
	_expect(flow.display_node("seed_lines").visible and flow.display_node("sinks").visible, "view 2 shows the seed paths and the sinks")
	for k in 4:
		scene._unhandled_input(_key(KEY_SPACE, false))
	await physics_frame
	await physics_frame
	var before := flow.water_paths.size()
	scene._unhandled_input(_key(KEY_SPACE, true))
	var added := flow.water_paths.size() == before + 1 and flow.water_paths[before].from_user and flow.view == SurfaceFlow.View.PATHS
	_expect(added, "Shift+Space drops water at the crosshair: %s" % (flow.water_paths[flow.water_paths.size() - 1].describe() if added else "no path"))
	(scene as Node3D).call("_update_hud")
	var label := scene.get_node("HUD/WaterLabel") as Label
	_expect(label.visible and label.text.contains("water (Lesson 24)") and label.text.contains("Hodge") and not (scene.get_node("HUD/FlowLabel") as Label).visible, "HUD/WaterLabel shows the water; Lesson 23's FlowLabel is hidden")
	scene.queue_free()
	await process_frame


func _check_input_map() -> void:
	_expect(_keys(&"cycle_flow_view") == [KEY_SPACE], "Space bound to cycle_flow_view, keyboard only")
	_expect(_keys(&"step_flow") == [KEY_ENTER] and _keys(&"reset_flow") == [KEY_BACKSPACE], "Lesson 23 keys Return and Backspace")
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
		if _has_key(action, KEY_SPACE):
			taken.append(action)
	_expect(taken == [&"cycle_flow_view"], "Space carries one action: %s" % [taken])
	var old: Node = (load(OLD_SCENE) as PackedScene).instantiate()
	_expect(old.get_node_or_null("SurfaceFlow") == null and old.get_node_or_null("HUD/WaterLabel") == null and old.get_node_or_null("Weathered") != null, "Lesson 23 scene has Weathered and no SurfaceFlow or WaterLabel")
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
