extends SceneTree
## Measures the cost of the skies and the fog of the Lesson 19 scene.
## Called by tools/sky_perf.sh; runs in a window (the GPU must draw).
##
## Arguments after "--":  [frames per measurement] [rounds] [width] [output dir]
##
## The method is the one of tools/godot/light_perf.gd (Lesson 18, README
## section 3.8): the scene's scripts and physics are stopped once it is
## built, and fixed camera views are drawn into an offscreen SubViewport of
## `width` x (width * 9 / 16) pixels, where the GPU is the slower of CPU
## and GPU; with vsync off the frame time then measures the GPU's work.
## Read that file's questions first.
##
## For each view and each configuration the script applies the
## configuration, waits WARMUP frames, then records `frames` frame times.
## The rounds repeat all measurements in turn. It prints the 5th
## percentile, median and 95th percentile of the frame time over all
## rounds.
##
## Q: What does "moving" change?
## A: With the scene stopped, the DayCycle stops too, and the sky's
##    uniforms stop changing. Godot then stops re-rendering the sky into
##    its radiance cubemap (the source of the ambient light), and only the
##    background pixels cost anything. The running game behaves the same
##    way while its clock is stopped (time scale 0): DayCycle writes a
##    uniform only when its value changes. In a "moving" configuration
##    this script advances the clock by 2 game minutes every frame, so
##    that the cubemap is re-rendered as it is in the running game while
##    its clock runs.

const SCENE := "res://scenes/lessons/19_sky_and_time_of_day.tscn"
const WARMUP := 60
## Each view: [name, eye (x, z), eye height above ground, look direction].
const VIEWS := [
	["sky", Vector2(20.0, 46.0), 5.0, Vector3(-1.0, 0.35, 0.0)],
	["hollow", Vector2(13.0, 48.5), 1.6, Vector3(-8.5, -2.7, -6.0)],
	["start", Vector2.INF, 0.0, Vector3.ZERO],
]
## Each configuration: [name, sky index (the root's sky_materials order),
## view samples, light samples, half resolution, fog mode, moving]. Fog
## modes: "scene" (exponential and
## height fog, volumetric fog with the FogVolume), "none" (all fog off),
## "depth" (exponential and height fog, no volumetric fog), "global"
## (scene plus a global volumetric density of 0.02 per meter).
const CONFIGS := [
	["procedural sky", 2, 16, 8, true, "scene", false],
	["physical sky", 1, 16, 8, true, "scene", false],
	["atmosphere 16/8", 0, 16, 8, true, "scene", false],
	["atmosphere 16/8 full res", 0, 16, 8, false, "scene", false],
	["atmosphere 8/4", 0, 8, 4, true, "scene", false],
	["atmosphere 32/16", 0, 32, 16, true, "scene", false],
	["atmosphere 16/8, moving", 0, 16, 8, true, "scene", true],
	["physical sky, moving", 1, 16, 8, true, "scene", true],
	["fog: none", 0, 16, 8, true, "none", false],
	["fog: depth + height", 0, 16, 8, true, "depth", false],
	["fog: + volume (scene)", 0, 16, 8, true, "scene", false],
	["fog: + global volumetric", 0, 16, 8, true, "global", false],
]

var _scene: Node
var _day: DayCycle
var _environment: Environment
var _viewport: SubViewport
var _camera: Camera3D
var _player_camera: Camera3D
var _frames := 300
var _rounds := 3
var _width := 3840
var _out_dir := ""
## Each job: [view index, config index, round].
var _jobs: Array = []
var _job := -1
var _frame := 0
var _last_usec := 0
## "view/config" -> Array of frame times (ms), all rounds.
var _times := {}
var _start_hour := 0.0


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
	_day = _scene.get_node("DayCycle")
	_environment = (_scene.get_node("WorldEnvironment") as WorldEnvironment).environment
	_viewport = SubViewport.new()
	_viewport.size = Vector2i(_width, _width * 9 / 16)
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_viewport)
	_camera = Camera3D.new()
	_camera.fov = 65.0
	_viewport.add_child(_camera)
	var view := TextureRect.new()
	view.texture = _viewport.get_texture()
	view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	view.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(view)
	for r in _rounds:
		for v in VIEWS.size():
			for c in CONFIGS.size():
				_jobs.append([v, c, r])
	print("driver %s, %s; %d frames x %d rounds per measurement; offscreen %dx%d" % [RenderingServer.get_current_rendering_driver_name(), RenderingServer.get_video_adapter_name(), _frames, _rounds, _viewport.size.x, _viewport.size.y])


func _process(_delta: float) -> bool:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var now := Time.get_ticks_usec()
	if _job < 0:
		_frame += 1
		if _frame == 30:
			_player_camera = _scene.get_node("Player/CameraPivot/SpringArm3D/Camera3D")
			_start_hour = _day.hour
			print("DayCycle.update(): %d us (one transmittance of %d steps; the body below the horizon returns before the loop)" % [_day.update_microseconds, _day.transmittance_steps])
			_freeze_scene()
			root.disable_3d = true
			_next_job()
		_last_usec = now
		return false
	var config: Array = CONFIGS[_jobs[_job][1]]
	if config[6]:
		_day.set_hour(_day.hour + 2.0 / 60.0)
	_frame += 1
	if _frame > WARMUP:
		(_times[_key(_jobs[_job])] as Array).append((now - _last_usec) / 1000.0)
	_last_usec = now
	if _frame == WARMUP + _frames:
		if _out_dir != "" and _jobs[_job][2] == _rounds - 1:
			_viewport.get_texture().get_image().save_png("%s/%s_%d.png" % [_out_dir, VIEWS[_jobs[_job][0]][0], _jobs[_job][1]])
		if _job + 1 == _jobs.size():
			_report()
			quit(0)
			return true
		_next_job()
	return false


## The same freeze as tools/godot/light_perf.gd (collision objects stay in
## the physics space; nothing here casts rays, but the scene is left as
## Lesson 18's harness leaves it).
func _freeze_scene() -> void:
	for node in _scene.find_children("*", "CollisionObject3D", true, false):
		(node as CollisionObject3D).disable_mode = CollisionObject3D.DISABLE_MODE_KEEP_ACTIVE
	_scene.process_mode = Node.PROCESS_MODE_DISABLED


func _key(job: Array) -> String:
	return "%s/%d" % [VIEWS[job[0]][0], job[1]]


func _next_job() -> void:
	_job += 1
	_frame = 0
	var job: Array = _jobs[_job]
	if not _times.has(_key(job)):
		_times[_key(job)] = []
	_apply(CONFIGS[job[1]])
	_place_camera(VIEWS[job[0]])


func _apply(config: Array) -> void:
	_day.set_hour(_start_hour)
	var materials: Array = _scene.sky_materials
	_environment.sky.sky_material = materials[config[1]]
	var sky := materials[0] as ShaderMaterial
	sky.set_shader_parameter("view_samples", config[2])
	sky.set_shader_parameter("light_samples", config[3])
	sky.set_shader_parameter("use_half_res", config[4])
	var fog: String = config[5]
	_environment.fog_enabled = fog != "none"
	_environment.volumetric_fog_enabled = fog == "scene" or fog == "global"
	_environment.volumetric_fog_density = 0.02 if fog == "global" else 0.0


func _place_camera(view: Array) -> void:
	if view[1] == Vector2.INF:
		_camera.global_transform = _player_camera.global_transform
		return
	var terrain: Terrain = _scene.get_node("Terrain")
	var xz: Vector2 = view[1]
	var eye := Vector3(xz.x, terrain.height_at(xz.x, xz.y) + view[2], xz.y)
	_camera.global_position = eye
	_camera.look_at(eye + (view[3] as Vector3).normalized(), Vector3.UP)


func _percentile(sorted: PackedFloat32Array, q: float) -> float:
	return sorted[clampi(int(round(q * (sorted.size() - 1))), 0, sorted.size() - 1)]


func _report() -> void:
	for v in VIEWS.size():
		print("")
		print("view %s (frame time in ms)" % VIEWS[v][0])
		print("%-3s %-26s %7s %7s %7s %8s" % ["#", "configuration", "p05", "median", "p95", "delta"])
		var base := 0.0
		for c in CONFIGS.size():
			var sorted := PackedFloat32Array(_times["%s/%d" % [VIEWS[v][0], c]])
			sorted.sort()
			var median := _percentile(sorted, 0.5)
			if c == 0:
				base = median
			print("%-3d %-26s %7.2f %7.2f %7.2f %+8.2f" % [c, CONFIGS[c][0], _percentile(sorted, 0.05), median, _percentile(sorted, 0.95), median - base])
