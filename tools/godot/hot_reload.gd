extends SceneTree
## Measurements of Lesson 30, run by tools/hot_reload.sh.
##
## Modes (first argument after --):
##   modes                 what each ResourceLoader cache mode does to an
##                         object in use; modification-time resolution;
##                         signature costs. Writes only user://lesson30_tool/
##                         and removes it.
##   threaded <path> <blocking|threaded|threaded_sub>
##                         one load of <path>, after five warm-up frames of
##                         16 ms each; prints the duration, the largest
##                         frame overrun and the progress values
##   poll                  the Lesson 30 scene, headless: registry poll cost
##   latency               the Lesson 30 scene in a window, on a copy of
##                         game/ (hot_reload.sh makes it): terrain material
##                         writes to visible change, an override .wav to the
##                         binding, a PNG reimport to the held texture
## Output lines start with RESULT.

const SCENE := "res://scenes/lessons/30_asset_registry.tscn"
const TOOL_DIR := "user://lesson30_tool"

var _args := PackedStringArray()


func _initialize() -> void:
	_args = OS.get_cmdline_user_args()
	match _args[0] if _args.size() > 0 else "":
		"modes":
			_modes()
			quit()
		"threaded":
			_threaded.call_deferred()
		"poll":
			_poll.call_deferred()
		"latency":
			_latency.call_deferred()
		_:
			print("usage: modes | threaded <path> <mode> | poll | latency")
			quit(1)


# --- modes ---------------------------------------------------------------

func _modes() -> void:
	DirAccess.make_dir_recursive_absolute(TOOL_DIR)
	var path := TOOL_DIR.path_join("probe.txt")
	_write(path, "a")
	var distinct := {}
	var start := Time.get_ticks_msec()
	for i in 20:
		_write(path, "b%d" % i)
		distinct[FileAccess.get_modified_time(path)] = true
		OS.delay_msec(10)
	print("RESULT mtime: %d distinct values over 20 rewrites in %d ms (whole seconds)" % [distinct.size(), Time.get_ticks_msec() - start])
	for p in [path, "res://data/terrain/painted_terrain_material.tres", "res://assets/audio/samples/vo_murmur_01.wav", "res://assets/textures/tex_granite_detail_normal.png"]:
		var t := Time.get_ticks_usec()
		for i in 200:
			FileAccess.get_modified_time(p)
		var mtime_us := (Time.get_ticks_usec() - t) / 200.0
		t = Time.get_ticks_usec()
		for i in 50:
			FileAccess.get_md5(p)
		print("RESULT cost %s (%d bytes): get_modified_time %.1f us, get_md5 %.1f us" % [p.get_file(), FileAccess.get_size(p), mtime_us, (Time.get_ticks_usec() - t) / 50.0])

	# A script resource: REUSE, IGNORE, REPLACE.
	var field_path := TOOL_DIR.path_join("field.tres")
	_write(field_path, _field_text(1.0))
	var held := ResourceLoader.load(field_path, "", ResourceLoader.CACHE_MODE_REPLACE) as HeightField
	var emitted := [0]
	held.changed.connect(func() -> void: emitted[0] += 1)
	_write(field_path, _field_text(2.0))
	var r := ResourceLoader.load(field_path, "", ResourceLoader.CACHE_MODE_REUSE)
	print("RESULT REUSE:   same object %s, held %.1f, returned %.1f" % [r == held, held.mound_height, r.get("mound_height")])
	r = ResourceLoader.load(field_path, "", ResourceLoader.CACHE_MODE_IGNORE)
	print("RESULT IGNORE:  same object %s, held %.1f, returned %.1f, cache still holds the old object %s" % [r == held, held.mound_height, r.get("mound_height"), ResourceLoader.get_cached_ref(field_path) == held])
	r = ResourceLoader.load(field_path, "", ResourceLoader.CACHE_MODE_REPLACE)
	print("RESULT REPLACE: same object %s, held %.1f, changed emitted %d times (2 properties in the file)" % [r == held, held.mound_height, emitted[0]])
	held.ripple_amplitude = 9.0
	ResourceLoader.load(field_path, "", ResourceLoader.CACHE_MODE_REPLACE)
	print("RESULT REPLACE: a property absent from the file keeps its value in memory: ripple_amplitude %.1f (default 1.4)" % held.ripple_amplitude)
	var t2 := Time.get_ticks_usec()
	for i in 100:
		ResourceLoader.load(field_path, "", ResourceLoader.CACHE_MODE_REPLACE)
	print("RESULT REPLACE of this file: %.0f us" % ((Time.get_ticks_usec() - t2) / 100.0))

	# A material with sub-resources and an external dependency.
	var noise_path := TOOL_DIR.path_join("noise.tres")
	var material_path := TOOL_DIR.path_join("material.tres")
	_write(noise_path, _noise_text(1))
	_write(material_path, _material_text(0.1, 1.0, noise_path))
	var m := ResourceLoader.load(material_path, "", ResourceLoader.CACHE_MODE_REPLACE) as StandardMaterial3D
	var tex := m.albedo_texture as NoiseTexture2D
	var ramp := tex.color_ramp
	var noise := tex.noise as FastNoiseLite
	_write(material_path, _material_text(0.9, 0.5, noise_path))
	_write(noise_path, _noise_text(7))
	r = ResourceLoader.load(material_path, "", ResourceLoader.CACHE_MODE_REPLACE)
	print("RESULT REPLACE material: same %s, albedo r %.1f; sub-resources same %s, updated (ramp offset %.1f); external noise same %s, seed %d (file 7)" % [r == m, m.albedo_color.r, m.albedo_texture == tex and tex.color_ramp == ramp, ramp.offsets[1], tex.noise == noise, noise.seed])
	r = ResourceLoader.load(material_path, "", ResourceLoader.CACHE_MODE_REPLACE_DEEP)
	print("RESULT REPLACE_DEEP material: same %s; external noise same %s, seed %d" % [r == m, tex.noise == noise, noise.seed])
	_write(noise_path, _noise_text(13))
	var fresh := ResourceLoader.load(material_path, "", ResourceLoader.CACHE_MODE_IGNORE_DEEP) as StandardMaterial3D
	print("RESULT IGNORE_DEEP material: same %s; its noise is the held one %s; new seed %d, held seed %d" % [fresh == m, (fresh.albedo_texture as NoiseTexture2D).noise == noise, ((fresh.albedo_texture as NoiseTexture2D).noise as FastNoiseLite).seed, noise.seed])
	var terrain_material := load("res://data/terrain/painted_terrain_material.tres") as ShaderMaterial
	var count := [0]
	terrain_material.changed.connect(func() -> void: count[0] += 1)
	t2 = Time.get_ticks_usec()
	r = ResourceLoader.load("res://data/terrain/painted_terrain_material.tres", "", ResourceLoader.CACHE_MODE_REPLACE)
	print("RESULT REPLACE painted_terrain_material.tres: same %s, %d us, changed emitted %d" % [r == terrain_material, Time.get_ticks_usec() - t2, count[0]])
	var field := load("res://data/terrain/valley_height_field.tres") as HeightField
	count[0] = 0
	field.changed.connect(func() -> void: count[0] += 1)
	t2 = Time.get_ticks_usec()
	ResourceLoader.load("res://data/terrain/valley_height_field.tres", "", ResourceLoader.CACHE_MODE_REPLACE)
	print("RESULT REPLACE valley_height_field.tres: %d us, changed emitted %d" % [Time.get_ticks_usec() - t2, count[0]])
	for f in DirAccess.get_files_at(TOOL_DIR):
		DirAccess.remove_absolute(TOOL_DIR.path_join(f))
	DirAccess.remove_absolute(TOOL_DIR)


# --- threaded ------------------------------------------------------------

func _threaded() -> void:
	var path := _args[1]
	var mode := _args[2]
	for i in 5:
		await process_frame
		OS.delay_usec(16000)
	var start := Time.get_ticks_usec()
	if mode == "blocking":
		var res := load(path)
		var elapsed := Time.get_ticks_usec() - start
		var t := Time.get_ticks_usec()
		var again := load(path)
		print("RESULT blocking %.1f ms; second load %d us, same object %s, ok %s" % [elapsed / 1000.0, Time.get_ticks_usec() - t, again == res, res != null])
		quit()
		return
	ResourceLoader.load_threaded_request(path, "", mode == "threaded_sub")
	var last := Time.get_ticks_usec()
	var largest := 0.0
	var frames := 0
	var values := PackedFloat64Array()
	while true:
		OS.delay_usec(16000)
		await process_frame
		var now := Time.get_ticks_usec()
		largest = maxf(largest, (now - last) / 1000.0 - 16.0)
		last = now
		frames += 1
		var progress := []
		var status := ResourceLoader.load_threaded_get_status(path, progress)
		if values.is_empty() or absf(values[values.size() - 1] - snappedf(progress[0], 0.001)) > 1e-6:
			values.append(snappedf(progress[0], 0.001))
		if status == ResourceLoader.THREAD_LOAD_LOADED:
			var res := ResourceLoader.load_threaded_get(path)
			print("RESULT %s %.1f ms over %d frames; largest frame overrun %.1f ms; progress values %s; ok %s" % [mode, (now - start) / 1000.0, frames, largest, values, res != null])
			break
		if status != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			print("RESULT %s failed (status %d)" % [mode, status])
			break
	quit()


# --- poll ----------------------------------------------------------------

func _poll() -> void:
	var scene: Node = (load(SCENE) as PackedScene).instantiate()
	(scene.get_node("Assets") as AssetRegistry).override_folder = TOOL_DIR
	root.add_child(scene)
	await process_frame
	var assets := scene.get_node("Assets") as AssetRegistry
	var costs := PackedFloat64Array()
	for i in 200:
		assets.poll(1000.0 + i * 0.25)
		costs.append(assets.watcher.last_poll_microseconds)
	costs.sort()
	var signature_costs := []
	for path in assets.watched_files():
		var t := Time.get_ticks_usec()
		for k in 50:
			FileWatcher.signature(path, assets.watcher.hash_limit_bytes)
		signature_costs.append("%s %d B %.0f us" % [path.get_file().left(28), FileAccess.get_size(path), (Time.get_ticks_usec() - t) / 50.0])
	print("RESULT poll of %d files: median %.0f us, 95th percentile %.0f us, largest %.0f us" % [assets.watched_files().size(), costs[100], costs[190], costs[199]])
	print("RESULT signatures: " + "; ".join(signature_costs))
	var terrain := scene.get_node("Terrain") as Terrain
	var t2 := Time.get_ticks_usec()
	terrain.rebuild()
	print("RESULT Terrain.rebuild() after a terrain_field reload: %.1f ms" % ((Time.get_ticks_usec() - t2) / 1000.0))
	var t3 := Time.get_ticks_usec()
	assets.reload_all()
	print("RESULT reload_all() (keypad +), seven names: %.1f ms" % ((Time.get_ticks_usec() - t3) / 1000.0))
	scene.queue_free()
	for i in 3:
		await process_frame
	quit()


# --- latency (windowed, on a copy of game/) ------------------------------

func _latency() -> void:
	var material_path := "res://data/terrain/painted_terrain_material.tres"
	var original := FileAccess.get_file_as_string(material_path)
	var scene: Node = (load(SCENE) as PackedScene).instantiate()
	var override_dir := TOOL_DIR
	DirAccess.make_dir_recursive_absolute(override_dir)
	(scene.get_node("Assets") as AssetRegistry).override_folder = override_dir
	root.add_child(scene)
	var assets := scene.get_node("Assets") as AssetRegistry
	var stream := scene.get_node("Stream") as StreamSurface
	var hud := scene.get_node("HUD") as CanvasLayer
	while not stream.is_ready():
		await process_frame
	for i in 60:
		await process_frame
	hud.visible = false
	var reload_usec := [0]
	assets.asset_reloaded.connect(func(_n: StringName, _r: Resource) -> void: reload_usec[0] = Time.get_ticks_usec())
	var rng := RandomNumberGenerator.new()
	rng.seed = 30
	var to_reload := PackedFloat64Array()
	var to_pixel := PackedFloat64Array()
	var frames_total := PackedInt32Array()
	var frame_ms := PackedFloat64Array()
	for trial in 12:
		for i in rng.randi_range(5, 25):
			await process_frame
		var before := _ground_mean()
		var color := "Color(0.9, 0.1, 0.8, 1)" if trial % 2 == 0 else "Color(0.33, 0.4, 0.2, 1)"
		var dirt := "Color(0.9, 0.1, 0.8, 1)" if trial % 2 == 0 else "Color(0.5, 0.4, 0.28, 1)"
		var text := original.replace("shader_parameter/grass_color = Color(0.33, 0.4, 0.2, 1)", "shader_parameter/grass_color = " + color)
		text = text.replace("shader_parameter/dirt_color = Color(0.5, 0.4, 0.28, 1)", "shader_parameter/dirt_color = " + dirt)
		reload_usec[0] = 0
		var t0 := Time.get_ticks_usec()
		_write(material_path, text)
		var frames := 0
		var reload_frame := -1
		var frame_start := Time.get_ticks_usec()
		while true:
			await process_frame
			frames += 1
			if reload_usec[0] != 0 and reload_frame < 0:
				reload_frame = frames
			if reload_usec[0] != 0 and absf(_ground_mean() - before) > 0.05:
				break
			if frames > 240:
				break
		var t1 := Time.get_ticks_usec()
		to_reload.append((reload_usec[0] - t0) / 1000.0)
		to_pixel.append((t1 - t0) / 1000.0)
		frames_total.append(frames - reload_frame)
		frame_ms.append((t1 - frame_start) / 1000.0 / frames)
	_write(material_path, original)
	print("RESULT terrain material, write to reload (ms): %s" % _stats(to_reload))
	print("RESULT terrain material, write to changed pixels (ms): %s" % _stats(to_pixel))
	print("RESULT frames from the reload to changed pixels: %s; mean frame %.1f ms (one viewport readback per frame)" % [frames_total, _mean(frame_ms)])

	# An override .wav: write to binding.
	var voice := scene.get_node("Voice") as VoiceLine
	var original_stream := voice.sample.stream
	var sound := AudioStreamWAV.new()
	sound.format = AudioStreamWAV.FORMAT_16_BITS
	sound.mix_rate = 48000
	var data := PackedByteArray()
	data.resize(96000)
	sound.data = data
	var to_bind := PackedFloat64Array()
	for trial in 6:
		for i in rng.randi_range(5, 25):
			await process_frame
		var t0 := Time.get_ticks_usec()
		sound.save_to_wav(ProjectSettings.globalize_path(override_dir.path_join("vo_murmur_01.wav")))
		while voice.sample.stream == original_stream:
			await process_frame
		to_bind.append((Time.get_ticks_usec() - t0) / 1000.0)
		DirAccess.remove_absolute(override_dir.path_join("vo_murmur_01.wav"))
		while voice.sample.stream != original_stream:
			await process_frame
	print("RESULT override .wav, write to Voice.sample.stream (ms): %s" % _stats(to_bind))

	# A PNG reimported by a second Godot process (the editor's part).
	var png := "res://assets/textures/tex_water_ripple_normal.png"
	var held := load(png) as Texture2D
	var pixel := held.get_image().get_pixel(5, 5)
	var image := Image.create(256, 256, false, Image.FORMAT_RGB8)
	image.fill(Color(0.5, 0.5, 1.0))
	image.save_png(ProjectSettings.globalize_path(png))
	var waiting_seen := -1.0
	var start := Time.get_ticks_usec()
	var pid := OS.create_process(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--import"])
	var import_end := 0
	var reloaded_at := 0
	var name_before := assets.reload_count + assets.replace_count
	while true:
		await process_frame
		if waiting_seen < 0.0 and assets.awaiting_import.has(&"tex_water_ripple_normal"):
			waiting_seen = (Time.get_ticks_usec() - start) / 1000.0
		if import_end == 0 and not OS.is_process_running(pid):
			import_end = Time.get_ticks_usec()
		if assets.last_name == &"tex_water_ripple_normal" and assets.reload_count + assets.replace_count > name_before:
			reloaded_at = reload_usec[0]
			if import_end == 0:
				while OS.is_process_running(pid):
					await process_frame
				import_end = Time.get_ticks_usec()
			break
		if Time.get_ticks_usec() - start > 30_000_000:
			break
	var same := assets.resolve(&"tex_water_ripple_normal") == held
	var new_pixel := held.get_image().get_pixel(5, 5)
	print("RESULT PNG: 'awaiting import' shown %.0f ms after the write; reload %.0f ms after the write; the external --import process ended at %.0f ms; same object %s; held pixel %s -> %s; kind %s" % [waiting_seen, (reloaded_at - start) / 1000.0, (import_end - start) / 1000.0, same, pixel, new_pixel, assets.last_kind])
	scene.queue_free()
	for i in 3:
		await process_frame
	DirAccess.remove_absolute(override_dir)
	quit()


func _ground_mean() -> float:
	# Mean red-minus-green of a patch of ground at the lower left (the bank
	# between the camera and the stream).
	var image := root.get_texture().get_image()
	var total := 0.0
	var n := 0
	var size := image.get_size()
	for y in range(int(size.y * 0.80), int(size.y * 0.97), 6):
		for x in range(int(size.x * 0.03), int(size.x * 0.30), 6):
			var c := image.get_pixel(x, y)
			total += c.r - c.g
			n += 1
	return total / n


func _stats(values: PackedFloat64Array) -> String:
	var sorted := values.duplicate()
	sorted.sort()
	return "min %.0f, median %.0f, max %.0f (n %d)" % [sorted[0], sorted[sorted.size() / 2], sorted[sorted.size() - 1], sorted.size()]


func _mean(values: PackedFloat64Array) -> float:
	var total := 0.0
	for v in values:
		total += v
	return total / values.size()


func _write(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func _field_text(height: float) -> String:
	return "[gd_resource type=\"Resource\" script_class=\"HeightField\" format=3]\n\n[ext_resource type=\"Script\" path=\"res://src/terrain/height_field.gd\" id=\"1\"]\n\n[resource]\nscript = ExtResource(\"1\")\nmound_height = %.1f\nmound_radius = 20.0\n" % height


func _noise_text(seed_value: int) -> String:
	return "[gd_resource type=\"FastNoiseLite\" format=3]\n\n[resource]\nseed = %d\n" % seed_value


func _material_text(red: float, offset: float, noise_path: String) -> String:
	return ("[gd_resource type=\"StandardMaterial3D\" format=3]\n\n[ext_resource type=\"FastNoiseLite\" path=\"%s\" id=\"1\"]\n\n"
		+ "[sub_resource type=\"Gradient\" id=\"g\"]\noffsets = PackedFloat32Array(0, %.1f)\n\n"
		+ "[sub_resource type=\"NoiseTexture2D\" id=\"t\"]\nwidth = 8\nheight = 8\nnoise = ExtResource(\"1\")\ncolor_ramp = SubResource(\"g\")\n\n"
		+ "[resource]\nalbedo_color = Color(%.1f, 0.5, 0.5, 1)\nalbedo_texture = SubResource(\"t\")\n") % [noise_path, offset, red]
