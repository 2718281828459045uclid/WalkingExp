extends SceneTree
## Lesson 24: vector fields on meshes, headless.
##   1. FaceGeometry: the hat gradients of a face sum to 0 and step 1 along
##      their corner's altitude; the gradient of a linear function is
##      constant and exact (flat jittered grid, tilted grid, icosphere: the
##      tangential part of the constant vector).
##   2. DiscreteForms and TangentField: d1 d0 = 0; d0ᵀ ⋆1 d0 = −L; FACE →
##      EDGE of ∇u is d0 u, EDGE → FACE of d0 u is ∇u; the two right-hand
##      sides of FaceGeometry equal −L u; a constant field survives FACE →
##      VERTEX → FACE on a flat grid; VERTEX → EDGE of a constant field.
##   3. HodgeDecomposition: on a torus, a known field ∇α0 + J∇ψ0 + ½h0
##      returns α0, ψ0 and ½h0, with orthogonal parts; the field around the
##      torus (e_θ / ρ) is almost all remainder (harmonic); on a disk with
##      ψ = 0 on the boundary, −∇h is all exact; on the icosphere (genus 0)
##      a smooth field leaves a small remainder; the 1-form route of DDG
##      gives the same α.
##   4. StreamlineTracer: cone and bowl paths end at the center vertex
##      (SINK); a tilted plane ends at the low boundary; a flat plane is
##      FLAT; a V-shaped valley slides along its floor.
##   5. CriticalPoints: icosphere h = z (1 minimum, 1 maximum, Σ index 2 =
##      χ); tilted torus (Σ index 0).
##   6. FlowAccumulation: on the bowl everything drains to the center.
##   7. FlowMap: the byte encoding round-trips within half a step, 0 is
##      exact, a tilted plane decodes to its slope, the blue channel.
##   8. FieldDesign: equal constraints give a constant field; constrained
##      vertices keep their vectors; the field is tangent.
## Run: Godot --headless --path game -s res://tests/test_24_surface_fields.gd

var _failures := 0
var _seed := 12345


func _initialize() -> void:
	_check_geometry()
	_check_forms()
	_check_hodge()
	_check_streamlines()
	_check_critical_points()
	_check_accumulation()
	_check_flow_map()
	_check_design()
	print("test_24_surface_fields: %s" % ("ok" if _failures == 0 else "%d failure(s)" % _failures))
	quit(0 if _failures == 0 else 1)


# --- Meshes ---

func _random() -> float:
	_seed = (_seed * 1103515245 + 12345) % 2147483648
	return float(_seed) / 2147483648.0


func _mesh(t: IndexedTriangles) -> HalfedgeMesh:
	var m := HalfedgeMesh.new()
	m.build(t.positions, t.indices)
	return m


## A grid of n × n squares of side s centered on the origin, front +y, with
## heights h(x, z).
func _height_grid(n: int, s: float, h: Callable) -> HalfedgeMesh:
	var t := MeshPrimitives.grid(n, n, s)
	for i in t.positions.size():
		var p := t.positions[i] - Vector3(n * s * 0.5, 0.0, n * s * 0.5)
		t.positions[i] = Vector3(p.x, h.call(p.x, p.z), p.z)
	return _mesh(t)


func _values(m: HalfedgeMesh, f: Callable) -> PackedFloat64Array:
	var u := PackedFloat64Array()
	for p in m.positions:
		u.append(f.call(p))
	return u


# --- 1. Geometry ---

func _check_geometry() -> void:
	var t := MeshPrimitives.grid(6, 5, 0.5)
	for i in t.positions.size():
		t.positions[i] += Vector3(0.15 * (_random() - 0.5), 0.0, 0.15 * (_random() - 0.5))
	var flat := _mesh(t)
	var geo := FaceGeometry.compute(flat)
	var sums := 0.0
	var steps := 0.0
	for f in flat.face_count():
		var k := 3 * f
		sums = maxf(sums, Vector3(geo.hat_x[k] + geo.hat_x[k + 1] + geo.hat_x[k + 2], geo.hat_y[k] + geo.hat_y[k + 1] + geo.hat_y[k + 2], geo.hat_z[k] + geo.hat_z[k + 1] + geo.hat_z[k + 2]).length())
		for c in 3:
			var p_c := flat.positions[flat.origin[3 * f + c]]
			var p_a := flat.positions[flat.origin[3 * f + (c + 1) % 3]]
			steps = maxf(steps, absf(geo.hat_gradient(f, c).dot(p_c - p_a) - 1.0))
	_expect(sums < 1e-9 and steps < 1e-6, "hat gradients: Σ∇φ_c = 0 (%s), ∇φ_c · (p_c − p_a) = 1 (%s)" % [_sci(sums), _sci(steps)])
	_expect(geo.normals[0].distance_to(Vector3.UP) < 1e-6, "outward normal of the grid (front +y) is +y")
	var a := Vector3(2.0, 0.0, -3.0)
	var g := geo.gradient(_values(flat, func(p: Vector3) -> float: return a.dot(p) + 1.0))
	var error := 0.0
	for v in g:
		error = maxf(error, v.distance_to(a))
	_expect(error < 1e-5, "jittered flat grid: ∇(2x − 3z + 1) = (2, 0, −3) on every face (largest error %s)" % _sci(error))

	var sphere := _mesh(CurvatureShapes.icosphere(2))
	var sgeo := FaceGeometry.compute(sphere)
	var b := Vector3(0.3, -1.2, 0.7)
	var sg := sgeo.gradient(_values(sphere, func(p: Vector3) -> float: return b.dot(p)))
	error = 0.0
	for f in sg.size():
		var n := sgeo.normals[f]
		error = maxf(error, sg[f].distance_to(b - n * n.dot(b)))
	_expect(error < 1e-5, "icosphere: ∇(b · p) = b − (b · n) n, the tangential part, on all %d faces (error %s)" % [sg.size(), _sci(error)])
	var outward := true
	for f in sphere.face_count():
		outward = outward and sgeo.normals[f].dot(sgeo.centroids[f]) > 0.0
	_expect(outward, "icosphere face normals point outward")


# --- 2. Forms and storages ---

func _check_forms() -> void:
	var torus := _mesh(MeshPrimitives.torus(24, 12))
	var u := _values(torus, func(p: Vector3) -> float: return sin(3.0 * p.x) + p.y * p.z)
	var ddu := DiscreteForms.d1(torus, DiscreteForms.d0(torus, u))
	var largest := 0.0
	for x in ddu:
		largest = maxf(largest, absf(x))
	_expect(largest < 1e-12, "d1 d0 u = 0 on the torus (largest %s)" % _sci(largest))

	var sphere := _mesh(CurvatureShapes.icosphere(2))
	var curvature := DiscreteCurvature.compute(sphere)
	var laplacian := CotanLaplacian.build(curvature)
	var geo := FaceGeometry.compute(sphere)
	var w := _values(sphere, func(p: Vector3) -> float: return p.x * p.x - 0.5 * p.y + p.z * p.x * 3.0)
	var dec := DiscreteForms.d0_transpose(sphere, DiscreteForms.multiply(DiscreteForms.d0(sphere, w), DiscreteForms.star1(curvature)))
	var lw := laplacian.apply(w)
	var fem := geo.gradient_rhs(geo.gradient(w))
	var e1 := 0.0
	var e2 := 0.0
	var scale := 0.0
	for i in lw.size():
		e1 = maxf(e1, absf(dec[i] + lw[i]))
		e2 = maxf(e2, absf(fem[i] + lw[i]))
		scale = maxf(scale, absf(lw[i]))
	_expect(e1 < 1e-9 * scale and e2 < 1e-5 * scale, "d0ᵀ ⋆1 d0 w = −L w (%s) and Σ A_f ∇w · ∇φ_i = −(L w)_i (%s), |L w| up to %.3f" % [_sci(e1), _sci(e2), scale])
	var rot := geo.rotated_rhs(geo.rotated(geo.gradient(w)))
	var e3 := 0.0
	for i in lw.size():
		e3 = maxf(e3, absf(rot[i] + lw[i]))
	_expect(e3 < 1e-5 * scale, "Σ A_f J∇w · J∇φ_i = −(L w)_i: J is an isometry (%s)" % _sci(e3))

	var grad := TangentField.on_faces(geo, geo.gradient(w))
	var form := grad.to_edges()
	var d0w := DiscreteForms.d0(sphere, w)
	var e4 := 0.0
	for e in form.values.size():
		e4 = maxf(e4, absf(form.values[e] - d0w[e]))
	var back := TangentField.on_edges(geo, d0w).to_faces()
	var e5 := 0.0
	for f in back.vectors.size():
		e5 = maxf(e5, back.vectors[f].distance_to(grad.vectors[f]))
	_expect(e4 < 1e-5 and e5 < 1e-4, "FACE → EDGE of ∇w is d0 w (%s); EDGE → FACE (Whitney) of d0 w is ∇w (%s)" % [_sci(e4), _sci(e5)])

	var flat := _mesh(MeshPrimitives.grid(5, 4, 0.7))
	var fgeo := FaceGeometry.compute(flat)
	var constant := PackedVector3Array()
	constant.resize(flat.face_count())
	constant.fill(Vector3(0.4, 0.0, -1.1))
	var to_v := TangentField.on_faces(fgeo, constant).to_vertices()
	var to_f := to_v.to_faces()
	var e6 := 0.0
	for x in to_v.vectors:
		e6 = maxf(e6, x.distance_to(constant[0]))
	for x in to_f.vectors:
		e6 = maxf(e6, x.distance_to(constant[0]))
	var edges := to_v.to_edges()
	var e7 := 0.0
	for e in flat.edge_count():
		var ends := flat.edge_vertices(e)
		e7 = maxf(e7, absf(edges.values[e] - constant[0].dot(flat.positions[ends.y] - flat.positions[ends.x])))
	_expect(e6 < 1e-6 and e7 < 1e-6, "a constant field survives FACE → VERTEX → FACE (%s) and VERTEX → EDGE gives its circulations (%s)" % [_sci(e6), _sci(e7)])
	_expect(to_v.storage == TangentField.Storage.VERTEX and edges.storage == TangentField.Storage.EDGE and edges.values.size() == flat.edge_count(), "storages: %d vertex vectors, %d edge values" % [to_v.vectors.size(), edges.values.size()])


# --- 3. Hodge decomposition ---

func _check_hodge() -> void:
	var torus := _mesh(MeshPrimitives.torus(48, 24, 1.0, 0.35))
	var geo := FaceGeometry.compute(torus)
	var laplacian := CotanLaplacian.from_mesh(torus)
	# The field around the axis, e_θ / ρ: closed and co-closed (README P5).
	var around := PackedVector3Array()
	for f in torus.face_count():
		var c := geo.centroids[f]
		var rho2 := c.x * c.x + c.z * c.z
		var e := Vector3(-c.z, 0.0, c.x) / rho2
		var n := geo.normals[f]
		around.append(e - n * n.dot(e))
	var harmonic := HodgeDecomposition.decompose(geo, laplacian, around)
	var s := harmonic.shares()
	_expect(s.z > 0.99, "torus, e_θ / ρ: shares exact %s, co-exact %s, remainder %.5f (harmonic)" % [_sci(s.x), _sci(s.y), s.z])
	var h0 := harmonic.remainder

	var alpha0 := _values(torus, func(p: Vector3) -> float: return p.x * p.z + sin(2.0 * p.y) + 0.3 * p.x)
	var psi0 := _values(torus, func(p: Vector3) -> float: return cos(p.x) * p.y + 0.5 * p.z * p.z)
	var ga := geo.gradient(alpha0)
	var jp := geo.rotated(geo.gradient(psi0))
	var known := PackedVector3Array()
	for f in torus.face_count():
		known.append(ga[f] + jp[f] + 0.5 * h0[f])
	var d := HodgeDecomposition.decompose(geo, laplacian, known)
	var ea := _difference_up_to_constant(d.alpha, alpha0)
	var ep := _difference_up_to_constant(d.psi, psi0)
	var eh := 0.0
	var hmax := 0.0
	for f in h0.size():
		eh = maxf(eh, d.remainder[f].distance_to(0.5 * h0[f]))
		hmax = maxf(hmax, 0.5 * h0[f].length())
	_expect(ea < 1e-6 and ep < 1e-6 and eh < 1e-5 * hmax, "torus, ∇α0 + J∇ψ0 + ½h0: α0 back to %s, ψ0 to %s, ½h0 to %s (of %.3f)" % [_sci(ea), _sci(ep), _sci(eh), hmax])
	_expect(d.largest_overlap() < 1e-7 and d.recomposition_error() < 1e-5, "the three parts are L²-orthogonal (largest |⟨a, b⟩| / ‖X‖² %s); recomposed from α and ψ to %s" % [_sci(d.largest_overlap()), _sci(d.recomposition_error())])
	_expect(d.exact_solve.converged and d.coexact_solve.converged, "both CG solves converged (%d, %d iterations)" % [d.exact_solve.iterations, d.coexact_solve.iterations])
	var form_alpha := HodgeDecomposition.exact_potential_of_form(laplacian, DiscreteForms.d0(torus, alpha0))
	_expect(_difference_up_to_constant(form_alpha, alpha0) < 1e-6, "DDG's 1-form system d0ᵀ ⋆1 d0 α = d0ᵀ ⋆1 (d0 α0) returns α0 (%s)" % _sci(_difference_up_to_constant(form_alpha, alpha0)))

	var disk := _height_grid(16, 1.0, func(x: float, z: float) -> float: return 0.1 * x - 0.05 * z + 0.8 * sin(0.4 * x) * cos(0.3 * z))
	var dgeo := FaceGeometry.compute(disk)
	var dlap := CotanLaplacian.from_mesh(disk)
	var down := TangentField.downhill(dgeo, _values(disk, func(p: Vector3) -> float: return p.y))
	var dd := HodgeDecomposition.decompose(dgeo, dlap, down.vectors)
	var ds := dd.shares()
	_expect(ds.x > 1.0 - 1e-8 and ds.y < 1e-8 and ds.z < 1e-8, "disk (boundary, ψ = 0 there), −∇h: shares %.10f, %s, %s" % [ds.x, _sci(ds.y), _sci(ds.z)])
	_expect(dd.largest_overlap() < 1e-6, "disk: parts orthogonal (largest |⟨a, b⟩| / ‖X‖² %s)" % _sci(dd.largest_overlap()))

	var sphere := _mesh(CurvatureShapes.icosphere(3))
	var sgeo := FaceGeometry.compute(sphere)
	var slap := CotanLaplacian.from_mesh(sphere)
	# A smooth field sampled at the centroids (not the gradient of a
	# piecewise linear function): the projected wind plus the rotation
	# about the y axis, (−z, 0, x).
	var mixed := PackedVector3Array()
	for f in sphere.face_count():
		var n := sgeo.normals[f]
		var c := sgeo.centroids[f]
		var x := Vector3(1.0, 0.0, 0.3) + Vector3(-c.z, 0.0, c.x)
		mixed.append(x - n * n.dot(x))
	var sd := HodgeDecomposition.decompose(sgeo, slap, mixed)
	var ss := sd.shares()
	_expect(ss.z < 1e-3 and ss.x > 0.3 and ss.y > 0.3, "icosphere n = 3 (genus 0): projected wind + rotation about y: shares %.3f, %.3f, remainder %s" % [ss.x, ss.y, _sci(ss.z)])


func _difference_up_to_constant(a: PackedFloat64Array, b: PackedFloat64Array) -> float:
	var shift := 0.0
	for i in a.size():
		shift += a[i] - b[i]
	shift /= a.size()
	var largest := 0.0
	for i in a.size():
		largest = maxf(largest, absf(a[i] - b[i] - shift))
	return largest


# --- 4. Streamlines ---

func _check_streamlines() -> void:
	for shape in ["cone", "bowl"]:
		var h := (func(x: float, z: float) -> float: return sqrt(x * x + z * z)) if shape == "cone" else (func(x: float, z: float) -> float: return 0.1 * (x * x + z * z))
		var m := _height_grid(20, 1.0, h)
		var geo := FaceGeometry.compute(m)
		var down := TangentField.downhill(geo, _values(m, func(p: Vector3) -> float: return p.y))
		var tracer := StreamlineTracer.new(geo, down.vectors)
		var center := 10 * 21 + 10
		var all_center := true
		var count := 0
		for f in range(0, m.face_count(), 7):
			var line := tracer.from_point(f, Vector3(0.2, 0.3, 0.5))
			count += 1
			all_center = all_center and line.reason == StreamlineTracer.Reason.SINK and line.end_vertex == center
		_expect(all_center, "%s: all %d paths end in the SINK at the center vertex" % [shape, count])

	var plane := _height_grid(10, 1.0, func(x: float, _z: float) -> float: return 0.3 * x)
	var pgeo := FaceGeometry.compute(plane)
	var ptracer := StreamlineTracer.new(pgeo, TangentField.downhill(pgeo, _values(plane, func(p: Vector3) -> float: return p.y)).vectors)
	var line := ptracer.from_point(57, Vector3(0.3, 0.3, 0.4))
	_expect(line.reason == StreamlineTracer.Reason.BOUNDARY and absf(line.end_point().x + 5.0) < 1e-4, "tilted plane: BOUNDARY at x = %.4f (the low edge, −5)" % line.end_point().x)
	var start := line.points[0]
	_expect(absf(line.end_point().z - start.z) < 1e-4, "tilted plane: the path runs straight downhill (z %.4f → %.4f)" % [start.z, line.end_point().z])

	var flat := _height_grid(6, 1.0, func(_x: float, _z: float) -> float: return 0.0)
	var fgeo := FaceGeometry.compute(flat)
	var ftracer := StreamlineTracer.new(fgeo, TangentField.downhill(fgeo, _values(flat, func(p: Vector3) -> float: return p.y)).vectors)
	_expect(ftracer.from_point(5, Vector3(0.3, 0.3, 0.4)).reason == StreamlineTracer.Reason.FLAT, "flat plane: FLAT")

	var valley := _height_grid(12, 1.0, func(x: float, z: float) -> float: return absf(x) + 0.2 * z)
	var vgeo := FaceGeometry.compute(valley)
	var vtracer := StreamlineTracer.new(vgeo, TangentField.downhill(vgeo, _values(valley, func(p: Vector3) -> float: return p.y)).vectors)
	var vline := vtracer.from_point(2 * (8 * 12 + 9), Vector3(0.3, 0.3, 0.4))
	var end := vline.end_point()
	_expect(vline.reason == StreamlineTracer.Reason.BOUNDARY and absf(end.x) < 1e-5 and absf(end.z + 6.0) < 1e-5, "V-shaped valley: the path reaches the floor x = 0 and slides along it to the low end (%.4f, %.4f)" % [end.x, end.z])


# --- 5. Critical points ---

func _check_critical_points() -> void:
	var sphere := _mesh(CurvatureShapes.icosphere(3))
	var census := CriticalPoints.classify(sphere, _values(sphere, func(p: Vector3) -> float: return p.z + 0.01 * p.x))
	_expect(census.minima.size() == 1 and census.maxima.size() == 1 and census.saddles.is_empty() and census.index_sum == 2, "icosphere, height: 1 minimum, 1 maximum, no saddle, Σ index = 2 = χ")
	var torus := _mesh(MeshPrimitives.torus(24, 12))
	var tc := CriticalPoints.classify(torus, _values(torus, func(p: Vector3) -> float: return p.x + 0.3 * p.y))
	_expect(tc.index_sum == 0 and tc.minima.size() == 1 and tc.maxima.size() == 1 and tc.saddle_multiplicity == 2, "tilted torus: %d minimum, %d maximum, %d saddles; Σ index = 0 = χ" % [tc.minima.size(), tc.maxima.size(), tc.saddles.size()])


# --- 6. Accumulation ---

func _check_accumulation() -> void:
	var bowl := _height_grid(20, 1.0, func(x: float, z: float) -> float: return 0.1 * (x * x + z * z))
	var geo := FaceGeometry.compute(bowl)
	var acc := FlowAccumulation.compute(geo, _values(bowl, func(p: Vector3) -> float: return p.y))
	var center := 10 * 21 + 10
	_expect(acc.sinks.size() == 1 and acc.sinks[0] == center and absf(acc.upstream[center] - geo.total_area) < 1e-6 * geo.total_area, "bowl: one sink at the center, draining the whole area %.2f m² (%.2f)" % [geo.total_area, acc.upstream[center]])


# --- 7. Flow map ---

func _check_flow_map() -> void:
	var worst := 0.0
	for k in 1000:
		var v := Vector2(_random() * 2.0 - 1.0, _random() * 2.0 - 1.0) * 0.7
		var back := FlowMap.decode_velocity(FlowMap.encode_velocity(v, 1.0), 1.0)
		worst = maxf(worst, maxf(absf(back.x - v.x), absf(back.y - v.y)))
	_expect(worst <= 0.5 / 127.0 + 1e-12, "encoding round trip within half a step: %.5f <= %.5f" % [worst, 0.5 / 127.0])
	_expect(FlowMap.encode_velocity(Vector2.ZERO, 1.0) == Vector2i(128, 128) and FlowMap.decode_velocity(Vector2i(128, 128), 1.0) == Vector2.ZERO, "zero is byte 128 and decodes to 0")
	var long := FlowMap.decode_velocity(FlowMap.encode_velocity(Vector2(3.0, 4.0), 1.0), 1.0)
	_expect(absf(long.length() - 1.0) < 0.01 and absf(long.angle_to(Vector2(3.0, 4.0))) < 0.01, "a slope above max_slope is clamped to length 1, direction kept")

	var field := HeightField.new()
	field.tilt = Vector2(0.2, -0.1)
	field.mound_height = 0.0
	field.ripple_amplitude = 0.0
	var terrain := HeightFieldMesh.build(field, 16.0, 9)
	var planar := terrain.planar_gradients()
	for f in planar.size():
		planar[f] = -planar[f]
	var vertex := terrain.vertex_average(planar)
	var geo := FaceGeometry.compute(terrain.halfedges)
	var acc := FlowAccumulation.compute(geo, terrain.heights)
	var image := FlowMap.build(terrain, vertex, acc.upstream, 8, 1.0)
	var error := 0.0
	for j in 8:
		for i in 8:
			error = maxf(error, FlowMap.velocity_at(image, i, j, 1.0).distance_to(Vector2(-0.2, 0.1)))
	_expect(image.get_format() == Image.FORMAT_RGBA8 and image.get_width() == 8 and error < 1.0 / 127.0, "tilted plane: every texel decodes to −∇h = (−0.2, 0.1) within one step (%.4f)" % error)
	var blue_low := roundi(image.get_pixel(7, 0).b * 255.0)
	var blue_high := roundi(image.get_pixel(0, 7).b * 255.0)
	_expect(blue_high > blue_low, "blue: more water downhill (texel at low x, high z: %d) than uphill (%d)" % [blue_high, blue_low])


# --- 8. Design ---

func _check_design() -> void:
	var flat := _mesh(MeshPrimitives.grid(10, 10, 1.0))
	var geo := FaceGeometry.compute(flat)
	var laplacian := CotanLaplacian.from_mesh(flat)
	var w := Vector3(1.0, 0.0, 0.5)
	var same := FieldDesign.smoothest(geo, laplacian, PackedVector3Array([Vector3(2, 0, 2), Vector3(8, 0, 7)]), PackedVector3Array([w, w]), 1.2)
	var error := 0.0
	for y in same.field.vectors:
		error = maxf(error, y.distance_to(w))
	_expect(same.converged and error < 1e-8, "two equal constraints give the constant field (error %s)" % _sci(error))
	var a := Vector3(1.0, 0.0, 0.0)
	var b := Vector3(0.0, 0.0, 1.0)
	var two := FieldDesign.smoothest(geo, laplacian, PackedVector3Array([Vector3(1, 0, 5), Vector3(9, 0, 5)]), PackedVector3Array([a, b]), 1.2)
	var kept := true
	for v in two.constrained:
		var y := two.field.vectors[v]
		kept = kept and (y.distance_to(a) < 1e-12 or y.distance_to(b) < 1e-12)
	var middle := two.field.vectors[5 * 11 + 5]
	_expect(kept and two.disk_sizes[0] > 1 and absf(middle.x - 0.5) < 0.05 and absf(middle.z - 0.5) < 0.05, "constrained vertices (%d, %d per disk) keep their vectors; halfway the field is %s" % [two.disk_sizes[0], two.disk_sizes[1], middle])
	var sphere := _mesh(CurvatureShapes.icosphere(2))
	var sgeo := FaceGeometry.compute(sphere)
	var curved := FieldDesign.smoothest(sgeo, CotanLaplacian.from_mesh(sphere), PackedVector3Array([Vector3(1, 0, 0)]), PackedVector3Array([Vector3(0, 1, 0)]), 0.3)
	var normal_part := 0.0
	for v in sphere.vertex_count():
		normal_part = maxf(normal_part, absf(curved.field.vectors[v].dot(sgeo.vertex_normals[v])))
	_expect(normal_part < 1e-6, "on the icosphere the designed field is tangent (largest normal part %s)" % _sci(normal_part))


func _sci(x: float) -> String:
	if x == 0.0 or not is_finite(x):
		return str(x)
	var exponent := floori(log(absf(x)) / log(10.0))
	return "%.1fe%d" % [x / pow(10.0, exponent), exponent]


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("FAIL: " + message)
	else:
		print("ok    " + message)
