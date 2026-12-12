class_name WeatheredRock
extends Node3D
## Lesson 23: a copy of a rock mesh, rounded by a few steps of implicit
## mean curvature flow, with collision from the flowed triangles.
##
## How the files relate:
##   source             a node that shows its mesh in an internal
##                      MeshInstance3D (Rocks/Boulders, a CurvatureMesher);
##                      its mesh is read, never changed
##   inspector          the Lesson 21 HalfedgeInspector: mesh_for() hands
##                      out the cached HalfedgeMesh of the source
##   MeanCurvatureFlow  the flow; its steps run on a WorkerThreadPool task
##   this node          internal MeshInstance3D (the flowed triangles, the
##                      source's CUSTOM0 colors) and internal StaticBody3D
##                      (a trimesh of the flowed triangles); queues steps,
##                      starts one task at a time, applies the result on the
##                      main thread
##   lesson root        src/lessons/laplacian_and_flow.gd: Return steps,
##                      Shift+Return takes an explicit step, Backspace
##                      resets; writes describe() into HUD/FlowLabel
##   tools/godot/capture.gd   the windowed render check waits for
##                      is_ready() (group computes_after_start)
##
## The node uses the source mesh's own coordinates: place it like the
## source's parent (Rocks), and the copy stands where the node stands.
##
## Not changed by the flow: Lesson 15's holds, which the climbing face
## finds in its SDF, and Lesson 09's curvature colors (CUSTOM0 is copied
## from the source vertex, so the colors stay those of the unflowed rock).

## Group of nodes that compute after the scene starts and report
## is_ready(); tools/godot/capture.gd waits for them.
const COMPUTES_AFTER_START := &"computes_after_start"

@export var source: Node3D
@export var inspector: HalfedgeInspector
## The material of the copy; empty: the source's `material`.
@export var material: Material
## Length h of one flow step, in m² (time in the flow has units of area).
@export_range(0.0, 0.1, 0.0001, "or_greater") var step_size: float = 0.01
## Implicit steps taken once the source mesh exists.
@export var start_steps: int = 5
@export var restore: MeanCurvatureFlow.Restore = MeanCurvatureFlow.Restore.VOLUME
## Return the lowest vertex to its first height after each step.
@export var keep_base := true
@export var boundary: CotanLaplacian.Boundary = CotanLaplacian.Boundary.NEUMANN
@export var area_rule: DiscreteCurvature.AreaRule = DiscreteCurvature.AreaRule.MIXED
## CG stops at ‖r‖ ≤ tolerance · ‖h L f‖.
@export var tolerance: float = 1e-8
@export var preconditioned := true
## Run the steps on a worker thread (true) or inside _process (false).
@export var threaded := true
## A step that moves a vertex farther than this many meters is undone.
@export var divergence_limit: float = 1.0
## Estimate λ_max of the first Laplacian (300 power iterations), for the
## explicit step bound shown on the HUD.
@export var estimate_bound := true
@export var build_collision := true

var flow: MeanCurvatureFlow
## A task is running.
var busy := false
## Steps waiting to run (MeanCurvatureFlow.Scheme values).
var queued := PackedInt32Array()
var reports: Array[MeanCurvatureFlow.StepReport] = []
var last_report: MeanCurvatureFlow.StepReport
## λ_max of −M⁻¹L for the source mesh, and 2 / λ_max; 0 until measured.
var largest_eigenvalue := 0.0
var explicit_bound := 0.0
var bound_milliseconds := 0.0
## Time on the main thread to build the ArrayMesh and the collision shape.
var mesh_milliseconds := 0.0
var collision_milliseconds := 0.0
var initial_area := 0.0
var area := 0.0
var undone_steps := 0

var _mesh_instance: MeshInstance3D
var _collision_shape: CollisionShape3D
var _source_mesh: Mesh
var _custom := PackedFloat32Array()
var _task := -1
var _reset_pending := false
var _result_report: MeanCurvatureFlow.StepReport
var _result_bound := PackedFloat64Array()


func _ready() -> void:
	# Q: Why join a group?
	# A: The start steps run on a worker thread for a few hundred frames
	#    after the scene starts. tools/render_check.sh takes its screenshot
	#    after 60 frames, but waits while a node of this group reports
	#    is_ready() false, so that the image shows the flowed copy.
	add_to_group(COMPUTES_AFTER_START)
	_mesh_instance = MeshInstance3D.new()
	add_child(_mesh_instance, false, Node.INTERNAL_MODE_FRONT)
	var body := StaticBody3D.new()
	_collision_shape = CollisionShape3D.new()
	body.add_child(_collision_shape)
	add_child(body, false, Node.INTERNAL_MODE_FRONT)


## Q: Why wait for the task when the node leaves the tree?
## A: The task holds the flow and runs GDScript of this object. Freeing
##    the object while another thread runs its code would crash; waiting
##    lets the step finish first.
func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		busy = false


## Queues one step.
func step(scheme: MeanCurvatureFlow.Scheme = MeanCurvatureFlow.Scheme.IMPLICIT) -> void:
	queued.append(scheme)


## Back to the source positions (after the running step, if any).
func reset() -> void:
	queued.clear()
	_reset_pending = true


## No step running or waiting.
func is_idle() -> bool:
	return not busy and queued.is_empty() and not _reset_pending and flow != null


## For the group computes_after_start: the flow exists and no step runs or
## waits, so the start steps have ended.
func is_ready() -> bool:
	return is_idle()


func _process(_delta: float) -> void:
	if busy:
		if not WorkerThreadPool.is_task_completed(_task):
			return
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		busy = false
		_finish_step()
	var instance := HalfedgeInspector.mesh_instance_of(source) if source != null else null
	if instance == null:
		return
	if instance.mesh != _source_mesh:
		_start(instance)
	if _reset_pending:
		_reset_pending = false
		flow.reset()
		reports.clear()
		last_report = null
		undone_steps = 0
		_apply()
	# Q: Why check busy again here?
	# A: _start() may have just started the λ_max task. A second task on
	#    the same flow would read positions while the step writes them;
	#    the queued step waits for a later frame instead.
	if not queued.is_empty() and not busy:
		var scheme := queued[0]
		queued.remove_at(0)
		_run(scheme)


## A new source mesh: a new flow, its first Laplacian's λ_max, and the
## start steps.
func _start(instance: MeshInstance3D) -> void:
	_source_mesh = instance.mesh
	var halfedges := inspector.mesh_for(source) if inspector != null else HalfedgeMesh.from_mesh(_source_mesh, 0, 0.0)
	flow = MeanCurvatureFlow.new(halfedges)
	reports.clear()
	last_report = null
	undone_steps = 0
	_reset_pending = false
	# The colors: the source's CUSTOM0, one (H, K, k1, k2) per mesh vertex.
	var arrays := _source_mesh.surface_get_arrays(0)
	_custom = arrays[Mesh.ARRAY_CUSTOM0] if arrays[Mesh.ARRAY_CUSTOM0] is PackedFloat32Array else PackedFloat32Array()
	if material == null and "material" in source:
		material = source.get("material")
	initial_area = flow.surface_area()
	_apply()
	queued.clear()
	for k in start_steps:
		queued.append(MeanCurvatureFlow.Scheme.IMPLICIT)
	if estimate_bound:
		_run(-1)


## Runs one step (scheme -1: the λ_max estimate) on a worker thread, or
## here when threaded is off.
##
## Q: Why copy the settings into the flow here, and not in their setters?
## A: A setter can run while a task is using the flow. Here no task runs,
##    so the next step sees the values set in the inspector (or the Remote
##    tree) since the last one.
func _run(scheme: int) -> void:
	flow.area_rule = area_rule
	flow.boundary = boundary
	flow.restore = restore
	flow.keep_base = keep_base
	flow.tolerance = tolerance
	flow.preconditioned = preconditioned
	flow.divergence_limit = divergence_limit
	if threaded:
		busy = true
		_task = WorkerThreadPool.add_task(_work.bind(scheme, step_size), false, "mean curvature flow step")
	else:
		_work(scheme, step_size)
		_finish_step()


## Q: What may this function touch?
## A: It runs on a worker thread. It reads and writes the flow, which the
##    main thread leaves alone while busy is true, and the two _result
##    variables, which the main thread reads only after the task has ended.
##    Nothing in the scene tree: nodes, meshes and the physics server are
##    updated in _finish_step() on the main thread.
func _work(scheme: int, h: float) -> void:
	if scheme < 0:
		var started := Time.get_ticks_usec()
		var eigenvalue := CotanLaplacian.from_mesh(flow.mesh, area_rule).largest_eigenvalue(300)
		_result_bound = PackedFloat64Array([eigenvalue, (Time.get_ticks_usec() - started) / 1000.0])
		return
	_result_report = flow.step(h, scheme as MeanCurvatureFlow.Scheme)


## Takes over what _work() left, on the main thread.
func _finish_step() -> void:
	if _result_bound.size() == 2:
		largest_eigenvalue = _result_bound[0]
		explicit_bound = 2.0 / largest_eigenvalue if largest_eigenvalue > 0.0 else 0.0
		bound_milliseconds = _result_bound[1]
		_result_bound = PackedFloat64Array()
	if _result_report != null:
		var report := _result_report
		_result_report = null
		reports.append(report)
		last_report = report
		if report.finite:
			_apply()
		else:
			undone_steps += 1


## Builds the ArrayMesh and the trimesh collision from the flow's
## positions.
func _apply() -> void:
	var started := Time.get_ticks_usec()
	var m := flow.mesh
	var count := m.vertex_count()
	var indices := PackedInt32Array()
	indices.resize(3 * m.face_count())
	for f in m.face_count():
		var h := m.face_halfedge[f]
		indices[3 * f] = m.origin[h]
		indices[3 * f + 1] = m.origin[h + 1]
		indices[3 * f + 2] = m.origin[h + 2]
	# Q: Why look up the source vertex for the colors?
	# A: The halfedge mesh may hold more vertices than the ArrayMesh: the
	#    split copies of Lesson 21 (33 on the pile) come after the mesh's
	#    own vertices. input_vertex names the vertex each copy came from.
	var custom := PackedFloat32Array()
	custom.resize(4 * count)
	for v in count:
		var i := m.input_vertex[v]
		for c in 4:
			custom[4 * v + c] = _custom[4 * i + c] if 4 * i + c < _custom.size() else 0.0
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = flow.positions()
	arrays[Mesh.ARRAY_NORMAL] = flow.normals()
	arrays[Mesh.ARRAY_CUSTOM0] = custom
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	_mesh_instance.mesh = mesh
	_mesh_instance.material_override = material
	area = flow.surface_area()
	mesh_milliseconds = (Time.get_ticks_usec() - started) / 1000.0
	var collision_started := Time.get_ticks_usec()
	# Q: Where does the player stand on the weathered rock?
	# A: On these triangles: the trimesh is rebuilt from the flowed
	#    positions after every step. Lesson 15's climbing reads holds from
	#    the climbing face's SDF instead, which no flow changes.
	_collision_shape.shape = mesh.create_trimesh_shape() if build_collision else null
	collision_milliseconds = (Time.get_ticks_usec() - collision_started) / 1000.0


## The internal MeshInstance3D (for tests and tools).
func mesh_instance() -> MeshInstance3D:
	return _mesh_instance


func collision_shape() -> Shape3D:
	return _collision_shape.shape if _collision_shape != null else null


# --- HUD ---

func describe() -> String:
	var lines := PackedStringArray()
	if flow == null:
		lines.append("flow: waiting for %s" % (source.name if source != null else "a source"))
		return "\n".join(lines)
	lines.append("flow on %s copy: %d steps, t = %s m²  (h = %s m²)" % [source.name, flow.steps, _number(flow.time), _number(step_size)])
	lines.append("  [Return] implicit step  [Shift+Return] explicit step  [Backspace] reset")
	var state := "running a step on a worker thread" if busy else ("%d step(s) queued" % queued.size() if not queued.is_empty() else "idle")
	lines.append("  %s; boundary %s; restore %s" % [state, CotanLaplacian.BOUNDARY_NAMES[boundary], MeanCurvatureFlow.RESTORE_NAMES[restore]])
	if explicit_bound > 0.0:
		lines.append("  explicit steps stable for h < 2/λmax = %s m² (λmax %s /m², %d ms)" % [CurvatureMap._scientific(explicit_bound), CurvatureMap._scientific(largest_eigenvalue), roundi(bound_milliseconds)])
	var r := last_report
	if r != null:
		var what := MeanCurvatureFlow.SCHEME_NAMES[r.scheme]
		if not r.finite:
			lines.append("last: %s, h = %s: moved a vertex %s m > %s m: undone" % [what, _number(r.h), _number(r.max_displacement), _number(divergence_limit)])
		else:
			lines.append("last: %s, %d ms (%d weights, %d solve)%s" % [what, roundi(r.total_milliseconds), roundi(r.weights_milliseconds + r.assemble_milliseconds), roundi(r.solve_milliseconds), " + %d ms mesh, %d ms collision" % [roundi(mesh_milliseconds), roundi(collision_milliseconds)]])
			if r.iterations.size() == 3:
				var worst := maxf(r.residuals[0], maxf(r.residuals[1], r.residuals[2]))
				lines.append("  CG x/y/z %d/%d/%d iterations%s, residual <= %s" % [r.iterations[0], r.iterations[1], r.iterations[2], " (Jacobi)" if preconditioned else "", CurvatureMap._scientific(worst)])
			lines.append("  moved max %s m, mean %s m; volume %s m³ (flowed %s, scale %s)" % [_number(r.max_displacement), _number(r.mean_displacement), _number(r.volume), _number(r.volume_flowed), String.num(r.scale, 4)])
	lines.append("  area %s -> %s m²" % [_number(initial_area), _number(area)])
	return "\n".join(lines)


## Three significant digits, as CurvatureMap prints them.
static func _number(x: float) -> String:
	return CurvatureMap._number(x)
