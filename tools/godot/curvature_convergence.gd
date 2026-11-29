extends SceneTree
## Lesson 22: numerical tests of DiscreteCurvature (DDG §5.6), headless.
## Driven by tools/curvature_convergence.sh.
##
## Tables:
##   sphere   SdfSphere of radius 1 (center off the grid's points) meshed by
##            surface nets at cells 0.2, 0.1, 0.05, 0.025 m. Errors of the
##            discrete K and H against the exact curvature of the level set
##            through each vertex (1/r² and 1/r, r = distance to the
##            center), for both vertex areas; the same for Lesson 09's
##            implicit curvature (ImplicitCurvature.sample(), step 0.01);
##            the same for the mesh with its vertices projected onto the
##            sphere (connectivity unchanged).
##   ico      CurvatureShapes.icosphere(n), n = 1..5, against K = H = 1.
##   rocks    climbing_face.tres and boulder_pile.tres at three cells:
##            discrete minus implicit at the same vertices.
##   slopes   log(error ratio) / log(cell ratio) between successive rows:
##            the observed order of convergence.
## Errors: median, RMS (an L2 norm per vertex) and maximum (L∞) of the
## absolute error.
##
## Usage: Godot --headless --path game -s res://../tools/godot/curvature_convergence.gd -- [sphere|ico|rocks|all]

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var which := args[0] if args.size() > 0 else "all"
	if which == "sphere" or which == "all":
		_sphere_table()
	if which == "ico" or which == "all":
		_ico_table()
	if which == "rocks" or which == "all":
		_rock_table()
	quit(0)


func _sphere_table() -> void:
	var sphere := SdfSphere.new()
	sphere.center = Vector3(0.013, 0.027, 0.041)
	sphere.radius = 1.0
	print("# sphere r = 1 by surface nets: |error| median / RMS / max")
	print("# cell     V   area   K median  K RMS     K max     H median  H RMS     H max     | projected K med  H med | implicit K RMS  H RMS")
	var cells := [0.2, 0.1, 0.05, 0.025]
	var medians := {}
	for cell: float in cells:
		var grid := SdfGrid.sample(sphere, cell)
		var nets := SurfaceNets.new()
		nets.build(grid)
		var mesh := HalfedgeMesh.new()
		mesh.build(nets.positions, nets.indices)
		var projected_positions := nets.positions.duplicate()
		for i in projected_positions.size():
			projected_positions[i] = sphere.center + (projected_positions[i] - sphere.center).normalized()
		var projected := HalfedgeMesh.new()
		projected.build(projected_positions, nets.indices)
		var implicit_k := PackedFloat64Array()
		var implicit_h := PackedFloat64Array()
		for p in nets.positions:
			var r := float((p - sphere.center).length())
			var s := ImplicitCurvature.sample(sphere, p)
			implicit_k.append(s.gaussian - 1.0 / (r * r))
			implicit_h.append(s.mean - 1.0 / r)
		for rule in [DiscreteCurvature.AreaRule.BARYCENTRIC, DiscreteCurvature.AreaRule.MIXED]:
			var c := DiscreteCurvature.compute(mesh, rule)
			var cp := DiscreteCurvature.compute(projected, rule)
			var ek := PackedFloat64Array()
			var eh := PackedFloat64Array()
			var pk := PackedFloat64Array()
			var ph := PackedFloat64Array()
			for v in mesh.vertex_count():
				var r := float((mesh.positions[v] - sphere.center).length())
				ek.append(c.gaussian[v] - 1.0 / (r * r))
				eh.append(c.mean[v] - 1.0 / r)
				pk.append(cp.gaussian[v] - 1.0)
				ph.append(cp.mean[v] - 1.0)
			var name: String = ["bary", "mixed"][rule]
			medians["%s %s" % [name, cell]] = Vector2(_median(ek), _median(eh))
			print("%-6.3f %6d  %-5s  %s  %s  %s  %s  %s  %s  | %s  %s | %s  %s" % [cell, mesh.vertex_count(), name, _e(_median(ek)), _e(_rms(ek)), _e(_max(ek)), _e(_median(eh)), _e(_rms(eh)), _e(_max(eh)), _e(_median(pk)), _e(_median(ph)), _e(_rms(implicit_k)), _e(_rms(implicit_h))])
	print("# observed order (median error) between successive cells, mixed areas:")
	for i in range(1, cells.size()):
		var a: Vector2 = medians["mixed %s" % cells[i - 1]]
		var b: Vector2 = medians["mixed %s" % cells[i]]
		print("#   %.3f -> %.3f   K %.2f   H %.2f" % [cells[i - 1], cells[i], _order(a.x, b.x, cells[i - 1], cells[i]), _order(a.y, b.y, cells[i - 1], cells[i])])


func _ico_table() -> void:
	print("# icosphere r = 1: |error| RMS / max")
	print("# n      V   mean edge  bary K RMS  bary K max  mixed K RMS  mixed K max  mixed H RMS")
	var previous := Vector2.ZERO
	for n in range(1, 6):
		var mesh := HalfedgeMesh.from_triangles(CurvatureShapes.icosphere(n, 1.0), 0.0)
		var b := DiscreteCurvature.compute(mesh, DiscreteCurvature.AreaRule.BARYCENTRIC)
		var m := DiscreteCurvature.compute(mesh, DiscreteCurvature.AreaRule.MIXED)
		var bk := PackedFloat64Array()
		var mk := PackedFloat64Array()
		var mh := PackedFloat64Array()
		for v in mesh.vertex_count():
			bk.append(b.gaussian[v] - 1.0)
			mk.append(m.gaussian[v] - 1.0)
			mh.append(m.mean[v] - 1.0)
		var edge := _mean_edge(mesh)
		var order := ""
		if previous != Vector2.ZERO:
			order = "   order of mixed K RMS %.2f" % _order(previous.y, _rms(mk), previous.x, edge)
		previous = Vector2(edge, _rms(mk))
		print("%d %7d  %.4f     %s   %s   %s    %s    %s%s" % [n, mesh.vertex_count(), edge, _e(_rms(bk)), _e(_max(bk)), _e(_rms(mk)), _e(_max(mk)), _e(_rms(mh)), order])


func _rock_table() -> void:
	print("# rocks: |discrete - implicit| at the same vertices (vertices with |grad f| >= 0.5), mixed areas")
	print("# shape          cell     V   GB error   obtuse  w<0    K median  K p90     H median  H p90")
	for item in [["climbing_face", [0.16, 0.08, 0.04]], ["boulder_pile", [0.3, 0.15, 0.075]]]:
		var shape: SdfShape = load("res://data/rocks/%s.tres" % item[0])
		for cell: float in item[1]:
			var grid := SdfGrid.sample(shape, cell)
			var nets := SurfaceNets.new()
			nets.build(grid)
			var mesh := HalfedgeMesh.new()
			mesh.build(nets.positions, nets.indices)
			var c := DiscreteCurvature.compute(mesh)
			var dk := PackedFloat64Array()
			var dh := PackedFloat64Array()
			for v in nets.positions.size():
				if is_nan(c.gaussian[v]):
					continue
				var s := ImplicitCurvature.sample(shape, nets.positions[v])
				if s.gradient.length() < 0.5:
					continue
				dk.append(c.gaussian[v] - s.gaussian)
				dh.append(c.mean[v] - s.mean)
			print("%-14s %5.3f %6d  %s  %4.1f%%  %4.1f%%  %s  %s  %s  %s" % [item[0], cell, mesh.vertex_count(), _e(c.gauss_bonnet_error()), 100.0 * c.obtuse_faces / mesh.face_count(), 100.0 * c.negative_weights / mesh.edge_count(), _e(_median(dk)), _e(_quantile(dk, 0.9)), _e(_median(dh)), _e(_quantile(dh, 0.9))])


# --- Statistics of |x| over the finite values ---

func _median(a: PackedFloat64Array) -> float:
	return _quantile(a, 0.5)


func _quantile(a: PackedFloat64Array, q: float) -> float:
	var magnitudes := PackedFloat64Array()
	for x in a:
		magnitudes.append(absf(x))
	return Colormap.percentile(magnitudes, q)


func _rms(a: PackedFloat64Array) -> float:
	var total := 0.0
	var count := 0
	for x in a:
		if is_finite(x):
			total += x * x
			count += 1
	return sqrt(total / maxi(count, 1))


func _max(a: PackedFloat64Array) -> float:
	return _quantile(a, 1.0)


## Q: What is the observed order?
## A: If error ≈ C h^p, then log(e1 / e2) = p log(h1 / h2). On a log-log
##    plot of error against h, p is the slope. p = 2 halves h and quarters
##    the error; p = 0 means no convergence.
func _order(e1: float, e2: float, h1: float, h2: float) -> float:
	return log(e1 / e2) / log(h1 / h2)


func _mean_edge(mesh: HalfedgeMesh) -> float:
	var total := 0.0
	for e in mesh.edge_count():
		var ends := mesh.edge_vertices(e)
		total += mesh.positions[ends.x].distance_to(mesh.positions[ends.y])
	return total / mesh.edge_count()


## x as "m.mme±k" (GDScript's % operator has no %e).
func _e(x: float) -> String:
	if x == 0.0 or not is_finite(x):
		return "%-8s" % str(x)
	var exponent := floori(log(absf(x)) / log(10.0))
	return "%.2fe%+d" % [x / pow(10.0, exponent), exponent]
