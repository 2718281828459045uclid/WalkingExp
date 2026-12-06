extends SceneTree
## Lesson 27 on the GPU: the shader's wind functions read back and compared
## with WindMath, and the frame time of the swaying plants. Called by
## tools/wind_gpu.sh; runs in a window (the GPU must draw).
##
## Arguments after "--":  [frames per measurement] [rounds] [width] [output dir]
##
## Part 1, readback (README O2). A 128 × 128 SubViewport draws a ColorRect
## whose canvas_item shader includes shaders/wind/wind_field.gdshaderinc
## and writes one quantity per pass for each pixel's ground point p: p
## itself, wind_gust(p), wind_mean_velocity(p), wind_design_velocity(p),
## wind_response(p, ω, ζ) for the grass and the trees, wind_amplification,
## wind_time.
##
## Q: How does a 32-bit float leave the GPU without rounding?
## A: floatBitsToUint() gives its 32 bits as an integer; the four bytes go
##    into the R, G, B and A channels of an 8-bit render target as
##    byte / 255, which the target stores without loss. render_mode
##    blend_disabled keeps the alpha byte from blending. The CPU reads the
##    image and reassembles the bytes with PackedByteArray.decode_float().
##    A known constant (1.2345678) checks the round trip first.
##
## The CPU evaluates WindMath at the p read back from the GPU, with the
## globals WindDriver sent (time_scale 0: they do not change while the
## passes run), and the differences are printed per quantity.
##
## Part 2, frame time (README O6), the method of tools/godot/plant_perf.gd:
## the scene stops once the plants exist, two views are drawn offscreen at
## width × width · 9/16, vsync off, WARMUP frames skipped. Conditions:
##   no plants        every layer hidden
##   Lesson 26        every plant drawn with Lesson 26's material
##                    (data/plants/plant_material.tres), no wind code
##   wind             the Lesson 27 material, strength windy
##   wind, calm       the Lesson 27 material at strength 0: the vertex
##                    shader skips the bend (|U| = 0)
## With an output directory it saves one image per view and condition in
## the last round, and the start view in the three wind views.

const SCENE := "res://scenes/lessons/27_wind.tscn"
const PLANT_26 := "res://data/plants/plant_material.tres"
const WARMUP := 90
const SIZE := 128
const VIEWS := [
	["start", Vector3.INF, Vector3.INF],
	["valley", Vector3(45.0, 22.0, -58.0), Vector3(5.0, 0.0, -34.0)],
]
const CONDITIONS := ["no plants", "Lesson 26", "wind", "wind, calm"]
## Readback quantities: [name, shader expression].
const QUANTITIES := [
	["constant", "1.2345678"],
	["p.x", "p.x"],
	["p.y", "p.y"],
	["gust", "wind_gust(p)"],
	["mean.x", "wind_mean_velocity(p).x"],
	["mean.y", "wind_mean_velocity(p).y"],
	["design.x", "wind_design_velocity(p).x"],
	["response grass", "wind_response(p, GRASS_W, GRASS_Z)"],
	["response trees", "wind_response(p, TREE_W, TREE_Z)"],
	["amplification trees", "wind_amplification(TREE_W, TREE_Z)"],
	["wind_time", "wind_time"],
]

var _scene: Node
var _wind: WindDriver
var _plants: SwayingPlantField
var _frames := 200
var _rounds := 3
var _width := 3840
var _out_dir := ""
var _stage := "wait"
var _frame := 0
var _readback_view: SubViewport
var _readback_material: ShaderMaterial
var _quantity := 0
var _values := {}
var _viewport: SubViewport
var _camera: Camera3D
var _jobs: Array = []
var _job := -1
var _last_usec := 0
var _times := {}
var _start_transform := Transform3D.IDENTITY
var _material_26: ShaderMaterial
var _grass_w := 0.0
var _tree_w := 0.0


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
	_wind = _scene.get_node("Wind")
	_plants = _scene.get_node("Plants")
	for r in _rounds:
		for v in VIEWS.size():
			for c in CONDITIONS.size():
				_jobs.append([v, c, r])


func _process(_delta: float) -> bool:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var now := Time.get_ticks_usec()
	match _stage:
		"wait":
			if not (_plants.is_ready() and _wind.is_ready() and _wind.design_weight >= _wind.field.design_weight):
				return false
			_frame += 1
			if _frame == 10:
				_wind.time_scale = 0.0
				print("driver %s, %s; %d instances; WindDriver.advance %.1f µs this frame" % [RenderingServer.get_current_rendering_driver_name(), RenderingServer.get_video_adapter_name(), _plants.total_instances(), _wind.update_microseconds])
				_setup_readback()
				_stage = "readback"
				_frame = 0
		"readback":
			_frame += 1
			# Three frames per pass: one to set the uniform, one to draw,
			# one for the image to be available.
			if _frame == 3:
				_values[_quantity] = _read_floats()
				_quantity += 1
				_frame = 0
				if _quantity == QUANTITIES.size():
					_report_readback()
					_readback_view.queue_free()
					_start_timing()
					_stage = "timing"
					_last_usec = now
					return false
				_readback_material.set_shader_parameter(&"quantity", _quantity)
		"timing":
			_frame += 1
			if _frame > WARMUP:
				(_times[_key(_jobs[_job])] as Array).append((now - _last_usec) / 1000.0)
			_last_usec = now
			if _frame == WARMUP + _frames:
				_finish_job()
				if _job + 1 == _jobs.size():
					_report_timing()
					if _out_dir.is_empty():
						quit(0)
						return true
					_apply_condition("wind")
					_camera.global_transform = _start_transform
					_stage = "views"
					_frame = 0
					_quantity = 1
					_plants.plant_material.set_shader_parameter(&"wind_view", 1)
					return false
				_next_job()
		"views":
			# The start view in each wind view (not timed), four frames each.
			_frame += 1
			if _frame == 4:
				_viewport.get_texture().get_image().save_png(_out_dir.path_join("start_wind_view_%d.png" % _quantity))
				_quantity += 1
				_frame = 0
				if _quantity == 4:
					_plants.plant_material.set_shader_parameter(&"wind_view", 0)
					quit(0)
					return true
				_plants.plant_material.set_shader_parameter(&"wind_view", _quantity)
	return false


func _setup_readback() -> void:
	var grass := _plants.responses[0]
	var tree := _plants.responses[2]
	_grass_w = TAU * grass.natural_frequency_hz
	_tree_w = TAU * tree.natural_frequency_hz
	var code := "shader_type canvas_item;\nrender_mode blend_disabled;\n#include \"res://shaders/wind/wind_field.gdshaderinc\"\n"
	code += "uniform int quantity = 0;\n"
	code += "const float GRASS_W = %.9f;\nconst float GRASS_Z = %.9f;\nconst float TREE_W = %.9f;\nconst float TREE_Z = %.9f;\n" % [_grass_w, grass.damping_ratio, _tree_w, tree.damping_ratio]
	code += "void fragment() {\n\tvec2 p = vec2(-70.0) + FRAGCOORD.xy * (140.0 / %d.0);\n\tfloat v = 0.0;\n" % SIZE
	for q in QUANTITIES.size():
		code += "\tif (quantity == %d) { v = %s; }\n" % [q, QUANTITIES[q][1]]
	code += "\tuint u = floatBitsToUint(v);\n"
	code += "\tCOLOR = vec4(float(u & 255u), float((u >> 8u) & 255u), float((u >> 16u) & 255u), float(u >> 24u)) / 255.0;\n}\n"
	var shader := Shader.new()
	shader.code = code
	_readback_material = ShaderMaterial.new()
	_readback_material.shader = shader
	_readback_material.set_shader_parameter(&"quantity", 0)
	_readback_view = SubViewport.new()
	_readback_view.size = Vector2i(SIZE, SIZE)
	_readback_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_readback_view.transparent_bg = true
	var rect := ColorRect.new()
	rect.size = Vector2(SIZE, SIZE)
	rect.material = _readback_material
	_readback_view.add_child(rect)
	root.add_child(_readback_view)


func _read_floats() -> PackedFloat32Array:
	var image := _readback_view.get_texture().get_image()
	if image.get_format() != Image.FORMAT_RGBA8:
		image.convert(Image.FORMAT_RGBA8)
	var bytes := image.get_data()
	var result := PackedFloat32Array()
	result.resize(SIZE * SIZE)
	for i in SIZE * SIZE:
		result[i] = bytes.decode_float(4 * i)
	return result


func _report_readback() -> void:
	var constant: PackedFloat32Array = _values[0]
	var expected_constant := PackedFloat32Array([1.2345678])[0]
	print("READBACK constant: GPU %.9f, expected %.9f, bitwise equal %s" % [constant[0], expected_constant, constant[0] == expected_constant])
	var px: PackedFloat32Array = _values[1]
	var py: PackedFloat32Array = _values[2]
	print("READBACK p from (%.3f, %.3f) to (%.3f, %.3f)" % [px[0], py[0], px[SIZE * SIZE - 1], py[SIZE * SIZE - 1]])
	var g := _wind.globals
	var map := _wind.design_map
	for q in range(3, QUANTITIES.size()):
		var gpu: PackedFloat32Array = _values[q]
		var worst := 0.0
		var sum2 := 0.0
		var scale := 0.0
		var worst_at := Vector2.ZERO
		for i in SIZE * SIZE:
			var p := Vector2(px[i], py[i])
			var cpu := 0.0
			match QUANTITIES[q][0]:
				"gust":
					cpu = WindMath.gust(g, p)
				"mean.x":
					cpu = WindMath.mean_velocity(g, map, p).x
				"mean.y":
					cpu = WindMath.mean_velocity(g, map, p).y
				"design.x":
					cpu = WindMath.design_velocity(map, g[&"wind_map_rect"], p).x
				"response grass":
					cpu = WindMath.response(g, p, _grass_w, _plants.responses[0].damping_ratio)
				"response trees":
					cpu = WindMath.response(g, p, _tree_w, _plants.responses[2].damping_ratio)
				"amplification trees":
					cpu = WindMath.amplification(g, _tree_w, _plants.responses[2].damping_ratio)
				"wind_time":
					cpu = g[&"wind_time"]
			var d := absf(gpu[i] - cpu)
			if d > worst:
				worst = d
				worst_at = p
			sum2 += d * d
			scale = maxf(scale, absf(cpu))
		print("READBACK %-20s largest |GPU - CPU| %s (at %s), RMS %s, largest |value| %.4f" % [QUANTITIES[q][0], _sci(worst), worst_at, _sci(sqrt(sum2 / (SIZE * SIZE))), scale])


func _start_timing() -> void:
	_start_transform = (_scene.get_node("Player/CameraPivot/SpringArm3D/Camera3D") as Camera3D).global_transform
	_material_26 = (load(PLANT_26) as ShaderMaterial).duplicate() as ShaderMaterial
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
	_scene.process_mode = Node.PROCESS_MODE_DISABLED
	root.disable_3d = true
	print("TIMING %d frames x %d rounds per measurement; offscreen %dx%d" % [_frames, _rounds, _viewport.size.x, _viewport.size.y])
	_next_job()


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
	for result in _plants.results:
		result.holder.visible = condition != "no plants"
		for mmi in result.instances:
			mmi.material_override = _material_26 if condition == "Lesson 26" else _plants.plant_material
	_wind.strength_index = 0 if condition == "wind, calm" else 2
	_wind.advance(0.0)


func _finish_job() -> void:
	if not _out_dir.is_empty() and _jobs[_job][2] == _rounds - 1:
		var name := _key(_jobs[_job]).replace("/", "_").replace(" ", "_").replace(",", "")
		_viewport.get_texture().get_image().save_png(_out_dir.path_join(name + ".png"))


func _report_timing() -> void:
	print("TIMING view/condition: frame ms (p5 median p95)")
	for v in VIEWS.size():
		var base := 0.0
		for c in CONDITIONS.size():
			var key := "%s/%s" % [VIEWS[v][0], CONDITIONS[c]]
			var t: Array = _times[key]
			t.sort()
			var n := t.size()
			if c == 1:
				base = t[n / 2]
			print("TIMING %-22s %6.2f %6.2f %6.2f%s" % [key, t[n * 5 / 100], t[n / 2], t[n * 95 / 100], "" if c < 2 else "   (%+.2f ms against Lesson 26)" % (t[n / 2] - base)])


func _sci(x: float) -> String:
	if x == 0.0:
		return "0"
	var exponent := floori(log(absf(x)) / log(10.0))
	return "%.2fe%d" % [x / pow(10.0, exponent), exponent]
