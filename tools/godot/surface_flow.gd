extends SceneTree
## Measurements of Lesson 24, headless. Called by tools/surface_flow.sh.
##
## Argument after "--": gradient, weights, census, rocks, hodge, design or
## all.
##   gradient  the terrain's mesh gradient against Lesson 01's analytic
##             gradient at 17 to 257 vertices per side; the planar and
##             surface gradients of the same faces
##   weights   the Hodge star ⋆1 (cotan weights) of the terrain mesh and of
##             a flat grid: how many are negative or near zero
##   census    seeds, sinks, boundary exits, minima, accumulation and the
##             flow map (its error and clamped texels) at 65 and 129
##             vertices per side
##   rocks     the Lesson 24 scene's rocks: critical points per component,
##             where water from many rock vertices goes, for two detach
##             thresholds
##   hodge     torus, icosphere and terrain decompositions; the iterates
##             of preconditioned CG on the singular system; the wind field
##             of the scene on three grids
##   design    single-vertex against disk constraints under refinement
##
## Every printed line starts with "#" (a heading) or a lowercase word.

const SCENE := "res://scenes/lessons/24_flow_on_surfaces.tscn"
var _what := "all"
var _field: HeightField


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_what = args[0]
	_field = load("res://data/terrain/sandbox_height_field.tres") as HeightField
	if _what in ["gradient", "all"]:
		_gradient()
	if _what in ["weights", "all"]:
		_weights()
	if _what in ["census", "all"]:
		_census()
	if _what in ["hodge", "all"]:
		_hodge()
	if _what in ["design", "all"]:
		_design()
	if _what in ["rocks", "all"]:
		await _rocks()
	quit(0)


func _gradient() -> void:
	print("# gradient: mesh −∇h against Lesson 01's analytic gradient at the face centroids")
	print("# n   spacing   mean |error|   max |error|   mean angle   build ms   geometry ms")
	for n in [17, 33, 65, 129, 257]:
		var t := Time.get_ticks_usec()
		var mesh := HeightFieldMesh.build(_field, 128.0, n)
		var build := (Time.get_ticks_usec() - t) / 1000.0
		t = Time.get_ticks_usec()
		var geo := FaceGeometry.compute(mesh.halfedges)
		var geometry_ms := (Time.get_ticks_usec() - t) / 1000.0
		var planar := mesh.planar_gradients()
		var e := mesh.analytic_error(planar)
		print("grid %d %.3f m  %.5f  %.5f  %.3f°  %.0f  %.0f" % [n, mesh.spacing, e[0], e[1], e[2], build, geometry_ms])
		if n == 129:
			var worst: int = e[4]
			var c := geo.centroids[worst]
			print("worst face at (%.1f, %.1f): mesh %s, analytic %s" % [c.x, c.z, planar[worst], _field.gradient(Vector2(c.x, c.z))])
			var surface := geo.gradient(mesh.heights)
			var gap := 0.0
			for f in surface.size():
				var g := surface[f]
				var from_surface := Vector2(g.x, g.z) / (1.0 - g.length_squared())
				gap = maxf(gap, from_surface.distance_to(planar[f]))
			print("relation: max |(g.x, g.z)/(1 − |g|²) − ∇h| over %d faces = %s" % [surface.size(), _sci(gap)])
			var angles := 0
			for f in planar.size():
				var exact := _field.gradient(Vector2(geo.centroids[f].x, geo.centroids[f].z))
				if exact.length() > 0.02 and rad_to_deg(absf(exact.angle_to(planar[f]))) > 30.0:
					angles += 1
			print("faces with |∇h| > 0.02 and angle error > 30°: %d" % angles)


func _weights() -> void:
	print("# weights: ⋆1 = ½(cot α + cot β) per interior edge")
	var flat := HeightField.new()
	flat.tilt = Vector2.ZERO
	flat.mound_height = 0.0
	flat.ripple_amplitude = 0.0
	for item in [["terrain 129", _field], ["flat 129", flat]]:
		var mesh := HeightFieldMesh.build(item[1], 128.0, 129)
		var curvature := DiscreteCurvature.compute(mesh.halfedges)
		var interior := 0
		var negative := 0
		var tiny := 0
		var smallest := INF
		for e in mesh.halfedges.edge_count():
			if mesh.halfedges.is_boundary_edge(e):
				continue
			interior += 1
			var w := curvature.edge_weights[e]
			if w < 0.0:
				negative += 1
			if absf(w) < 1e-3:
				tiny += 1
			smallest = minf(smallest, absf(w))
		print("%s: %d interior edges, %d negative (%.1f %%), %d with |w| < 1e-3, smallest |w| %s" % [item[0], interior, negative, 100.0 * negative / interior, tiny, _sci(smallest)])


func _census() -> void:
	print("# census: seeds traced on the terrain mesh")
	for n in [65, 129]:
		var mesh := HeightFieldMesh.build(_field, 128.0, n)
		var geo := FaceGeometry.compute(mesh.halfedges)
		var down := TangentField.downhill(geo, mesh.heights)
		var tracer := StreamlineTracer.new(geo, down.vectors)
		var minima := CriticalPoints.classify(mesh.halfedges, mesh.heights)
		print("grid %d: %d minima, %d maxima, %d saddles (multiplicity %d), Σ index %d" % [n, minima.minima.size(), minima.maxima.size(), minima.saddles.size(), minima.saddle_multiplicity, minima.index_sum])
		for spacing in [4.0, 2.0]:
			var t := Time.get_ticks_usec()
			var counts := {}
			var reasons := PackedInt32Array([0, 0, 0, 0, 0, 0])
			var steps := 0
			var longest := 0
			var seeds := 0
			var length := 0.0
			var k := int(128.0 / spacing)
			for j in k:
				for i in k:
					var found := mesh.locate(-64.0 + (i + 0.5) * spacing, -64.0 + (j + 0.5) * spacing)
					var line := tracer.from_point(found[0], found[1])
					seeds += 1
					reasons[line.reason] += 1
					steps += line.steps
					longest = maxi(longest, line.steps)
					length += line.length
					if line.reason == StreamlineTracer.Reason.SINK:
						counts[line.end_vertex] = counts.get(line.end_vertex, 0) + 1
			var ms := (Time.get_ticks_usec() - t) / 1000.0
			var values := counts.values()
			values.sort()
			values.reverse()
			print("seeds every %.0f m: %d seeds, %d sink / %d boundary / %d flat / %d steps / %d cycle; %d sinks reached; largest %s; mean %.1f steps (max %d), mean length %.1f m; %.0f ms (%.0f µs per seed)" % [spacing, seeds, reasons[0], reasons[1], reasons[2], reasons[3], reasons[4], counts.size(), str(values.slice(0, 4)), float(steps) / seeds, longest, length / seeds, ms, 1000.0 * ms / seeds])
		var t2 := Time.get_ticks_usec()
		var acc := FlowAccumulation.compute(geo, mesh.heights)
		var acc_ms := (Time.get_ticks_usec() - t2) / 1000.0
		var drained := 0.0
		var largest := 0.0
		var largest_vertex := -1
		for v in acc.sinks:
			drained += acc.upstream[v]
			if acc.upstream[v] > largest:
				largest = acc.upstream[v]
				largest_vertex = v
		var out := 0.0
		for v in acc.outlets:
			out += acc.upstream[v]
		var p := mesh.halfedges.positions[largest_vertex]
		print("accumulation: %d sinks hold %.0f m², %d outlets %.0f m², total %.0f m²; largest basin %.0f m² at (%.0f, %.0f); %.1f ms" % [acc.sinks.size(), drained, acc.outlets.size(), out, geo.total_area, largest, p.x, p.z, acc_ms])
		var planar := mesh.planar_gradients()
		for f in planar.size():
			planar[f] = -planar[f]
		var vertex := mesh.vertex_average(planar)
		t2 = Time.get_ticks_usec()
		var image := FlowMap.build(mesh, vertex, acc.upstream, 128, 1.0)
		var map_ms := (Time.get_ticks_usec() - t2) / 1000.0
		var error := 0.0
		var total := 0.0
		var slopes := [0.25, 0.5, 1.0]
		# Per max_slope: texels the encoder clamps (the interpolated vertex
		# field, as in FlowMap.build) and texels where Lesson 01's |∇h|
		# exceeds max_slope (README T5).
		var clamped := [0, 0, 0]
		var analytic_above := [0, 0, 0]
		for j in 128:
			for i in 128:
				var x := -64.0 + (i + 0.5)
				var z := -64.0 + (j + 0.5)
				var exact := -_field.gradient(Vector2(x, z))
				var stored := FlowMap.velocity_at(image, i, j, 1.0)
				var d := stored.distance_to(exact)
				total += d
				error = maxf(error, d)
				var found := mesh.locate(x, z)
				var interpolated := Vector2.ZERO
				for c in 3:
					interpolated += found[1][c] * vertex[mesh.halfedges.origin[3 * found[0] + c]]
				for k in slopes.size():
					if interpolated.length() > slopes[k]:
						clamped[k] += 1
					if exact.length() > slopes[k]:
						analytic_above[k] += 1
		print("flow map 128²: %.0f ms; decoded against −∇h of Lesson 01: mean %.4f, max %.4f; clamped texels at max_slope 0.25, 0.5, 1: %s (Lesson 01's |∇h| above max_slope: %s)" % [map_ms, total / 16384.0, error, str(clamped), str(analytic_above)])


func _torus_field(geo: FaceGeometry) -> PackedVector3Array:
	var around := PackedVector3Array()
	for f in geo.mesh.face_count():
		var c := geo.centroids[f]
		var e := Vector3(-c.z, 0.0, c.x) / (c.x * c.x + c.z * c.z)
		var n := geo.normals[f]
		around.append(e - n * n.dot(e))
	return around


func _mesh(t: IndexedTriangles) -> HalfedgeMesh:
	var m := HalfedgeMesh.new()
	m.build(t.positions, t.indices)
	return m


func _hodge() -> void:
	print("# hodge: shares of ‖X‖² (exact, co-exact, remainder), largest |⟨a, b⟩| / ‖X‖², CG iterations, ms")
	for size in [[24, 12], [48, 24], [96, 48]]:
		var torus := _mesh(MeshPrimitives.torus(size[0], size[1], 1.0, 0.35))
		var geo := FaceGeometry.compute(torus)
		var d := HodgeDecomposition.decompose(geo, CotanLaplacian.from_mesh(torus), _torus_field(geo))
		_print_hodge("torus %d × %d, e_θ/ρ" % [size[0], size[1]], d)
	for n in [2, 3, 4]:
		var sphere := _mesh(CurvatureShapes.icosphere(n))
		var geo := FaceGeometry.compute(sphere)
		var x := PackedVector3Array()
		for f in sphere.face_count():
			var c := geo.centroids[f]
			var v := Vector3(1.0, 0.0, 0.3) + Vector3(-c.z, 0.0, c.x)
			var nn := geo.normals[f]
			x.append(v - nn * nn.dot(v))
		_print_hodge("icosphere %d, wind + rotation" % n, HodgeDecomposition.decompose(geo, CotanLaplacian.from_mesh(sphere), x))
	for n in [33, 65]:
		var mesh := HeightFieldMesh.build(_field, 128.0, n)
		var geo := FaceGeometry.compute(mesh.halfedges)
		_print_hodge("terrain %d, −∇h" % n, HodgeDecomposition.decompose(geo, CotanLaplacian.from_mesh(mesh.halfedges), TangentField.downhill(geo, mesh.heights).vectors))
	_singular_iterates()
	var flow := (load(SCENE) as PackedScene).instantiate()
	var node := flow.get_node("SurfaceFlow") as SurfaceFlow
	var points := node.wind_points
	var vectors := node.wind_vectors
	var radius := node.wind_radius
	flow.free()
	for n in [17, 33, 65]:
		var mesh := HeightFieldMesh.build(_field, 128.0, n)
		var geo := FaceGeometry.compute(mesh.halfedges)
		var lap := CotanLaplacian.from_mesh(mesh.halfedges)
		var centers := PackedVector3Array()
		var given := PackedVector3Array()
		for k in points.size():
			centers.append(Vector3(points[k].x, _field.height(points[k]), points[k].y))
			given.append(Vector3(vectors[k].x, 0.0, vectors[k].y))
		var t := Time.get_ticks_usec()
		var design := FieldDesign.smoothest(geo, lap, centers, given, radius)
		var design_ms := (Time.get_ticks_usec() - t) / 1000.0
		var d := HodgeDecomposition.decompose(geo, lap, design.field.to_faces().vectors)
		print("wind %d: design %s iterations, %d fixed vertices, %.0f ms" % [n, design.iterations, design.constrained.size(), design_ms])
		_print_hodge("wind %d" % n, d)
		var div := geo.divergence(d.remainder)
		var curl := geo.curl(d.remainder)
		var div_x := geo.divergence(design.field.to_faces().vectors)
		var largest := [0.0, 0.0, 0.0]
		for i in div.size():
			if mesh.halfedges.is_boundary_vertex(i):
				continue
			largest[0] = maxf(largest[0], absf(div[i]))
			largest[1] = maxf(largest[1], absf(curl[i]))
			largest[2] = maxf(largest[2], absf(div_x[i]))
		print("interior vertices: |div R| <= %s, |curl R| <= %s (|div X| up to %.3f)" % [_sci(largest[0]), _sci(largest[1]), largest[2]])


## README P5(b): Jacobi-preconditioned CG on (−L) x = b with nothing fixed.
## The iterates gain a constant (Σ x ≠ 0), while Σ D_ii x_i stays 0, D the
## diagonal of −L.
func _singular_iterates() -> void:
	var mesh := HeightFieldMesh.build(_field, 128.0, 33)
	var geo := FaceGeometry.compute(mesh.halfedges)
	var lap := CotanLaplacian.from_mesh(mesh.halfedges)
	var b := geo.gradient_rhs(TangentField.downhill(geo, mesh.heights).vectors)
	var diagonal := lap.matrix.diagonal()
	var b_sum := 0.0
	for value in b:
		b_sum += value
	var row := "terrain 33, −∇h, preconditioned CG from x = 0: Σ b %s;" % _sci(b_sum)
	for iterations in [1, 2, 5, 20]:
		var result := HodgeDecomposition.solve_stiffness(lap, b, PackedByteArray(), PackedFloat64Array(), 0.0, iterations)
		var plain := 0.0
		var weighted := 0.0
		for i in result.x.size():
			plain += result.x[i]
			weighted -= diagonal[i] * result.x[i]
		row += " after %d: Σ x %.3f, Σ D x %s;" % [iterations, plain, _sci(weighted)]
	print(row)


func _print_hodge(label: String, d: HodgeDecomposition) -> void:
	var s := d.shares()
	print("%s: %.6f %.6f %.6f  overlap %s  iterations %d, %d  %.0f ms" % [label, s.x, s.y, s.z, _sci(d.largest_overlap()), d.exact_solve.iterations, d.coexact_solve.iterations, d.milliseconds])


func _design() -> void:
	# A flat square of the terrain's size: the tangent planes do not turn,
	# so the energy measures the constraints alone.
	var flat := HeightField.new()
	flat.tilt = Vector2.ZERO
	flat.mound_height = 0.0
	flat.ripple_amplitude = 0.0
	print("# design on a flat 128 m square: two arrows, (4, 0) at (−20, 0) and (0, 4) at (20, 0); Dirichlet energy Σ ∫|∇Y_c|² and the field 8 m east of the first arrow")
	for radius in [0.0, 6.0]:
		for n in [33, 65, 129]:
			var mesh := HeightFieldMesh.build(flat, 128.0, n)
			var geo := FaceGeometry.compute(mesh.halfedges)
			var lap := CotanLaplacian.from_mesh(mesh.halfedges)
			var centers := PackedVector3Array([Vector3(-20, 0.0, 0), Vector3(20, 0.0, 0)])
			var t := Time.get_ticks_usec()
			var design := FieldDesign.smoothest(geo, lap, centers, PackedVector3Array([Vector3(4, 0, 0), Vector3(0, 0, 4)]), radius)
			var ms := (Time.get_ticks_usec() - t) / 1000.0
			var energy := 0.0
			for axis in [0, 2]:
				var u := PackedFloat64Array()
				for y in design.field.vectors:
					u.append(y[axis])
				energy -= lap.matrix.quadratic_form(u)
			var near := design.field.vectors[mesh.nearest_vertex(-12.0, 0.0)]
			var mid := design.field.vectors[mesh.nearest_vertex(0.0, 0.0)]
			print("radius %.0f, grid %d: %d fixed; Dirichlet energy %.2f; at 8 m east of the first arrow (%.2f, %.2f); at the middle (%.2f, %.2f); %s iterations, %.0f ms" % [radius, n, design.constrained.size(), energy, near.x, near.z, mid.x, mid.z, design.iterations, ms])


func _rocks() -> void:
	print("# rocks: the Lesson 24 scene")
	var scene: Node = (load(SCENE) as PackedScene).instantiate()
	root.add_child(scene)
	var flow := scene.get_node("SurfaceFlow") as SurfaceFlow
	var frames := 0
	while frames < 4000 and not flow.is_ready():
		await process_frame
		frames += 1
	print("timings (ms): %s" % flow.timings)
	for entry in flow.rock_entries:
		var m := entry.halfedges
		for c in m.component_count():
			var counts := [0, 0, 0, 0]
			for v in entry.census.minima:
				if m.vertex_component[v] == c:
					counts[0] += 1
			for v in entry.census.maxima:
				if m.vertex_component[v] == c:
					counts[1] += 1
			for v in entry.census.saddles:
				if m.vertex_component[v] == c:
					counts[2] += 1
			for v in m.vertex_count():
				if m.vertex_component[v] == c:
					counts[3] += entry.census.index[v]
			var comp := m.components[c]
			print("rock %s component %d: %d minima, %d maxima, %d saddles, Σ index %d; χ %d, boundary loops %d" % [entry.label, c, counts[0], counts[1], counts[2], counts[3], comp.euler_characteristic, comp.boundary_loops])
	for threshold in [-0.2, -1.01]:
		flow.detach_normal_y = threshold
		for entry in flow.rock_entries:
			var endings := {}
			var count := 0
			var m := entry.halfedges
			for v in range(0, m.vertex_count(), 7):
				if m.vertex_halfedge[v] < 0:
					continue
				var w := entry.transform * m.positions[v]
				if w.y < flow._ground_height(w.x, w.z) + 0.3:
					continue
				var line := entry.tracer.from_vertex(v)
				var key: String = StreamlineTracer.REASON_NAMES[line.reason]
				if line.reason == StreamlineTracer.Reason.STOPPED:
					key = "ground" if line.stop_code == SurfaceFlow.GROUND else "drips"
				endings[key] = endings.get(key, 0) + 1
				count += 1
			print("detach below %.2f, %s: %d starts above the ground: %s" % [threshold, entry.label, count, endings])
	flow.detach_normal_y = -0.2
	for path in flow.water_paths:
		print("spring path: %s, %.1f m" % [path.describe(), path.length])
	scene.queue_free()
	await process_frame


func _sci(x: float) -> String:
	if x == 0.0 or not is_finite(x):
		return str(x)
	var exponent := floori(log(absf(x)) / log(10.0))
	return "%.1fe%d" % [x / pow(10.0, exponent), exponent]
