extends SceneTree
## Measures the frame time of the Lesson 10 scene with the raymarched
## formations hidden and with several step budgets. Called by
## tools/raymarch_perf.sh; runs in a window (the GPU must draw).
##
## Arguments after "--":  [frames per measurement] [rounds] [width]
##
## For each of two fixed camera views and each setting (formations hidden,
## max_steps 16, 32, 64, 96, 192) the script waits WARMUP frames, then
## records the duration of `frames` frames. The rounds repeat all
## measurements in turn, so that a slow moment of the machine spreads over
## all settings instead of falling on one. At the end it prints, per view
## and setting, the 5th percentile, median and 95th percentile of the
## frame time over all rounds, and the median minus the median of "hidden".
##
## Q: Why frame time and not GPU time?
## A: viewport_get_measured_render_time_gpu() returns 0 on Godot 4.6.2's
##    Metal backend (the script prints the value). With vsync off, a frame
##    takes as long as the slower of CPU and GPU.
##
## Q: Then how does the frame time show the march's cost?
## A: By making the GPU the slower of the two, as tools/godot/light_perf.gd
##    does for Lesson 18.
##    1. The scene's scripts and physics are stopped once the scene is
##       built: the CPU's share is then small and the same in every
##       measurement.
##    2. The views are drawn into an offscreen SubViewport of `width` x
##       (width * 9 / 16) pixels (default 3840 x 2160); the window itself
##       draws no 3D, only that image scaled down.
##    Drawn in the 1280 x 720 window instead, the frame time of a light
##    scene does not follow the GPU's work. Measured in Lesson 10 with the
##    display on: an empty scene with one camera had a median frame time
##    of about 1.8 ms, but at least 5 % of its frames took about 12.5 ms
##    or more, which raised the mean to about 4.2 ms. With the display
##    asleep the same scene had a median of about 0.45 ms and a 95th
##    percentile of about 0.8 ms: the long frames are waits to present
##    the window, not work.
##    Differences of 1 ms between settings drown in those waits. At
##    3840 x 2160 every setting with the formations shown keeps its 5th
##    and 95th percentiles within about 0.5 ms of the median (README O5).
##    The "hidden" setting is light enough that, with the display on, the
##    waits still raise its median, by up to 2 ms; "added" then reads low
##    by as much (README O5).
##    The median and the percentiles, not the mean, are printed because a
##    few long frames move the mean but not the median.
##
## Q: Why does the script raise epsilon_pixels?
## A: The hit tolerance is counted in pixels. 2160 rows are three times the
##    720 rows of the game window, so one pixel subtends a third of the
##    angle, and with 0.5 pixels each ray would march to a tolerance three
##    times finer than in the game. epsilon_pixels = 0.5 * height / 720
##    keeps the tolerance per meter of distance of a 1280 x 720 window with
##    the same 75-degree camera (the setting of README O6): every ray takes
##    the steps it would take there, and the image holds (width / 1280)^2
##    times as many rays.

const SCENE := "res://scenes/lessons/10_raymarching.tscn"
const WARMUP := 60
const BUDGETS: PackedInt32Array = [16, 32, 64, 96, 192]
## The game window's height and the scene's default epsilon_pixels.
const GAME_ROWS := 720.0
const GAME_EPSILON := 0.5
## Two camera placements: [name, position, target]. The camera keeps the
## default vertical field of view of Camera3D, 75 degrees.
const VIEWS := [
	["overview", Vector3(0, 16, 45), Vector3(0, 4, -10)],
	["close", Vector3(-7, 2.5, 35), Vector3(-9, 1.5, 31)],
]
## The setting code for "formations hidden"; every other setting is a budget.
const HIDDEN := 0

var _scene: Node
var _viewport: SubViewport
var _camera: Camera3D
var _frames := 240
var _rounds := 3
var _width := 3840
## Each job: [view index, setting]; setting is a budget or HIDDEN.
var _jobs: Array = []
var _job := -1
var _frame := 0
var _last_usec := 0
## "view/setting" -> Array of frame times (ms), all rounds.
var _times := {}


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_frames = int(args[0])
	if args.size() > 1:
		_rounds = int(args[1])
	if args.size() > 2:
		_width = int(args[2])
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	_scene = (load(SCENE) as PackedScene).instantiate()
	root.add_child(_scene)
	_scene.get_node("HUD").visible = false
	_viewport = SubViewport.new()
	_viewport.size = Vector2i(_width, _width * 9 / 16)
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_viewport)
	RenderingServer.viewport_set_measure_render_time(_viewport.get_viewport_rid(), true)
	_camera = Camera3D.new()
	_viewport.add_child(_camera)
	# The window shows the offscreen image, scaled to fit.
	var view := TextureRect.new()
	view.texture = _viewport.get_texture()
	view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	view.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(view)
	for r in _rounds:
		for v in VIEWS.size():
			_jobs.append([v, HIDDEN])
			for budget in BUDGETS:
				_jobs.append([v, budget])
	print("driver %s, %s; %d frames x %d rounds per measurement; offscreen %dx%d; epsilon_pixels %.2f" % [
		RenderingServer.get_current_rendering_driver_name(),
		RenderingServer.get_video_adapter_name(),
		_frames, _rounds, _viewport.size.x, _viewport.size.y, _epsilon()])


func _process(_delta: float) -> bool:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var now := Time.get_ticks_usec()
	# Q: Why wait 30 frames before the first job?
	# A: The scene places its formations and builds its rocks in its first
	#    frames; the scene is stopped after that.
	if _job < 0:
		_frame += 1
		if _frame == 30:
			_scene.process_mode = Node.PROCESS_MODE_DISABLED
			root.disable_3d = true
			for volume in _volumes():
				volume.epsilon_pixels = _epsilon()
			_next_job()
		_last_usec = now
		return false
	_frame += 1
	if _frame > WARMUP:
		(_times[_key(_jobs[_job])] as Array).append((now - _last_usec) / 1000.0)
	_last_usec = now
	if _frame == WARMUP + _frames:
		if _job + 1 == _jobs.size():
			_report()
			quit(0)
			return true
		_next_job()
	return false


func _epsilon() -> float:
	return GAME_EPSILON * _viewport.size.y / GAME_ROWS


func _volumes() -> Array[Node]:
	return _scene.get_node("Formations").get_children()


func _key(job: Array) -> String:
	return "%s/%d" % [VIEWS[job[0]][0], job[1]]


func _next_job() -> void:
	_job += 1
	_frame = 0
	var job: Array = _jobs[_job]
	if not _times.has(_key(job)):
		_times[_key(job)] = []
	var view: Array = VIEWS[job[0]]
	_camera.make_current()
	_camera.look_at_from_position(view[1], view[2])
	var formations: Node3D = _scene.get_node("Formations")
	formations.visible = job[1] != HIDDEN
	if job[1] != HIDDEN:
		for volume in _volumes():
			volume.max_steps = job[1]


func _percentile(sorted: PackedFloat32Array, q: float) -> float:
	return sorted[mini(int(q * sorted.size()), sorted.size() - 1)]


func _sorted(key: String) -> PackedFloat32Array:
	var times := PackedFloat32Array(_times[key])
	times.sort()
	return times


func _report() -> void:
	print("GPU time reported by the renderer: %.3f ms" % RenderingServer.viewport_get_measured_render_time_gpu(_viewport.get_viewport_rid()))
	print("frame time in ms over all rounds; added = median - median of hidden")
	print("%-10s %6s %8s %8s %8s %8s" % ["view", "steps", "p05", "median", "p95", "added"])
	for v in VIEWS.size():
		var hidden_median := _percentile(_sorted("%s/%d" % [VIEWS[v][0], HIDDEN]), 0.5)
		var settings: Array = [HIDDEN]
		settings.append_array(Array(BUDGETS))
		for setting in settings:
			var times := _sorted("%s/%d" % [VIEWS[v][0], setting])
			var median := _percentile(times, 0.5)
			print("%-10s %6s %8.3f %8.3f %8.3f %8.3f" % [
				VIEWS[v][0], "hidden" if setting == HIDDEN else str(setting),
				_percentile(times, 0.05), median, _percentile(times, 0.95), median - hidden_median])
