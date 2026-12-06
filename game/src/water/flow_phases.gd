class_name FlowPhases
extends RefCounted
## The two-phase flow-map technique of Lesson 25 on the CPU: the same
## formulas as shaders/water/stream_water.gdshader, for tests, tools and
## the HUD. Change both copies together.
##
## How the files relate:
##   shaders/water/stream_water.gdshader   flow_phase(), flow_weights() and
##                                         the sample offsets, per pixel
##   tests/test_25_water_math.gd           checks the weights and offsets
##   tools/godot/flowing_water.gd          measures stretching and contrast
##
## The idea (README section 3.3). A texture carried by a flow u is sampled
## at the point the water came from: p − u τ after a time τ. That point
## drifts farther from p as τ grows, and where u varies the pattern
## stretches. So τ is reset every period T. A reset is a jump; to hide it,
## two copies of the pattern run half a period apart, and each is faded
## out at its own reset:
##     phase_k(t) = fract(t / T + k / 2)              k = 0, 1
##     τ_k        = (phase_k − 1/2) T                 from −T/2 to +T/2
##     w_0        = 1 − |2 phase_0 − 1|,   w_1 = 1 − w_0
## w_0 is 0 at the moment phase_0 jumps from 1 back to 0, and w_1 is 0 when
## phase_1 jumps. The sum is 1 at every time.


## fract(t / T + offset), in [0, 1).
static func phase(time: float, period: float, offset: float = 0.0) -> float:
	return fposmod(time / period + offset, 1.0)


## (w_0, w_1): the weight of each copy at a time.
static func weights(time: float, period: float) -> Vector2:
	var w0 := 1.0 - absf(2.0 * phase(time, period, 0.0) - 1.0)
	return Vector2(w0, 1.0 - w0)


## τ = (phase − 1/2) T: the time over which a copy has been carried.
##
## Q: Why subtract 1/2?
## A: The copy then moves from p + u T/2 through p to p − u T/2 during one
##    period, instead of from p to p − u T. The largest distance from the
##    unshifted pattern, where the stretching is worst, is halved, and it
##    falls at phase 0 and 1, where the copy's weight is 0 (README P3).
static func carried_time(phase_value: float, period: float) -> float:
	return (phase_value - 0.5) * period


## The point whose pattern a copy shows at p: p − u τ.
static func sample_point(p: Vector2, velocity: Vector2, phase_value: float, period: float) -> Vector2:
	return p - velocity * carried_time(phase_value, period)


## Q: Why does the sum of two weighted normal-map samples look flatter in
##    the middle of the cross-fade?
## A: Two independent patterns with weights w_0 and w_1 add to a pattern
##    whose amplitude (standard deviation) is √(w_0² + w_1²) times the
##    amplitude of one: 1 at w = (1, 0), 1/√2 ≈ 0.71 at w = (1/2, 1/2).
##    Dividing the blended slopes by this factor restores the contrast
##    (README P4).
static func contrast(w: Vector2) -> float:
	return sqrt(w.x * w.x + w.y * w.y)


## The largest relative stretch of the pattern a copy shows, |τ| times the
## largest singular value of ∇u: the Jacobian of p ↦ p − u(p) τ is
## I − τ ∇u (README P3).
static func stretch(phase_value: float, period: float, largest_gradient: float) -> float:
	return absf(carried_time(phase_value, period)) * largest_gradient


## The longest period for which no copy stretches by more than the
## fraction `limit` where u changes by `largest_gradient` m/s per meter
## (a gradient in 1/s): (T/2) · ‖∇u‖ ≤ limit.
static func longest_period(limit: float, largest_gradient: float) -> float:
	return 2.0 * limit / maxf(largest_gradient, 1e-9)
