class_name TerrainHandles
extends RefCounted
## Lesson 31: handles that edit a HeightField (Lesson 01) and a
## ValleyHeightField (Lesson 25) from the 3D view.
##
## How the files relate:
##   HeightField, ValleyHeightField (src/terrain/)   read here; the gizmo
##                         writes the values
##   handle_math.gd        the ray constructions
##   addons/walkingexp_tools/terrain_gizmo_plugin.gd   draws points() and
##                         guide_lines(), calls value_from_ray() while a
##                         handle is dragged
##   game/tests/test_31_handle_math.gd   round trips
##
## All points are in the Terrain node's local frame, which is the field's
## frame: the Terrain draws the vertex (x, h(x, z), z) at local (x, ·, z)
## (terrain.gd, _build_arrays()). The handles and what dragging does:
##   MOUND_HEIGHT   at the peak (0, h(0, 0), 0); moves up and down
##   MOUND_RADIUS   at (σ, h(σ, 0), 0); moves in the horizontal plane;
##                  σ = distance from the y axis
##   VALLEY_CENTER  on the valley axis at x = 0; moves along z
##   VALLEY_WIDTH   at the valley's rim at x = 0; moves along z;
##                  r = distance from the axis

enum Id { MOUND_HEIGHT, MOUND_RADIUS, VALLEY_CENTER, VALLEY_WIDTH }

const NAMES: Array[String] = ["mound height", "mound radius", "valley center z", "valley half width"]
const PROPERTIES: Array[StringName] = [&"mound_height", &"mound_radius", &"valley_center_z", &"valley_half_width"]
## The export ranges of the properties (height_field.gd,
## valley_height_field.gd). The half width keeps 1 m so that its handle
## never lands on the center handle (0 would turn the valley off).
const RADIUS_RANGE := Vector2(1.0, 200.0)
const HALF_WIDTH_RANGE := Vector2(1.0, 64.0)
## Guide lines float this far above the ground so the terrain does not hide them.
const LIFT := 0.15


## The handles this field offers.
static func ids_of(field: HeightField) -> Array[Id]:
	if field is ValleyHeightField:
		return [Id.MOUND_HEIGHT, Id.MOUND_RADIUS, Id.VALLEY_CENTER, Id.VALLEY_WIDTH]
	return [Id.MOUND_HEIGHT, Id.MOUND_RADIUS]


## Where handle `id` is drawn, in the Terrain's frame.
static func point(field: HeightField, id: Id) -> Vector3:
	match id:
		Id.MOUND_HEIGHT:
			return _on_ground(field, 0.0, 0.0)
		Id.MOUND_RADIUS:
			return _on_ground(field, field.mound_radius, 0.0)
		Id.VALLEY_CENTER:
			var valley := field as ValleyHeightField
			return _on_ground(field, 0.0, valley.axis_z(0.0))
		Id.VALLEY_WIDTH:
			var valley := field as ValleyHeightField
			return _on_ground(field, 0.0, valley.axis_z(0.0) + valley.valley_half_width)
	return Vector3.ZERO


static func _on_ground(field: HeightField, x: float, z: float) -> Vector3:
	return Vector3(x, field.height(Vector2(x, z)), z)


## The new value of the handle's property that the ray (in the Terrain's
## frame) asks for, or null when the ray gives no answer.
static func value_from_ray(field: HeightField, id: Id, ray_origin: Vector3, ray_direction: Vector3) -> Variant:
	var start := point(field, id)
	match id:
		Id.MOUND_HEIGHT:
			var s := HandleMath.closest_on_line(ray_origin, ray_direction, start, Vector3.UP)
			if is_nan(s):
				return null
			return HandleMath.snap(mound_height_for(field, start.y + s))
		Id.MOUND_RADIUS:
			var hit := HandleMath.ray_plane(ray_origin, ray_direction, start, Vector3.UP)
			if not HandleMath.is_point(hit):
				return null
			return HandleMath.snap(clampf(Vector2(hit.x, hit.z).length(), RADIUS_RANGE.x, RADIUS_RANGE.y))
		Id.VALLEY_CENTER:
			var s := HandleMath.closest_on_line(ray_origin, ray_direction, start, Vector3.BACK)
			if is_nan(s):
				return null
			return HandleMath.snap((field as ValleyHeightField).valley_center_z + s)
		Id.VALLEY_WIDTH:
			var axis := point(field, Id.VALLEY_CENTER)
			var s := HandleMath.closest_on_line(ray_origin, ray_direction, axis, Vector3.BACK)
			if is_nan(s):
				return null
			return HandleMath.snap(clampf(absf(s), HALF_WIDTH_RANGE.x, HALF_WIDTH_RANGE.y))
	return null


## The mound height that puts the ground at the origin at height y.
##
## Q: Why can the height at the origin be solved for in one step?
## A: At p = 0 the mound term is mound_height · e⁰ = mound_height, the
##    ripple term R sin(0) cos(0) is 0, and the tilt term is 0. For a
##    ValleyHeightField h = b + w (f − b) = (1 − w) b + w f, so h(0)
##    depends on mound_height with slope c = 1 − w(0) (README P4). The
##    height is linear in mound_height, and one step of Newton's method
##    is exact: m' = m + (y − h(0)) / c.
static func mound_height_for(field: HeightField, y: float) -> float:
	var c := mound_coefficient(field)
	if c < 1e-6:
		return field.mound_height
	return field.mound_height + (y - field.height(Vector2.ZERO)) / c


## ∂h(0, 0) / ∂mound_height: 1 for Lesson 01's field, 1 − w(0) inside a
## valley.
static func mound_coefficient(field: HeightField) -> float:
	if field is ValleyHeightField:
		return 1.0 - (field as ValleyHeightField).valley_weight(Vector2.ZERO)
	return 1.0


## Guide lines in the Terrain's frame, as segment pairs: the ring of radius
## σ around the mound (where its slope is steepest, Lesson 01 P6), a
## vertical tick at the peak, and for a valley its axis and two rims across
## the terrain's width `size_meters`.
static func guide_lines(field: HeightField, size_meters: float) -> PackedVector3Array:
	var lines := PackedVector3Array()
	var half := size_meters * 0.5
	var lift := Vector3(0, LIFT, 0)
	var ring := 64
	var previous := _on_ground(field, field.mound_radius, 0.0) + lift
	for i in range(1, ring + 1):
		var angle := TAU * i / ring
		var next := _on_ground(field, field.mound_radius * cos(angle), field.mound_radius * sin(angle)) + lift
		lines.append(previous)
		lines.append(next)
		previous = next
	var peak := _on_ground(field, 0.0, 0.0)
	lines.append(peak)
	lines.append(peak + Vector3(0, 3, 0))
	if field is ValleyHeightField:
		var valley := field as ValleyHeightField
		for offset in [-valley.valley_half_width, 0.0, valley.valley_half_width]:
			var steps := 64
			var last := Vector3.ZERO
			for i in steps + 1:
				var x := -half + size_meters * i / steps
				var z: float = clampf(valley.axis_z(x) + offset, -half, half)
				var p := _on_ground(field, x, z) + lift
				if i > 0:
					lines.append(last)
					lines.append(p)
				last = p
	return lines
