@tool
class_name ValleyHeightField
extends HeightField
## Lesson 25: Lesson 01's height field with a meandering valley carved into
## it, so that water running downhill travels the length of the terrain
## instead of stopping in a ripple pit after a few meters (Lesson 24 O1).
##
## How the files relate:
##   HeightField (height_field.gd)   the tilt, the mound and the ripples;
##                                   this class calls them through super()
##   data/terrain/valley_height_field.tres   the values; assigned to the
##                                   Terrain only in the Lesson 25 scene, so
##                                   the scenes of Lessons 00-24 keep
##                                   sandbox_height_field.tres
##   Terrain, HeightFieldMesh, SurfaceFlow   call height() and gradient()
##                                   and never see the difference
##
## The valley. Its axis is the curve z = c(x) = z0 + A sin(k x + φ). The
## offset of a point from the axis, measured along z and in units of the
## half width r, is d = (z − c(x)) / r. A weight
##     w(d) = (1 − d²)³   for |d| < 1,   0 outside
## is 1 on the axis and falls to 0 at the valley's rim with zero slope and
## zero curvature (w' = w'' = 0 at |d| = 1). The height is a blend between
## the base terrain b(p) and a floor f(x) = f0 + s x + a sin(k_f x) that
## falls toward −x (s > a k_f):
##     h(p) = b(p) + w(d) · (f(x) − b(p)).
## Outside the band |d| < 1 the terrain is Lesson 01's, bit for bit.
##
## Q: Why is the axis a valley floor and not a ridge?
## A: Across the valley (x fixed), near d = 0, w ≈ 1 − 3d², so
##        h ≈ f + 3 d² (b − f).
##    Where the floor lies below the base terrain (b − f > 0) this is a
##    parabola that opens upward: a trough. README P1 asks for the
##    curvature; the .tres keeps b − f ≥ 1 m along the whole axis.
##
## Q: Why does water on the axis keep running instead of stopping in a pit?
## A: On the axis h = f(x), whose slope f'(x) = s + a k_f cos(k_f x) stays
##    positive while a k_f < s: it falls toward −x everywhere, and across
##    the axis h rises on both sides.
##    No point of the axis is a local minimum, so no pit can catch the
##    water there (README P1(c)).

@export_group("Valley")
## Half width r of the valley, measured along z, in meters. 0 turns the
## valley off: the terrain is then the base HeightField, bit for bit.
@export_range(0.0, 64.0) var valley_half_width: float = 12.0:
	set(value):
		valley_half_width = value
		emit_changed()
## z of the axis where the meander crosses its mean line (z0), meters.
@export var valley_center_z: float = -42.0:
	set(value):
		valley_center_z = value
		emit_changed()
## Amplitude A of the meander along z, meters.
@export var meander_amplitude: float = 5.0:
	set(value):
		meander_amplitude = value
		emit_changed()
## Wavelength of the meander along x, meters (k = 2π / wavelength).
@export_range(1.0, 1000.0) var meander_wavelength: float = 64.0:
	set(value):
		meander_wavelength = value
		emit_changed()
## Phase φ of the meander, radians.
@export var meander_phase: float = 0.0:
	set(value):
		meander_phase = value
		emit_changed()
## Height f0 of the valley floor at x = 0, meters.
@export var floor_height: float = -0.9:
	set(value):
		floor_height = value
		emit_changed()
## Slope s of the floor: rise per meter toward +x. Positive values make the
## water run toward −x.
@export var floor_slope: float = 0.05:
	set(value):
		floor_slope = value
		emit_changed()
## Amplitude a of a sinusoidal undulation of the floor along x, meters: the
## floor alternates between steeper reaches (riffles) and flatter ones
## (pools). The floor keeps falling toward −x while a · 2π / wavelength < s.
@export var floor_step_height: float = 0.05:
	set(value):
		floor_step_height = value
		emit_changed()
## Wavelength of the undulation along x, meters.
@export_range(1.0, 1000.0) var floor_step_wavelength: float = 16.0:
	set(value):
		floor_step_wavelength = value
		emit_changed()


## z of the valley axis at x.
func axis_z(x: float) -> float:
	return valley_center_z + meander_amplitude * sin(_meander_k() * x + meander_phase)


## The world point (x, f(x), c(x)) on the valley floor's axis.
func axis_point(x: float) -> Vector3:
	return Vector3(x, floor_at(x), axis_z(x))


## The floor f(x) = f0 + s x + a sin(k_f x), k_f = 2π / floor_step_wavelength.
func floor_at(x: float) -> float:
	return floor_height + floor_slope * x + floor_step_height * sin(TAU / floor_step_wavelength * x)


## f'(x): the slope of the floor along x.
func floor_slope_at(x: float) -> float:
	var k := TAU / floor_step_wavelength
	return floor_slope + floor_step_height * k * cos(k * x)


## The blend weight w at p: 1 on the axis, 0 outside the valley.
func valley_weight(p: Vector2) -> float:
	if valley_half_width <= 0.0:
		return 0.0
	var d := (p.y - axis_z(p.x)) / valley_half_width
	if absf(d) >= 1.0:
		return 0.0
	var one_minus := 1.0 - d * d
	return one_minus * one_minus * one_minus


func height(p: Vector2) -> float:
	var base := super(p)
	var w := valley_weight(p)
	if w == 0.0:
		return base
	return base + w * (floor_at(p.x) - base)


## Q: How is the gradient of the blend found?
## A: The product rule on b + w (f − b):
##        ∇h = ∇b + w (∇f − ∇b) + (f − b) ∇w.
##    ∇f = (f'(x), 0). w depends on p only through d, so ∇w = w'(d) ∇d with
##        w'(d) = −6 d (1 − d²)²    (chain rule on (1 − d²)³)
##        ∇d = (−c'(x), 1) / r,     c'(x) = A k cos(k x + φ).
##    tests/test_25_water_math.gd compares this with central differences.
func gradient(p: Vector2) -> Vector2:
	var base_gradient := super(p)
	if valley_half_width <= 0.0:
		return base_gradient
	var k := _meander_k()
	var d := (p.y - axis_z(p.x)) / valley_half_width
	if absf(d) >= 1.0:
		return base_gradient
	var one_minus := 1.0 - d * d
	var w := one_minus * one_minus * one_minus
	var dw := -6.0 * d * one_minus * one_minus
	var slope_of_axis := meander_amplitude * k * cos(k * p.x + meander_phase)
	var grad_d := Vector2(-slope_of_axis, 1.0) / valley_half_width
	var base := super.height(p)
	var floor_gradient := Vector2(floor_slope_at(p.x), 0.0)
	return base_gradient + w * (floor_gradient - base_gradient) + (floor_at(p.x) - base) * dw * grad_d


func _meander_k() -> float:
	return TAU / meander_wavelength
