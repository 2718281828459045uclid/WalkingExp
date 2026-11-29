class_name SurfaceFlow
extends Node3D
## Lesson 24: where water runs on the terrain and on the rocks, the flow map
## for Lesson 25, and a designed wind field with its Hodge decomposition.
##
## How the files relate:
##   terrain            the Lesson 01 Terrain: its HeightField is sampled
##                      into a HeightFieldMesh (vertices_per_side, the same
##                      grid the Terrain draws at 129)
##   rocks              Rocks/Boulders and ClimbFace: their HalfedgeMesh comes
##                      from the inspector's cache (Lesson 21)
##   inspector          HalfedgeInspector: mesh_for() and pick() (Shift+Space
##                      drops water at the crosshair)
##   FaceGeometry, TangentField    −∇h per face on every surface
##   StreamlineTracer   water paths from the springs and from a grid of
##                      seeds (the census of sinks)
##   CriticalPoints     minima, maxima, saddles of the height on each surface
##   FlowAccumulation, FlowMap     the flow map Image (flow_map) for Lesson 25
##   FieldDesign, HodgeDecomposition   the wind field on a coarser grid of
##                      the terrain, split into exact, co-exact and remainder
##   FieldDisplay       arrows, ribbons, lines, markers
##   lesson root        src/lessons/flow_on_surfaces.gd: Space cycles the
##                      view, Shift+Space drops water; describe() for the HUD
##   tools/godot/capture.gd   the windowed render check waits for
##                      is_ready() (group computes_after_start)
##
## Everything is computed once, on a WorkerThreadPool task, when the rock
## meshes exist (about 1 to 2 s; README O1). The task reads the meshes and
## the height field and writes only this node's variables; the meshes for
## drawing are built on the main thread afterwards.
##
## Water on a rock stops where it reaches the terrain (GROUND) or where the
## rock faces downward (DETACH: the water drips); in both cases the path goes
## on over the terrain from the point below.

enum View {PATHS, ARROWS, SEEDS, WIND, HODGE, OFF}
const VIEW_NAMES: Array[String] = ["water paths", "−∇h arrows and paths", "seed census: sinks", "designed wind field", "wind: exact (blue) and co-exact (orange) parts", "off"]
## Stop codes of rock paths (StreamlineTracer.stop).
const GROUND := 1
const DETACH := 2
## Group of nodes that compute after the scene starts and report is_ready().
const COMPUTES_AFTER_START := &"computes_after_start"

@export var terrain: Terrain
@export var rocks: Array[Node3D] = []
@export var inspector: HalfedgeInspector
@export var start_view: View = View.PATHS
@export_group("Water")
## Grid of the terrain mesh for water (129: the Terrain's own grid).
@export_range(3, 513) var vertices_per_side: int = 129
## Springs on the terrain, world (x, z).
@export var springs := PackedVector2Array()
## Springs on the rocks, world points; each starts at the nearest rock
## vertex.
@export var rock_springs := PackedVector3Array()
## Spacing of the seed grid for the census, m.
@export var seed_spacing: float = 4.0
## A rock face whose world normal has y below this lets the water drip.
@export_range(-1.0, 1.0) var detach_normal_y: float = -0.2
@export var max_user_paths: int = 8
@export_group("Flow map")
@export var flow_map_size: int = 128
## Slope (m per m) stored as R or G = 255 or 1.
@export var max_slope: float = 1.0
## A flow map baked by tools/bake_flow_map.sh. Empty: generated at load.
## The PNG does not record its encoding range: bake it with this node's
## max_slope and the Terrain's size_meters, or the decoded slopes are
## scaled (decision 0024).
@export var baked_flow_map: Texture2D
@export_group("Wind design")
@export_range(3, 129) var design_vertices_per_side: int = 33
## Where the wind is given, world (x, z), and the wind there (x, z), m/s.
@export var wind_points := PackedVector2Array()
@export var wind_vectors := PackedVector2Array()
## Every design vertex within this distance of a wind point is fixed.
@export var wind_radius: float = 6.0
@export_group("Display")
@export var path_width: float = 0.5
@export var path_lift: float = 0.12
@export var arrow_spacing: float = 2.0
@export var threaded := true

## One water path, over one surface or several (a rock, then the
## terrain).
class WaterPath:
	extends RefCounted
	## World points and normals of each piece.
	var pieces: Array[PackedVector3Array] = []
	var piece_normals: Array[PackedVector3Array] = []
	## Per piece: "Terrain", "ClimbFace", ... and how it ended.
	var surfaces := PackedStringArray()
	var endings := PackedStringArray()
	var length := 0.0
	var from_user := false

	func describe() -> String:
		var parts := PackedStringArray()
		for k in surfaces.size():
			parts.append("%s → %s" % [surfaces[k], endings[k]])
		return ", ".join(parts)


## One rock: its mesh, geometry, downhill field and critical points.
class RockEntry:
	extends RefCounted
	var node: Node3D
	## The node's name, read on the main thread for the worker's labels.
	var label := ""
	var halfedges: HalfedgeMesh
	var transform := Transform3D.IDENTITY
	var geometry: FaceGeometry
	## −∇_S h per face, h the world height of each vertex.
	var field: TangentField
	var heights := PackedFloat64Array()
	var census: CriticalPoints.Census
	var tracer: StreamlineTracer


var view: View = View.PATHS
var busy := false
var computed := false
var compute_milliseconds := 0.0
## Milliseconds of each stage of the computation, by name.
var timings := {}

var terrain_mesh: HeightFieldMesh
var terrain_geometry: FaceGeometry
## −∇_S y per face (3D, in the faces' planes).
var terrain_field: TangentField
## −∇h per face and per vertex in the xz plane (m per m).
var planar_faces := PackedVector2Array()
var planar_vertices := PackedVector2Array()
## HeightFieldMesh.analytic_error() of the mesh gradient against Lesson 01.
var gradient_error: Array = []
var terrain_census: CriticalPoints.Census
var accumulation: FlowAccumulation
var flow_map: Image
var flow_map_texture: Texture2D
var terrain_tracer: StreamlineTracer
var seed_lines: Array = []
## Sink vertex → number of seeds that end there.
var sink_counts := {}
var reason_counts := PackedInt32Array()
var rock_entries: Array[RockEntry] = []
var water_paths: Array[WaterPath] = []
var design_mesh: HeightFieldMesh
var design_geometry: FaceGeometry
var design: FieldDesign.Result
var wind_faces: TangentField
var hodge: HodgeDecomposition

var _task := -1
var _terrain_transform := Transform3D.IDENTITY
var _field: HeightField
var _size := 128.0
var _display := {}


func _ready() -> void:
	# Q: Why join this group?
	# A: tools/godot/capture.gd (tools/render_check.sh) waits for the nodes
	#    of the group until is_ready() returns true, so that its screenshot
	#    shows the water and not the "computing" state.
	add_to_group(COMPUTES_AFTER_START)
	view = start_view
	for key in ["paths", "terrain_arrows", "rock_arrows", "seed_lines", "sinks", "wind", "wind_marks", "exact", "coexact"]:
		var node: GeometryInstance3D = MeshInstance3D.new() if key in ["paths", "seed_lines"] else MultiMeshInstance3D.new()
		node.name = "Flow_" + key
		node.top_level = true
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node, false, Node.INTERNAL_MODE_FRONT)
		_display[key] = node
	(_display["paths"] as GeometryInstance3D).material_override = FieldDisplay.material(Color(0.2, 0.75, 1.0), false)
	for key in ["terrain_arrows", "rock_arrows", "seed_lines", "sinks", "wind", "wind_marks", "exact", "coexact"]:
		(_display[key] as GeometryInstance3D).material_override = FieldDisplay.material(Color.WHITE, true)
	_show_view()


## Q: Why wait for the task when the node leaves the tree?
## A: As in Lesson 23's WeatheredRock: the task runs this object's code; it
##    must end before the object is freed.
func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		busy = false
	# Q: Why drop the rock tracers here?
	# A: Each tracer's stop callable is bound to its RockEntry, which holds
	#    the tracer: a cycle of references that reference counting alone
	#    never frees.
	for entry in rock_entries:
		entry.tracer = null


func cycle_view() -> void:
	view = ((view + 1) % View.size()) as View
	_show_view()


func is_ready() -> bool:
	return computed and not busy


func _process(_delta: float) -> void:
	if busy:
		if not WorkerThreadPool.is_task_completed(_task):
			return
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		busy = false
		_finish()
		return
	if computed or terrain == null or terrain.field == null:
		return
	# The rock meshes are built by their own nodes' _ready(); wait for them.
	for rock in rocks:
		if rock != null and HalfedgeInspector.mesh_instance_of(rock) == null:
			return
	_start()


## On the main thread: everything the task needs from the scene tree.
func _start() -> void:
	_field = terrain.field
	_size = terrain.size_meters
	_terrain_transform = terrain.global_transform
	rock_entries.clear()
	for rock in rocks:
		if rock == null:
			continue
		var entry := RockEntry.new()
		entry.node = rock
		entry.label = rock.name
		var instance := HalfedgeInspector.mesh_instance_of(rock)
		entry.transform = instance.global_transform
		entry.halfedges = inspector.mesh_for(rock) if inspector != null else HalfedgeMesh.from_mesh(instance.mesh)
		rock_entries.append(entry)
	if threaded:
		busy = true
		_task = WorkerThreadPool.add_task(_work, false, "surface flow")
	else:
		_work()
		_finish()


## Q: What may this function touch?
## A: It runs on a worker thread: the height field (math only), the rock
##    HalfedgeMeshes (read only) and this node's variables, which the main
##    thread leaves alone while busy is true. No node, mesh resource or
##    server.
func _work() -> void:
	var started := Time.get_ticks_usec()
	var t := Time.get_ticks_usec()
	terrain_mesh = HeightFieldMesh.build(_field, _size, vertices_per_side)
	terrain_geometry = FaceGeometry.compute(terrain_mesh.halfedges)
	terrain_field = TangentField.downhill(terrain_geometry, terrain_mesh.heights)
	var gradients := terrain_mesh.planar_gradients()
	gradient_error = terrain_mesh.analytic_error(gradients)
	planar_faces = gradients.duplicate()
	for f in planar_faces.size():
		planar_faces[f] = -planar_faces[f]
	planar_vertices = terrain_mesh.vertex_average(planar_faces)
	timings["terrain field"] = _lap(t)

	t = Time.get_ticks_usec()
	accumulation = FlowAccumulation.compute(terrain_geometry, terrain_mesh.heights)
	terrain_census = CriticalPoints.classify(terrain_mesh.halfedges, terrain_mesh.heights)
	if baked_flow_map == null:
		flow_map = FlowMap.build(terrain_mesh, planar_vertices, accumulation.upstream, flow_map_size, max_slope)
	timings["accumulation and flow map"] = _lap(t)

	t = Time.get_ticks_usec()
	terrain_tracer = StreamlineTracer.new(terrain_geometry, terrain_field.vectors)
	_census()
	timings["seed census"] = _lap(t)

	t = Time.get_ticks_usec()
	for entry in rock_entries:
		_prepare_rock(entry)
	timings["rock fields"] = _lap(t)

	t = Time.get_ticks_usec()
	water_paths.clear()
	for p in springs:
		water_paths.append(trace_terrain(_terrain_transform * Vector3(p.x, 0.0, p.y)))
	for p in rock_springs:
		var path := _trace_rock_spring(p)
		if path != null:
			water_paths.append(path)
	timings["springs"] = _lap(t)

	t = Time.get_ticks_usec()
	_design_wind()
	timings["wind design and Hodge"] = _lap(t)
	compute_milliseconds = _lap(started)


static func _lap(since: int) -> float:
	return (Time.get_ticks_usec() - since) / 1000.0


## Seeds on a grid; counts where each path ends.
func _census() -> void:
	seed_lines.clear()
	sink_counts.clear()
	reason_counts.resize(StreamlineTracer.Reason.size())
	reason_counts.fill(0)
	var half := terrain_mesh.size_meters * 0.5
	var count := int(terrain_mesh.size_meters / seed_spacing)
	for j in count:
		for i in count:
			var x := -half + (i + 0.5) * seed_spacing
			var z := -half + (j + 0.5) * seed_spacing
			var found := terrain_mesh.locate(x, z)
			if found[0] < 0:
				continue
			var line := terrain_tracer.from_point(found[0], found[1])
			seed_lines.append(line)
			reason_counts[line.reason] += 1
			if line.reason == StreamlineTracer.Reason.SINK:
				sink_counts[line.end_vertex] = sink_counts.get(line.end_vertex, 0) + 1


func _prepare_rock(entry: RockEntry) -> void:
	var m := entry.halfedges
	entry.geometry = FaceGeometry.compute(m)
	entry.heights.resize(m.vertex_count())
	for v in m.vertex_count():
		entry.heights[v] = (entry.transform * m.positions[v]).y
	entry.field = TangentField.downhill(entry.geometry, entry.heights)
	entry.census = CriticalPoints.classify(m, entry.heights)
	entry.tracer = StreamlineTracer.new(entry.geometry, entry.field.vectors)
	entry.tracer.stop = _rock_stop.bind(entry)


## Q: Where does water leave a rock?
## A: Where the rock enters the ground: the point lies below the terrain
##    (GROUND). Or where the rock's surface faces downward, an overhang:
##    water does not run along a ceiling but drips (DETACH).
func _rock_stop(p: Vector3, f: int, entry: RockEntry) -> int:
	var w := entry.transform * p
	if w.y < _ground_height(w.x, w.z):
		return GROUND
	if f >= 0 and (entry.transform.basis * entry.geometry.normals[f]).normalized().y < detach_normal_y:
		return DETACH
	return 0


func _ground_height(x: float, z: float) -> float:
	var local := _terrain_transform.affine_inverse() * Vector3(x, 0.0, z)
	return (_terrain_transform * Vector3(local.x, _field.height(Vector2(local.x, local.z)), local.z)).y


## A water path over the terrain from the world point p (its x and z).
func trace_terrain(p: Vector3, path: WaterPath = null) -> WaterPath:
	if path == null:
		path = WaterPath.new()
	var local := _terrain_transform.affine_inverse() * p
	var found := terrain_mesh.locate(local.x, local.z)
	if found[0] < 0:
		path.surfaces.append("Terrain")
		path.endings.append("outside")
		return path
	var line := terrain_tracer.from_point(found[0], found[1])
	_add_piece(path, line, _terrain_transform, "Terrain", StreamlineTracer.REASON_NAMES[line.reason])
	return path


## A water path from vertex v of a rock, continued over the terrain when the
## water reaches the ground or drips.
func trace_rock(entry: RockEntry, v: int, path: WaterPath = null) -> WaterPath:
	if path == null:
		path = WaterPath.new()
	var line := entry.tracer.from_vertex(v)
	var ending: String = StreamlineTracer.REASON_NAMES[line.reason]
	if line.reason == StreamlineTracer.Reason.STOPPED:
		ending = "ground" if line.stop_code == GROUND else "drips"
	_add_piece(path, line, entry.transform, entry.label, ending)
	if line.reason == StreamlineTracer.Reason.STOPPED:
		trace_terrain(entry.transform * line.end_point(), path)
	return path


func _trace_rock_spring(p: Vector3) -> WaterPath:
	var best: RockEntry = null
	var best_vertex := -1
	var best_distance := INF
	for entry in rock_entries:
		var local := entry.transform.affine_inverse() * p
		for v in entry.halfedges.vertex_count():
			var d := local.distance_squared_to(entry.halfedges.positions[v])
			if d < best_distance and entry.halfedges.vertex_halfedge[v] >= 0:
				best_distance = d
				best = entry
				best_vertex = v
	return trace_rock(best, best_vertex) if best != null else null


func _add_piece(path: WaterPath, line: StreamlineTracer.Streamline, xf: Transform3D, surface: String, ending: String) -> void:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	for k in line.points.size():
		points.append(xf * line.points[k])
		normals.append((xf.basis * line.normals[k]).normalized())
	path.pieces.append(points)
	path.piece_normals.append(normals)
	path.surfaces.append(surface)
	path.endings.append(ending)
	path.length += line.length


## The wind: the smoothest field through the given arrows on a coarse grid
## of the terrain, then its Hodge decomposition.
func _design_wind() -> void:
	design_mesh = HeightFieldMesh.build(_field, _size, design_vertices_per_side)
	design_geometry = FaceGeometry.compute(design_mesh.halfedges)
	var laplacian := CotanLaplacian.from_mesh(design_mesh.halfedges)
	var centers := PackedVector3Array()
	var vectors := PackedVector3Array()
	for k in mini(wind_points.size(), wind_vectors.size()):
		var local := _terrain_transform.affine_inverse() * Vector3(wind_points[k].x, 0.0, wind_points[k].y)
		centers.append(Vector3(local.x, _field.height(Vector2(local.x, local.z)), local.z))
		vectors.append(_terrain_transform.basis.inverse() * Vector3(wind_vectors[k].x, 0.0, wind_vectors[k].y))
	if centers.is_empty():
		design = null
		hodge = null
		return
	design = FieldDesign.smoothest(design_geometry, laplacian, centers, vectors, wind_radius)
	wind_faces = design.field.to_faces()
	hodge = HodgeDecomposition.decompose(design_geometry, laplacian, wind_faces.vectors)


## Shift+Space: water from the vertex under the crosshair (Lesson 21's
## pick). Returns whether a path was added.
func drop_water() -> bool:
	if not is_ready() or inspector == null or not inspector.pick():
		return false
	var path: WaterPath = null
	if inspector.target == terrain:
		var p := inspector.mesh_instance.global_transform * inspector.mesh.positions[inspector.vertex]
		path = trace_terrain(p)
	else:
		for entry in rock_entries:
			if entry.node == inspector.target and entry.halfedges == inspector.mesh:
				path = trace_rock(entry, inspector.vertex)
	if path == null:
		return false
	path.from_user = true
	water_paths.append(path)
	var users := 0
	for w in water_paths:
		if w.from_user:
			users += 1
	if users > max_user_paths:
		for k in water_paths.size():
			if water_paths[k].from_user:
				water_paths.remove_at(k)
				break
	_build_paths()
	return true


# --- Display (main thread) ---

func _finish() -> void:
	var started := Time.get_ticks_usec()
	if baked_flow_map != null:
		flow_map_texture = baked_flow_map
		flow_map = baked_flow_map.get_image()
	elif flow_map != null:
		flow_map_texture = ImageTexture.create_from_image(flow_map)
	_build_paths()
	_build_terrain_arrows()
	_build_rock_arrows()
	_build_census()
	_build_wind()
	computed = true
	timings["display"] = _lap(started)
	_show_view()


func _build_paths() -> void:
	var lines: Array = []
	var normals: Array = []
	for path in water_paths:
		lines.append_array(path.pieces)
		normals.append_array(path.piece_normals)
	(_display["paths"] as MeshInstance3D).mesh = FieldDisplay.ribbons(lines, normals, path_width, path_lift)


func _build_terrain_arrows() -> void:
	var points := PackedVector3Array()
	var directions := PackedVector3Array()
	var normals := PackedVector3Array()
	var lengths := PackedFloat64Array()
	var colors := PackedColorArray()
	var half := terrain_mesh.size_meters * 0.5
	var count := int(terrain_mesh.size_meters / arrow_spacing)
	for j in count:
		for i in count:
			var x := -half + (i + 0.5) * arrow_spacing
			var z := -half + (j + 0.5) * arrow_spacing
			var found := terrain_mesh.locate(x, z)
			var f: int = found[0]
			if f < 0:
				continue
			var speed := planar_faces[f].length()
			var n := terrain_geometry.normals[f]
			points.append(_terrain_transform * (terrain_geometry.point(f, found[1]) + n * path_lift))
			directions.append(_terrain_transform.basis * terrain_field.vectors[f])
			normals.append(_terrain_transform.basis * n)
			lengths.append(arrow_spacing * (0.25 + 0.6 * minf(speed / max_slope, 1.0)))
			colors.append(Colormap.sequential(minf(speed / max_slope, 1.0)))
	(_display["terrain_arrows"] as MultiMeshInstance3D).multimesh = FieldDisplay.arrows(points, directions, normals, lengths, colors)


func _build_rock_arrows() -> void:
	var points := PackedVector3Array()
	var directions := PackedVector3Array()
	var normals := PackedVector3Array()
	var lengths := PackedFloat64Array()
	var colors := PackedColorArray()
	for entry in rock_entries:
		var stride := maxi(1, entry.halfedges.face_count() / 2500)
		for f in range(0, entry.halfedges.face_count(), stride):
			var n := entry.geometry.normals[f]
			var v := entry.field.vectors[f]
			points.append(entry.transform * (entry.geometry.centroids[f] + n * 0.02))
			directions.append(entry.transform.basis * v)
			normals.append(entry.transform.basis * n)
			lengths.append(0.16)
			# |∇_S h| = sin of the slope angle: 0 on a flat top, 1 on a wall.
			colors.append(Colormap.sequential(clampf(v.length(), 0.0, 1.0)))
	(_display["rock_arrows"] as MultiMeshInstance3D).multimesh = FieldDisplay.arrows(points, directions, normals, lengths, colors)


func _build_census() -> void:
	var lines: Array = []
	var normals: Array = []
	var colors := PackedColorArray()
	for line in seed_lines:
		var points := PackedVector3Array()
		var up := PackedVector3Array()
		for k in line.points.size():
			points.append(_terrain_transform * line.points[k])
			up.append(_terrain_transform.basis * line.normals[k])
		lines.append(points)
		normals.append(up)
		colors.append(_sink_color(line.end_vertex) if line.reason == StreamlineTracer.Reason.SINK else Color(0.55, 0.55, 0.55))
	(_display["seed_lines"] as MeshInstance3D).mesh = FieldDisplay.polylines(lines, normals, colors, path_lift)
	var points := PackedVector3Array()
	var sizes := PackedFloat64Array()
	var marker_colors := PackedColorArray()
	for v in sink_counts:
		points.append(_terrain_transform * (terrain_mesh.halfedges.positions[v] + Vector3(0.0, 0.3, 0.0)))
		sizes.append(0.3 + 0.25 * sqrt(float(sink_counts[v])))
		marker_colors.append(_sink_color(v))
	(_display["sinks"] as MultiMeshInstance3D).multimesh = FieldDisplay.markers(points, sizes, marker_colors)


## A color per sink: the golden-ratio hue sequence on the vertex index.
static func _sink_color(v: int) -> Color:
	return Color.from_hsv(fmod(v * 0.618034, 1.0), 0.75, 0.95)


func _build_wind() -> void:
	if design == null:
		return
	var m := design_mesh.halfedges
	var largest := 0.0
	for y in design.field.vectors:
		largest = maxf(largest, y.length())
	var scale := 0.85 * design_mesh.spacing / maxf(largest, 1e-9)
	var points := PackedVector3Array()
	var directions := PackedVector3Array()
	var normals := PackedVector3Array()
	var lengths := PackedFloat64Array()
	var colors := PackedColorArray()
	for v in m.vertex_count():
		var y := design.field.vectors[v]
		var n := design_geometry.vertex_normals[v]
		points.append(_terrain_transform * (m.positions[v] + n * 0.4))
		directions.append(_terrain_transform.basis * y)
		normals.append(_terrain_transform.basis * n)
		lengths.append(scale * y.length())
		colors.append(Colormap.sequential(y.length() / maxf(largest, 1e-9)))
	(_display["wind"] as MultiMeshInstance3D).multimesh = FieldDisplay.arrows(points, directions, normals, lengths, colors)
	var marks := PackedVector3Array()
	var sizes := PackedFloat64Array()
	var mark_colors := PackedColorArray()
	for v in design.constrained:
		marks.append(_terrain_transform * (m.positions[v] + Vector3(0.0, 0.4, 0.0)))
		sizes.append(0.5)
		mark_colors.append(Color(1.0, 1.0, 1.0))
	(_display["wind_marks"] as MultiMeshInstance3D).multimesh = FieldDisplay.markers(marks, sizes, mark_colors)
	for key in ["exact", "coexact"]:
		var part := hodge.exact if key == "exact" else hodge.coexact
		var color := Color(0.3, 0.55, 1.0) if key == "exact" else Color(1.0, 0.55, 0.15)
		points = PackedVector3Array()
		directions = PackedVector3Array()
		normals = PackedVector3Array()
		lengths = PackedFloat64Array()
		colors = PackedColorArray()
		for f in range(0, m.face_count(), 2):
			var n := design_geometry.normals[f]
			points.append(_terrain_transform * (design_geometry.centroids[f] + n * (0.4 if key == "exact" else 0.5)))
			directions.append(_terrain_transform.basis * part[f])
			normals.append(_terrain_transform.basis * n)
			lengths.append(scale * part[f].length())
			colors.append(color)
		(_display[key] as MultiMeshInstance3D).multimesh = FieldDisplay.arrows(points, directions, normals, lengths, colors)


func _show_view() -> void:
	if _display.is_empty():
		return
	var shown := {
		"paths": view in [View.PATHS, View.ARROWS, View.SEEDS],
		"terrain_arrows": view == View.ARROWS,
		"rock_arrows": view == View.ARROWS,
		"seed_lines": view == View.SEEDS,
		"sinks": view == View.SEEDS,
		"wind": view == View.WIND,
		"wind_marks": view in [View.WIND, View.HODGE],
		"exact": view == View.HODGE,
		"coexact": view == View.HODGE,
	}
	for key in shown:
		(_display[key] as GeometryInstance3D).visible = shown[key]


## The internal display node of a key ("paths", "terrain_arrows", ...), for
## tests and tools.
func display_node(key: String) -> GeometryInstance3D:
	return _display.get(key)


# --- HUD ---

func describe() -> String:
	var lines := PackedStringArray()
	lines.append("water (Lesson 24): %s  [Space] next view  [Shift+Space] water at the crosshair" % VIEW_NAMES[view])
	if not computed:
		lines.append("  computing on a worker thread ..." if busy else "  waiting for the rock meshes")
		return "\n".join(lines)
	var n := terrain_mesh.vertices_per_side
	lines.append("terrain %d × %d (%s m): −∇h of the mesh against Lesson 01: mean %.4f, max %.4f; angle mean %.2f°, max %.1f°" % [n, n, str(snappedf(terrain_mesh.spacing, 0.01)), gradient_error[0], gradient_error[1], gradient_error[2], gradient_error[3]])
	var c := terrain_census
	lines.append("  height: %d minima, %d maxima, %d saddles inside (Σ index %d), %d boundary vertices" % [c.minima.size(), c.maxima.size(), c.saddles.size(), c.index_sum, c.boundary_vertices])
	var biggest := -1
	for v in sink_counts:
		if biggest < 0 or sink_counts[v] > sink_counts[biggest]:
			biggest = v
	var total := seed_lines.size()
	var text := "  %d seeds (every %.0f m): %d in %d sinks, %d off the map" % [total, seed_spacing, reason_counts[StreamlineTracer.Reason.SINK], sink_counts.size(), reason_counts[StreamlineTracer.Reason.BOUNDARY]]
	if biggest >= 0:
		var p := _terrain_transform * terrain_mesh.halfedges.positions[biggest]
		text += "; most: %d at (%.0f, %.0f)" % [sink_counts[biggest], p.x, p.z]
	lines.append(text)
	for entry in rock_entries:
		var r := entry.census
		lines.append("%s: %d minima, %d maxima, %d saddles; Σ index %d (χ %d%s)" % [entry.label, r.minima.size(), r.maxima.size(), r.saddles.size(), r.index_sum, entry.halfedges.euler_characteristic(), ", %d boundary vertices" % r.boundary_vertices if r.boundary_vertices > 0 else ""])
	var springs_text := PackedStringArray()
	for path in water_paths:
		springs_text.append("%.0f m" % path.length)
	lines.append("water paths: %d (%s)" % [water_paths.size(), ", ".join(springs_text)])
	if not water_paths.is_empty():
		lines.append("  last: " + water_paths[water_paths.size() - 1].describe())
	if hodge != null:
		var s := hodge.shares()
		lines.append("wind: %d arrows, %d vertices fixed; Hodge: exact %.1f %%, co-exact %.1f %%, remainder %.2f %%; overlap %s" % [design.disk_sizes.size(), design.constrained.size(), 100.0 * s.x, 100.0 * s.y, 100.0 * s.z, CurvatureMap._scientific(hodge.largest_overlap())])
	var source := "baked texture" if baked_flow_map != null else "generated"
	lines.append("flow map %d² RGBA8 (%s); computed in %d ms on a worker thread" % [flow_map.get_width() if flow_map != null else 0, source, roundi(compute_milliseconds)])
	return "\n".join(lines)
