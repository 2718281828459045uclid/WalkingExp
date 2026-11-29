extends SceneTree
## Lesson 25: the math of the stream, without the scene.
##   1. Advection: uniform flow and rotation against the exact backward
##      map; the orders of the Euler and midpoint backtraces; the blur of a
##      scalar step; no new maxima; substeps for a Courant limit.
##   2. FlowPhases: the weights sum to 1, each is 0 at its copy's reset,
##      the reset jump is hidden there; the contrast factor; the period
##      bound.
##   3. ValleyHeightField: gradient against central differences; the base
##      terrain outside the band and with half width 0; the floor on the
##      axis, falling toward −x.
##   4. StreamChannel: resampling, smoothing, Manning, depth; on the valley:
##      level never rising, depth ≥ min_depth, nearest() and its sides.
##   5. FoamField: divergence and u · ∇|u| of linear fields; decay without
##      transport; the channel image's bytes.
##   6. /env/water: address, type tags, length, big-endian floats.
## Run: Godot --headless --path game -s res://tests/test_25_water_math.gd

const VALLEY := "res://data/terrain/valley_height_field.tres"
const SANDBOX := "res://data/terrain/sandbox_height_field.tres"

var _failures := 0


func _initialize() -> void:
	_check_advection()
	_check_phases()
	_check_valley()
	_check_channel()
	_check_foam()
	_check_message()
	print("test_25_water_math: %s" % ("ok" if _failures == 0 else "%d failure(s)" % _failures))
	quit(0 if _failures == 0 else 1)


# --- 1 -------------------------------------------------------------------

func _check_advection() -> void:
	var size := Vector2i(41, 41)
	var origin := Vector2(-10.0, -10.0)
	var h := 0.5
	var u := Vector2(0.7, -0.3)
	var uniform := func(_p: Vector2) -> Vector2: return u
	for dt: float in [0.5, 3.0]:
		var x := _identity(size, origin, h)
		for n in 4:
			x = Advection.step_coordinates(x, size, origin, h, uniform, dt, Advection.Backtrace.EULER)
		var t := 4.0 * dt
		var e := _largest_error(x, size, origin, h, func(p: Vector2) -> Vector2: return p - u * t, 0.0)
		_expect(e < 1e-4, "uniform flow, dt %.1f s (C = %.1f): X = p − u t to %s m" % [dt, Advection.courant(u.length(), dt, h), _sci(e)])
	var omega := 0.5
	var rotation := func(p: Vector2) -> Vector2: return omega * Vector2(-p.y, p.x)
	var errors := {}
	for backtrace: Advection.Backtrace in [Advection.Backtrace.EULER, Advection.Backtrace.MIDPOINT]:
		for dt: float in [0.2, 0.1]:
			var x := _identity(size, origin, h)
			var steps := roundi(PI / omega / dt)
			for n in steps:
				x = Advection.step_coordinates(x, size, origin, h, rotation, dt, backtrace)
			var t := steps * dt
			errors[[backtrace, dt]] = _largest_error(x, size, origin, h, func(p: Vector2) -> Vector2: return p.rotated(-omega * t), 5.0)
	var euler_ratio: float = errors[[Advection.Backtrace.EULER, 0.2]] / errors[[Advection.Backtrace.EULER, 0.1]]
	var midpoint_ratio: float = errors[[Advection.Backtrace.MIDPOINT, 0.2]] / errors[[Advection.Backtrace.MIDPOINT, 0.1]]
	_expect(euler_ratio > 1.7 and euler_ratio < 2.4, "rotation, half a turn: Euler error halves with dt (ratio %.2f, first order)" % euler_ratio)
	_expect(midpoint_ratio > 3.3 and midpoint_ratio < 4.8, "rotation: midpoint error quarters with dt (ratio %.2f, second order)" % midpoint_ratio)
	_expect(errors[[Advection.Backtrace.MIDPOINT, 0.1]] < 0.01, "rotation, midpoint, dt 0.1 s: within r ≤ 5 m to %s m" % _sci(errors[[Advection.Backtrace.MIDPOINT, 0.1]]))
	# Scalar steps along a line of 400 nodes.
	var line := Vector2i(400, 3)
	var velocities := PackedVector2Array()
	velocities.resize(line.x * line.y)
	velocities.fill(Vector2(1.0, 0.0))
	var spike := PackedFloat32Array()
	spike.resize(line.x * line.y)
	spike[line.x + 100] = 1.0
	var moved := Advection.step_scalars(spike, line, 0.5, velocities, 0.5, Advection.Backtrace.EULER)
	_expect(moved[line.x + 101] == 1.0 and moved[line.x + 100] == 0.0, "C = 1: a spike moves exactly one cell")
	var blob := PackedFloat32Array()
	blob.resize(line.x * line.y)
	for j in line.y:
		for i in line.x:
			blob[j * line.x + i] = exp(-pow((i - 50) * 0.5, 2.0) / 2.0)
	var largest := 1.0
	for n in 160:
		blob = Advection.step_scalars(blob, line, 0.5, velocities, 0.25, Advection.Backtrace.EULER)
		for v in blob:
			largest = maxf(largest, v) if v > 1.0 else largest
	var moments := _moments(blob, line)
	_expect(absf(moments.y - 1.0 - 10.0) < 0.05, "C = 0.5, 160 steps, 40 m on a 0.5 m grid: σ² grows by L Δx (1 − C) = 10 m²: %.3f" % (moments.y - 1.0))
	_expect(largest <= 1.0, "no value above the initial maximum (a weighted mean with weights in [0, 1])")
	_expect(Advection.substeps(2.5, 1.0, 0.5, 1.0) == 5 and Advection.substeps(2.5, 1.0 / 15.0, 0.5, 1.0) == 1, "substeps: C ≤ 1 at 2.5 m/s on 0.5 m: 5 for 1 s, 1 for 1/15 s")


static func _identity(size: Vector2i, origin: Vector2, h: float) -> PackedVector2Array:
	var x := PackedVector2Array()
	x.resize(size.x * size.y)
	for j in size.y:
		for i in size.x:
			x[j * size.x + i] = origin + Vector2(i, j) * h
	return x


static func _largest_error(x: PackedVector2Array, size: Vector2i, origin: Vector2, h: float, exact: Callable, radius: float) -> float:
	var worst := 0.0
	var center := origin + Vector2(size - Vector2i.ONE) * h * 0.5
	for j in size.y:
		for i in size.x:
			var p := origin + Vector2(i, j) * h
			if radius > 0.0 and p.distance_to(center) > radius:
				continue
			worst = maxf(worst, x[j * size.x + i].distance_to(exact.call(p)))
	return worst


## (mean, variance) in meters of the middle row of a 0.5 m line.
static func _moments(values: PackedFloat32Array, size: Vector2i) -> Vector2:
	var mass := 0.0
	var mean := 0.0
	for i in size.x:
		mass += values[size.x + i]
		mean += values[size.x + i] * i * 0.5
	mean /= mass
	var variance := 0.0
	for i in size.x:
		variance += values[size.x + i] * pow(i * 0.5 - mean, 2.0)
	return Vector2(mean, variance / mass)


# --- 2 -------------------------------------------------------------------

func _check_phases() -> void:
	var period := 1.2
	var worst := 0.0
	for n in 2000:
		var w := FlowPhases.weights(n * 0.0037, period)
		worst = maxf(worst, absf(w.x + w.y - 1.0))
	_expect(worst < 1e-6, "w0 + w1 = 1 at 2000 times to %s (FlowPhases returns a Vector2: 32-bit floats)" % _sci(worst))
	var resets_hidden := true
	for k in 5:
		resets_hidden = resets_hidden and absf(FlowPhases.weights(k * period, period).x) < 1e-9
		resets_hidden = resets_hidden and absf(FlowPhases.weights((k + 0.5) * period, period).y) < 1e-9
	_expect(resets_hidden, "w0 = 0 where copy 0 restarts (t = kT), w1 = 0 where copy 1 restarts (t = (k + 1/2) T)")
	# The jump of copy 0's sample point at t = T: from p − u T/2 to p + u T/2.
	var p := Vector2(3.0, -2.0)
	var u := Vector2(1.5, 0.25)
	var before := FlowPhases.sample_point(p, u, FlowPhases.phase(period - 1e-6, period), period)
	var after := FlowPhases.sample_point(p, u, FlowPhases.phase(period + 1e-6, period), period)
	var weight_at_jump := FlowPhases.weights(period, period).x
	_expect(before.distance_to(p - u * period * 0.5) < 1e-4 and after.distance_to(p + u * period * 0.5) < 1e-4 and weight_at_jump < 1e-9, "copy 0 jumps by u T = %.2f m at its reset, where its weight is %s" % [(after - before).length(), _sci(weight_at_jump)])
	_expect(absf(FlowPhases.contrast(Vector2(0.5, 0.5)) - sqrt(0.5)) < 1e-12 and FlowPhases.contrast(Vector2(1.0, 0.0)) == 1.0, "contrast √(w0² + w1²): 1/√2 midway, 1 at a reset")
	_expect(absf(FlowPhases.longest_period(0.25, 0.325) - 1.538) < 1e-3 and absf(FlowPhases.stretch(0.0, 1.2, 0.325) - 0.195) < 1e-9, "stretch (T/2)|∇u|: T ≤ 1.54 s for 0.25 at 0.325 /s; 0.195 at T = 1.2 s")


# --- 3 -------------------------------------------------------------------

func _check_valley() -> void:
	var valley: ValleyHeightField = load(VALLEY)
	var base: HeightField = load(SANDBOX)
	var rng := RandomNumberGenerator.new()
	rng.seed = 25
	var worst := 0.0
	var step := 0.01
	for n in 2000:
		var p := Vector2(rng.randf_range(-63.0, 63.0), rng.randf_range(-60.0, -24.0))
		var fd := Vector2(valley.height(p + Vector2(step, 0.0)) - valley.height(p - Vector2(step, 0.0)),
				valley.height(p + Vector2(0.0, step)) - valley.height(p - Vector2(0.0, step))) / (2.0 * step)
		worst = maxf(worst, (fd - valley.gradient(p)).length())
	_expect(worst < 1e-3, "valley gradient against central differences (step 1 cm, 2000 points): %s" % _sci(worst))
	var outside := 0.0
	var on_axis := 0.0
	for n in 2000:
		var p := Vector2(rng.randf_range(-64.0, 64.0), rng.randf_range(-24.0, 64.0))
		outside = maxf(outside, absf(valley.height(p) - base.height(p)) + (valley.gradient(p) - base.gradient(p)).length())
		var x := rng.randf_range(-64.0, 64.0)
		on_axis = maxf(on_axis, absf(valley.height(Vector2(x, valley.axis_z(x))) - valley.floor_at(x)))
	_expect(outside == 0.0, "outside the band the height and gradient are Lesson 01's, bit for bit")
	_expect(on_axis < 1e-6, "on the axis h = f(x) (largest difference %s)" % _sci(on_axis))
	var falling := true
	for n in 1281:
		falling = falling and valley.floor_slope_at(-64.0 + n * 0.1) > 0.0
	_expect(falling, "the floor falls toward −x everywhere (f' > 0: s = %.3f > a k = %.4f)" % [valley.floor_slope, valley.floor_step_height * TAU / valley.floor_step_wavelength])
	var off := valley.duplicate() as ValleyHeightField
	off.valley_half_width = 0.0
	var same := true
	for n in 500:
		var p := Vector2(rng.randf_range(-64.0, 64.0), rng.randf_range(-64.0, 64.0))
		same = same and off.height(p) == base.height(p) and off.gradient(p) == base.gradient(p)
	_expect(same, "half width 0: the ValleyHeightField is the base HeightField")


# --- 4 -------------------------------------------------------------------

func _check_channel() -> void:
	var zigzag := PackedVector2Array()
	for i in 21:
		zigzag.append(Vector2(i, 0.3 if i % 2 == 1 else -0.3))
	var smoothed := StreamChannel.smooth(zigzag, 1)
	var flat := true
	for i in range(1, smoothed.size() - 1):
		flat = flat and absf(smoothed[i].y) < 1e-6
	_expect(flat, "one [1/4, 1/2, 1/4] pass removes a zigzag of alternating offsets")
	var resampled := StreamChannel.resample(PackedVector2Array([Vector2.ZERO, Vector2(10.0, 0.0), Vector2(10.0, 7.5)]), 1.0)
	var even := true
	for i in range(1, resampled.size() - 1):
		even = even and absf(resampled[i].distance_to(resampled[i - 1]) - 1.0) < 1e-5
	_expect(resampled.size() == 19 and even, "resample: 17.5 m of polyline every 1 m → %d points, equal steps along the bend's straight parts" % resampled.size())
	_expect(absf(StreamChannel.manning_speed(0.3, 0.04, 0.07) - pow(0.3, 2.0 / 3.0) * 0.2 / 0.07) < 1e-12 and absf(StreamChannel.manning_speed(0.3, 0.04, 0.07) - 1.280) < 1e-3, "Manning: D 0.3 m, S 0.04, n 0.07 → 1.280 m/s")
	_expect(StreamChannel.hydraulic_depth(1000.0, 0.02, 0.4, 0.08, 0.6) == 0.02 * pow(1000.0, 0.4) and StreamChannel.hydraulic_depth(0.0, 0.02, 0.4, 0.08, 0.6) == 0.08, "depth 0.02 a^0.4, clamped below at min_depth")
	var c := _valley_channel()
	var monotone := true
	var deep := true
	for i in c.sample_count():
		if i > 0:
			monotone = monotone and c.level[i] <= c.level[i - 1] + 1e-12
		deep = deep and c.depth[i] >= c.settings.min_depth - 1e-12
	_expect(c.length() > 120.0, "the valley's stream: %.0f m of centerline" % c.length())
	_expect(monotone and deep, "level never rises downstream; depth ≥ min_depth (%d samples raised)" % c.raised)
	var i := c.sample_count() / 2
	var probe := c.centers[i] + c.normals[i] * 1.5
	var near := c.nearest(probe)
	_expect(absf(near.offset - 1.5) < 0.05 and absf(near.distance - 1.5) < 0.05, "nearest(): a point 1.5 m to the left reads offset +%.3f m" % near.offset)
	var right := c.nearest(c.centers[i] - c.normals[i] * 0.8)
	_expect(absf(right.offset + 0.8) < 0.05, "nearest(): to the right, offset %.3f m" % right.offset)
	var t := c.tangents[i]
	var left := c.normals[i]
	_expect(absf(t.y * left.x - t.x * left.y - 1.0) < 1e-6, "the left normal is t turned +90° about +y: (t × n).y = t_z n_x − t_x n_z = +1")


func _valley_channel() -> StreamChannel:
	var field: HeightField = load(VALLEY)
	var mesh := HeightFieldMesh.build(field, 128.0, 129)
	var geometry := FaceGeometry.compute(mesh.halfedges)
	var accumulation := FlowAccumulation.compute(geometry, mesh.heights)
	var tracer := StreamlineTracer.new(geometry, TangentField.downhill(geometry, mesh.heights).vectors)
	var found := mesh.locate(62.0, -43.0)
	var line := tracer.from_point(found[0], found[1])
	return StreamChannel.build(line.points, field, mesh, accumulation.upstream)


# --- 5 -------------------------------------------------------------------

func _check_foam() -> void:
	var f := FoamField.new()
	f.size = Vector2i(9, 7)
	f.spacing = 0.5
	f.origin = Vector2(1.0, 2.0)
	var count := f.size.x * f.size.y
	f.velocities.resize(count)
	f.mask.resize(count)
	f.mask.fill(1)
	f.wet.resize(count)
	f.wet.fill(1.0)
	for a in [f.divergence, f.acceleration, f.source, f.foam]:
		a.resize(count)
	f.rock_distance.resize(count)
	f.rock_distance.fill(INF)
	# u = (0.3 x, −0.1 z): div u = 0.2 everywhere.
	for j in f.size.y:
		for i in f.size.x:
			var p := f.node_position(i, j)
			f.velocities[j * f.size.x + i] = Vector2(0.3 * p.x, -0.1 * p.y)
	f.update_derivatives()
	var worst := 0.0
	for k in count:
		worst = maxf(worst, absf(f.divergence[k] - 0.2))
	_expect(worst < 1e-5, "div (0.3 x, −0.1 z) = 0.2 at every node, edges one-sided (%s)" % _sci(worst))
	# u = (0.5 x, 0) with x > 0: |u| = 0.5 x, u · ∇|u| = 0.25 x.
	for j in f.size.y:
		for i in f.size.x:
			var p := f.node_position(i, j)
			f.velocities[j * f.size.x + i] = Vector2(0.5 * p.x, 0.0)
	f.update_derivatives()
	worst = 0.0
	for j in f.size.y:
		for i in f.size.x:
			worst = maxf(worst, absf(f.acceleration[j * f.size.x + i] - 0.25 * f.node_position(i, j).x))
	_expect(worst < 1e-5, "u · ∇|u| of (0.5 x, 0) = 0.25 x (%s)" % _sci(worst))
	# Decay without transport or source.
	f.velocities.fill(Vector2.ZERO)
	f.source.fill(0.0)
	f.foam.fill(1.0)
	f.decay_seconds = 2.0
	for n in 10:
		f.step(0.1)
	_expect(absf(f.foam[30] - exp(-0.5)) < 1e-5, "without flow or source, F decays as e^(−t/τ): %.5f after 1 s with τ = 2 s" % f.foam[30])
	var image := f.channel_image()
	var c := image.get_pixel(0, 0)
	_expect(image.get_format() == Image.FORMAT_RGBA8 and roundi(c.r * 255.0) == FoamField.ZERO and roundi(c.b * 255.0) == 255 and roundi(c.a * 255.0) == 255, "channel image: still water reads byte 128, wet 255, no stone 255")


# --- 6 -------------------------------------------------------------------

func _check_message() -> void:
	var message := WaterAudioReporter.message_for({"speed": 1.25, "flow": 1.4, "foam": -0.2, "distance": 6.5})
	var bytes := OscEncoder.encode_message(message[0], message[1])
	_expect(message[0] == "/env/water" and message[1] == [1.25, 1.0, 0.0, 6.5], "/env/water speed flow foam distance; flow and foam clamped to [0, 1]")
	var address := bytes.slice(0, 12).get_string_from_ascii()
	var tags := bytes.slice(12, 20).get_string_from_ascii()
	_expect(bytes.size() == 36 and address == "/env/water" and tags == ",ffff", "encoded: 12 bytes of address, 8 of type tags ',ffff', 16 of floats = %d bytes" % bytes.size())
	var values := []
	for k in 4:
		var word := bytes.slice(20 + 4 * k, 24 + 4 * k)
		word.reverse()
		values.append(word.decode_float(0))
	_expect(values == [1.25, 1.0, 0.0, 6.5], "floats big-endian: %s" % [values])


func _sci(x: float) -> String:
	if x == 0.0 or not is_finite(x):
		return str(x)
	var exponent := floori(log(absf(x)) / log(10.0))
	return "%.1fe%d" % [x / pow(10.0, exponent), exponent]


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("FAIL: " + message)
	else:
		print("ok    " + message)
