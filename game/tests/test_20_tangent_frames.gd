extends SceneTree
## Lesson 20: TangentFrame, headless.
##   1. triangle_derivatives() recovers dP/du and dP/dv of an affine map
##      from the uv plane, also a sheared and stretched one.
##   2. orthonormal_tangent() gives a unit T perpendicular to N, and the
##      binormal (N x T) w is a unit vector perpendicular to both; w = +1
##      for an ordinary map and -1 for a mirrored one, as
##      SurfaceTool.generate_tangents() stores it.
##   3. mesh_tangents() on Godot's SphereMesh against the mesh's own
##      tangents and against SurfaceTool.generate_tangents(): same sign w
##      at every vertex, directions compared (largest angle printed).
##   4. Change of basis: to_tangent(to_world(v)) = v; for an orthonormal
##      frame the transpose is the inverse; for a sheared frame it is not.
##   5. Godot's convention on a PlaneMesh: the tangent-space vectors
##      (0.5, 0, 0.866) and (0, 0.5, 0.866) map to (0.5, 0.866, 0) and
##      (0, 0.866, -0.5), the world normals measured in a render
##      (README section 3.2; tests/test_20_normal_map_pixels.gd repeats the
##      render in a window).
## Run: Godot --headless --path game -s res://tests/test_20_tangent_frames.gd

var _failures := 0
var _rng := RandomNumberGenerator.new()


func _initialize() -> void:
	_rng.seed = 20
	_check_triangle()
	_check_orthonormal()
	_check_mesh()
	_check_change_of_basis()
	_check_plane_convention()
	print("test_20_tangent_frames: %s" % ("ok" if _failures == 0 else "%d failure(s)" % _failures))
	quit(0 if _failures == 0 else 1)


func _random_vector() -> Vector3:
	return Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), _rng.randf_range(-1, 1))


func _check_triangle() -> void:
	var worst := 0.0
	for k in 200:
		# An affine map P(u, v) = o + u a + v b with arbitrary a, b.
		var o := _random_vector()
		var a := _random_vector()
		var b := _random_vector()
		var uv0 := Vector2(_rng.randf(), _rng.randf())
		var uv1 := uv0 + Vector2(_rng.randf_range(0.1, 1), _rng.randf_range(-0.5, 0.5))
		var uv2 := uv0 + Vector2(_rng.randf_range(-0.5, 0.5), _rng.randf_range(0.1, 1))
		var d := TangentFrame.triangle_derivatives(o + uv0.x * a + uv0.y * b, o + uv1.x * a + uv1.y * b, o + uv2.x * a + uv2.y * b, uv0, uv1, uv2)
		worst = maxf(worst, maxf((d[0] - a).length(), (d[1] - b).length()))
	_expect(worst < 1e-4, "triangle_derivatives recovers dP/du, dP/dv of 200 affine maps (worst error %s)" % _sci(worst))
	var flat := TangentFrame.triangle_derivatives(Vector3.ZERO, Vector3.RIGHT, Vector3.BACK, Vector2.ZERO, Vector2(1, 1), Vector2(2, 2))
	_expect(flat[0] == Vector3.ZERO and flat[1] == Vector3.ZERO, "a triangle whose uv image has no area gives zero derivatives")


func _check_orthonormal() -> void:
	var worst := 0.0
	for k in 500:
		var n := _random_vector().normalized()
		var t := TangentFrame.orthonormal_tangent(n, _random_vector(), _random_vector())
		var t3 := Vector3(t.x, t.y, t.z)
		var b := TangentFrame.binormal(n, t)
		worst = maxf(worst, absf(t3.length() - 1.0))
		worst = maxf(worst, absf(t3.dot(n)))
		worst = maxf(worst, absf(b.length() - 1.0))
		worst = maxf(worst, absf(b.dot(n)) + absf(b.dot(t3)))
	_expect(worst < 1e-5, "500 random frames: |T| = |B| = 1, T.N = B.N = B.T = 0 (worst %s)" % _sci(worst))
	# u along +x, v along +z on the floor (normal +y): Godot stores w = +1.
	var plain := TangentFrame.orthonormal_tangent(Vector3.UP, Vector3.RIGHT, Vector3.BACK)
	var mirrored := TangentFrame.orthonormal_tangent(Vector3.UP, Vector3.LEFT, Vector3.BACK)
	_expect(plain.w == 1.0 and mirrored.w == -1.0, "handedness: w = +1 for u +x, v +z; w = -1 with u mirrored")
	var godot_plain := _surface_tool_tangent(Vector2(1, 0))
	var godot_mirrored := _surface_tool_tangent(Vector2(-1, 0))
	_expect(godot_plain.w == plain.w and godot_mirrored.w == mirrored.w, "the same signs as SurfaceTool.generate_tangents() (%+.0f, %+.0f)" % [godot_plain.w, godot_mirrored.w])
	_expect(TangentFrame.binormal(Vector3.UP, plain).is_equal_approx(Vector3.FORWARD), "binormal (N x T) w points to -dP/dv, the top of the image")


## The stored tangent of a floor quad whose u runs along du (v along +z).
func _surface_tool_tangent(du: Vector2) -> Vector4:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p in [Vector3(0, 0, 0), Vector3(1, 0, 1), Vector3(1, 0, 0), Vector3(0, 0, 0), Vector3(0, 0, 1), Vector3(1, 0, 1)]:
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(0.5, 0.5) + du * p.x + Vector2(0, 1) * p.z)
		st.add_vertex(p)
	st.generate_tangents()
	var t: PackedFloat32Array = st.commit_to_arrays()[Mesh.ARRAY_TANGENT]
	return Vector4(t[0], t[1], t[2], t[3])


func _check_mesh() -> void:
	var sphere := SphereMesh.new()
	var arrays := sphere.get_mesh_arrays()
	var positions: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var ours := TangentFrame.mesh_tangents(positions, normals, uvs, indices)
	var primitive: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT]
	var st := SurfaceTool.new()
	st.create_from_arrays(arrays)
	st.generate_tangents()
	var generated: PackedFloat32Array = st.commit_to_arrays()[Mesh.ARRAY_TANGENT]
	_expect(generated.size() == ours.size(), "SurfaceTool keeps the %d vertices of the SphereMesh" % positions.size())
	for which in [["SphereMesh tangents", primitive], ["SurfaceTool.generate_tangents()", generated]]:
		var other: PackedFloat32Array = which[1]
		var signs := 0
		var angles := PackedFloat64Array()
		var compared := 0
		for i in positions.size():
			# Q: Why skip the poles?
			# A: At a pole every u meets at one point: dP/du is zero, and the
			#    tangent there is a convention of each generator, not geometry.
			if absf(normals[i].y) > 0.999:
				continue
			compared += 1
			if signf(ours[4 * i + 3]) == signf(other[4 * i + 3]):
				signs += 1
			var a := Vector3(ours[4 * i], ours[4 * i + 1], ours[4 * i + 2])
			var b := Vector3(other[4 * i], other[4 * i + 1], other[4 * i + 2]).normalized()
			angles.append(rad_to_deg(a.angle_to(b)))
		angles.sort()
		_expect(signs == compared, "%s: same w at %d of %d vertices off the poles" % [which[0], signs, compared])
		_expect(angles[angles.size() / 2] < 0.5 and angles[angles.size() - 1] < 5.0, "%s: tangent directions agree (median %.4f°, largest %.4f°)" % [which[0], angles[angles.size() / 2], angles[angles.size() - 1]])


func _check_change_of_basis() -> void:
	var worst := 0.0
	var worst_transpose := 0.0
	for k in 300:
		var n := _random_vector().normalized()
		var t := TangentFrame.orthonormal_tangent(n, _random_vector(), _random_vector())
		var frame := TangentFrame.tbn(n, t)
		var v := _random_vector()
		worst = maxf(worst, (TangentFrame.to_tangent(frame, TangentFrame.to_world(frame, v)) - v).length())
		worst_transpose = maxf(worst_transpose, (frame.transposed() * (frame * v) - v).length())
	_expect(worst < 1e-5 and worst_transpose < 1e-5, "300 orthonormal frames: round trip (worst %s), transpose = inverse (worst %s)" % [_sci(worst), _sci(worst_transpose)])
	# A sheared frame: raw dP/du, dP/dv of a stretched, skewed map.
	var sheared := Basis(Vector3(2, 0, 0), Vector3(0.6, 0, -1), Vector3.UP)
	var v := Vector3(0.3, -0.2, 0.9)
	var round_trip := TangentFrame.to_tangent(sheared, TangentFrame.to_world(sheared, v))
	var by_transpose := sheared.transposed() * (sheared * v)
	_expect((round_trip - v).length() < 1e-5 and (by_transpose - v).length() > 0.1, "sheared frame: inverse round-trips, transpose misses by %.2f" % (by_transpose - v).length())


func _check_plane_convention() -> void:
	var plane := PlaneMesh.new()
	var arrays := plane.get_mesh_arrays()
	var t: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT]
	var n: Vector3 = (arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array)[0]
	var frame := TangentFrame.tbn(n, Vector4(t[0], t[1], t[2], t[3]))
	var red := frame * Vector3(0.5, 0.0, sqrt(0.75))
	var green := frame * Vector3(0.0, 0.5, sqrt(0.75))
	_expect(red.distance_to(Vector3(0.5, sqrt(0.75), 0.0)) < 1e-4 and green.distance_to(Vector3(0.0, sqrt(0.75), -0.5)) < 1e-4, "PlaneMesh: red tilts toward +x (u), green toward -z (up the image): %s, %s" % [red, green])


## x in scientific notation with two digits: 1.6e-06.
static func _sci(x: float) -> String:
	if x == 0.0:
		return "0"
	var e := floori(log(absf(x)) / log(10.0))
	return "%.1fe%d" % [x / pow(10.0, e), e]


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("FAIL: " + message)
	else:
		print("ok    " + message)
