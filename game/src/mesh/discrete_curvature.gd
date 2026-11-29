class_name DiscreteCurvature
extends RefCounted
## Curvature of a triangle mesh at its vertices, from angles, areas and
## cotangents alone (Lesson 22, DDG chapter 5).
##
## How the files relate:
##   HalfedgeMesh       (Lesson 21) the connectivity and the positions; read,
##                      never changed
##   this file          compute(): one pass over the faces (angles, cotangents,
##                      areas, normals), one pass over the vertices (defect,
##                      curvatures); keeps every intermediate array
##   CurvatureMap       colors the rock meshes by K, H, k1 or k2 and compares
##                      them with Lesson 09's implicit curvature
##   Lesson 23          reads edge_weights (the cotan weights) and the vertex
##                      areas to build the cotan Laplacian
##
## The quantities, per vertex i (README section 2 derives them):
##   angle sum      Θ_i = Σ of the corner angles of the faces at i
##   angle defect   d_i = 2π − Θ_i inside, π − Θ_i on the boundary
##                  (the integrated Gaussian curvature; DDG Exercise 5.9)
##   area gradient  ∇_i A = ½ Σ_j (cot α_ij + cot β_ij)(p_i − p_j)
##                  (DDG Exercise 5.4; points outward at a convex vertex)
##   vertex area    A_i, barycentric or mixed Voronoi (AreaRule)
##   K_i = d_i / A_i            H_i = (∇_i A · N_i) / (2 A_i)
##   k1, k2 = H ± sqrt(H² − K), with H² − K clamped at 0
## Sign: H > 0 on a sphere with outward normals, as in Lesson 09
## (ImplicitCurvature), so the two can be compared number for number.
##
## Precision: positions are Vector3 (32-bit). Every computation below copies
## the coordinates into 64-bit floats first, so that the angle sum of each
## triangle is π to about 1e-15 and Gauss-Bonnet holds to round-off of the
## sum (README P8, T2).

## How a vertex's share of the surface area is measured.
enum AreaRule {
	## One third of each face at the vertex (DDG Coding 13, p. 97).
	BARYCENTRIC,
	## The Voronoi cell inside non-obtuse triangles, a fixed fraction of
	## obtuse ones (Meyer, Desbrun, Schröder and Barr 2003).
	MIXED,
}
const AREA_NAMES: Array[String] = ["barycentric", "mixed Voronoi"]

var mesh: HalfedgeMesh
var area_rule: AreaRule = AreaRule.MIXED

# --- Per face halfedge h = 3f + c (corner c of face f) ---
## The interior angle of face f at the vertex origin[h], radians.
var corner_angles := PackedFloat64Array()

# --- Per halfedge (boundary halfedges included) ---
## cot of the angle opposite h in its face; 0 for a boundary halfedge.
var opposite_cotans := PackedFloat64Array()

# --- Per edge ---
## The cotan weight w_ij = ½ (cot α_ij + cot β_ij); one term on a boundary
## edge. Negative when α + β > π.
var edge_weights := PackedFloat64Array()

# --- Per face ---
var face_areas := PackedFloat64Array()
## Unit outward normal (Godot: corners clockwise seen from outside).
var face_normals := PackedVector3Array()

# --- Per vertex ---
var angle_sums := PackedFloat64Array()
var angle_defects := PackedFloat64Array()
var barycentric_areas := PackedFloat64Array()
var mixed_areas := PackedFloat64Array()
## The areas of area_rule; K and H divide by these.
var vertex_areas := PackedFloat64Array()
## ∇_i A, the cotan formula (meters). Equal to 2 H N A_i on a smooth
## surface: the integrated mean curvature normal.
var area_gradients := PackedVector3Array()
## Unit vector-area normal Σ A_f N_f (DDG §5.3, Exercise 5.6). Used only to
## give H a sign.
var vertex_normals := PackedVector3Array()
## Pointwise curvatures. NAN on boundary vertices and on vertices without
## area: there the defect is not a Gaussian curvature (README 3.4).
var gaussian := PackedFloat64Array()
var mean := PackedFloat64Array()
var k1 := PackedFloat64Array()
var k2 := PackedFloat64Array()

# --- Totals and counts ---
## Σ d_i over all vertices. Gauss-Bonnet: 2πχ.
var total_angle_defect := 0.0
var total_area := 0.0
## Faces with an angle above π/2.
var obtuse_faces := 0
## Interior edges with a negative cotan weight.
var negative_weights := 0
## Faces whose cross product has length 0 (cotangents set to 0).
var degenerate_faces := 0
## Interior vertices where H² < K and the square root was clamped.
var clamped_vertices := 0
var compute_milliseconds := 0.0


static func compute(halfedges: HalfedgeMesh, rule: AreaRule = AreaRule.MIXED) -> DiscreteCurvature:
	var result := DiscreteCurvature.new()
	result.mesh = halfedges
	result.area_rule = rule
	result._compute()
	return result


func _compute() -> void:
	var started := Time.get_ticks_usec()
	_allocate()
	for f in mesh.face_count():
		_add_face(f)
	_finish_edges()
	_finish_vertices()
	compute_milliseconds = (Time.get_ticks_usec() - started) / 1000.0


func _allocate() -> void:
	var faces := mesh.face_count()
	corner_angles.resize(3 * faces)
	opposite_cotans.resize(mesh.halfedge_count())
	opposite_cotans.fill(0.0)
	edge_weights.resize(mesh.edge_count())
	face_areas.resize(faces)
	face_normals.resize(faces)
	angle_sums = _zeros()
	barycentric_areas = _zeros()
	mixed_areas = _zeros()
	_gx = _zeros()
	_gy = _zeros()
	_gz = _zeros()
	_nx = _zeros()
	_ny = _zeros()
	_nz = _zeros()


## One 64-bit zero per vertex.
func _zeros() -> PackedFloat64Array:
	var array := PackedFloat64Array()
	array.resize(mesh.vertex_count())
	array.fill(0.0)
	return array


# 64-bit accumulators per vertex: area gradient (g) and vector area (n).
var _gx := PackedFloat64Array()
var _gy := PackedFloat64Array()
var _gz := PackedFloat64Array()
var _nx := PackedFloat64Array()
var _ny := PackedFloat64Array()
var _nz := PackedFloat64Array()


## One triangle: its three angles and cotangents, its area and normal, and
## its share of each corner's angle sum, areas and area gradient.
func _add_face(f: int) -> void:
	var h0 := mesh.face_halfedge[f]
	var corner := PackedInt32Array([mesh.origin[h0], mesh.origin[h0 + 1], mesh.origin[h0 + 2]])
	# The corners in 64-bit: x[c], y[c], z[c].
	var x := PackedFloat64Array()
	var y := PackedFloat64Array()
	var z := PackedFloat64Array()
	for c in 3:
		var p := mesh.positions[corner[c]]
		x.append(p.x)
		y.append(p.y)
		z.append(p.z)

	# Q: How is the angle at corner c measured?
	# A: With u and w the edges from corner c to the next two corners,
	#    u · w = |u||w| cos θ and |u × w| = |u||w| sin θ. atan2 of the two
	#    gives θ in [0, π] with full precision at every angle, where acos
	#    of the normalized dot product loses digits near 0 and π. The same
	#    two numbers give cot θ = (u · w) / |u × w| without a trigonometric
	#    function.
	var angle := PackedFloat64Array([0.0, 0.0, 0.0])
	var cotan := PackedFloat64Array([0.0, 0.0, 0.0])
	var cross_length := 0.0
	for c in 3:
		var a := (c + 1) % 3
		var b := (c + 2) % 3
		var ux := x[a] - x[c]
		var uy := y[a] - y[c]
		var uz := z[a] - z[c]
		var wx := x[b] - x[c]
		var wy := y[b] - y[c]
		var wz := z[b] - z[c]
		var dot := ux * wx + uy * wy + uz * wz
		var cx := uy * wz - uz * wy
		var cy := uz * wx - ux * wz
		var cz := ux * wy - uy * wx
		var sine := sqrt(cx * cx + cy * cy + cz * cz)
		angle[c] = atan2(sine, dot)
		cotan[c] = dot / sine if sine > 0.0 else 0.0
		if c == 0:
			cross_length = sine
			# Q: Which way does u × w point?
			# A: u = p1 − p0, w = p2 − p0. Seen from outside, Godot lists the
			#    corners clockwise, so u × w points inward (right-hand rule,
			#    HalfedgeInspector._face_lift()). The outward normal is
			#    −(u × w).
			if sine > 0.0:
				face_normals[f] = Vector3(-cx, -cy, -cz) / sine
			else:
				face_normals[f] = Vector3.ZERO

	if cross_length == 0.0:
		degenerate_faces += 1
	var area := 0.5 * cross_length
	face_areas[f] = area
	var obtuse := angle[0] > PI / 2.0 or angle[1] > PI / 2.0 or angle[2] > PI / 2.0
	if obtuse:
		obtuse_faces += 1

	for c in 3:
		var a := (c + 1) % 3
		var b := (c + 2) % 3
		var v := corner[c]
		corner_angles[h0 + c] = angle[c]
		angle_sums[v] += angle[c]
		# The halfedge from corner a to corner b lies opposite corner c.
		opposite_cotans[h0 + a] = cotan[c]
		barycentric_areas[v] += area / 3.0

		# The two edges at c, from c to a and from c to b, and their
		# squared lengths.
		var ax := x[a] - x[c]
		var ay := y[a] - y[c]
		var az := z[a] - z[c]
		var bx := x[b] - x[c]
		var by := y[b] - y[c]
		var bz := z[b] - z[c]
		var la := ax * ax + ay * ay + az * az
		var lb := bx * bx + by * by + bz * bz

		# Q: What is the mixed area of corner c in this face?
		# A: Inside a non-obtuse triangle, the part of the face closer to c
		#    than to the other corners (its Voronoi cell), bounded by the
		#    perpendicular bisectors of the two edges at c:
		#        (|c a|² cot(angle at b) + |c b|² cot(angle at a)) / 8.
		#    In an obtuse triangle the circumcenter lies outside, and the
		#    formula gives a negative area at some corner. Meyer et al.
		#    use A/2 for the obtuse corner and A/4 for the other two.
		if not obtuse:
			mixed_areas[v] += (la * cotan[b] + lb * cotan[a]) / 8.0
		elif angle[c] > PI / 2.0:
			mixed_areas[v] += area / 2.0
		else:
			mixed_areas[v] += area / 4.0

		# Q: What does this face add to the area gradient at c?
		# A: Exercise 5.3 of DDG: pulling c perpendicular to the opposite
		#    edge grows the area; written with cotangents,
		#        ½ (cot(angle at b) (c − a) + cot(angle at a) (c − b)).
		#    Summed over the faces at c, each edge c j collects the two
		#    angles opposite it: the cotan formula.
		_gx[v] -= 0.5 * (cotan[b] * ax + cotan[a] * bx)
		_gy[v] -= 0.5 * (cotan[b] * ay + cotan[a] * by)
		_gz[v] -= 0.5 * (cotan[b] * az + cotan[a] * bz)
		_nx[v] += area * face_normals[f].x
		_ny[v] += area * face_normals[f].y
		_nz[v] += area * face_normals[f].z
	total_area += area


func _finish_edges() -> void:
	for e in mesh.edge_count():
		var h := mesh.edge_halfedge[e]
		var t := mesh.twin[h]
		edge_weights[e] = 0.5 * (opposite_cotans[h] + opposite_cotans[t])
		if edge_weights[e] < 0.0 and not mesh.is_boundary_edge(e):
			negative_weights += 1


func _finish_vertices() -> void:
	var count := mesh.vertex_count()
	vertex_areas = mixed_areas if area_rule == AreaRule.MIXED else barycentric_areas
	angle_defects.resize(count)
	gaussian.resize(count)
	mean.resize(count)
	k1.resize(count)
	k2.resize(count)
	area_gradients.resize(count)
	vertex_normals.resize(count)
	total_angle_defect = 0.0
	for v in count:
		var boundary := mesh.is_boundary_vertex(v)
		# Q: Why π − Θ on the boundary?
		# A: A flat boundary vertex has Θ = π (half a disk), and π − Θ is
		#    the angle the boundary turns there, the discrete geodesic
		#    curvature of the boundary curve. With this convention the
		#    defects sum to 2πχ on every surface, with or without boundary
		#    (README P3(b)).
		angle_defects[v] = (PI if boundary else TAU) - angle_sums[v]
		total_angle_defect += angle_defects[v]
		area_gradients[v] = Vector3(_gx[v], _gy[v], _gz[v])
		var n_length := sqrt(_nx[v] * _nx[v] + _ny[v] * _ny[v] + _nz[v] * _nz[v])
		var nx := _nx[v] / n_length if n_length > 0.0 else 0.0
		var ny := _ny[v] / n_length if n_length > 0.0 else 0.0
		var nz := _nz[v] / n_length if n_length > 0.0 else 0.0
		vertex_normals[v] = Vector3(nx, ny, nz)
		var area := vertex_areas[v]
		if boundary or area <= 0.0:
			gaussian[v] = NAN
			mean[v] = NAN
			k1[v] = NAN
			k2[v] = NAN
			continue
		gaussian[v] = angle_defects[v] / area
		# Q: Why the dot product with the normal, and not the length of
		#    the area gradient?
		# A: On a smooth surface ∇A = 2 H N A points along the normal. On
		#    an irregular mesh it also has a tangential part, which is
		#    error; the length would count that error as curvature and lose
		#    the sign. The dot product keeps the normal part and its sign.
		mean[v] = (_gx[v] * nx + _gy[v] * ny + _gz[v] * nz) / (2.0 * area)
		var k := principal_curvatures(mean[v], gaussian[v])
		k1[v] = k[0]
		k2[v] = k[1]
		if mean[v] * mean[v] < gaussian[v]:
			clamped_vertices += 1


## [k1, k2] with k1 >= k2, the roots of k² − 2 H k + K = 0.
##
## Q: Why clamp H² − K at zero?
## A: On a smooth surface H² − K = ((k1 − k2) / 2)² >= 0. The discrete H and
##    K come from different formulas (cotangents against angles) and
##    different errors, so H² < K happens: near umbilic points (spheres)
##    and where the mesh is irregular. The clamp returns k1 = k2 = H there;
##    clamped_vertices counts how often (README P9).
##
## Q: Why an array and not a Vector2, as ImplicitCurvature.principal_curvatures()
##    of Lesson 09 returns?
## A: The formula is the same, but a Vector2 holds two 32-bit floats: k1 and
##    k2 would be rounded to 32 bits before they reach the 64-bit arrays.
##    A PackedFloat64Array keeps the precision of H and K.
static func principal_curvatures(h: float, k: float) -> PackedFloat64Array:
	var spread := sqrt(maxf(h * h - k, 0.0))
	return PackedFloat64Array([h + spread, h - spread])


# --- Totals ---

## 2πχ of the whole mesh: what Gauss-Bonnet says total_angle_defect is.
func gauss_bonnet_target() -> float:
	return TAU * mesh.euler_characteristic()


## total_angle_defect − 2πχ. Zero up to round-off on every mesh.
func gauss_bonnet_error() -> float:
	return total_angle_defect - gauss_bonnet_target()


## Σ d_i over the vertices of one component (its own Gauss-Bonnet).
func component_angle_defect(component: int) -> float:
	var total := 0.0
	for v in mesh.vertex_count():
		if mesh.vertex_component[v] == component:
			total += angle_defects[v]
	return total


## The cotan weight of the edge from a to b, or NAN if there is none.
func weight_between(a: int, b: int) -> float:
	for h in mesh.outgoing_halfedges(a):
		if mesh.tip(h) == b:
			return edge_weights[mesh.edge[h]]
	return NAN


## Interior vertices with a finite K.
func interior_count() -> int:
	var count := 0
	for v in mesh.vertex_count():
		if not is_nan(gaussian[v]):
			count += 1
	return count
