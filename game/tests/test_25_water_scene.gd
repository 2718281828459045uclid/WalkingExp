extends SceneTree
## Lesson 25: the Lesson 25 scene, headless (no pixels; tools/render_check.sh
## shows the water).
##   1. Wiring: the Terrain's field is the ValleyHeightField; Stream,
##      StreamStones, Emitters/Water (kind stream), WaterAudio,
##      HUD/StreamLabel; the first spring sits at the valley's head.
##   2. Lesson 24's computation, then the stream's on a second worker task.
##   3. The water path of the first spring runs to the west edge (> 120 m).
##   4. The water mesh follows the path: the offset-0 point of every row
##      lies within 1.5 m of the streamline; rows sit at the level; every
##      triangle faces up; depth ≥ min_depth on the centerline.
##   5. The material copy has the channel map, the foam map, the sheet
##      flow map and the stream's grid; PageUp and PageDown change
##      water_view and flow_technique.
##   6. The foam advances on its worker task and is uploaded; with threaded
##      off it steps and uploads on the main thread.
##   7. /env/water: the emitter stands on the nearest water point; messages
##      go out at about 10 Hz.
##   8. The HUD.
##   9. Input map: PageUp and PageDown keyboard only and unshared; the
##      bindings of Lessons 15-24; the Lesson 24 scene keeps Lesson 01's
##      height field and has no Stream. The run/main_scene check moved to
##      test_26_plants_scene.gd.
## Run: Godot --headless --path game -s res://tests/test_25_water_scene.gd

const SCENE := "res://scenes/lessons/25_flowing_water.tscn"
const OLD_SCENE := "res://scenes/lessons/24_flow_on_surfaces.tscn"

var _failures := 0


func _initialize() -> void:
	await _check_scene()
	_check_input_map()
	print("test_25_water_scene: %s" % ("ok" if _failures == 0 else "%d failure(s)" % _failures))
	quit(0 if _failures == 0 else 1)


func _check_scene() -> void:
	var scene: Node = (load(SCENE) as PackedScene).instantiate()
	root.add_child(scene)
	var terrain := scene.get_node("Terrain") as Terrain
	var flow := scene.get_node("SurfaceFlow") as SurfaceFlow
	var stream := scene.get_node("Stream") as StreamSurface
	var stones := scene.get_node("StreamStones") as SdfMesher
	var emitter := scene.get_node("Emitters/Water") as SoundEmitter
	var audio := scene.get_node("WaterAudio") as WaterAudioReporter

	# 1. Wiring.
	await process_frame
	_expect(terrain.field is ValleyHeightField, "Terrain.field is a ValleyHeightField (data/terrain/valley_height_field.tres)")
	_expect(stream.surface_flow == flow and stream.terrain == terrain and stream.rocks == [stones] and stream.material != null and stream.path_index == 0, "Stream: SurfaceFlow, Terrain, rocks [StreamStones], a material, path 0")
	_expect(emitter.kind == &"stream" and emitter.emitter_id == 3 and audio.stream == stream and audio.emitter == emitter and audio.listener == scene.get_node("Player/CameraPivot/SpringArm3D/Camera3D"), "Emitters/Water (id 3, kind stream); WaterAudio: stream, emitter, the camera as listener")
	_expect(flow.springs[0] == Vector2(62.0, -43.0) and flow.view == SurfaceFlow.View.OFF, "first spring at (62, −43), the valley's head; Lesson 24's view starts off")
	_expect(scene.get_node("HUD/StreamLabel") is Label and stream.view == StreamSurface.WaterView.LIT and stream.technique == StreamSurface.Technique.TWO_PHASES, "HUD/StreamLabel; lit view, two phases")

	# 2. Lesson 24 first, then the stream on its own worker task.
	var frames := 0
	var busy_frames := 0
	while frames < 6000 and not stream.is_ready():
		await process_frame
		frames += 1
		if stream.busy:
			busy_frames += 1
	_expect(flow.is_ready() and stream.is_ready() and busy_frames > 3, "stream built on a worker thread in %d ms while %d frames went on" % [roundi(stream.compute_milliseconds), busy_frames])

	# 3. The path.
	var path := flow.water_paths[0]
	_expect(path.surfaces.size() == 1 and path.endings[0] == "boundary" and path.length > 120.0, "water path 0: %s, %.0f m" % [path.describe(), path.length])

	# 4. The mesh follows the path.
	var channel := stream.channel
	var arrays := stream.mesh_instance.mesh.surface_get_arrays(0)
	var positions: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var uv2: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var m := stream.cross_vertices
	var line := path.pieces[0]
	var farthest := 0.0
	var level_error := 0.0
	var shallowest := INF
	for i in channel.sample_count():
		# The point of the row at offset 0 (UV.y holds the offset in m),
		# between the two vertices on either side of it.
		var k := 0
		while k < m - 2 and uv[i * m + k + 1].y < 0.0:
			k += 1
		var a := positions[i * m + k]
		var b := positions[i * m + k + 1]
		var middle := a.lerp(b, -uv[i * m + k].y / (uv[i * m + k + 1].y - uv[i * m + k].y))
		farthest = maxf(farthest, _distance_to_polyline(Vector2(middle.x, middle.z), line))
		for column in m:
			level_error = maxf(level_error, absf(positions[i * m + column].y - channel.level[i]))
		shallowest = minf(shallowest, uv2[i * m + m / 2].x)
	_expect(positions.size() == channel.sample_count() * m, "%d rows of %d vertices, one per centerline sample" % [channel.sample_count(), m])
	_expect(farthest < 1.5, "every row's centerline point within 1.5 m of the streamline (largest %.2f m)" % farthest)
	_expect(level_error < 1e-4 and shallowest >= stream.min_depth - 1e-3, "rows flat at the level (%s m); depth at each row's middle vertex ≥ min_depth (%.3f m)" % [str(snappedf(level_error, 1e-6)), shallowest])
	var facing_up := true
	for t in range(0, indices.size(), 3):
		var a := positions[indices[t]]
		var b := positions[indices[t + 1]]
		var c := positions[indices[t + 2]]
		# Godot's front faces are clockwise from the camera, so
		# (p1 − p0) × (p2 − p0) points away from the viewer: down.
		facing_up = facing_up and (b - a).cross(c - a).y < 0.0
	_expect(facing_up, "all %d triangles face up (clockwise seen from above)" % (indices.size() / 3))

	# 5. The material.
	var mat := stream.water_material
	_expect(mat != null and mat != stream.material and mat.get_shader_parameter("channel_map") == stream.channel_texture and mat.get_shader_parameter("foam_map") == stream.foam_texture and mat.get_shader_parameter("sheet_flow_map") == flow.flow_map_texture, "material copy holds the channel map, the foam map and Lesson 24's flow map")
	_expect(mat.get_shader_parameter("stream_origin") == stream.foam.origin and stream.channel_texture.get_width() == stream.foam.size.x, "stream grid %d × %d from (%.1f, %.1f)" % [stream.foam.size.x, stream.foam.size.y, stream.foam.origin.x, stream.foam.origin.y])
	scene._unhandled_input(_key(KEY_PAGEUP))
	scene._unhandled_input(_key(KEY_PAGEDOWN))
	_expect(int(mat.get_shader_parameter("water_view")) == 1 and int(mat.get_shader_parameter("flow_technique")) == 1, "PageUp: view 1 (flow); PageDown: technique 1 (one phase)")
	for n in 5:
		scene._unhandled_input(_key(KEY_PAGEUP))
	for n in 3:
		scene._unhandled_input(_key(KEY_PAGEDOWN))
	_expect(stream.view == StreamSurface.WaterView.LIT and stream.technique == StreamSurface.Technique.TWO_PHASES, "six views and four techniques cycle back")

	# 6. Foam.
	var uploads := stream.foam_uploads
	var sends := audio.sends
	for n in 120:
		await physics_frame
	_expect(stream.foam_uploads > uploads and stream.total_foam() > 0.0, "foam stepped and uploaded %d times in 120 frames; %.0f m² of foam" % [stream.foam_uploads - uploads, stream.total_foam()])

	# 7. /env/water.
	var state := audio.last_state
	_expect(not state.is_empty() and emitter.global_position.distance_to(state["point"]) < 1e-3, "the water emitter stands on the nearest water point")
	var camera := scene.get_node("Player/CameraPivot/SpringArm3D/Camera3D") as Node3D
	_expect(absf(camera.global_position.distance_to(state["point"]) - float(state["distance"])) < 0.5, "distance %.1f m from the camera to the water" % float(state["distance"]))
	var rate := (audio.sends - sends) / 2.0
	_expect(audio.sender == null or (rate >= 8.0 and rate <= 12.0), "/env/water at %.1f per second" % rate)

	# 6, continued after the rate, which counts the sends of the 120 frames.
	stream.threaded = false
	uploads = stream.foam_uploads
	for n in 30:
		await physics_frame
	_expect(stream.foam_uploads > uploads and absf(stream.total_foam() - stream.foam.total_foam()) < 1e-6, "threaded off: %d uploads on the main thread in 30 frames; the snapshot equals the foam" % (stream.foam_uploads - uploads))
	stream.threaded = true

	# 8. HUD.
	(scene as Node3D).call("_update_hud")
	var label := scene.get_node("HUD/StreamLabel") as Label
	_expect(label.visible and label.text.contains("stream (Lesson 25)") and label.text.contains("/env/water"), "HUD/StreamLabel shows the stream and the audio line")
	scene.queue_free()
	await process_frame


static func _distance_to_polyline(p: Vector2, line: PackedVector3Array) -> float:
	var best := INF
	for i in range(1, line.size()):
		var a := Vector2(line[i - 1].x, line[i - 1].z)
		var b := Vector2(line[i].x, line[i].z)
		var ab := b - a
		var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-12), 0.0, 1.0)
		best = minf(best, p.distance_to(a + ab * t))
	return best


func _check_input_map() -> void:
	_expect(_keys(&"cycle_water_view") == [KEY_PAGEUP] and _keys(&"cycle_water_technique") == [KEY_PAGEDOWN], "PageUp and PageDown bound to cycle_water_view and cycle_water_technique, keyboard only")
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
	for code in [KEY_PAGEUP, KEY_PAGEDOWN]:
		var taken := []
		for action in InputMap.get_actions():
			if String(action).begins_with("ui_"):
				continue
			if _has_key(action, code):
				taken.append(action)
		_expect(taken.size() == 1, "%s carries one action: %s" % [OS.get_keycode_string(code), taken])
	var old: Node = (load(OLD_SCENE) as PackedScene).instantiate()
	var old_terrain := old.get_node("Terrain") as Terrain
	_expect(old.get_node_or_null("Stream") == null and not (old_terrain.field is ValleyHeightField) and old_terrain.field.resource_path.ends_with("sandbox_height_field.tres"), "Lesson 24 scene: no Stream, Lesson 01's sandbox_height_field.tres")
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
