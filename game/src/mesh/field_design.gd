class_name FieldDesign
extends RefCounted
## The smoothest tangent field that takes given vectors at a few places
## (Lesson 24, DDG §8.4 at an introductory level, README P7, section 3.7).
##
## How the files relate:
##   CotanLaplacian      (Lesson 23) L, the Dirichlet energy of each
##                       component: −uᵀLu = ∫|∇u|²
##   HodgeDecomposition  solve_stiffness() with fixed vertices
##   FaceGeometry        vertex normals for the projection
##   SurfaceFlow         designs the wind field on the terrain from a few
##                       arrows (the scene's wind_points and wind_vectors)
##
## The method: write the field in one fixed frame of R³, Y = (Y_x, Y_y, Y_z),
## and minimize Σ over the three components of ∫|∇Y_c|², with Y fixed at the
## constrained vertices. Each component is then a discrete harmonic
## function: (−L) Y_c = 0 at the free vertices. Three Poisson solves, then
## each vector is projected onto its vertex's tangent plane.
##
## Q: When is "smooth in a fixed frame" the same as "smooth on the surface"?
## A: When all tangent planes lie close to one plane, as on the terrain:
##    they differ from the horizontal by at most 41°. On a curved surface a
##    field that is constant in R³ is not parallel on the surface, and the
##    projection creates zeros wherever the fixed vector is normal to the
##    surface (on a closed rock at least two, Poincaré–Hopf). Smoothness on
##    the surface needs a connection (DDG §8.3) and its trivial connections
##    (§8.4); exercise E8.
##
## Q: Why constrain disks and not single vertices?
## A: A harmonic function in the plane pinned at one point is a logarithm
##    near it: on a finer mesh the field returns to its surroundings ever
##    closer to the point, and the constraint shrinks to a spike (README
##    P7(c)). A disk of fixed radius keeps its influence under refinement.

class Result:
	extends RefCounted
	## VERTEX storage.
	var field: TangentField
	## The constrained vertices and how many vertices each disk caught.
	var constrained := PackedInt32Array()
	var disk_sizes := PackedInt32Array()
	## CG iterations of the three component solves.
	var iterations := PackedInt32Array()
	var converged := true
	var milliseconds := 0.0


## centers: points in mesh coordinates; vectors: the field there (projected
## onto each tangent plane at the end). Every vertex within radius of a
## center takes that center's vector; where disks overlap, the nearer
## center wins.
static func smoothest(geometry: FaceGeometry, cotan: CotanLaplacian, centers: PackedVector3Array,
		vectors: PackedVector3Array, radius: float, tolerance: float = 1e-10, max_iterations: int = 5000) -> Result:
	var started := Time.get_ticks_usec()
	var result := Result.new()
	var mesh := geometry.mesh
	var n := mesh.vertex_count()
	var fixed := PackedByteArray()
	fixed.resize(n)
	fixed.fill(0)
	var given := PackedVector3Array()
	given.resize(n)
	given.fill(Vector3.ZERO)
	var nearest := PackedFloat64Array()
	nearest.resize(n)
	nearest.fill(INF)
	var owner := PackedInt32Array()
	owner.resize(n)
	owner.fill(-1)
	result.disk_sizes.resize(centers.size())
	result.disk_sizes.fill(0)
	for k in centers.size():
		var best := -1
		var best_distance := INF
		for v in n:
			var d := mesh.positions[v].distance_to(centers[k])
			if d < best_distance:
				best_distance = d
				best = v
			if d <= radius and d < nearest[v]:
				nearest[v] = d
				fixed[v] = 1
				given[v] = vectors[k]
				owner[v] = k
		# A disk smaller than the spacing still pins its nearest vertex.
		if best >= 0 and best_distance < nearest[best]:
			nearest[best] = best_distance
			fixed[best] = 1
			given[best] = vectors[k]
			owner[best] = k
	for v in n:
		if fixed[v]:
			result.constrained.append(v)
			result.disk_sizes[owner[v]] += 1

	var components := []
	for axis in 3:
		var values := PackedFloat64Array()
		values.resize(n)
		for v in n:
			values[v] = given[v][axis]
		var zeros := PackedFloat64Array()
		zeros.resize(n)
		zeros.fill(0.0)
		var solve := HodgeDecomposition.solve_stiffness(cotan, zeros, fixed, values, tolerance, max_iterations)
		components.append(solve.x)
		result.iterations.append(solve.iterations)
		result.converged = result.converged and solve.converged
	var field := PackedVector3Array()
	field.resize(n)
	for v in n:
		var y := Vector3(components[0][v], components[1][v], components[2][v])
		var normal := geometry.vertex_normals[v]
		field[v] = y - normal * normal.dot(y)
	result.field = TangentField.on_vertices(geometry, field)
	result.milliseconds = (Time.get_ticks_usec() - started) / 1000.0
	return result
