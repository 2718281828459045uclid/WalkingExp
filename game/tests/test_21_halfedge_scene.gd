extends SceneTree
## Lesson 21: the Lesson 21 scene, headless (no pixels; tools/render_check.sh
## shows the drawing).
##   1. Wiring: Halfedges (HalfedgeInspector) with the player and the three
##      targets, start view STAR, aim above the center; HUD/MeshLabel,
##      HUD/Crosshair.
##   2. Pick: at the start the ray through the aim point lands on the
##      climbing face, and the picked vertex is the vertex nearest the hit.
##   3. The real pipeline's meshes:
##      ClimbFace  one closed component, χ 2, genus 0, manifold
##      Boulders   input χ -17 (Lesson 08 P5), 8 non-manifold edges, cut and
##                 split; per component 2 - b - χ even and >= 0; the
##                 counts after the cut follow from the counts before
##      Terrain    one disk: χ 1, one boundary loop of 4 x 128 edges
##      all        validate() empty, cached (a second request builds
##                 nothing)
##   4. Keys: - cycles off / star / topology, = pins the selection; HUD
##      (the build time shown is that of the picked mesh).
##   5. Input map (the new keys keyboard only and unshared, and the
##      bindings of Lessons 15-20); the Lesson 20 scene has no Halfedges
##      node. (The run/main_scene check moved to test_22_curvature_scene.gd
##      with Lesson 22.)
## Run: Godot --headless --path game -s res://tests/test_21_halfedge_scene.gd

const SCENE := "res://scenes/lessons/21_halfedge_mesh.tscn"
const OLD_SCENE := "res://scenes/lessons/20_detail_normals.tscn"

var _failures := 0


func _initialize() -> void:
	await _check_scene()
	_check_input_map()
	print("test_21_halfedge_scene: %s" % ("ok" if _failures == 0 else "%d failure(s)" % _failures))
	quit(0 if _failures == 0 else 1)


func _check_scene() -> void:
	var scene: Node = (load(SCENE) as PackedScene).instantiate()
	root.add_child(scene)
	for k in 10:
		await physics_frame
	var inspector := scene.get_node("Halfedges") as HalfedgeInspector
	var terrain := scene.get_node("Terrain") as Terrain
	var boulders := scene.get_node("Rocks/Boulders") as CurvatureMesher
	var face := scene.get_node("ClimbFace") as ClimbableRock

	# 1. Wiring.
	_expect(inspector != null and inspector.player == scene.get_node("Player") and inspector.targets == [terrain, boulders, face], "Halfedges: player and targets Terrain, Boulders, ClimbFace")
	_expect(inspector.start_view == HalfedgeInspector.View.STAR and inspector.aim.is_equal_approx(Vector2(0.5, 0.36)), "start view STAR, aim (0.5, 0.36)")
	_expect(scene.get_node("HUD/MeshLabel") is Label and scene.get_node("HUD/Crosshair") is CrosshairMark, "HUD/MeshLabel and HUD/Crosshair")

	# 2. Pick.
	_expect(inspector.target == face and inspector.vertex >= 0, "start: the aim point is on the climbing face, vertex %d" % inspector.vertex)
	var camera := root.get_viewport().get_camera_3d()
	var point := root.get_viewport().get_visible_rect().size * inspector.aim
	var query := PhysicsRayQueryParameters3D.create(camera.project_ray_origin(point), camera.project_ray_origin(point) + camera.project_ray_normal(point) * inspector.reach)
	query.exclude = [inspector.player.get_rid()]
	var hit := inspector.get_world_3d().direct_space_state.intersect_ray(query)
	var m := inspector.mesh_for(face)
	var local: Vector3 = HalfedgeInspector.mesh_instance_of(face).global_transform.affine_inverse() * (hit.position as Vector3)
	var nearest := -1
	var best := INF
	for v in m.vertex_count():
		var d := local.distance_squared_to(m.positions[v])
		if d < best:
			best = d
			nearest = v
	_expect(nearest == inspector.vertex, "picked vertex = nearest vertex to the hit (%.3f m away)" % sqrt(best))

	# 3. Meshes of the pipeline.
	_expect(m.vertex_count() == face.vertex_count() and m.face_count() == face.triangle_count(), "ClimbFace: V %d F %d as the mesher made them (no vertex merged)" % [m.vertex_count(), m.face_count()])
	_expect(m.component_count() == 1 and m.components[0].is_closed() and m.euler_characteristic() == 2 and m.components[0].genus == 0, "ClimbFace: one closed component, χ %d, genus %d" % [m.euler_characteristic(), m.components[0].genus])
	_expect(m.is_manifold_input() and m.validate().is_empty(), "ClimbFace: manifold, valid")
	print("      ClimbFace build %.1f ms, %d bytes" % [m.build_milliseconds, m.memory_bytes()])
	_expect(inspector.mesh_for(face) == m, "ClimbFace: second request returns the cached mesh")

	var pile := inspector.mesh_for(boulders)
	_expect(pile.input_euler_characteristic == -17, "Boulders: input χ = %d (Lesson 08 P5: -17)" % pile.input_euler_characteristic)
	_expect(pile.non_manifold_edges.size() == 8 and pile.inconsistent_edges.is_empty(), "Boulders: 8 non-manifold edges, no inconsistent ones")
	var ends_split := true
	for pair in pile.non_manifold_edges:
		ends_split = ends_split and pile.non_manifold_vertices.has(pair.x) and pile.non_manifold_vertices.has(pair.y)
	_expect(ends_split, "both ends of every cut edge were split")
	var copies := pile.vertex_count() - boulders.vertex_count()
	var input_edges := boulders.vertex_count() - pile.input_euler_characteristic + boulders.triangle_count()
	_expect(pile.edge_count() == input_edges + 3 * pile.non_manifold_edges.size(), "Boulders: E after the cut = %d input edges + 3 per edge of four triangles = %d" % [input_edges, pile.edge_count()])
	_expect(pile.euler_characteristic() == pile.input_euler_characteristic + copies - 3 * pile.non_manifold_edges.size(), "Boulders: χ %d = -17 + %d vertex copies - 24 edges" % [pile.euler_characteristic(), copies])
	var sum := 0
	var genera_ok := true
	for c in pile.components:
		sum += c.euler_characteristic
		var twice_genus := 2 - c.boundary_loops - c.euler_characteristic
		genera_ok = genera_ok and twice_genus >= 0 and twice_genus % 2 == 0
	_expect(sum == pile.euler_characteristic() and genera_ok, "Boulders: χ adds over %d components; 2 - b - χ even and >= 0 on each" % pile.component_count())
	_expect(pile.validate().is_empty(), "Boulders: valid after the cut")

	var ground := inspector.mesh_for(terrain)
	_expect(ground.vertex_count() == 129 * 129 and ground.face_count() == 2 * 128 * 128, "Terrain: V %d F %d" % [ground.vertex_count(), ground.face_count()])
	_expect(ground.component_count() == 1 and ground.euler_characteristic() == 1 and ground.boundary_loops.size() == 1 and ground.boundary_loops[0].size() == 4 * 128 and ground.components[0].genus == 0, "Terrain: one disk, χ 1, one boundary loop of 512 edges")
	_expect(ground.validate().is_empty(), "Terrain: valid")

	# 4. Keys and HUD.
	(scene as Node3D).call("_update_hud")
	var label := scene.get_node("HUD/MeshLabel") as Label
	var crosshair := scene.get_node("HUD/Crosshair") as Control
	_expect(label.visible and crosshair.visible and label.text.contains("ClimbFace: V %d" % m.vertex_count()) and label.text.contains("genus 0") and label.text.contains("link a loop"), "HUD/MeshLabel: mesh, components, vertex line")
	# The terrain was built last; the HUD must still give the face's own time.
	var face_time := "built in %.0f ms" % m.build_milliseconds
	_expect(label.text.contains(face_time) and inspector.build_milliseconds == ground.build_milliseconds, "HUD: '%s' is the picked mesh's build time (last build: terrain, %.0f ms)" % [face_time, ground.build_milliseconds])
	scene._unhandled_input(_key(KEY_MINUS))
	_expect(inspector.view == HalfedgeInspector.View.TOPOLOGY, "- -> topology view")
	scene._unhandled_input(_key(KEY_MINUS))
	await physics_frame
	(scene as Node3D).call("_update_hud")
	_expect(inspector.view == HalfedgeInspector.View.OFF and not label.visible and not crosshair.visible, "- -> off: label and crosshair hidden")
	scene._unhandled_input(_key(KEY_MINUS))
	await physics_frame
	var picked := inspector.vertex
	scene._unhandled_input(_key(KEY_EQUAL))
	_expect(inspector.pinned, "= pins the selection")
	var player := scene.get_node("Player") as Player
	player._rotate_camera(0.6, 0.0)
	for k in 3:
		await physics_frame
	_expect(inspector.vertex == picked and inspector.target == face, "pinned: turning the camera keeps vertex %d" % picked)
	scene._unhandled_input(_key(KEY_EQUAL))
	for k in 3:
		await physics_frame
	_expect(not inspector.pinned and inspector.vertex != picked, "= releases; the pick follows the camera again (vertex %d)" % inspector.vertex)
	scene.queue_free()
	await process_frame


func _check_input_map() -> void:
	_expect(_keys(&"cycle_halfedge_view") == [KEY_MINUS] and _keys(&"toggle_halfedge_pin") == [KEY_EQUAL], "- and = bound, keyboard only")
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
		for code in [KEY_MINUS, KEY_EQUAL]:
			if _has_key(action, code):
				taken.append(action)
	_expect(taken.size() == 2, "each new key carries one action: %s" % [taken])
	var old: Node = (load(OLD_SCENE) as PackedScene).instantiate()
	_expect(old.get_node_or_null("Halfedges") == null and old.get_node_or_null("HUD/MeshLabel") == null, "Lesson 20 scene has no Halfedges node and no MeshLabel")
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
