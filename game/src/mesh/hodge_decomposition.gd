class_name HodgeDecomposition
extends RefCounted
## Splits a per-face tangent field X into a gradient, a rotated gradient and
## a remainder (Lesson 24, DDG §8.1, README P4–P5, section 3.6):
##
##   X = ∇α + J∇ψ + R
##
##   ∇α    exact part (curl-free): α solves (−L) α = b,  b_i = Σ A_f X_f · ∇φ_i
##   J∇ψ   co-exact part (divergence-free): ψ solves (−L) ψ = c,
##         c_i = Σ A_f X_f · J∇φ_i; ψ = 0 on the boundary
##   R     what is left: X − ∇α − J∇ψ
##
## How the files relate:
##   FaceGeometry      gradient(), rotated(), the two right-hand sides, the
##                     L² inner product Σ A_f X_f · Y_f
##   CotanLaplacian    (Lesson 23) L; −L is the stiffness matrix of the hat
##                     functions, positive semi-definite on every mesh
##   ConjugateGradient (Lesson 23) solves both systems
##   DiscreteForms     exact_potential_of_form() is DDG's first system in
##                     1-form form (d0ᵀ ⋆1 d0 α = d0ᵀ ⋆1 ω); for a gradient
##                     it gives the same α
##   SurfaceFlow       decomposes the designed wind field on the terrain
##
## Each solve is a least-squares fit: ∇α is the gradient field closest to X
## in the L² norm, so X − ∇α is orthogonal to every gradient (it has no
## divergence in the weak sense); J∇ψ is the closest rotated gradient. ∇α
## and J∇ψ are orthogonal on a closed mesh, and on a mesh with boundary when
## ψ = 0 there (README P5(c)).
##
## What R is (README P5(d)): on a smooth closed surface of genus g the
## remainder is a harmonic field, in a space of dimension 2g. With face
## fields and vertex potentials the counts do not add up: 2F numbers per
## field against (V − 1) + (V − 1) + 2g for the three parts (on a closed
## mesh F = 2V − 4 + 4g). R holds the harmonic part plus a discretization
## remainder that shrinks with the mesh. Polthier and Preuss (2003) make
## the split exact with one potential on edge midpoints (Crouzeix–Raviart
## functions); exercise E6.

var geometry: FaceGeometry
var laplacian: CotanLaplacian
var field := PackedVector3Array()
var exact := PackedVector3Array()
var coexact := PackedVector3Array()
var remainder := PackedVector3Array()
## Per vertex, 64-bit. α has mass-weighted mean 0; ψ is 0 on the boundary
## (or has mean 0 on a closed mesh).
var alpha := PackedFloat64Array()
var psi := PackedFloat64Array()
var exact_solve: ConjugateGradient.Result
var coexact_solve: ConjugateGradient.Result
## ‖·‖² = Σ A_f |·|² of the field and of the three parts.
var field_norm := 0.0
var exact_norm := 0.0
var coexact_norm := 0.0
var remainder_norm := 0.0
## ⟨exact, coexact⟩, ⟨exact, remainder⟩, ⟨coexact, remainder⟩.
var exact_coexact := 0.0
var exact_remainder := 0.0
var coexact_remainder := 0.0
var milliseconds := 0.0


static func decompose(geo: FaceGeometry, cotan: CotanLaplacian, face_field: PackedVector3Array,
		tolerance: float = 1e-10, max_iterations: int = 5000) -> HodgeDecomposition:
	var result := HodgeDecomposition.new()
	result._decompose(geo, cotan, face_field, tolerance, max_iterations)
	return result


func _decompose(geo: FaceGeometry, cotan: CotanLaplacian, face_field: PackedVector3Array, tolerance: float, max_iterations: int) -> void:
	var started := Time.get_ticks_usec()
	geometry = geo
	laplacian = cotan
	field = face_field
	# 1. The exact part: natural (Neumann) boundary, mean removed.
	exact_solve = solve_stiffness(cotan, geo.gradient_rhs(face_field), PackedByteArray(), PackedFloat64Array(), tolerance, max_iterations)
	alpha = _without_mean(exact_solve.x)
	exact = geo.gradient(alpha)

	# 2. The co-exact part, from the field itself.
	# Q: Why from X and not from X − ∇α?
	# A: ∇α and J∇ψ are orthogonal (with ψ = 0 on the boundary), so the
	#    rotated-gradient part of ∇α is zero; both right-hand sides give the
	#    same ψ up to the solver's tolerance, and this one does not depend
	#    on how well step 1 converged.
	var fixed := PackedByteArray()
	if cotan.boundary_count() > 0:
		fixed = cotan.on_boundary
	coexact_solve = solve_stiffness(cotan, geo.rotated_rhs(face_field), fixed, PackedFloat64Array(), tolerance, max_iterations)
	psi = coexact_solve.x if not fixed.is_empty() else _without_mean(coexact_solve.x)
	coexact = geo.rotated(geo.gradient(psi))

	# 3. The rest.
	remainder.resize(face_field.size())
	for f in face_field.size():
		remainder[f] = face_field[f] - exact[f] - coexact[f]
	field_norm = geo.inner_product(field, field)
	exact_norm = geo.inner_product(exact, exact)
	coexact_norm = geo.inner_product(coexact, coexact)
	remainder_norm = geo.inner_product(remainder, remainder)
	exact_coexact = geo.inner_product(exact, coexact)
	exact_remainder = geo.inner_product(exact, remainder)
	coexact_remainder = geo.inner_product(coexact, remainder)
	milliseconds = (Time.get_ticks_usec() - started) / 1000.0


## The three shares of ‖X‖²: (exact, co-exact, remainder).
func shares() -> Vector3:
	if field_norm <= 0.0:
		return Vector3.ZERO
	return Vector3(exact_norm, coexact_norm, remainder_norm) / field_norm


## The largest of the three |⟨a, b⟩| / ‖X‖²: 0 for orthogonal parts.
##
## Q: Why divide by ‖X‖² and not by ‖a‖ ‖b‖ (a cosine)?
## A: A part can be zero up to the solver's tolerance (the co-exact part of
##    −∇h). The cosine between two such leftovers is a ratio of two round-off
##    numbers and can be anything; measured against the whole field it is
##    as small as they are.
func largest_overlap() -> float:
	if field_norm <= 0.0:
		return 0.0
	return maxf(absf(exact_coexact), maxf(absf(exact_remainder), absf(coexact_remainder))) / field_norm


## max_f |X_f − (∇α + J∇ψ + R)_f| with ∇α and J∇ψ recomputed from the
## potentials: the recomposition check of section 3.6.
func recomposition_error() -> float:
	var g := geometry.gradient(alpha)
	var j := geometry.rotated(geometry.gradient(psi))
	var largest := 0.0
	for f in field.size():
		largest = maxf(largest, (field[f] - g[f] - j[f] - remainder[f]).length())
	return largest


## DDG §8.1.3, first system, for a 1-form ω: d0ᵀ ⋆1 d0 α = d0ᵀ ⋆1 ω, with
## d0ᵀ ⋆1 d0 = −L (Lesson 23 P1(f)). Returns α with mean 0.
static func exact_potential_of_form(cotan: CotanLaplacian, omega: PackedFloat64Array,
		tolerance: float = 1e-10, max_iterations: int = 5000) -> PackedFloat64Array:
	var mesh := cotan.mesh
	var rhs := DiscreteForms.d0_transpose(mesh, DiscreteForms.multiply(omega, cotan.curvature.edge_weights))
	var result := solve_stiffness(cotan, rhs, PackedByteArray(), PackedFloat64Array(), tolerance, max_iterations)
	var a := result.x
	var mean := 0.0
	for value in a:
		mean += value
	mean /= maxi(a.size(), 1)
	for i in a.size():
		a[i] -= mean
	return a


## Solves (−L) x = b. Vertices with fixed[i] = 1 keep x_i = values[i] (0 if
## values is empty): their rows and columns become those of the identity
## and the known values move to the right-hand side, as in Lesson 23's
## Dirichlet solve.
##
## Q: Does CG work when nothing is fixed, and −L has the constants in its
##    kernel?
## A: Yes, if b sums to zero on every connected component. The solve is
##    Jacobi-preconditioned: it is plain CG on D^(−1/2) (−L) D^(−1/2) with
##    right-hand side D^(−1/2) b, D the diagonal of −L. That matrix has the
##    kernel D^(1/2)·1, and D^(−1/2) b is orthogonal to it if and only if
##    Σ b_i = 0; then CG converges. The iterates keep Σ D_ii x_i = 0 but may
##    gain a constant (Σ x_i ≠ 0), which _without_mean() removes. The
##    right-hand sides of this class sum to zero on their own, because the
##    three ∇φ of a face add up to zero (README P5(b)).
static func solve_stiffness(cotan: CotanLaplacian, b: PackedFloat64Array, fixed: PackedByteArray,
		values: PackedFloat64Array, tolerance: float, max_iterations: int) -> ConjugateGradient.Result:
	var n := cotan.mesh.vertex_count()
	var zeros := PackedFloat64Array()
	zeros.resize(n)
	zeros.fill(0.0)
	var a := cotan.matrix.scaled_plus_diagonal(-1.0, zeros)
	var rhs := b.duplicate()
	if not fixed.is_empty():
		for i in n:
			if fixed[i]:
				rhs[i] = values[i] if not values.is_empty() else 0.0
		for i in n:
			for k in range(a.row_starts[i], a.row_starts[i + 1]):
				var j := a.columns[k]
				if fixed[i]:
					a.values[k] = 1.0 if j == i else 0.0
				elif fixed[j]:
					if not values.is_empty():
						rhs[i] -= a.values[k] * values[j]
					a.values[k] = 0.0
	return ConjugateGradient.solve(a, rhs, PackedFloat64Array(), tolerance, max_iterations, true)


## x with its area-weighted mean subtracted. Q: Why return a new array
## instead of changing x in place? A: x is the solver's result
## (exact_solve.x). A packed array passed to a function is shared with the
## caller, so a subtraction in place would change the stored solve result
## as well.
func _without_mean(x: PackedFloat64Array) -> PackedFloat64Array:
	var total := 0.0
	var weight := 0.0
	for i in x.size():
		total += geometry.vertex_areas[i] * x[i]
		weight += geometry.vertex_areas[i]
	if weight <= 0.0:
		return x
	var mean := total / weight
	var result := x.duplicate()
	for i in result.size():
		result[i] -= mean
	return result
