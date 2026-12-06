class_name HandleMath
extends RefCounted
## Lesson 31: the geometry of dragging a handle with the mouse.
##
## How the files relate:
##   addons/walkingexp_tools/*_gizmo_plugin.gd   the editor's gizmos; they
##                     receive a Camera3D and a screen position, turn them
##                     into a ray, and call these functions
##   rock_handles.gd, terrain_handles.gd         map a point found here to a
##                     parameter of a Resource (a radius, a height)
## Nothing here touches the editor, a node or a Resource, so the tests call
## every function headless (game/tests/test_31_handle_math.gd).
##
## A mouse position does not name a point in 3D. It names a ray: every
## point the camera shows under the cursor. A handle constrains the drag to
## a line (a radius along an axis) or to a plane (a center moving parallel
## to the screen), and the dragged point is where the ray meets that
## constraint. Two constructions cover every handle of this lesson:
##   closest_on_line()  the point of a line nearest to the ray (README P2)
##   ray_plane()        where the ray crosses a plane (README P3)
## Points are Vector3 (32-bit floats); the parameters are float (64-bit).


## Returns s, the position along the line A + s û (û = line_direction
## normalized) of the point nearest to the ray B + t v. NAN when the line
## and the ray are parallel (no unique nearest point).
##
## Q: Where does the formula come from?
## A: Write P(s) = A + s u and Q(t) = B + t v, with w = A − B. The squared
##    distance |P(s) − Q(t)|² is smallest where its derivatives in s and t
##    vanish, which means P − Q is perpendicular to both directions:
##        u · (w + s u − t v) = 0
##        v · (w + s u − t v) = 0
##    With a = u·u, b = u·v, c = v·v, d = u·w, e = v·w this is
##        a s − b t = −d
##        b s − c t = −e
##    and Cramer's rule gives s = (b e − c d) / (a c − b²). README P2 asks
##    you to derive it; the denominator is |u|²|v|² − (u·v)² = |u × v|²,
##    zero when, and only when, the directions are parallel.
##
## Q: Why ignore that a ray has t ≥ 0?
## A: The nearest point of the infinite line is what the hand means even
##    when it lies "behind" the camera's near plane, which happens when the
##    axis points almost at the viewer. The gizmo keeps such values; the
##    parallel case alone has no answer.
static func closest_on_line(ray_origin: Vector3, ray_direction: Vector3, line_origin: Vector3, line_direction: Vector3) -> float:
	var u := line_direction.normalized()
	var v := ray_direction
	var w := line_origin - ray_origin
	var a := 1.0
	var b := float(u.dot(v))
	var c := float(v.dot(v))
	var d := float(u.dot(w))
	var e := float(v.dot(w))
	var denominator := a * c - b * b
	# Q: Why compare with a tolerance relative to c?
	# A: The denominator scales with |v|², and v need not be normalized
	#    (a ray brought into a scaled frame keeps its scale). Relative to
	#    c it is sin² of the angle between line and ray.
	if denominator <= 1e-10 * c:
		return NAN
	return (b * e - c * d) / denominator


## The point where the ray B + t v crosses the plane through plane_point
## with normal n. Vector3(NAN, NAN, NAN) when the ray runs parallel to the
## plane or meets it behind its origin (t < 0).
##
## Q: How is t found?
## A: Points X of the plane satisfy n · (X − plane_point) = 0. Substitute
##    X = B + t v: n · (B − plane_point) + t (n · v) = 0, so
##        t = n · (plane_point − B) / (n · v).
static func ray_plane(ray_origin: Vector3, ray_direction: Vector3, plane_point: Vector3, plane_normal: Vector3) -> Vector3:
	var along := float(plane_normal.dot(ray_direction))
	if absf(along) <= 1e-9 * plane_normal.length() * ray_direction.length():
		return Vector3(NAN, NAN, NAN)
	var t := float(plane_normal.dot(plane_point - ray_origin)) / along
	if t < 0.0:
		return Vector3(NAN, NAN, NAN)
	return ray_origin + ray_direction * t


## The ray (origin, direction) expressed in another frame: `to_frame` maps
## world points into that frame, for example node.global_transform
## .affine_inverse(). Returns [origin, direction].
##
## Q: Why transform the direction with the basis alone?
## A: A direction is a difference of two points. The translation cancels
##    in the difference and the basis remains.
##
## Q: In which units does closest_on_line() then return s?
## A: In the frame's units. The line (its origin and unit direction) is
##    given in the frame, and the ray's origin and direction are carried
##    into the same frame, so s counts frame units along the line: a radius
##    inside an SdfTransform of scale 0.5 comes out in the child's units.
##    The length of the carried direction plays no part. Replacing v by
##    k v multiplies the numerator and the denominator of s by k² (README
##    P2(d)), so the direction may stay unnormalized.
static func ray_in_frame(to_frame: Transform3D, ray_origin: Vector3, ray_direction: Vector3) -> Array:
	return [to_frame * ray_origin, to_frame.basis * ray_direction]


## Handle values are rounded to this step, in meters (1 mm).
const SNAP := 0.001


## v rounded to SNAP; a Vector3 component by component.
##
## Q: Why round at all?
## A: The ray arrives as 32-bit floats. A drag that should give 14 m gives
##    14.0000009 m (measured, README P8(b)), and the editor saves that
##    digit string into the .tres. A millimeter is far below what a hand places
##    with a mouse and keeps the saved files readable.
static func snap(v: Variant) -> Variant:
	if v is Vector3:
		return (v as Vector3).snapped(Vector3.ONE * SNAP)
	return snappedf(v, SNAP)


## True when v is a usable point (no NAN component).
static func is_point(v: Vector3) -> bool:
	return not (is_nan(v.x) or is_nan(v.y) or is_nan(v.z))


## Points of a closed polyline around `center` in the plane of the unit
## vectors `axis_u` and `axis_v`, with radii ru and rv (an ellipse; a
## circle when ru = rv), as segment pairs for EditorNode3DGizmo.add_lines():
## [p0, p1, p1, p2, ...]. Used to draw primitive outlines.
static func ellipse_segments(center: Vector3, axis_u: Vector3, axis_v: Vector3, ru: float, rv: float, segments: int = 32) -> PackedVector3Array:
	var points := PackedVector3Array()
	var previous := center + axis_u * ru
	for i in range(1, segments + 1):
		var angle := TAU * i / segments
		var next := center + axis_u * (ru * cos(angle)) + axis_v * (rv * sin(angle))
		points.append(previous)
		points.append(next)
		previous = next
	return points
