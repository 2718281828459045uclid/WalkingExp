class_name StreamChannel
extends RefCounted
## The stream of Lesson 25 as a one-dimensional channel: a smoothed
## centerline along a Lesson 24 water path, with a water level, a depth, a
## wet width and a speed at every sample.
##
## How the files relate:
##   SurfaceFlow (Lesson 24)   water_paths[k]: the streamline of −∇h from a
##                             spring (the centerline's raw points);
##                             accumulation.upstream and terrain_mesh: the
##                             area that drains to each vertex (the depth)
##   HeightField               the bed height h(x, z) (the Terrain's field,
##                             in the Lesson 25 scene a ValleyHeightField)
##   StreamSurface             builds this on a worker thread, then the mesh,
##                             the channel map and the foam from it
##   WaterAudioReporter        nearest() for the point of water nearest the
##                             listener
## All coordinates are those of the Terrain node (x, z; y up).
##
## The steps of build() (README section 3.4):
##   1. resample the path at equal arc length and smooth it (the streamline
##      zigzags across the triangles of the mesh; the water surface should
##      not);
##   2. bed height b(s), upstream area a(s) (the largest value of the
##      accumulation near the centerline, never decreasing downstream);
##   3. depth D(s) = c · a^0.4, clamped (hydraulic geometry: depth grows
##      about as the 0.4 power of the discharge; Leopold and Maddock 1953);
##   4. level y(s) = b + D, smoothed, never rising downstream;
##   5. surface slope S = −dy/ds; speed U = D^(2/3) S^(1/2) / n (Manning);
##   6. wet half widths: how far the level reaches on each side before the
##      bed rises above it.


## The parameters of build(); StreamSurface exports the same names.
class Settings:
	extends RefCounted
	## Distance between centerline samples, m.
	var spacing := 1.0
	## Passes of the [1/4, 1/2, 1/4] filter over the centerline.
	var smoothing_passes := 12
	## Radius around a sample within which the largest upstream area is
	## taken, m.
	var accumulation_radius := 1.5
	## D = depth_coefficient · a^depth_exponent (a in m², D in m).
	var depth_coefficient := 0.02
	var depth_exponent := 0.4
	var min_depth := 0.08
	var max_depth := 0.6
	## Manning's roughness n (s/m^(1/3)). n grows with the roughness of the
	## bed; Chow (1959) tabulates it for natural channels. 0.07 lies at the
	## rough, bouldery end and keeps the speeds below max_speed.
	var manning_n := 0.07
	var min_speed := 0.05
	var max_speed := 2.5
	## Samples over which the level is averaged before it is made
	## non-increasing (one side).
	var level_smoothing := 3
	## The search for the bank stops here, m.
	var max_half_width := 6.0


## One answer of nearest().
class Nearest:
	extends RefCounted
	## Sample before the nearest point, and the fraction toward the next.
	var index := 0
	var fraction := 0.0
	## Arc length, m; signed offset to the left of the flow (+) or right (−).
	var arc := 0.0
	var offset := 0.0
	## The nearest point of the centerline, (x, z).
	var point := Vector2.ZERO
	## Horizontal distance from the query point to the centerline, m.
	var distance := 0.0


var settings: Settings
## Per sample, all of the same length:
var centers := PackedVector2Array()
## Unit tangent (direction of flow) and unit normal (to the left of the
## flow, seen from above) in the xz plane.
var tangents := PackedVector2Array()
var normals := PackedVector2Array()
var arc := PackedFloat64Array()
var bed := PackedFloat64Array()
var upstream := PackedFloat64Array()
var depth := PackedFloat64Array()
var level := PackedFloat64Array()
var slope := PackedFloat64Array()
var speed := PackedFloat64Array()
var half_left := PackedFloat64Array()
var half_right := PackedFloat64Array()
## Samples where the smoothed level had to be raised to keep min_depth.
var raised := 0
var build_milliseconds := 0.0

var _field: HeightField
## Samples bucketed by 4 m cells, for nearest().
var _buckets := {}
const BUCKET := 4.0


## points: the raw path (Terrain coordinates, y ignored). terrain_mesh and
## upstream: Lesson 24's grid and accumulation; upstream may be empty (then
## every sample gets min_depth).
static func build(points: PackedVector3Array, field: HeightField, terrain_mesh: HeightFieldMesh,
		upstream_area: PackedFloat64Array, parameters: Settings = null) -> StreamChannel:
	var channel := StreamChannel.new()
	channel._build(points, field, terrain_mesh, upstream_area, parameters if parameters != null else Settings.new())
	return channel


func _build(points: PackedVector3Array, field: HeightField, terrain_mesh: HeightFieldMesh,
		upstream_area: PackedFloat64Array, parameters: Settings) -> void:
	var started := Time.get_ticks_usec()
	settings = parameters
	_field = field
	var flat := PackedVector2Array()
	for p in points:
		if flat.is_empty() or Vector2(p.x, p.z).distance_to(flat[flat.size() - 1]) > 1e-4:
			flat.append(Vector2(p.x, p.z))
	if flat.size() < 2:
		return
	# Step 1: resample, smooth, resample again (smoothing shortens the line
	# a little and leaves unequal gaps between the samples).
	centers = resample(smooth(resample(flat, settings.spacing), settings.smoothing_passes), settings.spacing)
	var n := centers.size()
	for a in [tangents, normals]:
		a.resize(n)
	for a in [arc, bed, upstream, depth, level, slope, speed, half_left, half_right]:
		a.resize(n)
	for i in n:
		var t := (centers[mini(i + 1, n - 1)] - centers[maxi(i - 1, 0)]).normalized()
		tangents[i] = t
		# Q: Why (t.y, −t.x) for the left side?
		# A: The left of a walker facing t is t turned a quarter turn
		#    counterclockwise seen from above, a rotation by +90° about +y.
		#    That rotation sends +x to −z: (t_x, t_z) ↦ (t_z, −t_x).
		#    Facing west, t = (−1, 0), the left is (0, 1): south.
		normals[i] = Vector2(t.y, -t.x)
		arc[i] = 0.0 if i == 0 else arc[i - 1] + centers[i].distance_to(centers[i - 1])
		bed[i] = field.height(centers[i])
	# Step 2: upstream area, never decreasing downstream.
	for i in n:
		var a := 0.0
		if terrain_mesh != null and not upstream_area.is_empty():
			a = _largest_upstream(terrain_mesh, upstream_area, centers[i], settings.accumulation_radius)
		upstream[i] = a if i == 0 else maxf(a, upstream[i - 1])
	# Step 3: depth.
	for i in n:
		depth[i] = hydraulic_depth(upstream[i], settings.depth_coefficient, settings.depth_exponent, settings.min_depth, settings.max_depth)
	# Step 4: level = bed + depth, averaged, then never rising downstream.
	var raw := PackedFloat64Array()
	raw.resize(n)
	for i in n:
		raw[i] = bed[i] + depth[i]
	var m := settings.level_smoothing
	for i in n:
		var total := 0.0
		var count := 0
		for k in range(maxi(i - m, 0), mini(i + m, n - 1) + 1):
			total += raw[k]
			count += 1
		level[i] = total / count
	raised = 0
	for i in n:
		if i > 0:
			level[i] = minf(level[i], level[i - 1])
		# Q: What if the bed rises above the falling level?
		# A: The streamline runs downhill on the mesh, but the smoothed
		#    centerline can cross a few centimeters of higher ground. The
		#    level is lifted to keep min_depth there and the count is kept;
		#    the HUD's path line and README P10(a) report it.
		if level[i] < bed[i] + settings.min_depth:
			level[i] = bed[i] + settings.min_depth
			raised += 1
		depth[i] = level[i] - bed[i]
	# Step 5: surface slope and Manning speed.
	for i in n:
		var a := maxi(i - 1, 0)
		var b := mini(i + 1, n - 1)
		var s := (level[a] - level[b]) / maxf(arc[b] - arc[a], 1e-9)
		slope[i] = maxf(s, 0.0)
		speed[i] = clampf(manning_speed(depth[i], slope[i], settings.manning_n), settings.min_speed, settings.max_speed)
	# Step 6: banks.
	for i in n:
		half_left[i] = bank_distance(centers[i], normals[i], level[i])
		half_right[i] = bank_distance(centers[i], -normals[i], level[i])
	_buckets.clear()
	for i in n:
		var key := Vector2i(floori(centers[i].x / BUCKET), floori(centers[i].y / BUCKET))
		if not _buckets.has(key):
			_buckets[key] = PackedInt32Array()
		# Known limit, found in Lesson 26: the cast copies the packed array,
		# so this append changes the copy and every bucket stays empty;
		# nearest() then searches all segments (exact, slower). Left as it
		# was measured; see Lesson 25's README section 3.4.
		(_buckets[key] as PackedInt32Array).append(i)
	build_milliseconds = (Time.get_ticks_usec() - started) / 1000.0


func sample_count() -> int:
	return centers.size()


func length() -> float:
	return arc[arc.size() - 1] if not arc.is_empty() else 0.0


## D = c · a^e, clamped. a in m², D in m.
static func hydraulic_depth(area: float, coefficient: float, exponent: float, low: float, high: float) -> float:
	return clampf(coefficient * pow(maxf(area, 0.0), exponent), low, high)


## Manning's formula for a channel much wider than deep (hydraulic radius ≈
## depth): U = D^(2/3) S^(1/2) / n, U in m/s, D in m, S in m per m.
static func manning_speed(depth_meters: float, surface_slope: float, n: float) -> float:
	return pow(maxf(depth_meters, 0.0), 2.0 / 3.0) * sqrt(maxf(surface_slope, 0.0)) / n


## Points along a polyline every `spacing` meters of arc length, first and
## last point kept.
static func resample(line: PackedVector2Array, spacing: float) -> PackedVector2Array:
	var result := PackedVector2Array()
	if line.size() < 2:
		return line.duplicate()
	result.append(line[0])
	var carried := 0.0
	for i in range(1, line.size()):
		var a := line[i - 1]
		var b := line[i]
		var piece := a.distance_to(b)
		var along := spacing - carried
		while along <= piece:
			result.append(a.lerp(b, along / piece))
			along += spacing
		carried = piece - (along - spacing)
	if result[result.size() - 1].distance_to(line[line.size() - 1]) > 0.25 * spacing:
		result.append(line[line.size() - 1])
	return result


## Repeated [1/4, 1/2, 1/4] averaging with the end points fixed.
##
## Q: What does one pass do to a zigzag?
## A: A zigzag of alternating offsets +e, −e, +e ... becomes
##    (−e + 2e − e)/4 = 0 in one pass: the filter's response at the highest
##    frequency of the samples is 0. A smooth bend of wavelength L samples
##    keeps a factor cos²(π/L) per pass (README P2).
static func smooth(line: PackedVector2Array, passes: int) -> PackedVector2Array:
	var a := line.duplicate()
	for pass_index in passes:
		var b := a.duplicate()
		for i in range(1, a.size() - 1):
			b[i] = 0.25 * a[i - 1] + 0.5 * a[i] + 0.25 * a[i + 1]
		a = b
	return a


## How far the water at `water_level` reaches from `center` along the unit
## direction `toward` before the bed rises above it, m (at most
## max_half_width).
func bank_distance(center: Vector2, toward: Vector2, water_level: float) -> float:
	var step := 0.1
	var limit := settings.max_half_width
	var previous := 0.0
	var d := step
	while d <= limit:
		if _field.height(center + toward * d) >= water_level:
			# Bisection between the last wet and the first dry point.
			var lo := previous
			var hi := d
			for k in 12:
				var mid := 0.5 * (lo + hi)
				if _field.height(center + toward * mid) >= water_level:
					hi = mid
				else:
					lo = mid
			return 0.5 * (lo + hi)
		previous = d
		d += step
	return limit


## The nearest point of the centerline to p (Terrain x, z).
func nearest(p: Vector2) -> Nearest:
	var result := Nearest.new()
	var n := centers.size()
	if n < 2:
		return result
	var best := INF
	var key := Vector2i(floori(p.x / BUCKET), floori(p.y / BUCKET))
	var candidates := PackedInt32Array()
	for dj in range(-1, 2):
		for di in range(-1, 2):
			var bucket: Variant = _buckets.get(key + Vector2i(di, dj))
			if bucket != null:
				candidates.append_array(bucket)
	# Q: What if no sample lies within the 3 × 3 buckets around p?
	# A: p is more than 4 m from the centerline; every segment is searched.
	#    (With the buckets empty, see _build(), every query takes this
	#    branch.)
	if candidates.is_empty():
		for i in n:
			candidates.append(i)
	for c in candidates:
		for i in [c - 1, c]:
			if i < 0 or i >= n - 1:
				continue
			var a := centers[i]
			var ab := centers[i + 1] - a
			var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-12), 0.0, 1.0)
			var q := a + ab * t
			var d := p.distance_squared_to(q)
			if d < best:
				best = d
				result.index = i
				result.fraction = t
				result.point = q
	var i := result.index
	result.arc = lerpf(arc[i], arc[i + 1], result.fraction)
	result.distance = sqrt(best)
	var normal := normals[i].lerp(normals[i + 1], result.fraction).normalized()
	result.offset = (p - result.point).dot(normal)
	return result


## A per-sample quantity at a Nearest (linear between samples).
func value_at(values: PackedFloat64Array, near: Nearest) -> float:
	var i := near.index
	return lerpf(values[i], values[mini(i + 1, values.size() - 1)], near.fraction)


## The channel velocity at p: U along the tangent of the nearest sample,
## m/s, in (x, z).
func velocity_at(near: Nearest) -> Vector2:
	var i := near.index
	var t := tangents[i].lerp(tangents[mini(i + 1, tangents.size() - 1)], near.fraction).normalized()
	return t * value_at(speed, near)


## The wet half width on the side of the centerline where the Nearest
## lies, m.
func wet_half_width(near: Nearest) -> float:
	return value_at(half_left if near.offset >= 0.0 else half_right, near)


static func _largest_upstream(terrain_mesh: HeightFieldMesh, upstream_area: PackedFloat64Array, p: Vector2, radius: float) -> float:
	var n := terrain_mesh.vertices_per_side
	var h := terrain_mesh.spacing
	var half := terrain_mesh.size_meters * 0.5
	var ci := roundi((p.x + half) / h)
	var cj := roundi((p.y + half) / h)
	var reach := ceili(radius / h)
	var best := 0.0
	for j in range(maxi(cj - reach, 0), mini(cj + reach, n - 1) + 1):
		for i in range(maxi(ci - reach, 0), mini(ci + reach, n - 1) + 1):
			var q := Vector2(-half + i * h, -half + j * h)
			if q.distance_to(p) <= radius:
				best = maxf(best, upstream_area[j * n + i])
	return best
