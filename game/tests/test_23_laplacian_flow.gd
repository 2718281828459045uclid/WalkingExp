extends SceneTree
## Lesson 23: SparseMatrix, ConjugateGradient, CotanLaplacian and
## MeanCurvatureFlow on meshes built in code.
##   1. SparseMatrix: triplets sorted and summed, every diagonal stored, the
##      product against a dense computation, scaled_plus_diagonal().
##   2. Cotan Laplacian: symmetric, rows sum to 0 (icosphere, torus, grid
##      with boundary); negative semi-definite on random vectors; L applied
##      to a linear function is 0 at interior vertices of a jittered flat
##      grid; L · positions = −(Lesson 22's area gradient).
##   3. Conjugate gradients: a 1D Poisson matrix (SPD) with a known
##      solution, with and without Jacobi; at most n iterations; the true
##      residual below the tolerance.
##   4. Poisson problems: Dirichlet on a regular grid (u = x² + z², ρ = 4,
##      exact for the cotan matrix of right isosceles triangles); Neumann
##      on the icosphere (Δz = −2z, so φ = −z/2), error falling with n.
##   5. Mean curvature flow of a sphere: r² = r0² − 4t (H the mean of the
##      principal curvatures); the mesh follows the recursion of the
##      linearized backward Euler step r' = r³/(r² + 2h) to 1e-4, and the
##      error against 1 − 4t halves with h (first order in time).
##   6. Stability: λmax of the icosphere n = 1 against a dense solver (the
##      top mode, which a start of alternating signs misses); on a
##      jittered sphere, explicit steps at 3 h* (h* = 2/λmax)
##      roughen the surface; implicit steps at 3 h* smooth it. At 10 h*,
##      three implicit steps (t below r0²/4) follow the recursion of 5,
##      and three explicit steps throw vertices out past 1.5 r0.
##   7. Restoration: volume back to V0, lowest vertex back to its height;
##      the source HalfedgeMesh untouched; Dirichlet boundary vertices fixed.
## Run: Godot --headless --path game -s res://tests/test_23_laplacian_flow.gd

var _failures := 0


func _initialize() -> void:
	_check_sparse_matrix()
	_check_laplacian()
	_check_conjugate_gradient()
	_check_poisson()
	_check_sphere_flow()
	_check_stability()
	_check_restoration()
	print("test_23_laplacian_flow: %s" % ("ok" if _failures == 0 else "%d failure(s)" % _failures))
	quit(0 if _failures == 0 else 1)


func _check_sparse_matrix() -> void:
	# The matrix of the header of sparse_matrix.gd, entered out of order and
	# with the diagonal of row 1 split into two triplets.
	var t := SparseMatrix.Triplets.new()
	t.add(2, 2, 4.0)
	t.add(1, 0, -1.0)
	t.add(0, 1, -1.0)
	t.add(1, 1, 3.0)
	t.add(1, 2, -1.0)
	t.add(0, 0, 4.0)
	t.add(2, 1, -1.0)
	t.add(1, 1, 1.0)
	var a := SparseMatrix.from_triplets(3, t)
	_expect(a.row_starts == PackedInt32Array([0, 2, 5, 7]) and a.columns == PackedInt32Array([0, 1, 0, 1, 2, 1, 2]), "CSR layout of the header example: row_starts %s, columns %s" % [a.row_starts, a.columns])
	_expect(a.values == PackedFloat64Array([4, -1, -1, 4, -1, -1, 4]), "duplicates summed (3 + 1 on the diagonal of row 1)")
	var y := a.multiply(PackedFloat64Array([1.0, 2.0, 3.0]))
	_expect(y == PackedFloat64Array([2.0, 4.0, 10.0]), "A · (1, 2, 3) = (2, 4, 10)")
	var empty := SparseMatrix.from_triplets(2, SparseMatrix.Triplets.new())
	_expect(empty.nonzero_count() == 2 and empty.get_entry(1, 1) == 0.0, "every diagonal stored, 0 when no triplet names it")
	var b := a.scaled_plus_diagonal(-2.0, PackedFloat64Array([10.0, 20.0, 30.0]))
	_expect(b.get_entry(0, 0) == 2.0 and b.get_entry(1, 1) == 12.0 and b.get_entry(1, 2) == 2.0 and b.columns == a.columns, "D − 2A keeps the pattern")
	_expect(a.asymmetry() == 0.0 and a.quadratic_form(PackedFloat64Array([1.0, 1.0, 1.0])) == 8.0, "symmetric; 1ᵀA1 = 8")


func _check_laplacian() -> void:
	var meshes := {
		"icosphere": HalfedgeMesh.from_triangles(CurvatureShapes.icosphere(3, 1.0), 0.0),
		"torus": HalfedgeMesh.from_triangles(MeshPrimitives.torus(24, 12, 1.0, 0.35), 0.0),
		"grid": HalfedgeMesh.from_triangles(MeshPrimitives.grid(6, 5, 0.5), 0.0),
	}
	for key: String in meshes:
		var mesh: HalfedgeMesh = meshes[key]
		var lap := CotanLaplacian.from_mesh(mesh)
		var row := 0.0
		for i in lap.matrix.size:
			row = maxf(row, absf(lap.matrix.row_sum(i)))
		_expect(lap.matrix.asymmetry() == 0.0 and row < 1e-12, "%s: L symmetric, rows sum to 0 (largest |row sum| %s)" % [key, _sci(row)])
		var seed := 7
		var largest := -INF
		for trial in 5:
			var u := PackedFloat64Array()
			for v in mesh.vertex_count():
				seed = (seed * 1103515245 + 12345) % 2147483648
				u.append(float(seed) / 2147483648.0 - 0.5)
			largest = maxf(largest, lap.matrix.quadratic_form(u))
		_expect(largest < 0.0, "%s: uᵀLu < 0 for 5 random u (largest %s): negative semi-definite" % [key, _sci(largest)])
		var px := PackedFloat64Array()
		for v in mesh.vertex_count():
			px.append(mesh.positions[v].x)
		var lx := lap.apply(px)
		var gap := 0.0
		for v in mesh.vertex_count():
			gap = maxf(gap, absf(lx[v] + lap.curvature.area_gradients[v].x))
		_expect(gap < 1e-6, "%s: L · x = −(∂A/∂x) of Lesson 22 (largest gap %s; area_gradients are 32-bit)" % [key, _sci(gap)])

	# A flat grid with its interior vertices moved in the plane.
	var grid := MeshPrimitives.grid(6, 5, 0.5)
	for i in grid.positions.size():
		var p := grid.positions[i]
		var interior := p.x > 0.1 and p.x < 2.9 and p.z > 0.1 and p.z < 2.4
		if interior:
			grid.positions[i] = p + Vector3(0.11 * sin(3.7 * i), 0.0, 0.09 * cos(5.3 * i))
	var flat := HalfedgeMesh.from_triangles(grid, 0.0)
	var lap_flat := CotanLaplacian.from_mesh(flat)
	var linear := PackedFloat64Array()
	for v in flat.vertex_count():
		var p := flat.positions[v]
		linear.append(2.0 * p.x - 3.0 * p.z + 0.5)
	var l_linear := lap_flat.apply(linear)
	var worst := 0.0
	var boundary_largest := 0.0
	for v in flat.vertex_count():
		if lap_flat.on_boundary[v]:
			boundary_largest = maxf(boundary_largest, absf(l_linear[v]))
		else:
			worst = maxf(worst, absf(l_linear[v]))
	_expect(worst < 1e-12, "jittered flat grid: L(2x − 3z + 0.5) = 0 at interior vertices (largest %s)" % _sci(worst))
	_expect(boundary_largest > 0.1, "... but not at boundary vertices (largest %s): the natural Neumann rows" % _sci(boundary_largest))


func _check_conjugate_gradient() -> void:
	var n := 50
	var t := SparseMatrix.Triplets.new()
	for i in n:
		t.add(i, i, 2.0)
		if i > 0:
			t.add(i, i - 1, -1.0)
		if i < n - 1:
			t.add(i, i + 1, -1.0)
	var a := SparseMatrix.from_triplets(n, t)
	var truth := PackedFloat64Array()
	for i in n:
		truth.append(sin(0.3 * i) + 0.01 * i * i)
	var b := a.multiply(truth)
	for preconditioned in [true, false]:
		var result := ConjugateGradient.solve(a, b, PackedFloat64Array(), 1e-12, 1000, preconditioned)
		var error := 0.0
		for i in n:
			error = maxf(error, absf(result.x[i] - truth[i]))
		var ax := a.multiply(result.x)
		var r := 0.0
		var bb := 0.0
		for i in n:
			r += (b[i] - ax[i]) * (b[i] - ax[i])
			bb += b[i] * b[i]
		var true_residual := sqrt(r / bb)
		var ok := result.converged and result.iterations <= n and error < 1e-9 and true_residual < 1e-11
		_expect(ok, "CG (Jacobi %s) on the 1D Poisson matrix, n = 50: %d iterations, residual %s (true %s), error %s" % [preconditioned, result.iterations, _sci(result.residual), _sci(true_residual), _sci(error)])
		_expect(result.history.size() == result.iterations + 1 and result.history[0] == 1.0, "history: the starting residual (1 from x0 = 0) and one entry per iteration")
	var zero := ConjugateGradient.solve(a, PackedFloat64Array(_zeros(n)))
	_expect(zero.converged and zero.iterations == 0, "b = 0: x = 0 without iterating")

	# The flow matrix M − hL of the icosphere with a known solution.
	var mesh := HalfedgeMesh.from_triangles(CurvatureShapes.icosphere(3, 1.0), 0.0)
	var lap := CotanLaplacian.from_mesh(mesh)
	var system := lap.matrix.scaled_plus_diagonal(-0.01, lap.masses)
	var known := PackedFloat64Array()
	for v in mesh.vertex_count():
		known.append(mesh.positions[v].x * mesh.positions[v].y + 0.3)
	var solve := ConjugateGradient.solve(system, system.multiply(known), PackedFloat64Array(), 1e-10, 1000, true)
	var e := 0.0
	for v in mesh.vertex_count():
		e = maxf(e, absf(solve.x[v] - known[v]))
	_expect(solve.converged and e < 1e-8, "CG on M − 0.01 L (icosphere, 642 unknowns): %d iterations, error %s" % [solve.iterations, _sci(e)])


func _check_poisson() -> void:
	var grid := HalfedgeMesh.from_triangles(MeshPrimitives.grid(8, 6, 0.5), 0.0)
	var lap := CotanLaplacian.from_mesh(grid)
	var rho := PackedFloat64Array()
	var g := PackedFloat64Array()
	for v in grid.vertex_count():
		var p := grid.positions[v]
		rho.append(4.0)
		g.append(p.x * p.x + p.z * p.z)
	var result := lap.solve_poisson(rho, CotanLaplacian.Boundary.DIRICHLET, g)
	var error := 0.0
	for v in grid.vertex_count():
		error = maxf(error, absf(result.x[v] - g[v]))
	_expect(lap.boundary_count() == 28 and error < 1e-8, "Dirichlet: Δu = 4, u = x² + z² on the 28 boundary vertices of a 8 × 6 grid: error %s (%d iterations)" % [_sci(error), result.iterations])

	var errors := []
	for n in [2, 3, 4]:
		var sphere := HalfedgeMesh.from_triangles(CurvatureShapes.icosphere(n, 1.0), 0.0)
		var sphere_lap := CotanLaplacian.from_mesh(sphere)
		var z := PackedFloat64Array()
		for v in sphere.vertex_count():
			z.append(sphere.positions[v].z)
		var phi := sphere_lap.solve_poisson(z)
		var worst := 0.0
		for v in sphere.vertex_count():
			worst = maxf(worst, absf(phi.x[v] + 0.5 * z[v]))
		errors.append(worst)
	_expect(errors[0] < 5e-4 and errors[1] < errors[0] / 3.0 and errors[2] < errors[1] / 3.0, "Neumann on the icosphere: Δφ = z gives φ = −z/2; largest error %s, %s, %s for n = 2, 3, 4" % [_sci(errors[0]), _sci(errors[1]), _sci(errors[2])])


func _check_sphere_flow() -> void:
	var gaps := []
	for h in [0.01, 0.005]:
		var flow := MeanCurvatureFlow.new(HalfedgeMesh.from_triangles(CurvatureShapes.icosphere(2, 1.0), 0.0))
		var r := 1.0
		var recursion_gap := 0.0
		while flow.time < 0.2 - 1e-9:
			flow.step(h)
			# The linearized step on a sphere: L of radius r applied to the
			# new sphere of radius r' gives r' = r − 2h r' / r².
			r = r * r * r / (r * r + 2.0 * h)
			recursion_gap = maxf(recursion_gap, absf(flow.mean_radius() - r))
		var r2 := flow.mean_radius() * flow.mean_radius()
		gaps.append(r2 - (1.0 - 4.0 * flow.time))
		_expect(recursion_gap < 1e-4, "sphere, h = %s: the mesh radius follows r' = r³/(r² + 2h) to %s" % [h, _sci(recursion_gap)])
		_expect(absf(gaps[-1]) < 5.0 * h, "sphere, h = %s, t = 0.2: r² = %.5f against r0² − 4t = 0.2 (gap %.5f < 5h)" % [h, r2, gaps[-1]])
	_expect(gaps[0] > 0.0 and absf(gaps[0] / gaps[1] - 2.0) < 0.2, "halving h halves the gap (%.5f / %.5f = %.2f): first order in time" % [gaps[0], gaps[1], gaps[0] / gaps[1]])


func _check_stability() -> void:
	var triangles := CurvatureShapes.icosphere(3, 1.0)
	for i in triangles.positions.size():
		triangles.positions[i] *= 1.0 + 0.01 * sin(12.9898 * i)
	var mesh := HalfedgeMesh.from_triangles(triangles, 0.0)
	# The top mode of the icosphere n = 1 has no component along a start of
	# alternating signs (Q/A of largest_eigenvalue()). A dense generalized
	# eigensolver on the same L and M gives 18.1771; the next cluster is 17.70.
	var ico1 := CotanLaplacian.from_mesh(HalfedgeMesh.from_triangles(CurvatureShapes.icosphere(1, 1.0), 0.0))
	var top := ico1.largest_eigenvalue(400)
	_expect(absf(top - 18.1771) < 1e-3, "icosphere n = 1: λmax %.4f, the top mode (dense solver 18.1771), not the next cluster (17.70)" % top)
	var eigenvalue := CotanLaplacian.from_mesh(mesh).largest_eigenvalue(400)
	var bound := 2.0 / eigenvalue
	var start := _roughness(MeanCurvatureFlow.new(mesh))
	var rough := {}
	for scheme in [MeanCurvatureFlow.Scheme.EXPLICIT, MeanCurvatureFlow.Scheme.IMPLICIT]:
		var flow := MeanCurvatureFlow.new(mesh)
		for k in 12:
			flow.step(3.0 * bound, scheme)
		rough[scheme] = _roughness(flow)
	_expect(rough[MeanCurvatureFlow.Scheme.EXPLICIT] > 10.0 * start, "explicit, 12 steps of 3 h* (h* = %s): spread of radii grows from %.4f to %.4f" % [_sci(bound), start, rough[MeanCurvatureFlow.Scheme.EXPLICIT]])
	_expect(rough[MeanCurvatureFlow.Scheme.IMPLICIT] < start, "implicit, the same steps: spread falls to %.5f" % rough[MeanCurvatureFlow.Scheme.IMPLICIT])

	# Q: Why only 3 steps of 10 h*?
	# A: The sphere vanishes at t = r0²/4 = 0.25. Three steps reach
	#    t = 30 h* ≈ 0.19, so the radius still measures the flow: the
	#    implicit run must follow the recursion of P7(c), and the explicit
	#    run of the same steps must leave the sphere instead of shrinking it.
	var big := MeanCurvatureFlow.new(mesh)
	var thrown := MeanCurvatureFlow.new(mesh)
	var r := big.mean_radius()
	var finite := true
	var recursion_gap := 0.0
	for k in 3:
		finite = finite and big.step(10.0 * bound).finite
		thrown.step(10.0 * bound, MeanCurvatureFlow.Scheme.EXPLICIT)
		r = r * r * r / (r * r + 20.0 * bound)
		recursion_gap = maxf(recursion_gap, absf(big.mean_radius() - r))
	_expect(finite and big.time < 0.25 and recursion_gap < 1e-3, "implicit, 3 steps of 10 h* (t = %.3f < 0.25): mean radius %.4f follows r' = r³/(r² + 2h) to %s" % [big.time, big.mean_radius(), _sci(recursion_gap)])
	var largest := 0.0
	for v in thrown.x.size():
		largest = maxf(largest, Vector3(thrown.x[v], thrown.y[v], thrown.z[v]).length())
	_expect(largest > 1.5, "explicit, the same 3 steps: a vertex %.2f from the origin (start at most 1.01, implicit mean radius %.2f): diverged" % [largest, big.mean_radius()])


## The spread of the vertex distances from the centroid, relative to their mean.
func _roughness(flow: MeanCurvatureFlow) -> float:
	var c := flow.centroid()
	var low := INF
	var high := 0.0
	for v in flow.x.size():
		var r := Vector3(flow.x[v] - c.x, flow.y[v] - c.y, flow.z[v] - c.z).length()
		low = minf(low, r)
		high = maxf(high, r)
	return (high - low) / flow.mean_radius()


func _check_restoration() -> void:
	var triangles := CurvatureShapes.icosphere(3, 1.0)
	for i in triangles.positions.size():
		triangles.positions[i] *= 1.0 + 0.01 * sin(12.9898 * i)
	var source := HalfedgeMesh.from_triangles(triangles, 0.0)
	var before := source.positions.duplicate()
	var flow := MeanCurvatureFlow.new(source)
	flow.restore = MeanCurvatureFlow.Restore.VOLUME
	flow.keep_base = true
	var report := flow.step(0.02)
	_expect(report.volume_flowed < 0.95 * flow.initial_volume and absf(report.volume / flow.initial_volume - 1.0) < 1e-12, "volume: %.6f after the flow, %.9f after the scale %.5f (V0 %.9f)" % [report.volume_flowed, report.volume, report.scale, flow.initial_volume])
	_expect(absf(flow.lowest() - flow.initial_lowest) < 1e-12, "keep_base: the lowest vertex back at y = %.6f" % flow.initial_lowest)
	_expect(source.positions == before and flow.mesh != source and flow.mesh.positions != source.positions and flow.mesh.twin == source.twin, "the source HalfedgeMesh keeps its positions; the flow's copy has its own positions and the same connectivity")
	flow.reset()
	_expect(flow.steps == 0 and flow.time == 0.0 and flow.positions() == source.positions, "reset() returns to the source positions")

	# A grid with a bump, its boundary fixed.
	var grid := MeshPrimitives.grid(8, 8, 0.25)
	for i in grid.positions.size():
		var p := grid.positions[i]
		grid.positions[i].y = 0.3 * exp(-((p.x - 1.0) * (p.x - 1.0) + (p.z - 1.0) * (p.z - 1.0)) / 0.2)
	var bumpy := HalfedgeMesh.from_triangles(grid, 0.0)
	var pinned := MeanCurvatureFlow.new(bumpy)
	pinned.boundary = CotanLaplacian.Boundary.DIRICHLET
	for k in 3:
		pinned.step(0.01)
	var moved_boundary := 0.0
	var lowered := 0.0
	for v in bumpy.vertex_count():
		var d := Vector3(pinned.x[v], pinned.y[v], pinned.z[v]) - bumpy.positions[v]
		if bumpy.is_boundary_vertex(v):
			moved_boundary = maxf(moved_boundary, d.length())
		else:
			lowered = minf(lowered, d.y)
	_expect(moved_boundary == 0.0 and lowered < -0.05, "Dirichlet: the 32 boundary vertices stay, the bump sinks (by up to %.3f m)" % -lowered)


func _zeros(n: int) -> PackedFloat64Array:
	var array := PackedFloat64Array()
	array.resize(n)
	array.fill(0.0)
	return array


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
