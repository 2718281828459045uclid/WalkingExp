extends SceneTree
## Lesson 20: NormalDetail (the CPU copy of the detail shaders) and the
## shaders themselves, headless.
##   1. multiply_32() equals the plain product modulo 2^32 where that fits
##      in 64 bits; lowbias32(0) = 0 and neighboring inputs differ in about
##      half of their bits.
##   2. Gradient noise: 0 at every lattice corner with the corner's
##      gradient as slope; the analytic gradient equals central
##      differences (64-bit) at 2000 points; value and gradient are
##      continuous across cell walls.
##   3. fBm: analytic gradient against central differences; the period
##      repeats the sum; the octave count follows the footprint.
##   4. Triplanar weights: non-negative, sum 1, equal to Lesson 03's
##      PaintMath.triplanar_weights() at offset 0, equal to 0 where
##      |n_i| <= offset (10 000 random normals, offsets 0-0.55).
##   5. Blends: reoriented blend = Quaternion(z, base) * d, unit length
##      without normalizing; a flat detail returns the base for UDN,
##      whiteout and RNM; on a surface facing a world axis, whiteout, RNM
##      and swizzle give the exact bump normal and UDN a flatter one.
##   6. The baked PNG (tools/bake_normal_map.py) against the CPU copy at
##      400 pixels: decoded normal within the 8-bit rounding.
##   7. The shaders compile; rock_detail.gdshader declares every uniform of
##      Lesson 09's rock_weathering.gdshader with the same declaration;
##      Lesson 17's LitShader accepts it.
## Run: Godot --headless --path game -s res://tests/test_20_normal_detail.gd

const BAKED_MAP := "res://assets/textures/tex_granite_detail_normal.png"
const BAKED_PERIOD := 4

var _failures := 0
var _rng := RandomNumberGenerator.new()


func _initialize() -> void:
	_rng.seed = 2020
	_check_hash()
	_check_noise()
	_check_fbm()
	_check_weights()
	_check_blends()
	_check_baked_map()
	_check_shaders()
	print("test_20_normal_detail: %s" % ("ok" if _failures == 0 else "%d failure(s)" % _failures))
	quit(0 if _failures == 0 else 1)


func _check_hash() -> void:
	var exact := true
	for k in 1000:
		var a := _rng.randi() & 0x7FFFFFFF
		var b := _rng.randi() & 0x7FFFFFFF
		if NormalDetail.multiply_32(a, b) != (a * b) & NormalDetail.MASK_32:
			exact = false
	_expect(exact, "multiply_32 equals (a * b) mod 2^32 for 1000 pairs below 2^31")
	var flips := 0
	for x in 1000:
		flips += _bit_count(NormalDetail.lowbias32(x) ^ NormalDetail.lowbias32(x + 1))
	var mean := flips / 1000.0
	_expect(NormalDetail.lowbias32(0) == 0 and mean > 14.0 and mean < 18.0, "lowbias32(0) = 0; neighbors differ in %.1f of 32 bits on average" % mean)


static func _bit_count(x: int) -> int:
	var count := 0
	while x != 0:
		count += x & 1
		x >>= 1
	return count


func _check_noise() -> void:
	var corner_ok := true
	for k in 50:
		var cx := _rng.randi_range(-100, 100)
		var cy := _rng.randi_range(-100, 100)
		var n := NormalDetail.gradient_noise(cx, cy, 3, 0)
		var g := NormalDetail.corner_gradient(cx, cy, 3, 0)
		if absf(n[0]) > 1e-12 or absf(n[1] - g.x) > 1e-6 or absf(n[2] - g.y) > 1e-6:
			corner_ok = false
	_expect(corner_ok, "gradient noise is 0 at 50 corners, with the corner's gradient as slope")
	var worst := 0.0
	var e := 1e-5
	for k in 2000:
		var x := _rng.randf_range(-50.0, 50.0)
		var y := _rng.randf_range(-50.0, 50.0)
		var n := NormalDetail.gradient_noise(x, y, k % 7, 0)
		var dx := (NormalDetail.gradient_noise(x + e, y, k % 7, 0)[0] - NormalDetail.gradient_noise(x - e, y, k % 7, 0)[0]) / (2.0 * e)
		var dy := (NormalDetail.gradient_noise(x, y + e, k % 7, 0)[0] - NormalDetail.gradient_noise(x, y - e, k % 7, 0)[0]) / (2.0 * e)
		worst = maxf(worst, maxf(absf(dx - n[1]), absf(dy - n[2])))
	_expect(worst < 1e-6, "analytic noise gradient = central differences at 2000 points (worst %s)" % _sci(worst))
	var jump := 0.0
	for k in 200:
		var wall := float(_rng.randi_range(-20, 20))
		var y := _rng.randf_range(-20.0, 20.0)
		var left := NormalDetail.gradient_noise(wall - 1e-9, y, 1, 0)
		var right := NormalDetail.gradient_noise(wall + 1e-9, y, 1, 0)
		for i in 3:
			jump = maxf(jump, absf(left[i] - right[i]))
	_expect(jump < 1e-6, "value and gradient continuous across 200 cell walls (largest jump %s)" % _sci(jump))


func _check_fbm() -> void:
	var p := NormalDetail.Params.new()
	var worst := 0.0
	var e := 1e-6
	for k in 500:
		var x := _rng.randf_range(-60.0, 60.0)
		var y := _rng.randf_range(-60.0, 60.0)
		var h := NormalDetail.fbm(x, y, p)
		var dx := (NormalDetail.fbm(x + e, y, p)[0] - NormalDetail.fbm(x - e, y, p)[0]) / (2.0 * e)
		var dy := (NormalDetail.fbm(x, y + e, p)[0] - NormalDetail.fbm(x, y - e, p)[0]) / (2.0 * e)
		worst = maxf(worst, maxf(absf(dx - h[1]), absf(dy - h[2])))
	_expect(worst < 1e-5, "fBm (6 octaves): analytic gradient = central differences at 500 points (worst %s)" % _sci(worst))
	p.period_cells = BAKED_PERIOD
	var tile := BAKED_PERIOD * p.scale_meters
	var repeat := 0.0
	for k in 200:
		var x := _rng.randf_range(-10.0, 10.0)
		var y := _rng.randf_range(-10.0, 10.0)
		var a := NormalDetail.fbm(x, y, p)
		var b := NormalDetail.fbm(x + tile, y - 2.0 * tile, p)
		for i in 3:
			repeat = maxf(repeat, absf(a[i] - b[i]))
	_expect(repeat < 1e-9, "period %d: fBm repeats every %.1f m in both directions (largest difference %s)" % [BAKED_PERIOD, tile, _sci(repeat)])
	p.period_cells = 0
	# Octave k (wavelength 0.8 / 2^k m) is evaluated while it covers more
	# than 2 pixels (fade > 0): at a footprint of 1 cm, wavelengths
	# 0.8 ... 0.025 m (all 6; the last at 2.5 pixels, weight 0.16); at 5 cm,
	# 0.8 ... 0.2 (3; 0.1 m covers 2 pixels, not more); at 30 cm, 0.8 (1).
	var counts := []
	for footprint in [0.01, 0.05, 0.3]:
		counts.append(int(NormalDetail.fbm(1.0, 2.0, p, footprint)[3]))
	_expect(counts == [6, 3, 1], "octaves evaluated at footprints 1, 5, 30 cm: %s" % [counts])


func _check_weights() -> void:
	var sum_error := 0.0
	var negative := false
	var paint_error := 0.0
	var zeros_ok := true
	for k in 10000:
		var n := Vector3(_rng.randfn(), _rng.randfn(), _rng.randfn()).normalized()
		var offset := _rng.randf_range(0.0, 0.55)
		var w := NormalDetail.triplanar_weights(n, 4.0, offset)
		sum_error = maxf(sum_error, absf(w.x + w.y + w.z - 1.0))
		negative = negative or w.x < 0.0 or w.y < 0.0 or w.z < 0.0
		for i in 3:
			if absf(n[i]) <= offset and w[i] != 0.0:
				zeros_ok = false
		var plain := NormalDetail.triplanar_weights(n, 4.0, 0.0)
		paint_error = maxf(paint_error, (plain - PaintMath.triplanar_weights(n, 4.0)).length())
	_expect(sum_error < 1e-6 and not negative, "10 000 random normals, offsets 0-0.55: weights >= 0, sum 1 (worst %s)" % _sci(sum_error))
	_expect(zeros_ok, "weight equal to 0 wherever |n_i| <= offset")
	_expect(paint_error < 1e-6, "offset 0 equals PaintMath.triplanar_weights() of Lesson 03")


func _random_up() -> Vector3:
	var v := Vector3(_rng.randfn(), _rng.randfn(), _rng.randfn()).normalized()
	return Vector3(v.x, v.y, absf(v.z) + 0.05).normalized()


func _check_blends() -> void:
	var worst_rotation := 0.0
	var worst_length := 0.0
	for k in 1000:
		var base := _random_up()
		var d := _random_up()
		var r := NormalDetail.reoriented(base, d)
		var q := Quaternion(Vector3(0, 0, 1), base)
		worst_rotation = maxf(worst_rotation, (r - q * d).length())
		worst_length = maxf(worst_length, absf(r.length() - 1.0))
	_expect(worst_rotation < 1e-4, "reoriented blend = Quaternion(z, base) * d for 1000 pairs (worst %s)" % _sci(worst_rotation))
	_expect(worst_length < 1e-4, "reoriented blend keeps unit length without normalizing (worst %s)" % _sci(worst_length))
	var flat_ok := true
	for k in 200:
		var base := _random_up()
		for blend in [NormalDetail.Blend.UDN, NormalDetail.Blend.WHITEOUT, NormalDetail.Blend.REORIENTED]:
			if NormalDetail.blend_one(base, Vector3(0, 0, 1), blend).normalized().distance_to(base) > 1e-5:
				flat_ok = false
	_expect(flat_ok, "flat detail (0, 0, 1) returns the surface normal for UDN, whiteout, RNM")
	# A surface facing +x or -x: the exact normal of the bump x = s h(z, y)
	# is (s, -dh/dy, -dh/dz), normalized.
	var p := NormalDetail.Params.new()
	var exact_ok := {}
	var udn_flatter := true
	for blend in NormalDetail.Blend.values():
		exact_ok[blend] = true
	for k in 200:
		var s := 1.0 if k % 2 == 0 else -1.0
		var point := Vector3(s * 3.0, _rng.randf_range(0.0, 3.0), _rng.randf_range(30.0, 50.0))
		var h := NormalDetail.fbm(point.z, point.y, p)
		var exact := Vector3(s, -h[2], -h[1]).normalized()
		for blend in NormalDetail.Blend.values():
			var got := NormalDetail.world_normal(point, Vector3(s, 0, 0), p, blend)
			if blend == NormalDetail.Blend.UDN:
				if got.angle_to(Vector3(s, 0, 0)) > exact.angle_to(Vector3(s, 0, 0)) + 1e-6:
					udn_flatter = false
			elif got.distance_to(exact) > 1e-5:
				exact_ok[blend] = false
	_expect(exact_ok[NormalDetail.Blend.SWIZZLE] and exact_ok[NormalDetail.Blend.WHITEOUT] and exact_ok[NormalDetail.Blend.REORIENTED], "surface facing +x or -x (200 points): swizzle, whiteout, RNM give the exact bump normal")
	_expect(udn_flatter, "UDN tilts less than the exact bump normal on the same points")


func _check_baked_map() -> void:
	var image := Image.load_from_file(ProjectSettings.globalize_path(BAKED_MAP))
	if image == null or image.is_empty():
		_expect(false, "baked map %s loads" % BAKED_MAP)
		return
	var size := image.get_width()
	var p := NormalDetail.Params.new()
	p.period_cells = BAKED_PERIOD
	var tile := BAKED_PERIOD * p.scale_meters
	var angles := PackedFloat64Array()
	for k in 400:
		var i := _rng.randi_range(0, size - 1)
		var j := _rng.randi_range(0, size - 1)
		var h := NormalDetail.fbm((i + 0.5) / size * tile, (j + 0.5) / size * tile, p)
		var expected := NormalDetail.height_normal(h[1], h[2])
		var decoded := NormalDetail.unpack_normal(image.get_pixel(i, j)).normalized()
		angles.append(rad_to_deg(decoded.angle_to(expected)))
	angles.sort()
	_expect(image.get_height() == size and angles[angles.size() - 1] < 0.6, "baked %d x %d map = CPU copy at 400 pixels (median %.3f°, largest %.3f°)" % [size, size, angles[angles.size() / 2], angles[angles.size() - 1]])
	var round_trip := 0.0
	for k in 200:
		var n := _random_up()
		round_trip = maxf(round_trip, (NormalDetail.unpack_normal(NormalDetail.pack_normal(n)) - n).length())
	_expect(round_trip < 1e-4, "pack_normal / unpack_normal round trip (green negated both ways)")


func _check_shaders() -> void:
	var detail := load("res://shaders/detail/rock_detail.gdshader") as Shader
	var names := {}
	for uniform in detail.get_shader_uniform_list():
		names[uniform["name"]] = true
	var wanted := ["detail_source", "detail_blend", "detail_view", "detail_filter", "detail_height_meters", "detail_scale_meters", "detail_octaves", "detail_gain", "detail_period_cells", "detail_fd_step_meters", "detail_sharpness", "detail_weight_offset", "detail_normal_texture", "detail_texture_meters"]
	var missing := wanted.filter(func(n: String) -> bool: return not names.has(n))
	_expect(missing.is_empty(), "rock_detail.gdshader compiles and declares the %d detail uniforms (missing: %s)" % [wanted.size(), missing])
	var base := load("res://shaders/rock_weathering.gdshader") as Shader
	var base_lines := _uniform_lines(base.code)
	var detail_lines := _uniform_lines(detail.code)
	var differing := []
	for uniform_name in base_lines:
		if detail_lines.get(uniform_name, "") != base_lines[uniform_name]:
			differing.append(uniform_name)
	_expect(base_lines.size() == 12 and differing.is_empty(), "the 12 Lesson 09 uniforms have the same declarations (differing: %s)" % [differing])
	var lit := LitShader.make(detail, load("res://shaders/lighting/custom_light.gdshaderinc"))
	_expect(lit != null and lit.get_shader_uniform_list().size() == detail.get_shader_uniform_list().size() + 5, "LitShader appends Lesson 17's light() (5 more uniforms)")
	var swatch := load("res://shaders/detail/normal_map_swatch.gdshader") as Shader
	_expect(swatch.get_shader_uniform_list().size() == 5, "normal_map_swatch.gdshader compiles")


## uniform name -> its declaration, without comment and surrounding space.
static func _uniform_lines(code: String) -> Dictionary:
	var found := {}
	var pattern := RegEx.create_from_string("(?m)^uniform\\s+\\w+\\s+(\\w+)[^;]*;")
	for m in pattern.search_all(code):
		found[m.get_string(1)] = m.get_string(0).strip_edges()
	return found


static func _sci(x: float) -> String:
	if x == 0.0:
		return "0"
	var e := floori(log(absf(x)) / log(10.0))
	return "%.1fe%d" % [x / pow(10.0, e), e]


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("FAIL: " + message)
	else:
		print("ok    " + message)
