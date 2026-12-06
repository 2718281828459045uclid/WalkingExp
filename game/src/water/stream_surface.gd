class_name StreamSurface
extends Node3D
## Lesson 25: the stream. A water surface along one of Lesson 24's water
## paths, shaded with a flow-map shader, with foam carried downstream.
##
## How the files relate:
##   surface_flow    SurfaceFlow (Lesson 24): water_paths[path_index] is the
##                   streamline of −∇h from the spring at the valley's head;
##                   terrain_mesh and accumulation give the upstream area;
##                   flow_map_texture is the sheet-flow map (technique
##                   SHEET_FLOW); is_ready() says when all of it exists
##   terrain         the Terrain: its HeightField (a ValleyHeightField in the
##                   Lesson 25 scene) and its transform
##   rocks           SdfMesher nodes (Lesson 08) standing in the stream; their
##                   SdfShape gives the distance for the rock foam
##   StreamChannel   the centerline, level, depth, width and speed
##   FoamField       the channel map and the foam, on a grid over the stream
##   material        data/water/stream_water_material.tres
##                   (shaders/water/stream_water.gdshader); this node works
##                   on a copy and sets the textures and the stream's grid
##   WaterAudioReporter   nearest_water() for /env/water
##   lesson root     src/lessons/flowing_water.gd: PageUp cycles the view,
##                   PageDown the technique; describe() for the HUD
##   tools/godot/capture.gd   waits for is_ready() (group
##                   computes_after_start)
##
## Order of events: SurfaceFlow computes on its worker thread (Lesson 24);
## when it is ready, this node starts its own task (the channel and the
## foam grid, about 1 s); _finish() builds the mesh on the main thread.
## From then on the foam advances on a worker task foam_step_hz times per
## second, and each finished step is uploaded to the foam texture.

enum WaterView {LIT, FLOW, PHASES, STRETCH, FOAM, DEPTH}
const VIEW_NAMES: Array[String] = ["lit", "flow: direction (hue) and speed (brightness)", "phase weights: w0 red, w1 green", "stretch: checkers carried by each phase", "foam: density (white), source (red), stones (blue)", "depth below the surface"]
enum Technique {TWO_PHASES, ONE_PHASE, STILL, SHEET_FLOW}
const TECHNIQUE_NAMES: Array[String] = ["two phases, channel flow", "one phase (the reset shows), channel flow", "still (no flow)", "two phases, sheet flow: Lesson 24's −∇h of the bed"]
const COMPUTES_AFTER_START := &"computes_after_start"

@export var surface_flow: SurfaceFlow
@export var terrain: Terrain
## Which of surface_flow.water_paths is the stream.
@export var path_index: int = 0
@export var material: ShaderMaterial
@export var rocks: Array[SdfMesher] = []
@export var start_view: WaterView = WaterView.LIT
@export var start_technique: Technique = Technique.TWO_PHASES
@export_group("Channel")
@export var spacing: float = 1.0
@export var smoothing_passes: int = 12
@export var accumulation_radius: float = 1.5
@export var depth_coefficient: float = 0.02
@export var depth_exponent: float = 0.4
@export var min_depth: float = 0.08
@export var max_depth: float = 0.6
@export var manning_n: float = 0.07
@export var min_speed: float = 0.05
@export var max_speed: float = 2.5
@export var max_half_width: float = 6.0
@export_group("Mesh")
## Vertices across the stream.
@export_range(3, 33) var cross_vertices: int = 11
## How far the surface reaches past the wet width on each side, m. The
## extra strip lies under the banks, where the depth test hides it.
@export var bank_margin: float = 0.6
@export_group("Foam")
@export var foam_cell: float = 0.5
@export var foam_step_hz: float = 15.0
@export var max_courant: float = 1.0
@export var backtrace: Advection.Backtrace = Advection.Backtrace.MIDPOINT
@export var foam_decay_seconds: float = 2.5
@export var foam_rise_seconds: float = 1.0
## −div u (1/s) above which convergence makes foam, and the excess over it
## that alone gives the full source.
@export var convergence_threshold: float = 0.1
@export var convergence_scale: float = 0.15
## u · ∇|u| (m/s²) above which acceleration makes foam, and the excess that
## gives the full source.
@export var acceleration_threshold: float = 0.17
@export var acceleration_scale: float = 0.25
## Within this distance of a stone the source rises to 1, m.
@export var rock_foam_meters: float = 0.6
@export var threaded := true

var view: WaterView = WaterView.LIT
var technique: Technique = Technique.TWO_PHASES
var channel: StreamChannel
var foam: FoamField
var mesh_instance: MeshInstance3D
var water_material: ShaderMaterial
var channel_texture: ImageTexture
var foam_texture: ImageTexture
var computed := false
var busy := false
var compute_milliseconds := 0.0
var mesh_milliseconds := 0.0
var foam_step_microseconds := 0.0
var foam_uploads := 0

var _task := -1
var _foam_task := -1
var _foam_clock := 0.0
var _foam_dt := 0.0
var _terrain_transform := Transform3D.IDENTITY
var _path := PackedVector3Array()
var _field: HeightField
var _stones: Array = []
## A copy of the foam density, read by nearest_water() while a step runs.
var _foam_snapshot := PackedFloat32Array()


func _ready() -> void:
	# Q: Why join this group?
	# A: As SurfaceFlow (Lesson 24): tools/godot/capture.gd waits for the
	#    group's is_ready() before its screenshot.
	add_to_group(COMPUTES_AFTER_START)
	view = start_view
	technique = start_technique
	mesh_instance = MeshInstance3D.new()
	mesh_instance.name = "Stream_surface"
	mesh_instance.top_level = true
	mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mesh_instance, false, Node.INTERNAL_MODE_FRONT)
	if material != null:
		water_material = material.duplicate() as ShaderMaterial
		mesh_instance.material_override = water_material


func _exit_tree() -> void:
	for task in [_task, _foam_task]:
		if task >= 0:
			WorkerThreadPool.wait_for_task_completion(task)
	_task = -1
	_foam_task = -1


func is_ready() -> bool:
	return computed


func cycle_view() -> void:
	view = ((view + 1) % WaterView.size()) as WaterView
	_apply_modes()


func cycle_technique() -> void:
	technique = ((technique + 1) % Technique.size()) as Technique
	_apply_modes()


func _process(delta: float) -> void:
	if busy:
		if not WorkerThreadPool.is_task_completed(_task):
			return
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		busy = false
		_finish()
		return
	if not computed:
		if surface_flow != null and terrain != null and surface_flow.is_ready():
			_start()
		return
	_advance_foam(delta)


## On the main thread: what the task needs from the scene tree.
func _start() -> void:
	if path_index < 0 or path_index >= surface_flow.water_paths.size():
		push_error("StreamSurface: no water path %d" % path_index)
		computed = true
		return
	_terrain_transform = terrain.global_transform
	_field = terrain.field
	var to_terrain := _terrain_transform.affine_inverse()
	_path = PackedVector3Array()
	var water := surface_flow.water_paths[path_index]
	for k in water.pieces.size():
		if water.surfaces[k] != "Terrain":
			continue
		for p in water.pieces[k]:
			_path.append(to_terrain * p)
	_stones.clear()
	for rock in rocks:
		if rock == null or rock.shape == null:
			continue
		# Terrain coordinates → the stone's shape space; a uniform scale in
		# the node's transform scales the distances back.
		var to_shape := rock.global_transform.affine_inverse() * _terrain_transform
		_stones.append([rock.shape, to_shape, rock.global_transform.basis.get_scale().x])
	if threaded:
		busy = true
		_task = WorkerThreadPool.add_task(_work, false, "stream surface")
	else:
		_work()
		_finish()


## Q: What may this function touch?
## A: It runs on a worker thread: the path and the stones copied by
##    _start(), the height field (math only), Lesson 24's terrain mesh and
##    accumulation (read only, finished before is_ready() turned true) and
##    this node's variables. No node, mesh or texture.
func _work() -> void:
	var started := Time.get_ticks_usec()
	var settings := StreamChannel.Settings.new()
	settings.spacing = spacing
	settings.smoothing_passes = smoothing_passes
	settings.accumulation_radius = accumulation_radius
	settings.depth_coefficient = depth_coefficient
	settings.depth_exponent = depth_exponent
	settings.min_depth = min_depth
	settings.max_depth = max_depth
	settings.manning_n = manning_n
	settings.min_speed = min_speed
	settings.max_speed = max_speed
	settings.max_half_width = max_half_width
	var upstream := surface_flow.accumulation.upstream if surface_flow.accumulation != null else PackedFloat64Array()
	channel = StreamChannel.build(_path, _field, surface_flow.terrain_mesh, upstream, settings)
	foam = FoamField.new()
	foam.convergence_threshold = convergence_threshold
	foam.convergence_scale = convergence_scale
	foam.acceleration_threshold = acceleration_threshold
	foam.acceleration_scale = acceleration_scale
	foam.rock_meters = rock_foam_meters
	foam.decay_seconds = foam_decay_seconds
	foam.rise_seconds = foam_rise_seconds
	foam.backtrace = backtrace
	foam.max_courant = max_courant
	foam._build(channel, foam_cell, bank_margin, max_speed, _stones)
	compute_milliseconds = (Time.get_ticks_usec() - started) / 1000.0


func _finish() -> void:
	if channel == null or channel.sample_count() < 2:
		computed = true
		return
	var started := Time.get_ticks_usec()
	mesh_instance.mesh = build_mesh()
	mesh_instance.global_transform = _terrain_transform
	channel_texture = ImageTexture.create_from_image(foam.channel_image())
	foam_texture = ImageTexture.create_from_image(Image.create_from_data(foam.size.x, foam.size.y, false, Image.FORMAT_RG8, foam.foam_bytes()))
	_foam_snapshot = foam.foam.duplicate()
	if water_material != null:
		water_material.set_shader_parameter("channel_map", channel_texture)
		water_material.set_shader_parameter("foam_map", foam_texture)
		water_material.set_shader_parameter("stream_origin", foam.origin)
		water_material.set_shader_parameter("stream_extent", Vector2(foam.size - Vector2i.ONE) * foam.spacing)
		water_material.set_shader_parameter("stream_texels", Vector2(foam.size))
		water_material.set_shader_parameter("channel_max_speed", max_speed)
		water_material.set_shader_parameter("sheet_flow_map", surface_flow.flow_map_texture)
		water_material.set_shader_parameter("sheet_max_slope", surface_flow.max_slope)
		water_material.set_shader_parameter("terrain_extent", terrain.size_meters)
	_apply_modes()
	mesh_milliseconds = (Time.get_ticks_usec() - started) / 1000.0
	computed = true


## The water surface: cross_vertices across every centerline sample, flat
## across at the sample's level.
##
## Per vertex: POSITION (Terrain coordinates), NORMAL (up), UV = (arc
## length, offset) in meters, UV2.x = depth = level − bed height at the
## vertex (negative under the banks), UV2.y = offset / wet half width.
func build_mesh() -> ArrayMesh:
	var n := channel.sample_count()
	var m := cross_vertices
	var positions := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()
	var indices := PackedInt32Array()
	for i in n:
		var c := channel.centers[i]
		var left := channel.half_left[i] + bank_margin
		var right := channel.half_right[i] + bank_margin
		var y := channel.level[i]
		for k in m:
			# Offsets from −right (k = 0) to +left (k = m − 1).
			var o := lerpf(-right, left, float(k) / (m - 1))
			var q := c + channel.normals[i] * o
			positions.append(Vector3(q.x, y, q.y))
			normals.append(Vector3.UP)
			uvs.append(Vector2(channel.arc[i], o))
			var half := channel.half_left[i] if o >= 0.0 else channel.half_right[i]
			uv2s.append(Vector2(y - _field.height(q), o / maxf(half, 1e-3)))
	# Q: In which order do the corners of each quad go?
	# A: Godot's front faces run clockwise seen from the camera (CLAUDE.md).
	#    Seen from above, with the flow along t and k growing to the left
	#    of the flow, the corners (i, k) → (i + 1, k) → (i, k + 1) turn
	#    counterclockwise; the order (i, k) → (i, k + 1) → (i + 1, k) turns
	#    clockwise, so the surface faces up (README T5 swaps it).
	for i in n - 1:
		for k in m - 1:
			var a := i * m + k
			var b := (i + 1) * m + k
			indices.append_array([a, a + 1, b, b, a + 1, b + 1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = positions
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = uv2s
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _apply_modes() -> void:
	if water_material == null:
		return
	water_material.set_shader_parameter("water_view", int(view))
	water_material.set_shader_parameter("flow_technique", int(technique))


## Q: Why step the foam on a worker task at a fixed rate instead of every
##    frame?
## A: A step costs 5 to 8 ms in GDScript (README O7), too much for every
##    frame on the main thread. On a worker it overlaps the frame. The
##    rate also fixes the Courant number of each step, which sets the
##    numerical blur (README P7).
func _advance_foam(delta: float) -> void:
	if _foam_task >= 0:
		if not WorkerThreadPool.is_task_completed(_foam_task):
			_foam_clock += delta
			return
		WorkerThreadPool.wait_for_task_completion(_foam_task)
		_foam_task = -1
		_upload_foam()
	_foam_clock += delta
	if foam_step_hz <= 0.0 or _foam_clock < 1.0 / foam_step_hz:
		return
	# A hitch must not hand the step a huge dt: at most four periods.
	_foam_dt = minf(_foam_clock, 4.0 / foam_step_hz)
	_foam_clock = 0.0
	if threaded:
		_foam_task = WorkerThreadPool.add_task(_step_foam, false, "stream foam")
	else:
		_step_foam()
		_upload_foam()


## On the main thread, after a finished step: the snapshot for
## nearest_water() and total_foam(), and the foam texture for the shader.
func _upload_foam() -> void:
	_foam_snapshot = foam.foam.duplicate()
	foam_texture.update(Image.create_from_data(foam.size.x, foam.size.y, false, Image.FORMAT_RG8, foam.foam_bytes()))
	foam_uploads += 1


func _step_foam() -> void:
	var started := Time.get_ticks_usec()
	foam.step(_foam_dt)
	foam_step_microseconds = Time.get_ticks_usec() - started


## The water nearest a world point: a Dictionary with point (world, on the
## surface), speed (m/s), flow (0..1, Lesson 24's log of the upstream area),
## foam (0..1), distance (m, 3D from p to the point), depth (m). Empty
## before the stream exists.
func nearest_water(p: Vector3) -> Dictionary:
	if not computed or channel == null or channel.sample_count() < 2:
		return {}
	var local := _terrain_transform.affine_inverse() * p
	var near := channel.nearest(Vector2(local.x, local.z))
	# Q: Why clamp the offset to the wet width?
	# A: The nearest point of the centerline lies in the middle of the
	#    stream; the nearest water lies at its edge on the listener's side.
	var half := channel.wet_half_width(near)
	var normal := channel.normals[near.index].lerp(channel.normals[mini(near.index + 1, channel.sample_count() - 1)], near.fraction).normalized()
	var edge := near.point + normal * clampf(near.offset, -half, half)
	var level := channel.value_at(channel.level, near)
	var world := _terrain_transform * Vector3(edge.x, level, edge.y)
	var a := channel.value_at(channel.upstream, near)
	var a_max := channel.upstream[channel.sample_count() - 1]
	var foam_value := 0.0
	if foam != null and not _foam_snapshot.is_empty():
		var g := foam.grid_coordinates(edge)
		if g.x >= 0.0 and g.y >= 0.0 and g.x <= foam.size.x - 1 and g.y <= foam.size.y - 1:
			foam_value = Advection.sample_scalar(_foam_snapshot, foam.size, g.x, g.y)
	return {
		"point": world,
		"speed": channel.value_at(channel.speed, near),
		"flow": log(1.0 + a) / log(1.0 + a_max) if a_max > 0.0 else 0.0,
		"foam": foam_value,
		"distance": p.distance_to(world),
		"depth": channel.value_at(channel.depth, near),
	}


func describe() -> String:
	var lines := PackedStringArray()
	lines.append("stream (Lesson 25): %s  [PageUp] view: %s  [PageDown] technique" % [TECHNIQUE_NAMES[technique], VIEW_NAMES[view]])
	if not computed:
		lines.append("  waiting for Lesson 24's water paths" if not busy else "  building the channel on a worker thread ...")
		return "\n".join(lines)
	if channel == null or channel.sample_count() < 2:
		lines.append("  no stream: water path %d is missing or too short" % path_index)
		return "\n".join(lines)
	var c := channel
	lines.append("  path %d: %.0f m, %d samples; depth %.2f–%.2f m; speed %.2f–%.2f m/s; level raised at %d samples" % [path_index, c.length(), c.sample_count(), _smallest(c.depth), _largest(c.depth), _smallest(c.speed), _largest(c.speed), c.raised])
	lines.append("  foam grid %d × %d (%.2f m), %d wet nodes; step %.1f ms at %.0f Hz, %d substeps (C ≤ %.2f), %s backtrace" % [foam.size.x, foam.size.y, foam.spacing, foam.active_nodes, foam_step_microseconds / 1000.0, foam_step_hz, foam.substeps_last, max_courant, Advection.BACKTRACE_NAMES[backtrace]])
	lines.append("  foam %.0f m²; built in %d ms (worker) + %d ms (mesh)" % [total_foam(), roundi(compute_milliseconds), roundi(mesh_milliseconds)])
	return "\n".join(lines)


## Total foam of the last finished step (Σ F · Δ²), m². Reads the snapshot,
## not the arrays a running step writes.
func total_foam() -> float:
	var total := 0.0
	for f in _foam_snapshot:
		total += f
	return total * foam.spacing * foam.spacing if foam != null else 0.0


static func _smallest(a: PackedFloat64Array) -> float:
	var x := INF
	for v in a:
		x = minf(x, v)
	return x


static func _largest(a: PackedFloat64Array) -> float:
	var x := -INF
	for v in a:
		x = maxf(x, v)
	return x
