class_name Advection
extends RefCounted
## Semi-Lagrangian advection on a regular grid (Lesson 25).
##
## How the files relate:
##   FoamField (foam_field.gd)     carries the foam density down the stream
##                                 with step_scalars()
##   FlowPhases (flow_phases.gd)   the flow-map shader's shortcut: one step of
##                                 length τ from the identity, redone every
##                                 period
##   tests/test_25_water_math.gd   uniform flow and rotation against their
##                                 exact solutions
##   tools/godot/flowing_water.gd  errors, blur and the Courant number
##
## The problem. A quantity q (a foam density, or the texture coordinate a
## pixel shows) is carried by a velocity field u without changing along the
## way:
##     ∂q/∂t + u · ∇q = 0.
## Its solution is constant along the paths of the water: q(p, t + Δt)
## equals q at the point the water at p came from, Δt seconds earlier.
##
## The semi-Lagrangian step (Stam, "Stable Fluids", 1999):
##     1. for each grid node p, trace backward: the departure point
##        x = p − ∫ u dt over Δt (EULER: x = p − u(p) Δt; MIDPOINT: half a
##        step back, then the full step with the velocity found there);
##     2. q_new(p) = q_old(x), read by bilinear interpolation.
## No value is ever larger than the largest old value (step 2 is a weighted
## mean with weights in [0, 1]), so the step cannot blow up for any Δt. What
## Δt does control is accuracy: README P5–P7 and O6–O7.
##
## Grid layout. Node (i, j) sits at origin + (i, j) · spacing, i along x,
## j along z (a Vector2's y holds z, as in Lesson 01). Arrays are row-major:
## index = j · size.x + i.

enum Backtrace {EULER, MIDPOINT}
const BACKTRACE_NAMES: Array[String] = ["Euler", "midpoint"]


## The Courant number C = |u| Δt / Δx: how many cells the water crosses in
## one step.
static func courant(speed: float, dt: float, spacing: float) -> float:
	return speed * dt / spacing


## The number of equal substeps that keep C at or below max_courant.
##
## Q: Why limit C if the step is stable for every Δt?
## A: The backtrace reads u only at p (EULER) or at p and one midpoint. A
##    departure point several cells away skips the velocities in between:
##    in a bend, the traced path cuts the corner. Keeping C ≤ 1 means the
##    trace never jumps over a cell whose velocity it did not see (README
##    P6).
static func substeps(max_speed: float, dt: float, spacing: float, max_courant: float) -> int:
	if max_courant <= 0.0:
		return 1
	return maxi(1, ceili(courant(max_speed, dt, spacing) / max_courant - 1e-9))


## The departure point of the water that reaches p after dt, for a velocity
## given as a Callable (Vector2) -> Vector2.
static func departure(p: Vector2, dt: float, velocity: Callable, backtrace: Backtrace) -> Vector2:
	var u: Vector2 = velocity.call(p)
	if backtrace == Backtrace.EULER:
		return p - u * dt
	# Q: Why is the midpoint rule more accurate?
	# A: Euler uses the velocity at the end of the path for the whole step;
	#    in a rotation it always steps along the tangent, which leads off
	#    the circle by about ½ (ω Δt)² r per step (README P5). The midpoint
	#    rule uses the velocity halfway along, where the path's direction is
	#    the average of its directions at the two ends; the error per step
	#    falls to the order Δt³.
	var half: Vector2 = velocity.call(p - u * (0.5 * dt))
	return p - half * dt


## Bilinear interpolation of a scalar grid at grid coordinates (gx, gy),
## clamped to the grid.
static func sample_scalar(values: PackedFloat32Array, size: Vector2i, gx: float, gy: float) -> float:
	var x := clampf(gx, 0.0, size.x - 1.0)
	var y := clampf(gy, 0.0, size.y - 1.0)
	var i := mini(int(x), size.x - 2)
	var j := mini(int(y), size.y - 2)
	var fx := x - i
	var fy := y - j
	var k := j * size.x + i
	var top := lerpf(values[k], values[k + 1], fx)
	var bottom := lerpf(values[k + size.x], values[k + size.x + 1], fx)
	return lerpf(top, bottom, fy)


## Bilinear interpolation of a vector grid; see sample_scalar().
static func sample_vector(values: PackedVector2Array, size: Vector2i, gx: float, gy: float) -> Vector2:
	var x := clampf(gx, 0.0, size.x - 1.0)
	var y := clampf(gy, 0.0, size.y - 1.0)
	var i := mini(int(x), size.x - 2)
	var j := mini(int(y), size.y - 2)
	var fx := x - i
	var fy := y - j
	var k := j * size.x + i
	var top := values[k].lerp(values[k + 1], fx)
	var bottom := values[k + size.x].lerp(values[k + size.x + 1], fx)
	return top.lerp(bottom, fy)


## One step for a field of texture coordinates X (the point whose texture
## each node shows). Returns the new field.
##
## Q: What happens where the departure point lies outside the grid?
## A: Nothing upstream is known. The step assumes that outside the grid the
##    field continues with slope 1 (X(q) = X(q_edge) + q − q_edge), which is
##    true for the field at the start, X(p) = p, and stays true for uniform
##    flow. In a curved flow the inflow edge then shows an error that the
##    flow carries inward (README O6).
static func step_coordinates(coordinates: PackedVector2Array, size: Vector2i, origin: Vector2, spacing: float,
		velocity: Callable, dt: float, backtrace: Backtrace) -> PackedVector2Array:
	var result := PackedVector2Array()
	result.resize(coordinates.size())
	for j in size.y:
		for i in size.x:
			var p := origin + Vector2(i, j) * spacing
			var x := departure(p, dt, velocity, backtrace)
			var g := (x - origin) / spacing
			var inside := Vector2(clampf(g.x, 0.0, size.x - 1.0), clampf(g.y, 0.0, size.y - 1.0))
			result[j * size.x + i] = sample_vector(coordinates, size, inside.x, inside.y) + (g - inside) * spacing
	return result


## One step for a scalar field, with the velocity given per node (bilinear
## between nodes). Departure points outside the grid read outside_value.
## Nodes whose mask entry is 0 are skipped (they keep outside_value); an
## empty mask means every node.
static func step_scalars(values: PackedFloat32Array, size: Vector2i, spacing: float,
		velocities: PackedVector2Array, dt: float, backtrace: Backtrace,
		outside_value: float = 0.0, mask: PackedByteArray = PackedByteArray()) -> PackedFloat32Array:
	var result := PackedFloat32Array()
	result.resize(values.size())
	result.fill(outside_value)
	var use_mask := not mask.is_empty()
	# Velocities in cells per second, so that the backtrace runs in grid
	# coordinates.
	var scale := dt / spacing
	for j in size.y:
		for i in size.x:
			var k := j * size.x + i
			if use_mask and mask[k] == 0:
				continue
			var u := velocities[k] * scale
			var g := Vector2(i, j) - u
			if backtrace == Backtrace.MIDPOINT:
				var mid := Vector2(i, j) - 0.5 * u
				g = Vector2(i, j) - sample_vector(velocities, size, mid.x, mid.y) * scale
			if g.x < 0.0 or g.y < 0.0 or g.x > size.x - 1.0 or g.y > size.y - 1.0:
				result[k] = outside_value
			else:
				result[k] = sample_scalar(values, size, g.x, g.y)
	return result
