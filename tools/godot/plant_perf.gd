extends SceneTree
## Measures the frame time of the Lesson 26 plants against the number of
## instances drawn. Called by tools/plant_perf.sh; runs in a window (the
## GPU must draw).
##
## Arguments after "--":  [frames per measurement] [rounds] [width] [output dir]
##
## The method is Lesson 18's (tools/godot/light_perf.gd, whose comments
## explain it): the scene's scripts and physics are stopped once the
## plants are placed, the views are drawn into an offscreen SubViewport of
## width × (width · 9 / 16) pixels, vsync is off, and the frame time is
## recorded after WARMUP frames. Rounds repeat all measurements in turn.
##
## The conditions, in each view:
##   none        no plants (the Lesson 25 scene's cost)
##   all 25 %    every MultiMesh draws the first quarter of its instances
##   all 50 %    half
##   all         every instance (the scene as it starts)
##   grass, scrub, trees   one layer alone
##   no culling  every instance at the near level of detail, at any
##               distance (Insert)
##
## Q: How is a fraction of the instances drawn without placing new plants?
## A: MultiMesh.visible_instance_count: the renderer draws the first n
##    instances of the buffer and ignores the rest (−1: all). The positions,
##    the meshes and the chunks stay the same; only the count changes.
##
## Printed per view and condition: median, 5th and 95th percentile of the
## frame time; draw calls and primitives (triangles) of the main pass, as
## the renderer reports them for the offscreen viewport (render info of the
## visible objects; the shadow pass is reported separately).

const SCENE := "res://scenes/lessons/26_plants_from_rules.tscn"
const WARMUP := 90
## Each view: [name, eye, target]. INF: the player's start camera.
const VIEWS := [
	["start", Vector3.INF, Vector3.INF],
	["valley", Vector3(45.0, 22.0, -58.0), Vector3(5.0, 0.0, -34.0)],
]
const CONDITIONS := ["none", "all 25 %", "all 50 %", "all", "grass", "scrub", "trees", "no culling"]

var _scene: Node
var _plants: PlantField
var _viewport: SubViewport
var _camera: Camera3D
var _frames := 200
var _rounds := 3
var _width := 3840
var _out_dir := ""
var _jobs: Array = []
var _job := -1
var _frame := 0
var _last_usec := 0
var _times := {}
var _info := {}
var _start_transform := Transform3D.IDENTITY


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_frames = int(args[0])
	if args.size() > 1:
		_rounds = int(args[1])
	if args.size() > 2:
		_width = int(args[2])
	if args.size() > 3:
		_out_dir = args[3]
		DirAccess.make_dir_recursive_absolute(_out_dir)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	_scene = (load(SCENE) as PackedScene).instantiate()
	root.add_child(_scene)
	_scene.get_node("HUD").visible = false
	_plants = _scene.get_node("Plants")
	for r in _rounds:
		for v in VIEWS.size():
			for c in CONDITIONS.size():
				_jobs.append([v, c, r])


func _process(_delta: float) -> bool:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var now := Time.get_ticks_usec()
	if _job < 0:
		# Wait for the stream and the plants (about 10 s), then build the
		# offscreen view and stop the scene.
		if not _plants.is_ready():
			return false
		_frame += 1
		if _frame == 10:
			_start_transform = (_scene.get_node("Player/CameraPivot/SpringArm3D/Camera3D") as Camera3D).global_transform
			_setup_viewport()
			_freeze_scene()
			root.disable_3d = true
			print("driver %s, %s; %d frames x %d rounds per measurement; offscreen %dx%d; %d instances" % [RenderingServer.get_current_rendering_driver_name(), RenderingServer.get_video_adapter_name(), _frames, _rounds, _viewport.size.x, _viewport.size.y, _plants.total_instances()])
			_next_job()
		_last_usec = now
		return false
	_frame += 1
	if _frame > WARMUP:
		(_times[_key(_jobs[_job])] as Array).append((now - _last_usec) / 1000.0)
	_last_usec = now
	if _frame == WARMUP + _frames:
		_finish_job()
		if _job + 1 == _jobs.size():
			_report()
			quit(0)
			return true
		_next_job()
	return false


func _setup_viewport() -> void:
	_viewport = SubViewport.new()
	_viewport.size = Vector2i(_width, _width * 9 / 16)
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_viewport)
	_camera = Camera3D.new()
	_camera.fov = 65.0
	_camera.far = 400.0
	_viewport.add_child(_camera)
	var view := TextureRect.new()
	view.texture = _viewport.get_texture()
	view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	view.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(view)


func _freeze_scene() -> void:
	_scene.process_mode = Node.PROCESS_MODE_DISABLED


func _key(job: Array) -> String:
	return "%s/%s" % [VIEWS[job[0]][0], CONDITIONS[job[1]]]


func _next_job() -> void:
	_job += 1
	_frame = 0
	var job: Array = _jobs[_job]
	if not _times.has(_key(job)):
		_times[_key(job)] = []
	var view: Array = VIEWS[job[0]]
	if view[1] == Vector3.INF:
		_camera.global_transform = _start_transform
	else:
		_camera.global_transform = Transform3D(Basis(), view[1]).looking_at(view[2])
	_apply_condition(CONDITIONS[job[1]])


func _apply_condition(condition: String) -> void:
	var fraction := 1.0
	if condition == "all 25 %":
		fraction = 0.25
	elif condition == "all 50 %":
		fraction = 0.5
	if _plants.culling != (condition != "no culling"):
		_plants.toggle_culling()
	var layer_mode := 0
	match condition:
		"none":
			layer_mode = _plants.layers.size() + 1
		"grass":
			layer_mode = 1
		"scrub":
			layer_mode = 2
		"trees":
			layer_mode = 3
	_plants.layer_mode = layer_mode
	_plants._apply_layers()
	for result in _plants.results:
		for mmi in result.instances:
			var mm := mmi.multimesh
			mm.visible_instance_count = -1 if fraction >= 1.0 else int(mm.instance_count * fraction)


func _finish_job() -> void:
	var key := _key(_jobs[_job])
	var rid := _viewport.get_viewport_rid()
	_info[key] = [
		RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
		RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME),
		RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME),
	]
	if not _out_dir.is_empty() and _jobs[_job][2] == _rounds - 1:
		var name := key.replace("/", "_").replace(" ", "_").replace("%", "pct")
		_viewport.get_texture().get_image().save_png(_out_dir.path_join(name + ".png"))


func _report() -> void:
	print("# view/condition: frame ms (p5 median p95); main pass draws, triangles; shadow triangles")
	for v in VIEWS.size():
		for c in CONDITIONS.size():
			var key := "%s/%s" % [VIEWS[v][0], CONDITIONS[c]]
			var t: Array = _times[key]
			t.sort()
			var n := t.size()
			var info: Array = _info[key]
			print("%-20s %6.2f %6.2f %6.2f   draws %5d  tris %9d  shadow tris %9d" % [key, t[n * 5 / 100], t[n / 2], t[n * 95 / 100], info[0], info[1], info[2]])
