extends SceneTree
## Measurements for Lesson 25 (README sections 4 and 8). Headless.
## Called by tools/flowing_water.sh; prints lines, changes nothing.
##
## Arguments after "--": [valley|advection|phases|channel|foam|tweaks|all]
##   valley     the ValleyHeightField: floor margin, gradient check, critical
##              points, where the spring's water goes (O1)
##   advection  semi-Lagrangian steps: uniform flow, rotation (Euler and
##              midpoint) against the exact solution; the blur of a blob
##              against the Courant number; the inflow edge (O6)
##   phases     the two-phase weights, the contrast of a blend of the ripple
##              map, the velocity gradients and the longest period (O4)
##   channel    the stream's channel: depth, level, speed, widths (P2(c),
##              P10, T6)
##   foam       foam sources, the foam after 20 s, the cost of a step, the
##              blur at the scene's rate (O5, O7)
##   tweaks     the numbers of the Tweak answers (T1, T3, T4, T8)

const VALLEY := "res://data/terrain/valley_height_field.tres"
const SANDBOX := "res://data/terrain/sandbox_height_field.tres"
const RIPPLE := "res://assets/textures/tex_water_ripple_normal.png"
const SPRING := Vector2(62.0, -43.0)


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var what := args[0] if args.size() > 0 else "all"
	if what in ["valley", "all"]:
		_valley()
	if what in ["advection", "all"]:
		_advection()
	if what in ["phases", "all"]:
		_phases()
	if what in ["channel", "all"]:
		_channel()
	if what in ["foam", "all"]:
		_foam()
	if what in ["tweaks", "all"]:
		_tweaks()
	quit(0)


# --- shared --------------------------------------------------------------

class Setup:
	var field: HeightField
	var mesh: HeightFieldMesh
	var geometry: FaceGeometry
	var accumulation: FlowAccumulation
	var tracer: StreamlineTracer
	var line: StreamlineTracer.Streamline
	var channel: StreamChannel


## What SurfaceFlow and StreamSurface compute in the Lesson 25 scene, with
## the same defaults, without the scene.
func _setup(settings: StreamChannel.Settings = null) -> Setup:
	var s := Setup.new()
	s.field = load(VALLEY)
	s.mesh = HeightFieldMesh.build(s.field, 128.0, 129)
	s.geometry = FaceGeometry.compute(s.mesh.halfedges)
	var downhill := TangentField.downhill(s.geometry, s.mesh.heights)
	s.accumulation = FlowAccumulation.compute(s.geometry, s.mesh.heights)
	s.tracer = StreamlineTracer.new(s.geometry, downhill.vectors)
	var found := s.mesh.locate(SPRING.x, SPRING.y)
	s.line = s.tracer.from_point(found[0], found[1])
	s.channel = StreamChannel.build(s.line.points, s.field, s.mesh, s.accumulation.upstream, settings)
	return s


## x in the form 1.23e-4 (GDScript's % has no %e).
static func _sci(x: float) -> String:
	if x == 0.0:
		return "0"
	var e := floori(log(absf(x)) / log(10.0))
	return "%.2fe%d" % [x / pow(10.0, e), e]


static func _percentile(values: Array, q: float) -> float:
	var sorted := values.duplicate()
	sorted.sort()
	return sorted[clampi(int(q * (sorted.size() - 1)), 0, sorted.size() - 1)]


static func _range(values: PackedFloat64Array) -> Vector3:
	var lo := INF
	var hi := -INF
	var total := 0.0
	for v in values:
		lo = minf(lo, v)
		hi = maxf(hi, v)
		total += v
	return Vector3(lo, total / maxi(values.size(), 1), hi)


# --- valley --------------------------------------------------------------

func _valley() -> void:
	var valley: ValleyHeightField = load(VALLEY)
	var base: HeightField = load(SANDBOX)
	var smallest := INF
	var smallest_x := 0.0
	var largest := -INF
	for i in 1281:
		var x := -64.0 + i * 0.1
		var margin := base.height(Vector2(x, valley.axis_z(x))) - valley.floor_at(x)
		if margin < smallest:
			smallest = margin
			smallest_x = x
		largest = maxf(largest, margin)
	print("VALLEY margin b − f on the axis: smallest %.3f m at x = %.1f, largest %.3f m" % [smallest, smallest_x, largest])
	var k := TAU / valley.floor_step_wavelength
	print("VALLEY floor slope s = %.3f, undulation a k = %.4f; f' from %.4f to %.4f" % [valley.floor_slope, valley.floor_step_height * k, valley.floor_slope - valley.floor_step_height * k, valley.floor_slope + valley.floor_step_height * k])
	# Cross-section curvature at the axis: 6 (b − f) / r² (README P1(b)).
	print("VALLEY cross curvature 6 (b − f) / r²: %.4f to %.4f per m" % [6.0 * smallest / pow(valley.valley_half_width, 2.0), 6.0 * largest / pow(valley.valley_half_width, 2.0)])
	for step: float in [1e-1, 1e-2, 1e-3]:
		var worst := 0.0
		var rng := RandomNumberGenerator.new()
		rng.seed = 7
		for n in 5000:
			var p := Vector2(rng.randf_range(-63.0, 63.0), rng.randf_range(-63.0, -21.0))
			var fd := Vector2(valley.height(p + Vector2(step, 0.0)) - valley.height(p - Vector2(step, 0.0)),
					valley.height(p + Vector2(0.0, step)) - valley.height(p - Vector2(0.0, step))) / (2.0 * step)
			worst = maxf(worst, (fd - valley.gradient(p)).length())
		print("VALLEY gradient against central differences, step %s m: largest difference %s (5000 points in the band's rows)" % [_sci(step), _sci(worst)])
	var outside := 0.0
	for n in 2000:
		var p := Vector2(randf_range(-64.0, 64.0), randf_range(-24.0, 64.0))
		outside = maxf(outside, absf(valley.height(p) - base.height(p)))
	print("VALLEY outside the band (z > −24): largest |h − h_sandbox| = %s m" % _sci(outside))
	for pair in [["sandbox", base], ["valley", valley]]:
		var mesh := HeightFieldMesh.build(pair[1], 128.0, 129)
		var census := CriticalPoints.classify(mesh.halfedges, mesh.heights)
		var in_band := 0
		var offsets := PackedStringArray()
		for v in census.minima:
			var q := mesh.halfedges.positions[v]
			if valley.valley_weight(Vector2(q.x, q.z)) > 0.0 or (pair[0] == "valley" and absf(q.z - valley.axis_z(q.x)) < valley.valley_half_width):
				in_band += 1
				offsets.append("%.1f" % absf(q.z - valley.axis_z(q.x)))
		if pair[0] == "valley":
			print("VALLEY minima in the band, distance from the axis (m): " + ", ".join(offsets))
		var geometry := FaceGeometry.compute(mesh.halfedges)
		var tracer := StreamlineTracer.new(geometry, TangentField.downhill(geometry, mesh.heights).vectors)
		var found := mesh.locate(SPRING.x, SPRING.y)
		var line := tracer.from_point(found[0], found[1])
		var e := line.points[line.points.size() - 1]
		print("VALLEY %s: %d minima (%d in the valley band), %d maxima, %d saddles; water from (62, −43): %.1f m, %s at (%.1f, %.1f), %d steps" % [pair[0], census.minima.size(), in_band, census.maxima.size(), census.saddles.size(), line.length, StreamlineTracer.REASON_NAMES[line.reason], e.x, e.z, line.steps])
	var s := _setup()
	var reached := 0
	var springs := 0
	for x in range(60, -61, -10):
		for off: float in [-3.0, 0.0, 3.0]:
			var found := s.mesh.locate(x, valley.axis_z(x) + off)
			var line := s.tracer.from_point(found[0], found[1])
			springs += 1
			if line.reason == StreamlineTracer.Reason.BOUNDARY and line.points[line.points.size() - 1].x < -63.0:
				reached += 1
	print("VALLEY springs on and 3 m beside the axis every 10 m: %d of %d reach the west edge" % [reached, springs])


# --- advection -----------------------------------------------------------

func _advection() -> void:
	var size := Vector2i(41, 41)
	var origin := Vector2(-10.0, -10.0)
	var h := 0.5
	# Uniform flow: X(p, t) = p − u t.
	var u := Vector2(0.7, -0.3)
	var uniform := func(_p: Vector2) -> Vector2: return u
	for backtrace: Advection.Backtrace in [Advection.Backtrace.EULER, Advection.Backtrace.MIDPOINT]:
		for dt: float in [0.1, 1.0, 3.0]:
			var x := _identity(size, origin, h)
			var t := 0.0
			while t < 6.0 - 1e-9:
				x = Advection.step_coordinates(x, size, origin, h, uniform, dt, backtrace)
				t += dt
			print("ADVECT uniform u = (0.7, −0.3), %s, dt %.1f s (C = %.2f): largest error at t = 6 s %s m" % [Advection.BACKTRACE_NAMES[backtrace], dt, Advection.courant(u.length(), dt, h), _sci(_largest_error(x, size, origin, h, func(p: Vector2) -> Vector2: return p - u * t, 0))])
	# Rotation about the origin: u = ω (−z, x); X(p, t) = R(−ωt) p.
	var omega := 0.5
	var rotation := func(p: Vector2) -> Vector2: return omega * Vector2(-p.y, p.x)
	for backtrace: Advection.Backtrace in [Advection.Backtrace.EULER, Advection.Backtrace.MIDPOINT]:
		var previous := 0.0
		for dt: float in [0.4, 0.2, 0.1, 0.05]:
			var x := _identity(size, origin, h)
			var t := 0.0
			var steps := roundi(PI / omega / dt)
			for n in steps:
				x = Advection.step_coordinates(x, size, origin, h, rotation, dt, backtrace)
			t = steps * dt
			var exact := func(p: Vector2) -> Vector2: return p.rotated(-omega * t)
			# Interior: nodes within 5 m of the center, away from the inflow
			# edges' errors.
			var e := _largest_error(x, size, origin, h, exact, 5.0)
			var edge := _largest_error(x, size, origin, h, exact, 0)
			var order := "" if previous == 0.0 else "  ratio %.2f (order %.2f)" % [previous / e, log(previous / e) / log(2.0)]
			print("ADVECT rotation ω = 0.5/s, half a turn, %s, dt %.2f s (C at r = 10 m: %.2f): error within r ≤ 5 m %s m, over the grid %s m%s" % [Advection.BACKTRACE_NAMES[backtrace], dt, Advection.courant(omega * 10.0, dt, h), _sci(e), _sci(edge), order])
			previous = e
	# The blur of a scalar blob: σ² after a distance L against C.
	var line_size := Vector2i(400, 3)
	for courant_number: float in [0.05, 0.1, 0.25, 0.5, 0.75, 1.0, 1.5]:
		var values := PackedFloat32Array()
		values.resize(line_size.x * line_size.y)
		for j in line_size.y:
			for i in line_size.x:
				values[j * line_size.x + i] = exp(-pow((i - 50) * 0.5, 2.0) / (2.0 * 1.0))
		var velocities := PackedVector2Array()
		velocities.resize(values.size())
		velocities.fill(Vector2(1.0, 0.0))
		var dt: float = courant_number * 0.5
		var distance := 0.0
		while distance < 40.0 - 1e-6:
			values = Advection.step_scalars(values, line_size, 0.5, velocities, dt, Advection.Backtrace.EULER)
			distance += dt
		var mass := 0.0
		var mean := 0.0
		for i in line_size.x:
			mass += values[line_size.x + i]
			mean += values[line_size.x + i] * i * 0.5
		mean /= mass
		var variance := 0.0
		for i in line_size.x:
			variance += values[line_size.x + i] * pow(i * 0.5 - mean, 2.0)
		variance /= mass
		print("ADVECT blob σ² = 1 m², moved 40 m at 1 m/s on a 0.5 m grid, C = %.2f: σ² = %.3f m² (growth %.3f; formula L Δx (1 − C) for C ≤ 1: %.3f); peak %.3f" % [courant_number, variance, variance - 1.0, 40.0 * 0.5 * (1.0 - courant_number) if courant_number <= 1.0 else 40.0 * 0.5 * (courant_number - floorf(courant_number)) * (1.0 - (courant_number - floorf(courant_number))) / courant_number, _peak(values, line_size)])
	print("ADVECT substeps for max speed 2.5 m/s, cell 0.5 m, C ≤ 1: dt 1/15 s → %d, 1/5 s → %d, 1 s → %d" % [Advection.substeps(2.5, 1.0 / 15.0, 0.5, 1.0), Advection.substeps(2.5, 0.2, 0.5, 1.0), Advection.substeps(2.5, 1.0, 0.5, 1.0)])


static func _identity(size: Vector2i, origin: Vector2, h: float) -> PackedVector2Array:
	var x := PackedVector2Array()
	x.resize(size.x * size.y)
	for j in size.y:
		for i in size.x:
			x[j * size.x + i] = origin + Vector2(i, j) * h
	return x


## Largest |X − exact(p)| over nodes; radius > 0 keeps nodes within it of
## the grid's center.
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


static func _peak(values: PackedFloat32Array, size: Vector2i) -> float:
	var top := 0.0
	for i in size.x:
		top = maxf(top, values[size.x + i])
	return top


# --- phases --------------------------------------------------------------

func _phases() -> void:
	var period := 1.2
	var smallest_sum := INF
	var largest_sum := -INF
	for n in 1201:
		var w := FlowPhases.weights(n * 0.001 * 3.0, period)
		smallest_sum = minf(smallest_sum, w.x + w.y)
		largest_sum = maxf(largest_sum, w.x + w.y)
	print("PHASES T = 1.2 s, 1201 times over 3 s: w0 + w1 from %.9f to %.9f; w0 at the resets of copy 0: %s, w1 at those of copy 1: %s" % [smallest_sum, largest_sum, _sci(FlowPhases.weights(2.4, period).x), _sci(FlowPhases.weights(0.6, period).y)])
	print("PHASES contrast √(w0² + w1²): %.4f at w = (1/2, 1/2), %.4f at (1/4, 3/4), 1 at (1, 0)" % [FlowPhases.contrast(Vector2(0.5, 0.5)), FlowPhases.contrast(Vector2(0.25, 0.75))])
	# Measured on the ripple map: RMS slope of one copy and of blends.
	var image := (load(RIPPLE) as Texture2D).get_image()
	if image.is_compressed():
		image.decompress()
	var size := image.get_width()
	var slopes := PackedVector2Array()
	slopes.resize(size * size)
	for j in size:
		for i in size:
			var c := image.get_pixel(i, j)
			var xy := Vector2(c.r * 2.0 - 1.0, c.g * 2.0 - 1.0)
			var z := sqrt(maxf(1.0 - xy.length_squared(), 1e-4))
			slopes[j * size + i] = Vector2(-xy.x, xy.y) / z
	var shift := Vector2i(roundi(0.37 * size), roundi(0.61 * size))
	for w0: float in [1.0, 0.75, 0.5]:
		var plain := 0.0
		var restored := 0.0
		var w := Vector2(w0, 1.0 - w0)
		for j in size:
			for i in size:
				var a := slopes[j * size + i]
				var b := slopes[((j + shift.y) % size) * size + (i + shift.x) % size]
				var blend := w.x * a + w.y * b
				plain += blend.length_squared()
				restored += (blend / FlowPhases.contrast(w)).length_squared()
		print("PHASES ripple map, copies shifted by (0.37, 0.61) tile: RMS slope at w0 = %.2f: %.4f plain, %.4f divided by the contrast" % [w0, sqrt(plain / (size * size)), sqrt(restored / (size * size))])
	var s := _setup()
	var foam := FoamField.build(s.channel, 0.5, 0.6, 2.5)
	var channel_gradient := _largest_gradient(foam, false, s)
	var sheet_gradient := _largest_gradient(foam, true, s)
	print("PHASES largest ‖∇u‖ (Frobenius) on the wet nodes: channel flow %.3f /s (99th percentile %.3f), sheet flow (10 m/s per unit slope) %.3f /s (99th percentile %.3f)" % [channel_gradient.x, channel_gradient.y, sheet_gradient.x, sheet_gradient.y])
	for limit: float in [0.1, 0.25]:
		print("PHASES longest period for a stretch ≤ %.2f: channel %.2f s (99th percentile %.2f s), sheet %.2f s" % [limit, FlowPhases.longest_period(limit, channel_gradient.x), FlowPhases.longest_period(limit, channel_gradient.y), FlowPhases.longest_period(limit, sheet_gradient.x)])
	print("PHASES at T = 1.2 s the largest carried distance |u| T / 2 at 2.17 m/s: %.2f m = %.2f ripple tiles" % [2.17 * 0.6, 2.17 * 0.6 / 2.0])


## (largest, 99th percentile) of the Frobenius norm of ∇u by central
## differences over the wet nodes; sheet = Lesson 24's −∇h of the bed.
func _largest_gradient(foam: FoamField, sheet: bool, s: Setup) -> Vector2:
	var values: Array = []
	var u := PackedVector2Array()
	u.resize(foam.velocities.size())
	for j in foam.size.y:
		for i in foam.size.x:
			var k := j * foam.size.x + i
			u[k] = -s.field.gradient(foam.node_position(i, j)) * 10.0 if sheet else foam.velocities[k]
	for j in range(1, foam.size.y - 1):
		for i in range(1, foam.size.x - 1):
			var k := j * foam.size.x + i
			if foam.mask[k] == 0 or foam.wet[k] < 1.0 or foam.mask[k - 1] == 0 or foam.mask[k + 1] == 0 or foam.mask[k - foam.size.x] == 0 or foam.mask[k + foam.size.x] == 0:
				continue
			var dx := (u[k + 1] - u[k - 1]) / (2.0 * foam.spacing)
			var dz := (u[k + foam.size.x] - u[k - foam.size.x]) / (2.0 * foam.spacing)
			values.append(sqrt(dx.length_squared() + dz.length_squared()))
	if not sheet:
		var top := -1.0
		var where := Vector2.ZERO
		for j in range(1, foam.size.y - 1):
			for i in range(1, foam.size.x - 1):
				var k := j * foam.size.x + i
				if foam.mask[k] == 0 or foam.wet[k] < 1.0 or foam.mask[k - 1] == 0 or foam.mask[k + 1] == 0 or foam.mask[k - foam.size.x] == 0 or foam.mask[k + foam.size.x] == 0:
					continue
				var dx := (u[k + 1] - u[k - 1]) / (2.0 * foam.spacing)
				var dz := (u[k + foam.size.x] - u[k - foam.size.x]) / (2.0 * foam.spacing)
				var g := sqrt(dx.length_squared() + dz.length_squared())
				if g > top:
					top = g
					where = foam.node_position(i, j)
		var near := s.channel.nearest(where)
		print("PHASES largest channel ‖∇u‖ at (%.1f, %.1f): arc %.1f m, offset %.2f m (wet half width %.2f m), speed %.2f m/s" % [where.x, where.y, near.arc, near.offset, s.channel.wet_half_width(near), s.channel.value_at(s.channel.speed, near)])
	return Vector2(values.max(), _percentile(values, 0.99))


# --- channel -------------------------------------------------------------

func _channel() -> void:
	var s := _setup()
	var c := s.channel
	var raw := 0.0
	for i in range(1, s.line.points.size()):
		var a := s.line.points[i - 1]
		var b := s.line.points[i]
		raw += Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z))
	print("CHANNEL streamline %.1f m (%d points, %s); centerline %.1f m in %d samples; built in %.1f ms; level raised at %d samples" % [raw, s.line.points.size(), StreamlineTracer.REASON_NAMES[s.line.reason], c.length(), c.sample_count(), c.build_milliseconds, c.raised])
	var turn := 0.0
	for i in range(1, s.line.points.size() - 1):
		var a := s.line.points[i] - s.line.points[i - 1]
		var b := s.line.points[i + 1] - s.line.points[i]
		turn = maxf(turn, Vector2(a.x, a.z).angle_to(Vector2(b.x, b.z)))
	var smooth_turn := 0.0
	for i in range(1, c.sample_count() - 1):
		smooth_turn = maxf(smooth_turn, absf((c.centers[i] - c.centers[i - 1]).angle_to(c.centers[i + 1] - c.centers[i])))
	print("CHANNEL largest turn between segments: streamline %.1f°, centerline %.1f°" % [rad_to_deg(absf(turn)), rad_to_deg(smooth_turn)])
	for key in ["upstream", "depth", "slope", "speed", "half_left", "half_right"]:
		var r := _range(c.get(key))
		print("CHANNEL %s: smallest %.3f, mean %.3f, largest %.3f" % [key, r.x, r.y, r.z])
	var drop := c.level[0] - c.level[c.sample_count() - 1]
	print("CHANNEL level falls %.2f m over %.1f m (mean slope %.4f)" % [drop, c.length(), drop / c.length()])
	# Width from the parabola of P1(b) against the search.
	var valley: ValleyHeightField = s.field
	var base: HeightField = load(SANDBOX)
	var errors: Array = []
	for i in range(5, c.sample_count() - 5, 5):
		var p := c.centers[i]
		var b := base.height(Vector2(p.x, valley.axis_z(p.x)))
		var kappa := 6.0 * (b - valley.floor_at(p.x)) / pow(valley.valley_half_width, 2.0)
		var predicted := 2.0 * sqrt(2.0 * c.depth[i] / kappa)
		var measured := c.half_left[i] + c.half_right[i]
		errors.append(measured / predicted)
	print("CHANNEL wet width / parabola 2 √(2D/κ): median %.2f, 10th–90th percentile %.2f–%.2f" % [_percentile(errors, 0.5), _percentile(errors, 0.1), _percentile(errors, 0.9)])
	for i in range(0, c.sample_count(), 15):
		print("CHANNEL s %5.1f m (%.1f, %.1f): bed %.2f, a %.0f m², D %.3f m, S %.4f, U %.2f m/s, width %.2f + %.2f m" % [c.arc[i], c.centers[i].x, c.centers[i].y, c.bed[i], c.upstream[i], c.depth[i], c.slope[i], c.speed[i], c.half_left[i], c.half_right[i]])
	for n: float in [0.035, 0.07]:
		var settings := StreamChannel.Settings.new()
		settings.manning_n = n
		var other := StreamChannel.build(s.line.points, s.field, s.mesh, s.accumulation.upstream, settings)
		var clamped := 0
		for u in other.speed:
			if u >= settings.max_speed - 1e-9:
				clamped += 1
		var r := _range(other.speed)
		print("CHANNEL Manning n = %.3f: speed %.2f–%.2f m/s, mean %.2f; %d of %d samples at max_speed" % [n, r.x, r.z, r.y, clamped, other.sample_count()])


# --- foam ----------------------------------------------------------------

func _foam() -> void:
	var s := _setup()
	var started := Time.get_ticks_usec()
	var stones: Array = []
	var shape: SdfShape = load("res://data/rocks/stream_stones.tres")
	var node_transform := Transform3D(Basis.IDENTITY, Vector3(19.35, -0.15, -37.59))
	stones.append([shape, node_transform.affine_inverse(), 1.0])
	var foam := FoamField.build(s.channel, 0.5, 0.6, 2.5, stones)
	print("FOAM grid %d × %d at 0.5 m, %d wet nodes, built in %d ms (with the stones)" % [foam.size.x, foam.size.y, foam.active_nodes, (Time.get_ticks_usec() - started) / 1000])
	var divergence: Array = []
	var acceleration: Array = []
	var near_rock := 0
	var causes := Vector3i.ZERO
	for k in foam.mask.size():
		if foam.mask[k] == 0:
			continue
		divergence.append(foam.divergence[k])
		acceleration.append(foam.acceleration[k])
		if foam.rock_distance[k] < foam.rock_meters:
			near_rock += 1
		if -foam.divergence[k] > foam.convergence_threshold:
			causes.x += 1
		if foam.acceleration[k] > foam.acceleration_threshold:
			causes.y += 1
		if foam.source[k] > 0.0:
			causes.z += 1
	print("FOAM div u: 1st %.3f, 5th %.3f, median %.3f, 95th %.3f, 99th %.3f percentile (1/s)" % [_percentile(divergence, 0.01), _percentile(divergence, 0.05), _percentile(divergence, 0.5), _percentile(divergence, 0.95), _percentile(divergence, 0.99)])
	print("FOAM u·∇|u|: 1st %.3f, median %.3f, 95th %.3f, 99th %.3f percentile (m/s²)" % [_percentile(acceleration, 0.01), _percentile(acceleration, 0.5), _percentile(acceleration, 0.95), _percentile(acceleration, 0.99)])
	var bins := {}
	for j in foam.size.y:
		for i in foam.size.x:
			var k := j * foam.size.x + i
			if foam.mask[k] == 1 and (foam.acceleration[k] > foam.acceleration_threshold or -foam.divergence[k] > foam.convergence_threshold):
				var key := floori(foam.node_position(i, j).x / 4.0) * 4
				bins[key] = bins.get(key, 0) + 1
	var keys := bins.keys()
	keys.sort()
	var histogram := PackedStringArray()
	for key in keys:
		histogram.append("%d: %d" % [key, bins[key]])
	print("FOAM nodes over a threshold per 4 m of x (bin start): " + ", ".join(histogram))
	print("FOAM sources over the thresholds: convergence %d, acceleration %d, within rock_meters of a stone %d; nodes with S > 0: %d of %d (%.1f %%)" % [causes.x, causes.y, near_rock, causes.z, foam.active_nodes, 100.0 * causes.z / foam.active_nodes])
	var cost := 0
	var dt := 1.0 / 15.0
	for n in 300:
		var t := Time.get_ticks_usec()
		foam.step(dt)
		cost += Time.get_ticks_usec() - t
		if n in [14, 74, 149, 299]:
			var covered := 0
			for k in foam.foam.size():
				if foam.foam[k] > 0.5:
					covered += 1
			print("FOAM after %.0f s at 15 Hz: total %.1f m², %d nodes above 0.5 (%.1f %% of the wet nodes)" % [(n + 1) * dt, foam.total_foam(), covered, 100.0 * covered / foam.active_nodes])
	print("FOAM step: %.2f ms mean over 300 steps (%d substep each, C = %.2f at 2.5 m/s)" % [cost / 300000.0, foam.substeps_last, Advection.courant(2.5, dt, 0.5)])
	# Foam behind the middle stone: distance downstream at which it falls
	# to half of its value at the stone.
	var stone := Vector2(19.35, -36.89)
	var near := s.channel.nearest(stone)
	var profile := PackedStringArray()
	for d: float in [0.0, 1.0, 2.0, 4.0, 6.0, 8.0]:
		var i := clampi(near.index + int(d), 0, s.channel.sample_count() - 1)
		var p := s.channel.centers[i] + s.channel.normals[i] * near.offset
		profile.append("%.0f m %.2f" % [d, foam.foam_at(p)])
	print("FOAM downstream of the middle stone (same offset): " + ", ".join(profile))
	for hz: float in [5.0, 15.0, 60.0]:
		var f := FoamField.build(s.channel, 0.5, 0.6, 2.5, stones)
		for n in roundi(20.0 * hz):
			f.step(1.0 / hz)
		var along := PackedStringArray()
		for d: float in [0.0, 2.0, 4.0, 6.0, 8.0]:
			var i := clampi(near.index + int(d), 0, s.channel.sample_count() - 1)
			along.append("%.0f m %.2f" % [d, f.foam_at(s.channel.centers[i] + s.channel.normals[i] * near.offset)])
		print("FOAM at %.0f Hz (C at 1.5 m/s %.2f): downstream of the middle stone %s" % [hz, Advection.courant(1.5, 1.0 / hz, 0.5), ", ".join(along)])
	for backtrace: Advection.Backtrace in [Advection.Backtrace.EULER, Advection.Backtrace.MIDPOINT]:
		for hz: float in [5.0, 15.0, 60.0]:
			var f := FoamField.build(s.channel, 0.5, 0.6, 2.5, stones)
			f.backtrace = backtrace
			for n in roundi(20.0 * hz):
				f.step(1.0 / hz)
			print("FOAM %s backtrace at %.0f Hz (C at 1.5 m/s: %.2f): total after 20 s %.1f m²" % [Advection.BACKTRACE_NAMES[backtrace], hz, Advection.courant(1.5, 1.0 / hz, 0.5), f.total_foam()])


# --- tweaks --------------------------------------------------------------

func _tweaks() -> void:
	var gradient := 0.325
	for period: float in [0.3, 1.2, 4.8]:
		print("TWEAK flow_period %.1f s: largest stretch (T/2) ‖∇u‖ = %.2f; weighted (T/8) ‖∇u‖ = %.3f; weights pulse at %.2f Hz" % [period, FlowPhases.stretch(0.0, period, gradient), period / 8.0 * gradient, 2.0 / period])
	for slope: float in [0.04, 0.05]:
		var valley: ValleyHeightField = (load(VALLEY) as ValleyHeightField).duplicate()
		valley.floor_slope = slope
		var mesh := HeightFieldMesh.build(valley, 128.0, 129)
		var geometry := FaceGeometry.compute(mesh.halfedges)
		var tracer := StreamlineTracer.new(geometry, TangentField.downhill(geometry, mesh.heights).vectors)
		var found := mesh.locate(SPRING.x, SPRING.y)
		var line := tracer.from_point(found[0], found[1])
		var e := line.points[line.points.size() - 1]
		var base: HeightField = load(SANDBOX)
		var margin := INF
		for i in 1281:
			var x := -64.0 + i * 0.1
			margin = minf(margin, base.height(Vector2(x, valley.axis_z(x))) - valley.floor_at(x))
		print("TWEAK floor_slope %.2f (floor_height −0.9): smallest margin %.2f m; water from (62, −43): %.1f m, %s at (%.1f, %.1f)" % [slope, margin, line.length, StreamlineTracer.REASON_NAMES[line.reason], e.x, e.z])
		var accumulation := FlowAccumulation.compute(geometry, mesh.heights)
		var channel := StreamChannel.build(line.points, valley, mesh, accumulation.upstream)
		var depth := _range(channel.depth)
		print("TWEAK floor_slope %.2f: channel %.1f m in %d samples, depth %.2f–%.2f m" % [slope, channel.length(), channel.sample_count(), depth.x, depth.z])
	for alpha: float in [0.0, 2.5, 10.0]:
		var parts := PackedStringArray()
		for degrees: float in [0.0, 60.0]:
			parts.append("%.0f° from vertical %.3f" % [degrees, exp(-alpha * 2.0 * 0.27 / cos(deg_to_rad(degrees)))])
		print("TWEAK absorption %.1f /m, depth 0.27 m: transmitted %s" % [alpha, ", ".join(parts)])
	for degrees: float in [0.0, 60.0, 80.0, 85.0]:
		var c := cos(deg_to_rad(degrees))
		print("TWEAK Fresnel (Schlick, f0 0.02) at %.0f° from the normal: %.3f" % [degrees, 0.02 + 0.98 * pow(1.0 - c, 5.0)])
