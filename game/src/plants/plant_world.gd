class_name PlantWorld
extends RefCounted
## Lesson 26: what the world is like at a point, for the placement rules.
## All positions are in the Terrain's coordinates: (x, z) on the ground,
## y = h(x, z).
##
## How the files relate:
##   HeightField        (Lesson 01) h and ∇h: the slope, exact at any point
##   HeightFieldMesh    (Lesson 24) the 129 × 129 grid the fields below use
##   DiscreteCurvature  (Lesson 22) mean curvature H at each grid vertex
##   FlowAccumulation   (Lesson 24) upstream area at each grid vertex, for
##                      the wetness index
##   StreamChannel      (Lesson 25) the stream's centerline, wet half
##                      widths: the distance to the water
##   SdfShape           (Lesson 07) the rocks' signed distance
##   PlantField         gathers these on the main thread, calls prepare()
##                      and site() on a worker thread
##   PlantLayer         decides from a Site
##
## Two passes, a coarse one and an exact one:
##   prepare()  fills one value per grid vertex (1 m apart) for the
##              curvature, the wetness, the distance to the water and the
##              distance to the rocks
##   site(p)    interpolates those values at p (bilinear); where the
##              interpolated distance to the water or to a rock is smaller
##              than exact_band, it computes that distance exactly
## The grid answers "far from everything" cheaply for most points; the
## exact test runs only near a boundary, where 1 m of interpolation could
## put a plant in the water or in a rock.

## Stands for "no water or rock near": finite, so that bilinear
## interpolation never multiplies INF by 0.
const FAR := 1.0e6

## What the rules read at one point.
class Site:
	var point := Vector2.ZERO
	var height := 0.0
	var gradient := Vector2.ZERO
	var slope_degrees := 0.0
	## Mean curvature, 1/m (Lesson 22's sign: H > 0 on a crest).
	var mean_curvature := 0.0
	## ln(a / tan β): a the upstream area per meter of contour, β the slope.
	var wetness_index := 0.0
	## Distance to the water's edge, m; negative in the water; FAR when none.
	var water_distance := FAR
	## Signed distance to the nearest rock, m; negative inside; FAR when none.
	var rock_distance := FAR
	var on_path := false
	## 0 dry .. 1 wet, from the wetness index and the distance to the water.
	var moisture := 0.0


## One rock: its shape and where it stands.
class Rock:
	var name := ""
	var shape: SdfShape
	## From Terrain coordinates to the shape's own coordinates.
	var to_shape := Transform3D.IDENTITY
	## World meters per shape unit (the node's uniform scale).
	var scale := 1.0
	## The ground rectangle (x, z) where the rock can be closer than reach.
	var box := Rect2()


var field: HeightField
var size := 128.0
var vertices_per_side := 129
var spacing := 1.0
var channel: StreamChannel
var rocks: Array[Rock] = []
## Keep-clear rectangles (x, z), already grown by the path clearance.
var clear_boxes: Array[Rect2] = []

## The moisture rule (exported on PlantField).
var wetness_dry := 3.0
var wetness_wet := 8.0
var water_reach := 6.0
## Interpolated distances below this are computed exactly, m.
var exact_band := 2.0
## Heights above the ground at which the rocks' distance is sampled, m.
var rock_heights := PackedFloat64Array([0.0, 0.6])

## Per grid vertex (index row · n + col; x = −size/2 + col · spacing,
## z = −size/2 + row · spacing).
var mean_curvature := PackedFloat64Array()
var wetness := PackedFloat64Array()
var water := PackedFloat64Array()
var rock := PackedFloat64Array()
var timings := {}

var _buckets := {}
const BUCKET := 4.0


## Fills the grid fields. terrain_mesh and upstream may be null and empty:
## then H is 0 and the wetness index is wetness_dry everywhere.
func prepare(terrain_mesh: HeightFieldMesh, upstream: PackedFloat64Array) -> void:
	var n := vertices_per_side
	var count := n * n
	spacing = size / float(n - 1)
	var started := Time.get_ticks_usec()
	mean_curvature.resize(count)
	mean_curvature.fill(0.0)
	if terrain_mesh != null and terrain_mesh.vertices_per_side == n:
		var curvature := DiscreteCurvature.compute(terrain_mesh.halfedges)
		for i in count:
			var h: float = curvature.mean[i]
			# Boundary vertices have no mean curvature (NAN, Lesson 22).
			mean_curvature[i] = h if not is_nan(h) else 0.0
	timings["curvature"] = _lap(started)
	started = Time.get_ticks_usec()
	wetness.resize(count)
	for i in count:
		var p := vertex_point(i)
		# Q: Why ln(a / tan β)?
		# A: The topographic wetness index (Beven and Kirkby 1979). Water
		#    from a large upstream area a passes a point, and it drains
		#    away slowly where the slope β is small: both make the ground
		#    wetter. a is the area per meter of contour (the vertex's
		#    upstream area over the grid spacing); tan β is |∇h|, clamped
		#    to 0.01 so that flat ground stays finite.
		if upstream.size() == count:
			var a := maxf(upstream[i], spacing * spacing) / spacing
			wetness[i] = log(a / maxf(field.gradient(p).length(), 0.01))
		else:
			wetness[i] = wetness_dry
	timings["wetness"] = _lap(started)
	started = Time.get_ticks_usec()
	_build_water()
	timings["water"] = _lap(started)
	started = Time.get_ticks_usec()
	_build_rocks()
	timings["rocks"] = _lap(started)


func vertex_point(i: int) -> Vector2:
	var n := vertices_per_side
	return Vector2(-size * 0.5 + (i % n) * spacing, -size * 0.5 + (i / n) * spacing)


func site(p: Vector2) -> Site:
	var s := Site.new()
	s.point = p
	s.height = field.height(p)
	s.gradient = field.gradient(p)
	# tan θ = |∇h| (Lesson 01 P4).
	s.slope_degrees = rad_to_deg(atan(s.gradient.length()))
	s.mean_curvature = sample(mean_curvature, p)
	s.wetness_index = sample(wetness, p)
	s.water_distance = sample(water, p)
	if s.water_distance < exact_band:
		s.water_distance = water_distance_exact(p)
	s.rock_distance = sample(rock, p)
	if s.rock_distance < exact_band:
		s.rock_distance = rock_distance_exact(p, s.height)
	for box in clear_boxes:
		if box.has_point(p):
			s.on_path = true
			break
	s.moisture = moisture(s.wetness_index, s.water_distance)
	return s


## Q: Why the larger of two terms?
## A: Two causes make ground wet: water arriving from upslope (the wetness
##    index) and the stream next to it, whose banks the index does not see
##    (the stream's water comes from far upstream along the channel, not
##    over this slope). Either one is enough.
func moisture(index: float, water_distance: float) -> float:
	var from_index := smoothstep(wetness_dry, wetness_wet, index)
	var from_water := 1.0 - smoothstep(0.0, water_reach, maxf(water_distance, 0.0))
	return maxf(from_index, from_water)


## Q: How does bilinear interpolation on the grid work?
## A: p falls in the square of vertices (c, r), (c + 1, r), (c, r + 1),
##    (c + 1, r + 1). With fx, fz its fractional position in that square,
##    the value is the mix of the two lower corners by fx, the two upper
##    corners by fx, and the two results by fz.
func sample(values: PackedFloat64Array, p: Vector2) -> float:
	var n := vertices_per_side
	var gx := clampf((p.x + size * 0.5) / spacing, 0.0, n - 1.0001)
	var gz := clampf((p.y + size * 0.5) / spacing, 0.0, n - 1.0001)
	var c := int(gx)
	var r := int(gz)
	var fx := gx - c
	var fz := gz - r
	var i := r * n + c
	var low := lerpf(values[i], values[i + 1], fx)
	var high := lerpf(values[i + n], values[i + n + 1], fx)
	return lerpf(low, high, fz)


## The distance from p to the wet strip of the channel: the distance to
## the nearest point of the centerline minus the wet half width on p's
## side there. Negative in the water.
func water_distance_exact(p: Vector2) -> float:
	if channel == null or channel.sample_count() < 2:
		return FAR
	var key := Vector2i(floori(p.x / BUCKET), floori(p.y / BUCKET))
	var best := FAR
	var segments: Variant = _buckets.get(key)
	if segments == null:
		return FAR
	for k in segments:
		best = minf(best, _segment_water_distance(p, k))
	return best


## The rocks' signed distance at the ground point (p, h) and above it.
func rock_distance_exact(p: Vector2, h: float) -> float:
	var best := FAR
	for r in rocks:
		if not r.box.has_point(p):
			continue
		for lift in rock_heights:
			var q := r.to_shape * Vector3(p.x, h + lift, p.y)
			best = minf(best, r.scale * r.shape.evaluate(q))
	return best


func _segment_water_distance(p: Vector2, k: int) -> float:
	var a := channel.centers[k]
	var ab := channel.centers[k + 1] - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-12), 0.0, 1.0)
	var q := a + ab * t
	var normal := channel.normals[k].lerp(channel.normals[k + 1], t)
	var left := (p - q).dot(normal) >= 0.0
	var half := lerpf(channel.half_left[k], channel.half_left[k + 1], t) if left else lerpf(channel.half_right[k], channel.half_right[k + 1], t)
	return p.distance_to(q) - half


## Q: How are the grid's water distances filled without searching every
##    segment for every vertex?
## A: Each segment visits only the vertices of its bounding box grown by
##    reach and lowers their value to its own distance (a "splat"); a
##    vertex that no segment visits stays FAR. The same pass registers the
##    segment in every 4 m bucket its grown box touches, for the exact
##    query of site().
func _build_water() -> void:
	var n := vertices_per_side
	water.resize(n * n)
	water.fill(FAR)
	_buckets.clear()
	if channel == null or channel.sample_count() < 2:
		return
	var widest := 0.0
	for i in channel.sample_count():
		widest = maxf(widest, maxf(channel.half_left[i], channel.half_right[i]))
	var reach := widest + maxf(water_reach, exact_band) + spacing
	for k in channel.sample_count() - 1:
		var a := channel.centers[k]
		var b := channel.centers[k + 1]
		var lo := Vector2(minf(a.x, b.x), minf(a.y, b.y)) - Vector2(reach, reach)
		var hi := Vector2(maxf(a.x, b.x), maxf(a.y, b.y)) + Vector2(reach, reach)
		var c0 := clampi(ceili((lo.x + size * 0.5) / spacing), 0, n - 1)
		var c1 := clampi(floori((hi.x + size * 0.5) / spacing), 0, n - 1)
		var r0 := clampi(ceili((lo.y + size * 0.5) / spacing), 0, n - 1)
		var r1 := clampi(floori((hi.y + size * 0.5) / spacing), 0, n - 1)
		for r in range(r0, r1 + 1):
			for c in range(c0, c1 + 1):
				var i := r * n + c
				water[i] = minf(water[i], _segment_water_distance(vertex_point(i), k))
		var near := widest + exact_band + 1.0
		for bz in range(floori((minf(a.y, b.y) - near) / BUCKET), floori((maxf(a.y, b.y) + near) / BUCKET) + 1):
			for bx in range(floori((minf(a.x, b.x) - near) / BUCKET), floori((maxf(a.x, b.x) + near) / BUCKET) + 1):
				var key := Vector2i(bx, bz)
				if not _buckets.has(key):
					_buckets[key] = PackedInt32Array()
				_buckets[key].append(k)


func _build_rocks() -> void:
	var n := vertices_per_side
	rock.resize(n * n)
	rock.fill(FAR)
	for i in n * n:
		var p := vertex_point(i)
		var inside_some := false
		for r in rocks:
			if r.box.has_point(p):
				inside_some = true
				break
		if inside_some:
			rock[i] = rock_distance_exact(p, field.height(p))


static func _lap(since: int) -> float:
	return (Time.get_ticks_usec() - since) / 1000.0
