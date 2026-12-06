class_name FoamField
extends RefCounted
## A grid over the stream that holds the channel's velocity, where foam is
## made, and the foam itself, carried downstream by semi-Lagrangian steps
## (Lesson 25, README section 3.5).
##
## How the files relate:
##   StreamChannel   the velocity U t̂ and the wet width at each grid node
##                   (nearest centerline sample)
##   SdfShape        (Lesson 07) the distance from each node to the stones
##                   in the stream, at the water level
##   Advection       step_scalars(): the foam's transport
##   FlowMap         (Lesson 24) encode_velocity(): the channel map stores
##                   its velocity in the same bytes as the flow map
##   StreamSurface   builds this on a worker thread, steps it, uploads
##                   channel_image() once and foam_bytes() after every step
##
## Grid. Node (i, j) at origin + (i, j) · spacing (Terrain x, z), as in
## Advection. The shader samples the two images with
##     uv = ((p.xz − origin) / spacing + 0.5) / size,
## so that node (i, j) falls on the center of texel (i, j), at
## uv = ((i, j) + 0.5) / size (stream_uv() in the shader; README
## section 3.6).
##
## Foam (README P8):
##     ∂F/∂t + u · ∇F = S (1 − F) / t_rise − F / t_decay
## The step splits this: carry F along u (Advection), then let it decay and
## grow at each node. The source S in [0, 1] adds three causes:
##     convergence   −div u above a threshold: the water slows, the
##                   surface piles up and floating foam collects
##     acceleration  u · ∇|u| above a threshold: the water speeds up over a
##                   riffle and breaks
##     rock          the distance to a stone is less than rock_meters

## Byte value of a velocity component of 0 (FlowMap's encoding).
const ZERO := 128

var origin := Vector2.ZERO
var spacing := 0.5
var size := Vector2i.ZERO
## Per node:
var velocities := PackedVector2Array()
## 1 inside the wet width, falling to 0 over blend_meters outside it.
var wet := PackedFloat32Array()
## 1 where the node takes part in the foam step (wet > 0).
var mask := PackedByteArray()
var divergence := PackedFloat32Array()
var acceleration := PackedFloat32Array()
## Distance to the nearest stone at the water level, m (INF without stones).
var rock_distance := PackedFloat32Array()
var source := PackedFloat32Array()
var foam := PackedFloat32Array()
var max_speed := 2.5
var active_nodes := 0

## Settings of the source and the step; StreamSurface copies its exports.
## A cause adds max(0, value − threshold) / scale to the source.
var convergence_threshold := 0.1
var convergence_scale := 0.15
var acceleration_threshold := 0.17
var acceleration_scale := 0.25
var rock_meters := 0.6
var decay_seconds := 2.5
var rise_seconds := 1.0
var backtrace: Advection.Backtrace = Advection.Backtrace.MIDPOINT
var max_courant := 1.0
var steps := 0
var substeps_last := 0


## The grid around the channel: every node within the wet width plus
## blend_meters of the centerline. stones: Array of [SdfShape, Transform3D
## (Terrain coordinates to the shape's space), distance scale].
static func build(channel: StreamChannel, cell: float, blend_meters: float, speed_limit: float, stones: Array = []) -> FoamField:
	var field := FoamField.new()
	field._build(channel, cell, blend_meters, speed_limit, stones)
	return field


func _build(channel: StreamChannel, cell: float, blend_meters: float, speed_limit: float, stones: Array) -> void:
	spacing = cell
	max_speed = speed_limit
	var low := Vector2(INF, INF)
	var high := Vector2(-INF, -INF)
	var reach := channel.settings.max_half_width + blend_meters
	for p in channel.centers:
		low = low.min(p - Vector2(reach, reach))
		high = high.max(p + Vector2(reach, reach))
	origin = (low / cell).floor() * cell
	size = Vector2i(ceili((high.x - origin.x) / cell) + 1, ceili((high.y - origin.y) / cell) + 1)
	var count := size.x * size.y
	velocities.resize(count)
	wet.resize(count)
	mask.resize(count)
	for a in [divergence, acceleration, source, foam]:
		a.resize(count)
		a.fill(0.0)
	rock_distance.resize(count)
	rock_distance.fill(INF)
	velocities.fill(Vector2.ZERO)
	wet.fill(0.0)
	mask.fill(0)
	active_nodes = 0
	for j in size.y:
		for i in size.x:
			var k := j * size.x + i
			var p := node_position(i, j)
			var near := channel.nearest(p)
			if near.distance > reach:
				continue
			var half := channel.wet_half_width(near)
			var w := 1.0 - smoothstep(half, half + blend_meters, absf(near.offset))
			if w <= 0.0:
				continue
			wet[k] = w
			mask[k] = 1
			active_nodes += 1
			velocities[k] = channel.velocity_at(near)
			for stone in stones:
				var shape: SdfShape = stone[0]
				var to_shape: Transform3D = stone[1]
				var q: Vector3 = to_shape * Vector3(p.x, channel.value_at(channel.level, near), p.y)
				# Q: Why test the bounds before evaluating?
				# A: evaluate() costs microseconds per call (Lesson 07); most
				#    nodes are far from every stone, and the bounding box
				#    grown by rock_meters answers "far" with six comparisons.
				if shape.bounds().grow(rock_meters + spacing).has_point(q):
					rock_distance[k] = minf(rock_distance[k], shape.evaluate(q) * float(stone[2]))
	update_derivatives()


func node_position(i: int, j: int) -> Vector2:
	return origin + Vector2(i, j) * spacing


## Grid coordinates of a point (Terrain x, z).
func grid_coordinates(p: Vector2) -> Vector2:
	return (p - origin) / spacing


## Fills divergence, acceleration and source from velocities and mask
## (public for the tests, which set an analytic field).
##
## Q: How are div u and u · ∇|u| found on the grid?
## A: Central differences: ∂u_x/∂x ≈ (u_x(i+1) − u_x(i−1)) / 2Δ, and so on.
##    DDG §4.7.3 reads the divergence as the flux through the boundary of
##    a small region divided by its area; the central difference is that
##    flux through the four sides of the 2Δ × 2Δ square around the node.
##    Nodes at the edge of the wet area use the neighbors that exist
##    (one-sided differences), and nodes outside it get 0.
func update_derivatives() -> void:
	for j in size.y:
		for i in size.x:
			var k := j * size.x + i
			if mask[k] == 0:
				continue
			var gx := _difference(i, j, 1, 0)
			var gz := _difference(i, j, 0, 1)
			# gx = ∂u/∂x (both components), gz = ∂u/∂z.
			divergence[k] = gx.x + gz.y
			var u := velocities[k]
			var speed_x := _speed_difference(i, j, 1, 0)
			var speed_z := _speed_difference(i, j, 0, 1)
			acceleration[k] = u.x * speed_x + u.y * speed_z
	_sources()


func _difference(i: int, j: int, di: int, dj: int) -> Vector2:
	var a := _index_if_active(i - di, j - dj)
	var b := _index_if_active(i + di, j + dj)
	var k := j * size.x + i
	if a >= 0 and b >= 0:
		return (velocities[b] - velocities[a]) / (2.0 * spacing)
	if b >= 0:
		return (velocities[b] - velocities[k]) / spacing
	if a >= 0:
		return (velocities[k] - velocities[a]) / spacing
	return Vector2.ZERO


func _speed_difference(i: int, j: int, di: int, dj: int) -> float:
	var a := _index_if_active(i - di, j - dj)
	var b := _index_if_active(i + di, j + dj)
	var k := j * size.x + i
	if a >= 0 and b >= 0:
		return (velocities[b].length() - velocities[a].length()) / (2.0 * spacing)
	if b >= 0:
		return (velocities[b].length() - velocities[k].length()) / spacing
	if a >= 0:
		return (velocities[k].length() - velocities[a].length()) / spacing
	return 0.0


func _index_if_active(i: int, j: int) -> int:
	if i < 0 or j < 0 or i >= size.x or j >= size.y:
		return -1
	var k := j * size.x + i
	return k if mask[k] != 0 else -1


## S = clamp(max(0, −div u − c0) / c1
##           + max(0, u · ∇|u| − a0) / a1
##           + (1 − smoothstep(0, rock_meters, distance)), 0, 1)
## with c0, c1 the convergence threshold and scale, a0, a1 those of the
## acceleration.
##
## Q: Why a threshold?
## A: Along this stream the speed changes a little everywhere (the floor's
##    riffles, the growing depth). Without a threshold every node makes
##    some foam and the whole surface turns white within a few seconds;
##    with it, only the strongest few percent of the nodes do (README O5).
func _sources() -> void:
	for k in source.size():
		if mask[k] == 0:
			source[k] = 0.0
			continue
		var s := maxf(0.0, -divergence[k] - convergence_threshold) / convergence_scale
		s += maxf(0.0, acceleration[k] - acceleration_threshold) / acceleration_scale
		if rock_distance[k] < INF:
			s += 1.0 - smoothstep(0.0, rock_meters, rock_distance[k])
		source[k] = clampf(s, 0.0, 1.0)


## Recomputes the sources after a change of the scales or rock_meters.
func refresh_sources() -> void:
	_sources()


## Advances the foam by dt seconds, in substeps that keep the Courant
## number at or below max_courant.
func step(dt: float) -> void:
	var n := Advection.substeps(max_speed, dt, spacing, max_courant)
	substeps_last = n
	var h := dt / n
	var keep := exp(-h / decay_seconds)
	for s in n:
		foam = Advection.step_scalars(foam, size, spacing, velocities, h, backtrace, 0.0, mask)
		for k in foam.size():
			if mask[k] == 0:
				continue
			var f := foam[k] * keep
			f += source[k] * (1.0 - f) * (h / rise_seconds)
			foam[k] = clampf(f, 0.0, 1.0)
	steps += 1


## Channel map, RGBA8, one texel per node: R, G = velocity (FlowMap's
## encoding with range max_speed), B = wet weight, A = distance to the
## nearest stone / rock_meters (255 = rock_meters or more).
func channel_image() -> Image:
	var data := PackedByteArray()
	data.resize(4 * size.x * size.y)
	for k in velocities.size():
		var rg := FlowMap.encode_velocity(velocities[k], max_speed)
		data[4 * k] = rg.x
		data[4 * k + 1] = rg.y
		data[4 * k + 2] = roundi(255.0 * wet[k])
		data[4 * k + 3] = roundi(255.0 * clampf(rock_distance[k] / rock_meters, 0.0, 1.0)) if rock_distance[k] < INF else 255
	return Image.create_from_data(size.x, size.y, false, Image.FORMAT_RGBA8, data)


## Foam bytes, RG8, one texel per node: R = foam density, G = source.
func foam_bytes() -> PackedByteArray:
	var data := PackedByteArray()
	data.resize(2 * size.x * size.y)
	for k in foam.size():
		data[2 * k] = roundi(255.0 * foam[k])
		data[2 * k + 1] = roundi(255.0 * source[k])
	return data


## Bilinear foam density at a point (Terrain x, z); 0 outside the grid.
func foam_at(p: Vector2) -> float:
	var g := grid_coordinates(p)
	if g.x < 0.0 or g.y < 0.0 or g.x > size.x - 1 or g.y > size.y - 1:
		return 0.0
	return Advection.sample_scalar(foam, size, g.x, g.y)


## Total foam (Σ F · Δ²), m².
func total_foam() -> float:
	var total := 0.0
	for f in foam:
		total += f
	return total * spacing * spacing
