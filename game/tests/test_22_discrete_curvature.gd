extends SceneTree
## Lesson 22: DiscreteCurvature, CurvatureShapes, Colormap.
##   1. Gauss-Bonnet: the angle defects sum to 2πχ (to 1e-9) on the
##      icosphere, the torus, the cube, the planar grid, a hemisphere with
##      a boundary, and per component of two shapes in one mesh.
##   2. Known curvature: icosphere (K = 1/r², H = 1/r), torus (K and H of
##      ImplicitCurvature.torus_curvatures() at every vertex), cube corners
##      (defect π/2 each), planar grids, regular and jittered (K = H = 0 in
##      the interior; the cotan formula is zero on any flat mesh).
##   3. Cotan weights against a hand computation (README P4): an acute and
##      an obtuse pair of triangles, a boundary edge; the obtuse and
##      negative-weight counters.
##   4. The area gradient against central differences of the total area
##      (the sign: outward), and both vertex areas summing to the total.
##   5. Principal curvatures with the clamp, returned in 64-bit; Colormap ends, monotone
##      lightness, color-space round trip, percentiles that ignore NAN.
## Run: Godot --headless --path game -s res://tests/test_22_discrete_curvature.gd

const MIXED := DiscreteCurvature.AreaRule.MIXED
const BARYCENTRIC := DiscreteCurvature.AreaRule.BARYCENTRIC

var _failures := 0


func _initialize() -> void:
	_check_sphere()
	_check_torus()
	_check_cube()
	_check_flat()
	_check_boundary()
	_check_weights()
	_check_area_gradient()
	_check_principal()
	_check_colormap()
	print("test_22_discrete_curvature: %s" % ("ok" if _failures == 0 else "%d failure(s)" % _failures))
	quit(0 if _failures == 0 else 1)


func _check_sphere() -> void:
	var radius := 2.0
	var m := HalfedgeMesh.from_triangles(CurvatureShapes.icosphere(3, radius), 0.0)
	var valences := {}
	for v in m.vertex_count():
		valences[m.valence(v)] = valences.get(m.valence(v), 0) + 1
	_expect(m.vertex_count() == 642 and m.face_count() == 1280 and m.euler_characteristic() == 2 and valences == {5: 12, 6: 630}, "icosphere(3): V 642, F 1280, χ 2, 12 vertices of valence 5")
	var c := DiscreteCurvature.compute(m, MIXED)
	var outward := true
	for f in m.face_count():
		var corners := m.face_vertices(f)
		outward = outward and c.face_normals[f].dot(m.positions[corners[0]]) > 0.0
	_expect(outward, "icosphere: every face normal points outward (clockwise corners)")
	_expect(absf(c.gauss_bonnet_error()) < 1e-9, "icosphere: Σ defect = 4π (error %s)" % _sci(c.gauss_bonnet_error()))
	var worst_k := 0.0
	var worst_h := 0.0
	for v in m.vertex_count():
		worst_k = maxf(worst_k, absf(c.gaussian[v] * radius * radius - 1.0))
		worst_h = maxf(worst_h, absf(c.mean[v] * radius - 1.0))
	_expect(worst_k < 0.01 and worst_h < 1e-3, "icosphere, mixed areas: K within %.2f %% of 1/r², H within %.4f %% of 1/r (positive: outward normals)" % [100.0 * worst_k, 100.0 * worst_h])
	var b := DiscreteCurvature.compute(m, BARYCENTRIC)
	var worst_b := 0.0
	for v in m.vertex_count():
		worst_b = maxf(worst_b, absf(b.gaussian[v] * radius * radius - 1.0))
	_expect(worst_b > 0.1 and absf(b.gauss_bonnet_error()) < 1e-9, "icosphere, barycentric areas: worst K error %.1f %% (at the valence-5 vertices); same Σ defect" % [100.0 * worst_b])


func _check_torus() -> void:
	var major := 1.0
	var minor := 0.35
	var m := HalfedgeMesh.from_triangles(MeshPrimitives.torus(48, 24, major, minor), 0.0)
	var c := DiscreteCurvature.compute(m, MIXED)
	_expect(absf(c.total_angle_defect) < 1e-9 and m.euler_characteristic() == 0, "torus 48 x 24: Σ defect = 0 = 2πχ (%s)" % _sci(c.total_angle_defect))
	var sum_k := 0.0
	var sum_h := 0.0
	var signs := true
	for v in m.vertex_count():
		var theta := CurvatureShapes.torus_angle(m.positions[v], major)
		var exact := ImplicitCurvature.torus_curvatures(major, minor, theta)
		sum_k += pow(c.gaussian[v] - exact.y, 2)
		sum_h += pow(c.mean[v] - exact.x, 2)
		if absf(cos(theta)) > 0.5:
			signs = signs and signf(c.gaussian[v]) == signf(exact.y)
	var rms_k := sqrt(sum_k / m.vertex_count())
	var rms_h := sqrt(sum_h / m.vertex_count())
	_expect(rms_k < 0.02 and rms_h < 0.005, "torus: K rms error %.4f /m², H rms error %.4f /m against the closed form" % [rms_k, rms_h])
	_expect(signs, "torus: K > 0 outside, K < 0 inside (where |cos θ| > 0.5)")
	_expect(c.obtuse_faces == m.face_count() / 2 and c.negative_weights == m.face_count() / 4, "torus: %d obtuse faces, %d negative weights (half and a quarter of F)" % [c.obtuse_faces, c.negative_weights])


func _check_cube() -> void:
	var m := HalfedgeMesh.from_triangles(MeshPrimitives.cube(), 0.0)
	var c := DiscreteCurvature.compute(m)
	var corners := true
	for v in m.vertex_count():
		corners = corners and absf(c.angle_defects[v] - PI / 2.0) < 1e-12
	_expect(corners, "cube: every corner has defect π/2, whichever diagonal splits its squares")
	_expect(absf(c.gauss_bonnet_error()) < 1e-12, "cube: Σ defect = 8 · π/2 = 4π")
	_expect(is_equal_approx(c.total_area, 24.0) and is_equal_approx(c.gaussian[0], (PI / 2.0) / c.vertex_areas[0]), "cube: area 24, K = defect / vertex area at a corner")


func _check_flat() -> void:
	for jitter in [0.0, 0.2]:
		var triangles := MeshPrimitives.grid(6, 5, 1.0)
		var rng := RandomNumberGenerator.new()
		rng.seed = 22
		for i in triangles.positions.size():
			triangles.positions[i] += Vector3(rng.randf_range(-jitter, jitter), 0.0, rng.randf_range(-jitter, jitter))
		var m := HalfedgeMesh.from_triangles(triangles, 0.0)
		var c := DiscreteCurvature.compute(m)
		var worst := 0.0
		var gradient := 0.0
		var nan_on_rim := true
		for v in m.vertex_count():
			if m.is_boundary_vertex(v):
				nan_on_rim = nan_on_rim and is_nan(c.gaussian[v]) and is_nan(c.mean[v])
				continue
			worst = maxf(worst, maxf(absf(c.gaussian[v]), absf(c.mean[v])))
			gradient = maxf(gradient, c.area_gradients[v].length())
		var name := "jittered grid" if jitter > 0.0 else "grid"
		_expect(worst < 1e-9 and gradient < 1e-9, "%s: interior |K|, |H| = %s; |∇A| = %s (the cotan formula vanishes on a flat mesh)" % [name, _sci(worst), _sci(gradient)])
		_expect(absf(c.total_angle_defect - TAU) < 1e-9 and nan_on_rim, "%s: Σ defect = 2π (χ 1, boundary vertices π − Θ); no K or H on the rim" % name)
		_expect(absf(_sum(c.mixed_areas) - c.total_area) < 1e-9 and absf(_sum(c.barycentric_areas) - c.total_area) < 1e-9, "%s: both vertex areas sum to the total area %.4f" % [name, c.total_area])
	var grid := HalfedgeMesh.from_triangles(MeshPrimitives.grid(4, 4), 0.0)
	var cg := DiscreteCurvature.compute(grid)
	var rim := true
	for v in grid.vertex_count():
		var p := grid.positions[v]
		var corner := (p.x == 0.0 or p.x == 4.0) and (p.z == 0.0 or p.z == 4.0)
		if grid.is_boundary_vertex(v):
			rim = rim and absf(cg.angle_defects[v] - (PI / 2.0 if corner else 0.0)) < 1e-12
	_expect(rim, "grid 4 x 4: boundary defect π/2 at the four corners, 0 along the sides")


func _check_boundary() -> void:
	# The upper half of an icosphere: faces whose three corners have y >= 0.
	var sphere := CurvatureShapes.icosphere(3, 1.0)
	var indices := PackedInt32Array()
	for f in sphere.triangle_count():
		var keep := true
		for c in 3:
			keep = keep and sphere.positions[sphere.indices[3 * f + c]].y >= -1e-6
		if keep:
			indices.append_array([sphere.indices[3 * f], sphere.indices[3 * f + 1], sphere.indices[3 * f + 2]])
	var m := HalfedgeMesh.from_triangles(IndexedTriangles.new(sphere.positions, indices), 0.0)
	var used := 0
	for v in m.vertex_count():
		if m.vertex_halfedge[v] >= 0:
			used += 1
	var c := DiscreteCurvature.compute(m)
	var chi := m.euler_characteristic()
	_expect(m.boundary_loops.size() == 1 and chi - (m.vertex_count() - used) == 1, "hemisphere: one boundary loop, a disk (χ 1 plus %d unused vertices)" % (m.vertex_count() - used))
	_expect(absf(c.gauss_bonnet_error()) < 1e-9, "hemisphere: Σ defect = 2πχ with π − Θ on the boundary (error %s)" % _sci(c.gauss_bonnet_error()))
	# Two closed shapes in one mesh: Gauss-Bonnet per component.
	var a := CurvatureShapes.icosphere(1, 1.0)
	var t := MeshPrimitives.torus(12, 6)
	var positions := a.positions.duplicate()
	var both := a.indices.duplicate()
	for p in t.positions:
		positions.append(p + Vector3(4, 0, 0))
	for i in t.indices:
		both.append(i + a.positions.size())
	var two := HalfedgeMesh.from_triangles(IndexedTriangles.new(positions, both), 0.0)
	var c2 := DiscreteCurvature.compute(two)
	var per := true
	for k in two.component_count():
		per = per and absf(c2.component_angle_defect(k) - TAU * two.components[k].euler_characteristic) < 1e-9
	_expect(two.component_count() == 2 and per and absf(c2.total_angle_defect - 4.0 * PI) < 1e-9, "sphere + torus in one mesh: 4π and 0 per component, 4π in all")


## Hand computation (README P4): edge p0 p1 with opposite corners p2 and p3.
##   p0 (0, 0, 0)   p1 (2, 0, 0)   p2 (1, 0, 1)   p3 (0.5, 0, -2)
##   at p2: u = (-1, 0, -1), w = (1, 0, -1): u · w = 0, cot = 0 (90°)
##   at p3: u = (-0.5, 0, 2), w = (1.5, 0, 2): u · w = 3.25, |u × w| = 4,
##          cot = 0.8125
##   w01 = (0 + 0.8125) / 2 = 0.40625
## With p2 moved to (1, 0, 0.25): u · w = -0.9375, |u × w| = 0.5,
##   cot = -1.875, w01 = (-1.875 + 0.8125) / 2 = -0.53125.
func _check_weights() -> void:
	for apex_z in [1.0, 0.25]:
		var positions := PackedVector3Array([Vector3(0, 0, 0), Vector3(2, 0, 0), Vector3(1, 0, apex_z), Vector3(0.5, 0, -2)])
		var m := HalfedgeMesh.from_triangles(IndexedTriangles.new(positions, PackedInt32Array([0, 1, 2, 1, 0, 3])), 0.0)
		var c := DiscreteCurvature.compute(m)
		var expected := 0.40625 if apex_z == 1.0 else -0.53125
		_expect(absf(c.weight_between(0, 1) - expected) < 1e-12 and absf(c.weight_between(1, 0) - expected) < 1e-12, "apex z %.2f: w01 = %.5f (hand: %.5f)" % [apex_z, c.weight_between(0, 1), expected])
		if apex_z == 1.0:
			_expect(absf(c.weight_between(1, 2) - 0.5) < 1e-12 and c.obtuse_faces == 0 and c.negative_weights == 0, "boundary edge p1 p2: one term, cot 45° / 2 = 0.5; no obtuse face, no negative weight")
		else:
			_expect(c.obtuse_faces == 1 and c.negative_weights == 1, "obtuse apex: 1 obtuse face, 1 negative weight")
		_expect(is_nan(c.weight_between(2, 3)), "no edge between p2 and p3: NAN")
	# Mixed area of an obtuse corner: half the face; the other two a quarter.
	var obtuse := HalfedgeMesh.from_triangles(IndexedTriangles.new(PackedVector3Array([Vector3(0, 0, 0), Vector3(2, 0, 0), Vector3(1, 0, 0.25)]), PackedInt32Array([0, 1, 2])), 0.0)
	var co := DiscreteCurvature.compute(obtuse)
	var area := co.face_areas[0]
	_expect(is_equal_approx(area, 0.25) and is_equal_approx(co.mixed_areas[2], area / 2.0) and is_equal_approx(co.mixed_areas[0], area / 4.0), "mixed areas of an obtuse triangle: A/2 at the obtuse corner, A/4 at the others")


## The cotan formula is the gradient of the total area (DDG Exercise 5.4).
func _check_area_gradient() -> void:
	var triangles := CurvatureShapes.icosphere(2, 1.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in triangles.positions.size():
		triangles.positions[i] *= rng.randf_range(0.9, 1.1)
	var m := HalfedgeMesh.from_triangles(triangles, 0.0)
	var c := DiscreteCurvature.compute(m)
	var step := 1e-3
	var worst := 0.0
	var outward := true
	for v in [0, 17, 101]:
		var numeric := Vector3.ZERO
		for axis in 3:
			var offset := Vector3.ZERO
			offset[axis] = step
			numeric[axis] = (_area_with(m, v, offset) - _area_with(m, v, -offset)) / (2.0 * step)
		worst = maxf(worst, (numeric - c.area_gradients[v]).length() / c.area_gradients[v].length())
		outward = outward and c.area_gradients[v].dot(m.positions[v]) > 0.0
	_expect(worst < 1e-3 and outward, "bumpy sphere: cotan formula = ∇A by central differences (relative error %s), pointing outward" % _sci(worst))


func _area_with(m: HalfedgeMesh, v: int, offset: Vector3) -> float:
	var saved := m.positions[v]
	m.positions[v] = saved + offset
	var area := DiscreteCurvature.compute(m).total_area
	m.positions[v] = saved
	return area


func _check_principal() -> void:
	var k := DiscreteCurvature.principal_curvatures(1.0, 0.75)
	_expect(is_equal_approx(k[0], 1.5) and is_equal_approx(k[1], 0.5), "H 1, K 0.75 -> k1 1.5, k2 0.5")
	k = DiscreteCurvature.principal_curvatures(1.0, 2.0)
	_expect(k[0] == 1.0 and k[1] == 1.0, "H 1, K 2 (H² < K): clamped to k1 = k2 = H")
	k = DiscreteCurvature.principal_curvatures(0.0, -4.0)
	_expect(k[0] == 2.0 and k[1] == -2.0, "saddle H 0, K -4 -> ±2")
	# A Vector2 would round 0.2 to 0.20000000298 (32-bit).
	k = DiscreteCurvature.principal_curvatures(0.1, 0.0)
	_expect(k[0] == 0.2 and k[1] == 0.0, "H 0.1, K 0 -> k1 0.2 in 64-bit (no 32-bit rounding)")


func _check_colormap() -> void:
	_expect(_close(Colormap.diverging(0.0), Colormap.NEUTRAL) and _close(Colormap.diverging(-1.0), Colormap.COOL) and _close(Colormap.diverging(1.0), Colormap.WARM), "diverging: 0 neutral, -1 cool, +1 warm (within 2/255)")
	_expect(_close(Colormap.diverging(-7.0), Colormap.COOL) and _close(Colormap.diverging(7.0), Colormap.WARM), "diverging: values beyond ±1 clamp to the ends")
	_expect(_close(Colormap.sequential(0.0), Colormap.VIRIDIS[0]) and _close(Colormap.sequential(0.5), Colormap.VIRIDIS[2]) and _close(Colormap.sequential(1.0), Colormap.VIRIDIS[4]), "sequential: the viridis samples at 0, 0.5, 1")
	var falling := true
	var rising := true
	var previous_left := 101.0
	var previous_right := 101.0
	var previous := -1.0
	for i in 21:
		var t := i / 20.0
		var left := Colormap.srgb_to_lab(Colormap.diverging(-t)).x
		var right := Colormap.srgb_to_lab(Colormap.diverging(t)).x
		var up := Colormap.srgb_to_lab(Colormap.sequential(t)).x
		falling = falling and left <= previous_left + 0.5 and right <= previous_right + 0.5
		rising = rising and up >= previous - 0.5
		previous_left = left
		previous_right = right
		previous = up
	_expect(falling and rising, "L* falls from the middle to both ends (diverging) and rises (sequential)")
	var round_trip := true
	for c in [Color(0.2, 0.5, 0.9), Color(1, 1, 1), Color(0.05, 0.05, 0.05), Colormap.WARM]:
		round_trip = round_trip and _close(Colormap.lab_to_srgb(Colormap.srgb_to_lab(c)), c)
	_expect(round_trip, "sRGB -> CIELAB -> sRGB returns the color")
	var lab := Colormap.srgb_to_lab(Color(1, 1, 1))
	_expect(absf(lab.x - 100.0) < 0.01 and absf(lab.y) < 0.01 and absf(lab.z) < 0.01, "white is L* 100, a* = b* = 0")
	var values := PackedFloat64Array()
	for i in range(1, 101):
		values.append(float(i))
	values.append(1.0e6)
	values.append(NAN)
	values.append(-INF)
	_expect(is_equal_approx(Colormap.percentile(values, 0.5), 51.0) and is_equal_approx(Colormap.robust_limit(values, 0.95), 96.0), "percentiles skip NAN and INF; 95 % of |x| over 1..100 and 10⁶ is 96, not 10⁶")


## x as "m.me±k" (GDScript's % operator has no %e).
func _sci(x: float) -> String:
	if x == 0.0 or not is_finite(x):
		return str(x)
	var exponent := floori(log(absf(x)) / log(10.0))
	return "%.1fe%d" % [x / pow(10.0, exponent), exponent]


func _sum(a: PackedFloat64Array) -> float:
	var total := 0.0
	for x in a:
		total += x
	return total


func _close(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) < 2.0 / 255.0 and absf(a.g - b.g) < 2.0 / 255.0 and absf(a.b - b.b) < 2.0 / 255.0


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("FAIL: " + message)
	else:
		print("ok    " + message)
