extends SceneTree
## Measurements of Lesson 23, headless. Called by tools/laplacian_flow.sh.
##
## Argument after "--": sphere, rocks, explicit or all.
##   sphere    icosphere: λ_max and the explicit bound per subdivision; the
##             Neumann Poisson error (Δφ = z); the flow's r² against 1 − 4t
##             and against the recursion r' = r³/(r² + 2h)
##   rocks     the boulder pile and the climbing face of the Lesson 22 scene:
##             sizes, assembly and product times, λ_max, CG iterations
##             against h with and without Jacobi, ten implicit steps of the
##             pile
##   explicit  forward Euler on the pile at fractions of the measured bound
##
## Every printed line starts with "#" (a heading) or a lowercase word.

var _what := "all"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_what = args[0]
	if _what in ["sphere", "all"]:
		_sphere()
	if _what in ["rocks", "explicit", "all"]:
		var scene: Node = (load("res://scenes/lessons/22_discrete_curvature.tscn") as PackedScene).instantiate()
		root.add_child(scene)
		for k in 3:
			await physics_frame
		var inspector := scene.get_node("Halfedges") as HalfedgeInspector
		var pile := inspector.mesh_for(scene.get_node("Rocks/Boulders"))
		var face := inspector.mesh_for(scene.get_node("ClimbFace"))
		if _what in ["rocks", "all"]:
			_rock("pile", pile)
			_rock("face", face)
			_flow_series(pile)
		if _what in ["explicit", "all"]:
			_explicit(pile)
		scene.queue_free()
	quit(0)


func _sphere() -> void:
	print("# icosphere (radius 1): n, V, lambda_max, h* = 2/lambda_max, Poisson max error |phi + z/2|, CG iterations")
	for n in [1, 2, 3, 4]:
		var mesh := HalfedgeMesh.from_triangles(CurvatureShapes.icosphere(n, 1.0), 0.0)
		var lap := CotanLaplacian.from_mesh(mesh)
		var eigenvalue := lap.largest_eigenvalue(400)
		var z := PackedFloat64Array()
		for v in mesh.vertex_count():
			z.append(mesh.positions[v].z)
		var phi := lap.solve_poisson(z)
		var worst := 0.0
		for v in mesh.vertex_count():
			worst = maxf(worst, absf(phi.x[v] + 0.5 * z[v]))
		print("ico n %d V %d lambda %s h* %s poisson %s its %d" % [n, mesh.vertex_count(), _sci(eigenvalue), _sci(2.0 / eigenvalue), _sci(worst), phi.iterations])
	print("# sphere flow to t = 0.2 (n = 3): h, steps, r^2 mesh, r^2 recursion, 1 - 4t, gap, ms per step, CG iterations of the first step")
	for h in [0.02, 0.01, 0.005, 0.0025]:
		var flow := MeanCurvatureFlow.new(HalfedgeMesh.from_triangles(CurvatureShapes.icosphere(3, 1.0), 0.0))
		var r := 1.0
		var first := PackedInt32Array()
		var total := 0.0
		while flow.time < 0.2 - 1e-9:
			var report := flow.step(h)
			total += report.total_milliseconds
			if first.is_empty():
				first = report.iterations
			r = r * r * r / (r * r + 2.0 * h)
		var mesh_r := flow.mean_radius()
		print("flow h %s steps %d mesh %.5f recursion %.5f exact %.5f gap %.5f ms %.1f its %s" % [h, flow.steps, mesh_r * mesh_r, r * r, 1.0 - 4.0 * flow.time, mesh_r * mesh_r - (1.0 - 4.0 * flow.time), total / flow.steps, first])


func _rock(label: String, mesh: HalfedgeMesh) -> void:
	var started := Time.get_ticks_usec()
	var curvature := DiscreteCurvature.compute(mesh)
	var curvature_ms := (Time.get_ticks_usec() - started) / 1000.0
	var lap := CotanLaplacian.build(curvature)
	var n := mesh.vertex_count()
	var u := PackedFloat64Array()
	for v in n:
		u.append(mesh.positions[v].x)
	started = Time.get_ticks_usec()
	for k in 20:
		lap.apply(u)
	var product_ms := (Time.get_ticks_usec() - started) / 20000.0
	var low := INF
	var high := 0.0
	var gershgorin := 0.0
	for i in n:
		var m := lap.masses[i]
		low = minf(low, m)
		high = maxf(high, m)
		var row := 0.0
		for k in range(lap.matrix.row_starts[i], lap.matrix.row_starts[i + 1]):
			row += absf(lap.matrix.values[k])
		gershgorin = maxf(gershgorin, row / m)
	var eigenvalue := lap.largest_eigenvalue(300)
	print("# %s" % label)
	print("size V %d E %d nonzeros %d (%.2f per row) csr %d KiB dense %d MB boundary %d" % [n, mesh.edge_count(), lap.matrix.nonzero_count(), float(lap.matrix.nonzero_count()) / n, lap.matrix.memory_bytes() / 1024, roundi(8.0 * n * n / 1.0e6), lap.boundary_count()])
	print("time curvature %.1f ms laplacian %.1f ms product %.2f ms" % [curvature_ms, lap.build_milliseconds, product_ms])
	print("mass min %s max %s; lambda_max %s (gershgorin bound %s); h* %s" % [_sci(low), _sci(high), _sci(eigenvalue), _sci(gershgorin), _sci(2.0 / eigenvalue)])
	for h in [1e-4, 1e-3, 1e-2, 3e-2]:
		var system := lap.matrix.scaled_plus_diagonal(-h, lap.masses)
		var rhs := lap.apply(u)
		for v in n:
			rhs[v] *= h
		var line := "cg h %s:" % _sci(h)
		for jacobi in [true, false]:
			var solve := ConjugateGradient.solve(system, rhs, PackedFloat64Array(), 1e-8, 5000, jacobi)
			line += " %s %d its %.0f ms" % ["jacobi" if jacobi else "plain", solve.iterations, solve.milliseconds]
		print(line)


func _flow_series(mesh: HalfedgeMesh) -> void:
	print("# pile: ten implicit steps of h = 0.01 m2, volume restored, base kept")
	var flow := MeanCurvatureFlow.new(mesh)
	flow.restore = MeanCurvatureFlow.Restore.VOLUME
	flow.keep_base = true
	var area0 := flow.surface_area()
	print("start volume %.4f area %.4f lowest %.4f" % [flow.initial_volume, area0, flow.initial_lowest])
	for k in 10:
		var r := flow.step(0.01)
		var mean_offset := 0.0
		var max_offset := 0.0
		for v in mesh.vertex_count():
			var d := Vector3(flow.x[v], flow.y[v], flow.z[v]).distance_to(mesh.positions[v])
			mean_offset += d / mesh.vertex_count()
			max_offset = maxf(max_offset, d)
		print("step %d t %.2f its %s total %.0f ms (weights %.0f assemble %.0f solve %.0f restore %.0f) flowed volume %.4f scale %.5f area %.3f moved %.4f/%.4f from source %.4f/%.4f" % [flow.steps, flow.time, r.iterations, r.total_milliseconds, r.weights_milliseconds, r.assemble_milliseconds, r.solve_milliseconds, r.restore_milliseconds, r.volume_flowed, r.scale, flow.surface_area(), r.mean_displacement, r.max_displacement, mean_offset, max_offset])


func _explicit(mesh: HalfedgeMesh) -> void:
	var lap := CotanLaplacian.from_mesh(mesh)
	var eigenvalue := lap.largest_eigenvalue(300)
	var bound := 2.0 / eigenvalue
	var n := mesh.vertex_count()
	print("# pile: heat flow u' = M^-1 L u of a random u with L fixed, 200 steps; largest |u| after 50, 100, 200 steps (start 0.5); h* = %s" % _sci(bound))
	for fraction in [0.5, 0.9, 0.99, 1.01, 1.1]:
		var u := PackedFloat64Array()
		var seed := 11
		for v in n:
			seed = (seed * 1103515245 + 12345) % 2147483648
			u.append(float(seed) / 2147483648.0 - 0.5)
		var line := "heat explicit %.2f h*:" % fraction
		for k in 200:
			var lu := lap.apply(u)
			for v in n:
				u[v] += fraction * bound * lu[v] / lap.masses[v]
			if k + 1 in [50, 100, 200]:
				var top := 0.0
				for v in n:
					top = maxf(top, absf(u[v]))
				line += " %s" % _sci(top)
		print(line)
	print("# pile: mean curvature flow, forward Euler with the weights recomputed each step; largest move in steps 1, 2, 3, 5, 10 (no restoration)")
	for fraction in [0.5, 1.1, 3.0, 30.0, 613.0]:
		var flow := MeanCurvatureFlow.new(mesh)
		var moves := []
		var started := Time.get_ticks_usec()
		for k in 10:
			var r := flow.step(fraction * bound, MeanCurvatureFlow.Scheme.EXPLICIT)
			if not r.finite:
				moves.append("undone at step %d (%s m)" % [k + 1, _sci(r.max_displacement)])
				break
			if k in [0, 1, 2, 4, 9]:
				moves.append(_sci(r.max_displacement))
		print("flow explicit %.1f h* (h %s): %s (%.0f ms per step)" % [fraction, _sci(fraction * bound), moves, (Time.get_ticks_usec() - started) / 1000.0 / maxi(flow.steps, 1)])
	for fraction in [30.0, 613.0]:
		var implicit := MeanCurvatureFlow.new(mesh)
		var r1 := implicit.step(fraction * bound)
		print("flow implicit one step of %.0f h* (h %s): largest move %s, %.0f ms" % [fraction, _sci(fraction * bound), _sci(r1.max_displacement), r1.total_milliseconds])


func _sci(x: float) -> String:
	if x == 0.0 or not is_finite(x):
		return str(x)
	var exponent := floori(log(absf(x)) / log(10.0))
	return "%.2fe%d" % [x / pow(10.0, exponent), exponent]
