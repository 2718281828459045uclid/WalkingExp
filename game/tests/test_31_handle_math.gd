extends SceneTree
## Lesson 31: the math behind the editor's handles, headless. No editor
## class is involved: HandleMath, RockHandles and TerrainHandles are plain
## classes, and the gizmo plugins only pass them a ray.
##   1. HandleMath: closest_on_line() and ray_plane() on cases worked by
##      hand, their parallel cases (NAN), an unnormalized ray direction,
##      ray_in_frame() through a scaled frame, s independent of the
##      direction's length, snap().
##   2. Rock round trips: for every primitive kind (sphere, ellipsoid, box,
##      capsule, torus) inside an SdfTransform with rotation and scale, and
##      a node transform with rotation and translation, every handle:
##      parameter → handle position → camera ray through it → parameter.
##      A ray through the current handle gives the current value; a ray
##      along a size line or parallel to a drag plane gives null; a size
##      dragged through the center gives its magnitude; MIN_SIZE holds.
##   3. Handle lists of the project's rocks: the cairn 18 handles, the
##      boulder pile 36 (tor_boulder.tres reached twice, one object), the
##      climbing face 12; the same tree gives the same order twice.
##   4. mound_height_for() without a ray, with the origin inside the
##      valley: one Newton step gives the target back to 64-bit rounding.
##      Terrain round trips on Lesson 01's field and Lesson 25's valley,
##      with the Terrain node moved and turned: mound height (also with
##      the origin inside the valley, where ∂h/∂m = 1 − w(0) < 1), mound
##      radius, valley center, valley half width, compared after both
##      values are snapped to 1 mm; clamping to the export ranges.
## Run: Godot --headless --path game -s res://tests/test_31_handle_math.gd

const TRIALS := 8

var _failures := 0
var _random := RandomNumberGenerator.new()


func _initialize() -> void:
	_random.seed = 31
	_check_handle_math()
	_check_rock_round_trips()
	_check_rock_lists()
	_check_terrain_round_trips()
	print("test_31_handle_math: %s" % ("ok" if _failures == 0 else "%d failure(s)" % _failures))
	quit(0 if _failures == 0 else 1)


# 1. HandleMath.
func _check_handle_math() -> void:
	# The line is the x axis; the ray comes down at x = 3, 5 m above it.
	var s := HandleMath.closest_on_line(Vector3(3, 5, 0), Vector3.DOWN, Vector3.ZERO, Vector3.RIGHT)
	_expect(is_equal_approx(s, 3.0), "closest_on_line: ray down at x = 3 meets the x axis at s = 3 (got %f)" % s)
	var s2 := HandleMath.closest_on_line(Vector3(3, 5, 2), Vector3(0, -2, 0), Vector3(1, 0, 0), Vector3(4, 0, 0))
	_expect(is_equal_approx(s2, 2.0), "closest_on_line: skew ray 2 m off the line, unnormalized directions, line origin x = 1: s = 2 (got %f)" % s2)
	_expect(is_nan(HandleMath.closest_on_line(Vector3(0, 1, 0), Vector3.RIGHT, Vector3.ZERO, Vector3.LEFT)), "closest_on_line: parallel ray gives NAN")
	var hit := HandleMath.ray_plane(Vector3(1, 5, 2), Vector3(0, -1, 0), Vector3(0, 2, 0), Vector3.UP)
	_expect(hit.is_equal_approx(Vector3(1, 2, 2)), "ray_plane: ray down from y = 5 meets the plane y = 2 at (1, 2, 2) (got %s)" % hit)
	_expect(not HandleMath.is_point(HandleMath.ray_plane(Vector3(0, 5, 0), Vector3.UP, Vector3.ZERO, Vector3.UP)), "ray_plane: plane behind the ray gives NAN")
	_expect(not HandleMath.is_point(HandleMath.ray_plane(Vector3(0, 5, 0), Vector3.RIGHT, Vector3.ZERO, Vector3.UP)), "ray_plane: ray parallel to the plane gives NAN")
	# A frame scaled by 2: world points map to half their coordinates, and
	# a unit direction comes out with length 0.5. s does not depend on that
	# length: it is in frame units because the line and the ray are both
	# given in the frame (README P2(d)).
	var to_frame := Transform3D(Basis.from_euler(Vector3(0.3, 1.1, -0.4)).scaled(Vector3.ONE * 2.0), Vector3(1, 2, 3)).affine_inverse()
	var ray := HandleMath.ray_in_frame(to_frame, Vector3(4, 4, 4), Vector3(0, 0, 1))
	_expect(is_equal_approx((ray[1] as Vector3).length(), 0.5), "ray_in_frame: a unit direction in a frame scaled by 2 has length 0.5")
	_expect((ray[0] as Vector3).is_equal_approx(to_frame * Vector3(4, 4, 4)), "ray_in_frame: origin mapped as a point")
	var s_carried := HandleMath.closest_on_line(ray[0], ray[1], Vector3(0.2, -0.1, 0.4), Vector3(1, 0.5, 0))
	var s_unit := HandleMath.closest_on_line(ray[0], (ray[1] as Vector3).normalized(), Vector3(0.2, -0.1, 0.4), Vector3(1, 0.5, 0))
	_expect(absf(s_carried - s_unit) < 1e-5, "closest_on_line: the carried direction and its normalized copy give the same s (%f, %f)" % [s_carried, s_unit])
	_expect(HandleMath.snap(14.000000909654464) == 14.0 and HandleMath.snap(1.049998) == 1.05, "snap: 14.0000009 → 14.0, 1.049998 → 1.05")
	_expect((HandleMath.snap(Vector3(0.2759, 0.3201, 0.11749)) as Vector3).is_equal_approx(Vector3(0.276, 0.32, 0.117)), "snap: Vector3 component by component")
	var ring := HandleMath.ellipse_segments(Vector3.ZERO, Vector3.RIGHT, Vector3.BACK, 2.0, 1.0, 16)
	_expect(ring.size() == 32 and ring[0].is_equal_approx(Vector3(2, 0, 0)) and ring[31].is_equal_approx(Vector3(2, 0, 0)), "ellipse_segments: 16 segments, 32 points, closed")


# 2. Rock round trips.
func _check_rock_round_trips() -> void:
	var tested := 0
	var worst := 0.0
	for trial in TRIALS:
		for leaf in _random_leaves():
			var wrapper := SdfTransform.new()
			wrapper.shape = leaf
			wrapper.translation = _mm(_random_vector(1.0))
			wrapper.rotation_degrees = Vector3(_random.randf_range(-180, 180), _random.randf_range(-180, 180), _random.randf_range(-180, 180))
			wrapper.scale = _random.randf_range(0.4, 2.5)
			var node_transform := Transform3D(Basis.from_euler(_random_vector(PI)), _random_vector(30.0))
			var handles := RockHandles.handles(wrapper)
			if trial == 0:
				_expect(handles.size() == RockHandles.specs_of(leaf).size(), "handles of a %s under one SdfTransform: %d" % [_kind_name(leaf), handles.size()])
			for handle in handles:
				var error := _round_trip(handle, node_transform)
				tested += 1
				if error < 0.0:
					continue
				worst = maxf(worst, error)
	_expect(worst < 1e-5, "rock round trips: %d handles over %d trials, largest error %s (values snapped to %.3f)" % [tested, TRIALS, String.num_scientific(worst), HandleMath.SNAP])

	# A ray through the current handle point returns the current value.
	var ellipsoid := SdfEllipsoid.new()
	ellipsoid.center = Vector3(0.1, 0.2, 0.3)
	ellipsoid.radii = Vector3(0.8, 0.5, 0.4)
	ellipsoid.rotation_degrees = Vector3(0, 30, 10)
	var handle := RockHandles.handles(ellipsoid)[1]
	var p := RockHandles.handle_point(ellipsoid, handle.kind, handle.axis)
	var from := p + Vector3(0.3, 2.0, 3.0)
	var same: Variant = RockHandles.value_from_ray(ellipsoid, handle.kind, handle.axis, from, p - from, Vector3.FORWARD)
	_expect(same is Vector3 and (same as Vector3).is_equal_approx(ellipsoid.radii), "ray through the current radii.x handle gives the current radii")

	# A ray along the size line has no nearest point; a ray parallel to the
	# drag plane misses it.
	var line := RockHandles.size_line(ellipsoid, handle.kind, handle.axis)
	_expect(RockHandles.value_from_ray(ellipsoid, handle.kind, handle.axis, line[0] - line[1] * 5.0, line[1], Vector3.FORWARD) == null, "ray along the size line: null")
	_expect(RockHandles.value_from_ray(ellipsoid, RockHandles.Kind.CENTER, 0, Vector3(0, 0, 5), Vector3.RIGHT, Vector3.FORWARD) == null, "center: ray parallel to the drag plane: null")

	# Sizes are magnitudes, and never below MIN_SIZE.
	var sphere := SdfSphere.new()
	sphere.radius = 0.5
	_expect(is_equal_approx(RockHandles.with_size(sphere, RockHandles.Kind.RADIUS, 0, -0.7), 0.7), "radius dragged through the center to −0.7: 0.7")
	_expect(is_equal_approx(RockHandles.with_size(sphere, RockHandles.Kind.RADIUS, 0, 0.0), RockHandles.MIN_SIZE), "radius dragged onto the center: MIN_SIZE")


## Moves one parameter of a copy of the handle's leaf, finds where the
## copy's handle sits in the world, aims a camera ray at that point and asks
## value_from_ray() on the original leaf. Returns the error, or −1 after
## reporting a failure.
func _round_trip(handle: RockHandles.Handle, node_transform: Transform3D) -> float:
	var shape := handle.primitive.shape
	var to_world := node_transform * handle.primitive.frame
	var to_leaf := to_world.affine_inverse()
	var property := RockHandles.property_of(shape, handle.kind)
	var moved: SdfShape = shape.duplicate()
	var expected: Variant
	var camera_forward: Vector3
	var target_world: Vector3
	if handle.kind == RockHandles.Kind.CENTER or handle.kind == RockHandles.Kind.END_B:
		# Q: Which displacement can a center drag reach without error?
		# A: The drag plane passes through the current center, perpendicular
		#    to the view. Pick the displacement d first, then a view direction
		#    perpendicular to d in the world: with a uniform scale, world
		#    perpendicular means leaf perpendicular.
		var start := RockHandles.handle_point(shape, handle.kind, handle.axis)
		var d := _mm(_random_vector(0.6))
		expected = start + d
		moved.set(property, expected)
		target_world = to_world * (expected as Vector3)
		var world_d := to_world.basis * d
		var f := _random_vector(1.0)
		camera_forward = (f - world_d * (f.dot(world_d) / world_d.length_squared())).normalized()
	else:
		var size := snappedf(RockHandles.size_of(shape, handle.kind, handle.axis) + _random.randf_range(0.05, 0.5), HandleMath.SNAP)
		expected = RockHandles.with_size(shape, handle.kind, handle.axis, size)
		moved.set(property, expected)
		target_world = to_world * RockHandles.handle_point(moved, handle.kind, handle.axis)
		camera_forward = _random_vector(1.0).normalized()
	var camera := target_world - camera_forward * _random.randf_range(3.0, 12.0)
	var ray := HandleMath.ray_in_frame(to_leaf, camera, (target_world - camera).normalized())
	var view := to_leaf.basis * camera_forward
	var got: Variant = RockHandles.value_from_ray(shape, handle.kind, handle.axis, ray[0], ray[1], view)
	if got == null:
		_expect(false, "round trip %s: null" % RockHandles.handle_name(handle))
		return -1.0
	var error: float = (got - expected).length() if got is Vector3 else absf(got - expected)
	if error > 1e-5:
		_expect(false, "round trip %s: expected %s, got %s" % [RockHandles.handle_name(handle), expected, got])
		return -1.0
	return error


func _random_leaves() -> Array[SdfShape]:
	var sphere := SdfSphere.new()
	sphere.center = _mm(_random_vector(0.5))
	sphere.radius = snappedf(_random.randf_range(0.2, 1.0), HandleMath.SNAP)
	var ellipsoid := SdfEllipsoid.new()
	ellipsoid.center = _mm(_random_vector(0.5))
	ellipsoid.radii = _mm(Vector3(_random.randf_range(0.2, 1.0), _random.randf_range(0.2, 1.0), _random.randf_range(0.2, 1.0)))
	ellipsoid.rotation_degrees = Vector3(_random.randf_range(-90, 90), _random.randf_range(-90, 90), _random.randf_range(-90, 90))
	var box := SdfBox.new()
	box.center = _mm(_random_vector(0.5))
	box.half_extents = _mm(Vector3(_random.randf_range(0.2, 1.0), _random.randf_range(0.2, 1.0), _random.randf_range(0.2, 1.0)))
	var capsule := SdfCapsule.new()
	capsule.a = _mm(_random_vector(0.6))
	capsule.b = _mm(_random_vector(0.6) + Vector3(0, 1, 0))
	capsule.radius = snappedf(_random.randf_range(0.1, 0.5), HandleMath.SNAP)
	var torus := SdfTorus.new()
	torus.center = _mm(_random_vector(0.5))
	torus.major_radius = snappedf(_random.randf_range(0.6, 1.2), HandleMath.SNAP)
	torus.minor_radius = snappedf(_random.randf_range(0.1, 0.4), HandleMath.SNAP)
	return [sphere, ellipsoid, box, capsule, torus]


# 3. Handle lists of the project's rocks.
func _check_rock_lists() -> void:
	var cairn := load("res://data/rocks/cairn.tres") as SdfShape
	var pile := load("res://data/rocks/boulder_pile.tres") as SdfShape
	var face := load("res://data/rocks/climbing_face.tres") as SdfShape
	_expect(RockHandles.handles(cairn).size() == 18, "cairn: 18 handles (3 ellipsoids × 4, sphere 2, box 4), got %d" % RockHandles.handles(cairn).size())
	_expect(RockHandles.handles(pile).size() == 36, "boulder pile: 36 handles, got %d" % RockHandles.handles(pile).size())
	_expect(RockHandles.handles(face).size() == 12, "climbing face: 12 handles (first copy of SdfRepeat only), got %d" % RockHandles.handles(face).size())
	var primitives := RockHandles.collect(pile)
	var tor := load("res://data/rocks/tor_boulder.tres")
	var tor_instances := 0
	var uses := {}
	for primitive in primitives:
		uses[primitive.shape] = uses.get(primitive.shape, 0) + 1
		if _contains(tor, primitive.shape):
			tor_instances += 1
	var shared := uses.values().filter(func(n: int) -> bool: return n > 1).size()
	_expect(primitives.size() == 9 and uses.size() == 6 and shared == 3, "boulder pile: 9 primitive instances of 6 leaf objects, 3 of them reached more than once (got %d, %d, %d)" % [primitives.size(), uses.size(), shared])
	_expect(tor_instances >= 2, "boulder pile: tor_boulder.tres leaves reached more than once (%d instances), the same objects" % tor_instances)
	var first := RockHandles.handles(pile)
	var second := RockHandles.handles(pile)
	var same_order := true
	for i in first.size():
		same_order = same_order and first[i].primitive.shape == second[i].primitive.shape and first[i].kind == second[i].kind and first[i].axis == second[i].axis
	_expect(same_order, "the same tree gives the same handle order twice (handle ids stay valid during a drag)")
	var box_handle := RockHandles.handles(cairn)[17]
	_expect(box_handle.primitive.shape is SdfBox and box_handle.primitive.depth == 3 and box_handle.primitive.frame.origin.is_equal_approx(Vector3(-0.8, 0.2, 0.5)), "cairn's box: depth 3, frame origin (−0.8, 0.2, 0.5) from its SdfTransform")


## True when `leaf` is one of the leaves of the tree `tree`.
func _contains(tree: Resource, leaf: SdfShape) -> bool:
	for primitive in RockHandles.collect(tree as SdfShape):
		if primitive.shape == leaf:
			return true
	return false


# 4. Terrain round trips.
func _check_terrain_round_trips() -> void:
	var plain := load("res://data/terrain/sandbox_height_field.tres").duplicate() as HeightField
	var valley := load("res://data/terrain/valley_height_field.tres").duplicate() as ValleyHeightField
	var inside := valley.duplicate() as ValleyHeightField
	inside.valley_center_z = 6.0
	var c := TerrainHandles.mound_coefficient(inside)
	_expect(c > 0.2 and c < 0.9, "valley moved to z = 6: the origin is inside it, ∂h/∂m = 1 − w(0) = %.4f" % c)
	_expect(is_equal_approx(TerrainHandles.mound_coefficient(valley), 1.0) and is_equal_approx(TerrainHandles.mound_coefficient(plain), 1.0), "Lesson 01's field and the project valley: ∂h/∂m = 1 at the origin")
	# Q: Is one Newton step exact, apart from the ray?
	# A: Take a copy with a target mound height, read its peak height in
	#    64 bits, and ask mound_height_for() for the mound height of that
	#    peak. h(0) is linear in the mound height, so the step must give
	#    the target back up to 64-bit rounding. No ray, no snapping.
	var newton_worst := 0.0
	for i in 32:
		var copy := inside.duplicate() as ValleyHeightField
		copy.mound_height = inside.mound_height - 4.0 + 10.0 * i / 31.0
		newton_worst = maxf(newton_worst, absf(TerrainHandles.mound_height_for(inside, copy.height(Vector2.ZERO)) - copy.mound_height))
	_expect(newton_worst < 1e-12, "mound_height_for() with the origin inside the valley: 32 targets, largest error %s m (no ray, no snapping)" % String.num_scientific(newton_worst))
	_expect(TerrainHandles.ids_of(plain).size() == 2 and TerrainHandles.ids_of(valley).size() == 4, "handles: 2 on a HeightField, 4 on a ValleyHeightField")
	var worst := 0.0
	var count := 0
	for field: HeightField in [plain, valley, inside]:
		for trial in TRIALS:
			var terrain := Transform3D(Basis(Vector3.UP, _random.randf_range(-PI, PI)), _random_vector(40.0))
			for id in TerrainHandles.ids_of(field):
				var error := _terrain_round_trip(field, id, terrain)
				count += 1
				if error >= 0.0:
					worst = maxf(worst, error)
	_expect(worst < 1e-6, "terrain round trips: %d drags on 3 fields, largest error %s (both values snapped to %.3f)" % [count, String.num_scientific(worst), HandleMath.SNAP])

	# Clamping to the export ranges.
	var from := Vector3(0, 50, 500)
	var far: Variant = TerrainHandles.value_from_ray(valley, TerrainHandles.Id.MOUND_RADIUS, from, Vector3(0, -50, 0) - from)
	_expect(far == TerrainHandles.RADIUS_RANGE.y, "mound radius dragged 500 m out: clamped to %.0f" % TerrainHandles.RADIUS_RANGE.y)
	var axis := TerrainHandles.point(valley, TerrainHandles.Id.VALLEY_CENTER)
	var narrow: Variant = TerrainHandles.value_from_ray(valley, TerrainHandles.Id.VALLEY_WIDTH, axis + Vector3(5, 5, 0), Vector3(-5, -5, 0))
	_expect(narrow == TerrainHandles.HALF_WIDTH_RANGE.x, "valley half width dragged onto the axis: clamped to %.0f m" % TerrainHandles.HALF_WIDTH_RANGE.x)
	_expect(TerrainHandles.value_from_ray(valley, TerrainHandles.Id.MOUND_HEIGHT, Vector3(0, 0, 9), Vector3.UP) == null, "mound height: vertical ray parallel to the drag line: null")


## The target value v1 is set on a copy; the target point is where the
## handle stands for v1 on its drag constraint. The camera ray through the
## target, brought into the Terrain's frame, must give v1 back.
func _terrain_round_trip(field: HeightField, id: TerrainHandles.Id, terrain: Transform3D) -> float:
	var start := TerrainHandles.point(field, id)
	var property := TerrainHandles.PROPERTIES[id]
	var expected := 0.0
	var target := Vector3.ZERO
	match id:
		TerrainHandles.Id.MOUND_HEIGHT:
			# The peak's new height, read from a copy with the new mound
			# height: this tests mound_height_for() against height().
			expected = snappedf(field.mound_height + _random.randf_range(-4.0, 6.0), HandleMath.SNAP)
			var copy := field.duplicate() as HeightField
			copy.mound_height = expected
			target = TerrainHandles.point(copy, id)
		TerrainHandles.Id.MOUND_RADIUS:
			expected = snappedf(_random.randf_range(5.0, 60.0), HandleMath.SNAP)
			var angle := _random.randf_range(-PI, PI)
			target = Vector3(expected * cos(angle), start.y, expected * sin(angle))
		TerrainHandles.Id.VALLEY_CENTER:
			var shift := snappedf(_random.randf_range(-10.0, 10.0), HandleMath.SNAP)
			expected = (field as ValleyHeightField).valley_center_z + shift
			target = start + Vector3(0, 0, shift)
		TerrainHandles.Id.VALLEY_WIDTH:
			expected = snappedf(_random.randf_range(4.0, 30.0), HandleMath.SNAP)
			target = TerrainHandles.point(field, TerrainHandles.Id.VALLEY_CENTER) + Vector3(0, 0, expected)
	var target_world := terrain * target
	var camera := target_world + Vector3(_random.randf_range(-30, 30), _random.randf_range(5, 30), _random.randf_range(-30, 30))
	var ray := HandleMath.ray_in_frame(terrain.affine_inverse(), camera, target_world - camera)
	var got: Variant = TerrainHandles.value_from_ray(field, id, ray[0], ray[1])
	if got == null or absf(got - expected) > 1e-6:
		_expect(false, "terrain round trip %s on %s: expected %f, got %s" % [property, field.get_script().get_global_name(), expected, got])
		return -1.0
	return absf(got - expected)


func _random_vector(scale: float) -> Vector3:
	return Vector3(_random.randf_range(-scale, scale), _random.randf_range(-scale, scale), _random.randf_range(-scale, scale))


func _mm(v: Vector3) -> Vector3:
	return v.snapped(Vector3.ONE * HandleMath.SNAP)


func _kind_name(shape: SdfShape) -> String:
	return shape.get_script().get_global_name()


func _expect(condition: bool, message: String) -> void:
	if condition:
		print("  ok    " + message)
	else:
		print("  FAIL  " + message)
		_failures += 1
