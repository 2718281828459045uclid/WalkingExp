class_name CotanLaplacian
extends RefCounted
## The cotan-Laplace matrix L and the lumped mass matrix M of a triangle
## mesh, built from Lesson 22's cotan weights and vertex areas (Lesson 23,
## DDG §6.2–6.5, §6.7).
##
## How the files relate:
##   HalfedgeMesh       (Lesson 21) connectivity; read, never changed
##   DiscreteCurvature  (Lesson 22) edge_weights w_ij = ½(cot α + cot β) and
##                      vertex_areas A_i; this class reads both
##   SparseMatrix       holds L; assembled from four triplets per edge
##   ConjugateGradient  solves the Poisson problems below
##   MeanCurvatureFlow  builds one CotanLaplacian per flow step
##
## Sign convention (DDG §6.3, Exercise 6.4, §6.7.2):
##   (L u)_i = Σ_j w_ij (u_j − u_i)
##   L_ij = w_ij (j a neighbor of i),  L_ii = −Σ_j w_ij,  rows sum to 0.
## With this sign uᵀ L u = −Σ_edges w_ij (u_i − u_j)² ≤ 0 when all w ≥ 0:
## L is negative semi-definite, as the smooth Laplacian is (Exercise 6.4).
## It stays negative semi-definite with negative weights too (README P3):
## −uᵀLu is the Dirichlet energy ∫|∇u|² of the piecewise linear u (§6.2).
##
## M is diagonal, M_ii = A_i (the mixed Voronoi area by default, Lesson 22):
## a lumped mass matrix (README P1(d)).
## M⁻¹ L u is the pointwise Laplacian; L u alone is the Laplacian
## integrated over each vertex's dual cell (§6.3: "d ⋆ d", README P1(f)).
##
## Boundary (§6.7): a boundary edge has one cotangent, which is what
## Lesson 22 stores, so this L carries the natural (zero Neumann) condition
## at boundary vertices. Dirichlet conditions are imposed by the solvers.

## How values at boundary vertices are treated in a solve.
enum Boundary {
	## Zero normal derivative: boundary vertices are unknowns like the rest.
	NEUMANN,
	## Prescribed values: boundary vertices keep the values given.
	DIRICHLET,
}
const BOUNDARY_NAMES: Array[String] = ["Neumann (free)", "Dirichlet (fixed)"]

var mesh: HalfedgeMesh
var curvature: DiscreteCurvature
var matrix: SparseMatrix
## M_ii, one per vertex.
var masses := PackedFloat64Array()
## 1 for boundary vertices, 0 inside.
var on_boundary := PackedByteArray()
var build_milliseconds := 0.0


## L and M from an existing DiscreteCurvature (its mesh and area rule).
static func build(from: DiscreteCurvature) -> CotanLaplacian:
	var result := CotanLaplacian.new()
	result._build(from)
	return result


## Computes the curvature first; for meshes that have none yet.
static func from_mesh(halfedges: HalfedgeMesh, rule: DiscreteCurvature.AreaRule = DiscreteCurvature.AreaRule.MIXED) -> CotanLaplacian:
	return build(DiscreteCurvature.compute(halfedges, rule))


func _build(from: DiscreteCurvature) -> void:
	var started := Time.get_ticks_usec()
	curvature = from
	mesh = from.mesh
	var n := mesh.vertex_count()
	var triplets := SparseMatrix.Triplets.new()
	# Q: Why loop over edges and not over vertex pairs?
	# A: Two edges can join the same pair of vertices: the pile's cut leaves
	#    boundary loops of length 2 (Lesson 21). Each edge adds its own
	#    weight; from_triplets() sums the two into one entry (i, j).
	for e in mesh.edge_count():
		var h := mesh.edge_halfedge[e]
		var i := mesh.origin[h]
		var j := mesh.origin[mesh.twin[h]]
		var w := from.edge_weights[e]
		triplets.add(i, j, w)
		triplets.add(j, i, w)
		triplets.add(i, i, -w)
		triplets.add(j, j, -w)
	matrix = SparseMatrix.from_triplets(n, triplets)
	masses = from.vertex_areas.duplicate()
	on_boundary.resize(n)
	for v in n:
		on_boundary[v] = 1 if mesh.is_boundary_vertex(v) else 0
	build_milliseconds = (Time.get_ticks_usec() - started) / 1000.0


## L u: the Laplacian of u integrated over each dual cell.
func apply(u: PackedFloat64Array) -> PackedFloat64Array:
	return matrix.multiply(u)


## M⁻¹ L u: the pointwise Laplacian (NAN where a vertex has no area).
func pointwise(u: PackedFloat64Array) -> PackedFloat64Array:
	var lu := matrix.multiply(u)
	for i in lu.size():
		lu[i] = lu[i] / masses[i] if masses[i] > 0.0 else NAN
	return lu


func boundary_count() -> int:
	var count := 0
	for b in on_boundary:
		count += b
	return count


## Solves the Poisson equation Δφ = ρ (DDG §6.5) as L φ = M ρ.
##
## NEUMANN: on a closed mesh, or with zero flux through the boundary, a
## solution exists only if ∫ρ = 0 (Exercise 6.2, §6.7.2); the mean of ρ
## (weighted by M) is removed first, and φ is returned with mean 0.
## DIRICHLET: φ = g at boundary vertices (g one value per vertex; only the
## boundary entries are read).
##
## Q: Why solve with −L and −Mρ?
## A: Conjugate gradients needs a positive (semi-)definite matrix; −L is
##    one. The solution of (−L) φ = −M ρ is the same φ.
func solve_poisson(rho: PackedFloat64Array, boundary: Boundary = Boundary.NEUMANN,
		g := PackedFloat64Array(), tolerance: float = 1e-10, max_iterations: int = 5000) -> ConjugateGradient.Result:
	var n := mesh.vertex_count()
	var rhs := PackedFloat64Array()
	rhs.resize(n)
	var fixed := boundary == Boundary.DIRICHLET and boundary_count() > 0
	if fixed:
		return _solve_dirichlet(rho, g, tolerance, max_iterations)
	var total_mass := 0.0
	var total_source := 0.0
	for i in n:
		total_mass += masses[i]
		total_source += masses[i] * rho[i]
	var mean_rho := total_source / total_mass if total_mass > 0.0 else 0.0
	for i in n:
		rhs[i] = -masses[i] * (rho[i] - mean_rho)
	var result := ConjugateGradient.solve(matrix.scaled_plus_diagonal(-1.0, _zeros(n)), rhs, PackedFloat64Array(), tolerance, max_iterations, true)
	# Q: Why shift the solution?
	# A: L kills constants (rows sum to 0), so φ + c solves the problem as
	#    well as φ. Mean 0 picks one solution.
	var mean_phi := 0.0
	for i in n:
		mean_phi += masses[i] * result.x[i]
	mean_phi /= total_mass
	for i in n:
		result.x[i] -= mean_phi
	return result


## The Dirichlet problem in the symmetric form of DDG §6.7.1: the known
## values move to the right-hand side (b_I − L_IB g), and the rows and
## columns of boundary vertices become those of the identity.
func _solve_dirichlet(rho: PackedFloat64Array, g: PackedFloat64Array, tolerance: float, max_iterations: int) -> ConjugateGradient.Result:
	var n := mesh.vertex_count()
	var a := matrix.scaled_plus_diagonal(-1.0, _zeros(n))
	var rhs := PackedFloat64Array()
	rhs.resize(n)
	for i in n:
		rhs[i] = g[i] if on_boundary[i] else -masses[i] * rho[i]
	for i in n:
		for k in range(a.row_starts[i], a.row_starts[i + 1]):
			var j := a.columns[k]
			if on_boundary[i]:
				a.values[k] = 1.0 if j == i else 0.0
			elif on_boundary[j]:
				rhs[i] -= a.values[k] * g[j]
				a.values[k] = 0.0
	return ConjugateGradient.solve(a, rhs, PackedFloat64Array(), tolerance, max_iterations, true)


## Estimates λ_max of −M⁻¹L, the fastest-decaying mode of the heat flow,
## by power iteration. The explicit (forward Euler) flow step is stable for
## h < 2 / λ_max (README P5, O5).
##
## Q: Why iterate with M⁻¹(−L), which is not symmetric?
## A: It has the same eigenvalues as the symmetric M^(−½)(−L)M^(−½), all
##    real and ≥ 0. Power iteration converges to the largest one at the
##    rate λ₂/λ₁ per step.
##
## Q: Why a pseudo-random start vector?
## A: Power iteration finds λ_max only if the start has a component along
##    its eigenvector. A start with a pattern can have none: on the
##    icosphere n = 1, u_i = (−1)^i is orthogonal (in the M inner product)
##    to the top mode, λ = 18.18, and the iteration returns the next one,
##    17.69, which would put the explicit bound 3 % too high. A
##    pseudo-random vector (the generator of the tests) has a component
##    along every eigenvector unless by accident.
func largest_eigenvalue(iterations: int = 300) -> float:
	var n := mesh.vertex_count()
	var u := PackedFloat64Array()
	u.resize(n)
	var seed := 12345
	for i in n:
		seed = (seed * 1103515245 + 12345) % 2147483648
		u[i] = float(seed) / 2147483648.0 - 0.5
	var estimate := 0.0
	for k in iterations:
		var lu := matrix.multiply(u)
		# Rayleigh quotient in the M inner product: uᵀ(−L)u / uᵀMu.
		var top := 0.0
		var bottom := 0.0
		var norm := 0.0
		for i in n:
			top -= u[i] * lu[i]
			bottom += masses[i] * u[i] * u[i]
			lu[i] = -lu[i] / masses[i] if masses[i] > 0.0 else 0.0
			norm += lu[i] * lu[i]
		estimate = top / bottom if bottom > 0.0 else 0.0
		norm = sqrt(norm)
		if norm == 0.0:
			return estimate
		for i in n:
			u[i] = lu[i] / norm
	return estimate


static func _zeros(n: int) -> PackedFloat64Array:
	var array := PackedFloat64Array()
	array.resize(n)
	array.fill(0.0)
	return array
