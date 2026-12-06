class_name TriggerCurve
extends RefCounted
## One number for the shape of the trigger curve: its slope at the start
## (Lesson 33, README section 3.4).
##
## How the files relate:
##   TriggerResponse (Lesson 14)    maps the trigger through a Curve
##                                  resource; data/input/trigger_curve.tres
##                                  holds two points, (0, 0) and (1, 1)
##   TriggerCurve (this file)       reads and writes the tangents of such a
##                                  two-point curve from one number
##   GameSettings                   calls set_start_slope() when the slider
##                                  "start slope" moves
##
## A Curve between two points is a cubic. Godot places the inner control
## points a third of the way along x, so x moves at a constant rate and y
## is the cubic Hermite polynomial with end slopes k0 and k1:
##
##   c(t) = (2t^3 - 3t^2 + 1)·0 + (t^3 - 2t^2 + t)·k0 + (-2t^3 + 3t^2)·1 + (t^3 - t^2)·k1
##
## The t^3 coefficient is k0 + k1 - 2. With k1 = 2 - k0 it vanishes and
## the cubic falls to a parabola:
##
##   c(t) = k0·t + (1 - k0)·t^2        c'(t) = k0 + 2(1 - k0)t
##
## c'(t) >= 0 on [0, 1] for k0 in [0, 2], so the curve never turns back.
## Lesson 14's curve, 0.5 t (1 + t), is k0 = 0.5. k0 = 1 is the straight
## line, k0 = 0 starts flat (fine control near rest), k0 = 2 starts steep.
##
##   1 |            ...--''     k0 = 2
##     |        .-''   ..--''   k0 = 1
##     |     .-'   ..-'   .-'   k0 = 0.5 (Lesson 14)
##     |   .'  ..-'    .-'
##     | .' .-'    ..-'         k0 = 0
##   0 |'.-'___..--'_________  t
##     0                     1

const MIN_SLOPE := 0.0
const MAX_SLOPE := 2.0


## The parabola's value at t for start slope k0.
static func value(k0: float, t: float) -> float:
	return k0 * t + (1.0 - k0) * t * t


## True when `curve` has the two points this file writes: (0, 0) and
## (1, 1). The tangents are not checked.
static func is_two_point(curve: Curve) -> bool:
	if curve == null or curve.point_count != 2:
		return false
	return curve.get_point_position(0).is_equal_approx(Vector2.ZERO) and curve.get_point_position(1).is_equal_approx(Vector2.ONE)


## True when `curve` is the parabola of this file: the two points, and an
## end slope equal to 2 minus the start slope.
##
## Q: Why check the tangents as well as the points?
## A: Two points with other tangents make a cubic, not the parabola. A
##    curve with points (0, 0), (1, 1) and both tangents 0.5 has no single
##    start slope that describes it; reading 0.5 from it would put a
##    slider value on a curve of another shape.
static func is_parabola(curve: Curve) -> bool:
	if not is_two_point(curve):
		return false
	return is_equal_approx(curve.get_point_left_tangent(1), 2.0 - curve.get_point_right_tangent(0))


## The start slope k0 of the parabola; 1.0 (the straight line) for no
## curve; NAN for a curve of another form (other points, or two points
## with tangents that do not add up to 2).
static func start_slope(curve: Curve) -> float:
	if curve == null:
		return 1.0
	if not is_parabola(curve):
		return NAN
	return curve.get_point_right_tangent(0)


## Makes `curve` the parabola with start slope k0: two points, tangents
## k0 at the start and 2 - k0 at the end. A curve with other points is
## cleared first; a two-point curve keeps its points and gets both
## tangents.
static func set_start_slope(curve: Curve, k0: float) -> void:
	var slope := clampf(k0, MIN_SLOPE, MAX_SLOPE)
	if not is_two_point(curve):
		curve.clear_points()
		curve.add_point(Vector2.ZERO)
		curve.add_point(Vector2.ONE)
	curve.set_point_right_tangent(0, slope)
	curve.set_point_left_tangent(1, 2.0 - slope)
