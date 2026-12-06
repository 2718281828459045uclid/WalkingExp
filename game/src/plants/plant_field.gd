class_name PlantField
extends Node3D
## Lesson 26: vegetation placed by rules and drawn with instancing.
##
## How the files relate:
##   terrain        Terrain (Lesson 01): its HeightField and transform
##   surface_flow   SurfaceFlow (Lesson 24): the 129 × 129 terrain mesh and
##                  its upstream areas; is_ready() says when they exist
##   stream         StreamSurface (Lesson 25, optional): the channel, for
##                  the distance to the water; this node waits for it
##   rocks          nodes with an SdfShape (`shape`: SdfMesher, Lesson 08,
##                  and its subclasses; RaymarchVolume, Lesson 10) or with a
##                  `source` that has one (WeatheredRock, Lesson 23): the
##                  plants keep their distance
##   keep_clear     nodes whose drawn bounding boxes, grown by
##                  path_clearance, stay free of plants: the player's paths
##   layers         PlantLayer resources (data/plants/*_layer.tres), each
##                  with a PlantModel (LSystemPlant, ColonizedPlant,
##                  GrassClump)
##   material       data/plants/plant_material.tres
##                  (shaders/plants/plant.gdshader); this node draws with a
##                  copy and sets its plant_view
##   PlantWorld     the rule fields and the Site of a point
##   PoissonDisk    the candidates of each layer
##   lesson root    src/lessons/plants_from_rules.gd: Home, End, Insert;
##                  describe() for the HUD
##   tools/godot/capture.gd   waits for is_ready() (group
##                  computes_after_start)
##
## Order of events: SurfaceFlow computes (Lesson 24), then the stream
## (Lesson 25); when both are ready, _start() copies what the worker needs
## from the scene tree; _work() runs on a WorkerThreadPool task: the
## world's fields, then per layer the candidates, the rules, the instance
## data (already in MultiMesh buffer layout) and the plant meshes' arrays;
## _finish() on the main thread makes the ArrayMeshes and one
## MultiMeshInstance3D per chunk, variant and level of detail.
##
## Q: Why one MultiMeshInstance3D per chunk instead of one per layer?
## A: Godot decides visibility per node: frustum culling and the visibility
##    range (visibility_range_begin / _end) test the node's bounding box. A
##    single MultiMesh over the whole terrain would always be drawn, with
##    every instance. Chunks of chunk_size meters let the renderer skip the
##    ones behind the camera and the ones farther than visibility_end, at
##    the cost of one draw call per visible chunk.

enum PlantView {LIT, ROOT_WEIGHT, BRANCH_WEIGHT, ORDER, PHASE, MOISTURE}
const VIEW_NAMES: Array[String] = ["lit", "root weight (UV2.x)", "branch weight (UV2.y)", "branch order (CUSTOM0.w)", "instance phase (INSTANCE_CUSTOM.x)", "moisture (INSTANCE_CUSTOM.y)"]
const COMPUTES_AFTER_START := &"computes_after_start"
## Floats per instance in a MultiMesh buffer with colors and custom data:
## 12 for the transform, 4 for the color, 4 for the custom data.
const FLOATS_PER_INSTANCE := 20

@export var terrain: Terrain
@export var surface_flow: SurfaceFlow
@export var stream: StreamSurface
@export var rocks: Array[Node3D] = []
@export var keep_clear: Array[Node3D] = []
## Margin around each keep-clear box, m.
@export var path_clearance: float = 1.5
@export var layers: Array[PlantLayer] = []
@export var material: ShaderMaterial
@export var start_view: PlantView = PlantView.LIT
@export_group("Moisture")
## Wetness index at which moisture starts to rise from 0, and where it
## reaches 1.
@export var wetness_dry: float = 3.0
@export var wetness_wet: float = 8.0
## Distance from the water's edge over which moisture falls from 1 to 0, m.
@export var water_reach: float = 6.0
@export_group("")
@export var threaded := true


## What one layer produced.
class LayerResult:
	var layer: PlantLayer
	var candidates := 0
	## Count per PlantLayer.Reason.
	var reasons := PackedInt32Array()
	## Per kept instance (world coordinates).
	var positions := PackedVector3Array()
	var variants := PackedInt32Array()
	var scales := PackedFloat64Array()
	var moistures := PackedFloat64Array()
	var slopes := PackedFloat64Array()
	## [variant][lod] -> mesh arrays, statistics, ArrayMesh.
	var arrays: Array = []
	var stats: Array = []
	var meshes: Array = []
	## Chunk key Vector3i(chunk x, chunk z, variant) -> PackedFloat32Array.
	var buffers := {}
	## Triangles of all instances at the near level of detail, counted once
	## by place() (layer_triangles()).
	var triangles := 0
	var instances: Array[MultiMeshInstance3D] = []
	var holder: Node3D
	var candidate_milliseconds := 0.0
	var rule_milliseconds := 0.0
	var model_milliseconds := 0.0

	func count() -> int:
		return positions.size()


var view: PlantView = PlantView.LIT
## 0: all layers; 1..n: layer n − 1 alone; n + 1: none.
var layer_mode := 0
var culling := true
var results: Array[LayerResult] = []
var world: PlantWorld
var plant_material: ShaderMaterial
var computed := false
var busy := false
var compute_milliseconds := 0.0
var mesh_milliseconds := 0.0

var _task := -1
var _terrain_transform := Transform3D.IDENTITY


func _ready() -> void:
	# Q: Why join this group?
	# A: As SurfaceFlow and StreamSurface: tools/godot/capture.gd waits for
	#    the group's is_ready() before its screenshot.
	add_to_group(COMPUTES_AFTER_START)
	view = start_view
	if material != null:
		plant_material = material.duplicate() as ShaderMaterial


func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


func is_ready() -> bool:
	return computed


func _process(_delta: float) -> void:
	if busy:
		if not WorkerThreadPool.is_task_completed(_task):
			return
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		busy = false
		_finish()
		return
	if computed or terrain == null or surface_flow == null:
		return
	if surface_flow.is_ready() and (stream == null or stream.is_ready()):
		_start()


## On the main thread: everything the worker needs from the scene tree.
func _start() -> void:
	_terrain_transform = terrain.global_transform
	var to_terrain := _terrain_transform.affine_inverse()
	world = PlantWorld.new()
	world.field = terrain.field
	world.size = terrain.size_meters
	world.vertices_per_side = surface_flow.terrain_mesh.vertices_per_side if surface_flow.terrain_mesh != null else 129
	world.wetness_dry = wetness_dry
	world.wetness_wet = wetness_wet
	world.water_reach = water_reach
	if stream != null and stream.channel != null:
		world.channel = stream.channel
	var reach := world.exact_band + 1.0
	for layer in layers:
		reach = maxf(reach, layer.rock_clearance + world.exact_band)
	for node in rocks:
		var r := _rock_of(node, to_terrain, reach)
		if r != null:
			world.rocks.append(r)
	for node in keep_clear:
		var box := _drawn_bounds(node)
		if box.size == Vector3.ZERO:
			continue
		box = to_terrain * box
		world.clear_boxes.append(Rect2(box.position.x, box.position.z, box.size.x, box.size.z).grow(path_clearance))
	if threaded:
		busy = true
		_task = WorkerThreadPool.add_task(_work, false, "PlantField")
	else:
		_work()
		_finish()


func _rock_of(node: Node3D, to_terrain: Transform3D, reach: float) -> PlantWorld.Rock:
	var shape: SdfShape = null
	var source: Variant = node.get(&"shape")
	if source is SdfShape:
		shape = source
	else:
		var other: Variant = node.get(&"source")
		if other is Node and (other as Node).get(&"shape") is SdfShape:
			shape = (other as Node).get(&"shape")
	if shape == null:
		push_warning("PlantField: %s has no SdfShape; it is not avoided" % node.name)
		return null
	var r := PlantWorld.Rock.new()
	r.name = node.name
	r.shape = shape
	var xf := to_terrain * node.global_transform
	r.to_shape = xf.affine_inverse()
	# Q: Why can the scale be read from one basis column?
	# A: The rock nodes are scaled uniformly (Lesson 10), so every column
	#    has the same length. A distance measured in shape units times that
	#    length is a distance in meters.
	r.scale = xf.basis.x.length()
	var box := xf * shape.bounds()
	r.box = Rect2(box.position.x, box.position.z, box.size.x, box.size.z).grow(reach)
	return r


## The world bounding box of a node's drawn geometry, internal children
## included (box courses keep their meshes there).
func _drawn_bounds(node: Node) -> AABB:
	var box := AABB()
	var found := false
	var stack: Array[Node] = [node]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is VisualInstance3D and not (n is Light3D):
			var b := (n as VisualInstance3D).global_transform * (n as VisualInstance3D).get_aabb()
			box = b if not found else box.merge(b)
			found = true
		stack.append_array(n.get_children(true))
	return box


## On the worker thread.
func _work() -> void:
	var started := Time.get_ticks_usec()
	world.prepare(surface_flow.terrain_mesh, surface_flow.accumulation.upstream if surface_flow.accumulation != null else PackedFloat64Array())
	results.clear()
	for layer in layers:
		results.append(place(layer))
	compute_milliseconds = (Time.get_ticks_usec() - started) / 1000.0


## Candidates, rules, instance data and model arrays of one layer.
func place(layer: PlantLayer) -> LayerResult:
	var result := LayerResult.new()
	result.layer = layer
	result.reasons.resize(PlantLayer.REASON_NAMES.size())
	result.reasons.fill(0)
	var started := Time.get_ticks_usec()
	var candidates := candidates_of(layer, world.size)
	result.candidates = candidates.size()
	result.candidate_milliseconds = (Time.get_ticks_usec() - started) / 1000.0
	started = Time.get_ticks_usec()
	for i in candidates.size():
		var p := candidates[i]
		var s := world.site(p)
		var reason := layer.evaluate(s, _random(layer.seed, i, 0))
		result.reasons[reason] += 1
		if reason != PlantLayer.Reason.KEPT:
			continue
		_add_instance(result, layer, s, i)
	result.rule_milliseconds = (Time.get_ticks_usec() - started) / 1000.0
	started = Time.get_ticks_usec()
	var levels := 2 if layer.lod_distance > 0.0 else 1
	for v in layer.variants:
		var per_lod: Array = []
		var per_stats: Array = []
		for lod in levels:
			per_lod.append(layer.model.build(v, lod) if layer.model != null else [])
			per_stats.append(layer.model.last_stats.duplicate() if layer.model != null else {})
		result.arrays.append(per_lod)
		result.stats.append(per_stats)
	result.triangles = layer_triangles(result)
	result.model_milliseconds = (Time.get_ticks_usec() - started) / 1000.0
	return result


## Q: Why repeat a small periodic tile for the grass instead of one
##    Bridson pass over the terrain?
## A: Cost. A pass over 128 × 128 m at the grass's 0.55 m spacing makes
##    about 33 500 points, k = 30 tries per active point, about 7 s in
##    GDScript (measured, README P7(a)). A periodic tile is computed once
##    and placed side by side; because its distances wrap around
##    (PoissonDisk, periodic), the spacing holds across the seams too.
##    The repetition every tile_size meters is broken up by the rules
##    and the random yaw, scale and color of each tuft.
static func candidates_of(layer: PlantLayer, size: float) -> PackedVector2Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = layer.seed
	var rect := Rect2(-size * 0.5, -size * 0.5, size, size)
	if layer.tile_size <= 0.0:
		return PoissonDisk.bridson(rect, layer.spacing, layer.attempts, rng).points
	var tile := PoissonDisk.bridson(Rect2(0.0, 0.0, layer.tile_size, layer.tile_size), layer.spacing, layer.attempts, rng, true).points
	var result := PackedVector2Array()
	var count := ceili(size / layer.tile_size)
	for tz in count:
		for tx in count:
			var offset := rect.position + Vector2(tx, tz) * layer.tile_size
			for q in tile:
				var p := offset + q
				if rect.has_point(p):
					result.append(p)
	return result


## Q: Why a hash of (seed, candidate, k) instead of one random generator
##    run through the candidates in order?
## A: With one generator, the numbers a candidate receives depend on how
##    many numbers all earlier candidates used. Change one rule and every
##    later plant would change its yaw, size and color. A hash gives
##    candidate i the same numbers whatever happens to the others, so a
##    tweak changes only the plants it should change.
static func _random(seed: int, i: int, k: int) -> float:
	return float(hash(Vector3i(seed, i, k)) & 0xFFFFFF) / 16777216.0


func _add_instance(result: LayerResult, layer: PlantLayer, s: PlantWorld.Site, i: int) -> void:
	var seed := layer.seed
	var variant := mini(int(_random(seed, i, 4) * layer.variants), layer.variants - 1)
	var scale := lerpf(layer.scale_range.x, layer.scale_range.y, _random(seed, i, 2))
	scale *= lerpf(1.0 - layer.moisture_scale, 1.0, s.moisture)
	var yaw := TAU * _random(seed, i, 1)
	# Q: How does align_to_ground tilt the plant?
	# A: The plant's up axis is moved from +y toward the terrain's normal
	#    by the fraction align_to_ground (spherical interpolation), then the
	#    plant is turned by its yaw about that axis. Grass follows the
	#    ground; trees grow straight up.
	var normal := Vector3(-s.gradient.x, 1.0, -s.gradient.y).normalized()
	var up := Vector3.UP.slerp(normal, layer.align_to_ground).normalized()
	var tilt := Basis(Quaternion(Vector3.UP, up)) if up.distance_to(Vector3.UP) > 1e-6 else Basis()
	var basis := (tilt * Basis(Vector3.UP, yaw)).scaled(Vector3.ONE * scale)
	var local := Vector3(s.point.x, s.height - layer.sink * scale, s.point.y)
	var xf := _terrain_transform * Transform3D(basis, local)
	var brightness := 1.0 + layer.color_jitter * (2.0 * _random(seed, i, 3) - 1.0)
	var color := layer.dry_color.lerp(layer.wet_color, s.moisture) * brightness
	color.a = 1.0
	var phase := _random(seed, i, 5)
	result.positions.append(xf.origin)
	result.variants.append(variant)
	result.scales.append(scale)
	result.moistures.append(s.moisture)
	result.slopes.append(s.slope_degrees)
	var key := Vector3i(floori((s.point.x + world.size * 0.5) / layer.chunk_size), floori((s.point.y + world.size * 0.5) / layer.chunk_size), variant)
	if not result.buffers.has(key):
		result.buffers[key] = PackedFloat32Array()
	# Q: In which order does a MultiMesh buffer hold one instance?
	# A: Measured on Godot 4.6.2 (TRANSFORM_3D, colors and custom data on):
	#    the 3 × 4 matrix [basis | origin] row by row, then the color, then
	#    the custom data: 20 floats. Row 0 is (X.x, Y.x, Z.x, origin.x),
	#    where X, Y, Z are the basis columns.
	var b := xf.basis
	var o := xf.origin
	result.buffers[key].append_array([
		b.x.x, b.y.x, b.z.x, o.x,
		b.x.y, b.y.y, b.z.y, o.y,
		b.x.z, b.y.z, b.z.z, o.z,
		color.r, color.g, color.b, color.a,
		phase, s.moisture, scale, 0.0,
	])


## On the main thread: meshes, MultiMeshes, nodes.
func _finish() -> void:
	var started := Time.get_ticks_usec()
	for result in results:
		var layer := result.layer
		result.holder = Node3D.new()
		result.holder.name = "Plants_" + layer.title
		result.holder.top_level = true
		add_child(result.holder, false, Node.INTERNAL_MODE_FRONT)
		result.meshes.clear()
		for v in result.arrays.size():
			var per_lod: Array = []
			for lod in (result.arrays[v] as Array).size():
				var arrays: Array = result.arrays[v][lod]
				var mesh := ArrayMesh.new()
				if not arrays.is_empty() and (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() > 0:
					mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, layer.model.format_flags())
				per_lod.append(mesh)
			result.meshes.append(per_lod)
		for key in result.buffers:
			var buffer: PackedFloat32Array = result.buffers[key]
			var variant: int = (key as Vector3i).z
			for lod in (result.meshes[variant] as Array).size():
				var mm := MultiMesh.new()
				mm.transform_format = MultiMesh.TRANSFORM_3D
				mm.use_colors = true
				mm.use_custom_data = true
				# The mesh before the buffer: Godot computes the bounding box
				# from both and reports an error without a mesh.
				mm.mesh = result.meshes[variant][lod]
				mm.instance_count = buffer.size() / FLOATS_PER_INSTANCE
				mm.buffer = buffer
				var mmi := MultiMeshInstance3D.new()
				mmi.name = "Chunk_%d_%d_v%d_lod%d" % [key.x, key.y, variant, lod]
				mmi.multimesh = mm
				mmi.material_override = plant_material
				mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if layer.cast_shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				mmi.set_meta(&"lod", lod)
				result.holder.add_child(mmi, false, Node.INTERNAL_MODE_FRONT)
				result.instances.append(mmi)
		result.arrays.clear()
		result.buffers.clear()
	_apply_ranges()
	_apply_view()
	_apply_layers()
	mesh_milliseconds = (Time.get_ticks_usec() - started) / 1000.0
	computed = true


## Q: What do begin, end and the margins of a visibility range do?
## A: A node is drawn while its distance from the camera lies between
##    visibility_range_begin and visibility_range_end (end 0: no limit).
##    The margins give hysteresis: past a threshold the state changes only
##    once the distance is beyond it by the margin, so that a camera
##    standing at the threshold does not make a chunk flicker. The near
##    level of detail ends at lod_distance and the far one begins there.
##    With culling off, every chunk shows its near level at any distance.
func _apply_ranges() -> void:
	for result in results:
		var layer := result.layer
		var two_levels := layer.lod_distance > 0.0
		for mmi in result.instances:
			var lod: int = mmi.get_meta(&"lod")
			mmi.visibility_range_begin_margin = layer.visibility_margin
			mmi.visibility_range_end_margin = layer.visibility_margin
			if not culling:
				mmi.visibility_range_begin = 0.0
				mmi.visibility_range_end = 0.0
				mmi.set_meta(&"hidden_by_culling", lod == 1)
			elif two_levels:
				mmi.visibility_range_begin = 0.0 if lod == 0 else layer.lod_distance
				mmi.visibility_range_end = layer.lod_distance if lod == 0 else layer.visibility_end
				mmi.set_meta(&"hidden_by_culling", false)
			else:
				mmi.visibility_range_begin = 0.0
				mmi.visibility_range_end = layer.visibility_end
				mmi.set_meta(&"hidden_by_culling", false)
	_apply_layers()


func _apply_view() -> void:
	if plant_material != null:
		plant_material.set_shader_parameter(&"plant_view", int(view))


func _apply_layers() -> void:
	for k in results.size():
		var shown := layer_mode == 0 or layer_mode == k + 1
		if results[k].holder != null:
			results[k].holder.visible = shown
		for mmi in results[k].instances:
			mmi.visible = not bool(mmi.get_meta(&"hidden_by_culling", false))


func cycle_view() -> void:
	view = ((view + 1) % PlantView.size()) as PlantView
	_apply_view()


func cycle_layers() -> void:
	layer_mode = (layer_mode + 1) % (layers.size() + 2)
	_apply_layers()


func toggle_culling() -> void:
	culling = not culling
	_apply_ranges()


func layer_mode_name() -> String:
	if layer_mode == 0:
		return "all layers"
	if layer_mode == layers.size() + 1:
		return "none"
	return layers[layer_mode - 1].title + " only"


func total_instances() -> int:
	var total := 0
	for result in results:
		total += result.count()
	return total


## Triangles of all instances of a layer at the near level of detail.
## Q: Why does describe() read result.triangles instead of calling this?
## A: The loop visits every kept instance (7022 in the scene) and reads a
##    Dictionary each time: about 1.6 ms for the three layers (measured).
##    describe() runs every frame for the HUD; the count does not change
##    after place(), which stores it once.
func layer_triangles(result: LayerResult) -> int:
	var total := 0
	for v in result.variants:
		total += int((result.stats[v][0] as Dictionary).get("triangles", 0))
	return total


func describe() -> String:
	var lines := PackedStringArray()
	lines.append("plants (Lesson 26): [Home] view: %s  [End] %s  [Insert] distance culling: %s" % [VIEW_NAMES[view], layer_mode_name(), "on" if culling else "off"])
	if not computed:
		lines.append("  waiting for the stream (Lesson 25)" if not busy else "  placing plants on a worker thread ...")
		return "\n".join(lines)
	for result in results:
		var layer := result.layer
		var parts := PackedStringArray()
		for reason in range(1, PlantLayer.REASON_NAMES.size()):
			parts.append("%s %d" % [PlantLayer.REASON_NAMES[reason], result.reasons[reason]])
		lines.append("  %s: %d of %d candidates (r %.2f m); removed: %s" % [layer.title, result.count(), result.candidates, layer.spacing, ", ".join(parts)])
		var stats: Dictionary = result.stats[0][0] if not result.stats.is_empty() else {}
		lines.append("    %d variants, %d triangles each (variant 0), %dk triangles in all; %d chunk nodes; drawn to %.0f m%s" % [layer.variants, int(stats.get("triangles", 0)), result.triangles / 1000, result.instances.size(), layer.visibility_end, (", far detail from %.0f m" % layer.lod_distance) if layer.lod_distance > 0.0 else ""])
	lines.append("  built in %d ms (worker) + %d ms (meshes and nodes)" % [roundi(compute_milliseconds), roundi(mesh_milliseconds)])
	return "\n".join(lines)
