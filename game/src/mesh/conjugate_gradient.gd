class_name ConjugateGradient
extends RefCounted
## The conjugate gradient method for A x = b, A symmetric positive definite,
## with an optional Jacobi (diagonal) preconditioner (Lesson 23).
##
## How the files relate:
##   SparseMatrix       A; read through multiply() and diagonal() only
##   this file          the iteration, the stopping test, the record of the
##                      residual after every iteration
##   CotanLaplacian     solves Poisson problems with it
##   MeanCurvatureFlow  solves (M − hL) d = h L f, once per coordinate
##
## The idea, from the quadratic φ(x) = ½ xᵀAx − bᵀx, whose gradient is
## Ax − b = −r (the residual with its sign flipped):
##   steepest descent walks along r and zig-zags in a long narrow valley;
##   conjugate gradients walks along directions p_k that are A-orthogonal
##   (p_iᵀ A p_k = 0 for i ≠ k), so that a step never undoes an earlier
##   one. In exact arithmetic it ends after at most n steps; in practice
##   the error e_k = x − x_k, measured in the A-norm ‖e‖_A = √(eᵀAe),
##   obeys ‖e_k‖_A ≤ 2((√κ − 1)/(√κ + 1))^k ‖e_0‖_A, κ the condition
##   number of A (Shewchuk §9; README P6). The residual r = Ae, which the
##   stopping test reads, obeys it only up to a factor √κ and need not
##   fall at every step.
##
## Jacobi preconditioning solves with D⁻¹A in place of A (D = diag A),
## which evens out rows of very different scale: the mass matrix M makes
## rows of large and small vertex areas differ by orders of magnitude.

## The outcome of one solve.
class Result:
	extends RefCounted
	var x := PackedFloat64Array()
	var iterations := 0
	## ‖b − A x‖ / ‖b‖ at the end (0 when b = 0).
	var residual := 0.0
	var converged := false
	## ‖b − A x‖ / ‖b‖ before the first iteration and after each one.
	var history := PackedFloat64Array()
	var milliseconds := 0.0


## Solves A x = b. x0 is the first guess (zeros if empty). Stops when
## ‖b − A x‖ ≤ tolerance · ‖b‖ or after max_iterations.
static func solve(matrix: SparseMatrix, b: PackedFloat64Array, x0 := PackedFloat64Array(),
		tolerance: float = 1e-8, max_iterations: int = 1000, preconditioned: bool = true) -> Result:
	var started := Time.get_ticks_usec()
	var n := matrix.size
	var result := Result.new()

	var x := x0.duplicate() if x0.size() == n else _zeros(n)
	# Q: What does the preconditioner store?
	# A: 1 / A_ii per row: applying D⁻¹ is one multiplication per entry.
	#    Without preconditioning the factors are 1.
	var inverse_diagonal := _zeros(n)
	var d := matrix.diagonal()
	for i in n:
		inverse_diagonal[i] = 1.0 / d[i] if preconditioned and d[i] != 0.0 else 1.0

	var r := b.duplicate()
	var ax := matrix.multiply(x)
	for i in n:
		r[i] -= ax[i]
	var b_norm := sqrt(_dot(b, b))
	if b_norm == 0.0:
		# A x = 0 has the solution x = 0.
		result.x = _zeros(n)
		result.converged = true
		result.history.append(0.0)
		result.milliseconds = (Time.get_ticks_usec() - started) / 1000.0
		return result

	var z := _zeros(n)
	for i in n:
		z[i] = inverse_diagonal[i] * r[i]
	var p := z.duplicate()
	var rz := _dot(r, z)
	var relative := sqrt(_dot(r, r)) / b_norm
	result.history.append(relative)

	var k := 0
	while relative > tolerance and k < max_iterations:
		var ap := matrix.multiply(p)
		var pap := _dot(p, ap)
		# Q: When is pᵀAp not positive?
		# A: Never for a symmetric positive definite A and p ≠ 0. A value
		#    ≤ 0 means A is not SPD (a sign error in the assembly, or a
		#    vertex without area): the method has no step to take.
		if pap <= 0.0:
			break
		# Q: Why this step length?
		# A: alpha minimizes φ along p: d/dα φ(x + αp) = −pᵀr + α pᵀAp = 0,
		#    and pᵀr = zᵀr for the conjugate directions built below.
		var alpha := rz / pap
		for i in n:
			x[i] += alpha * p[i]
			r[i] -= alpha * ap[i]
		k += 1
		relative = sqrt(_dot(r, r)) / b_norm
		result.history.append(relative)
		for i in n:
			z[i] = inverse_diagonal[i] * r[i]
		var rz_next := _dot(r, z)
		# Q: Why does adding beta · p make the next direction A-orthogonal
		#    to every earlier one, and not only to the last?
		# A: The residuals are mutually orthogonal (in the D⁻¹ inner
		#    product), and A p_k lies in the span of two consecutive
		#    residuals. One correction against p_k is then enough; the
		#    earlier directions are orthogonal already. Shewchuk's notes
		#    (docs/references.md) derive it in section 8.
		var beta := rz_next / rz
		rz = rz_next
		for i in n:
			p[i] = z[i] + beta * p[i]

	result.x = x
	result.iterations = k
	result.residual = relative
	result.converged = relative <= tolerance
	result.milliseconds = (Time.get_ticks_usec() - started) / 1000.0
	return result


static func _dot(a: PackedFloat64Array, b: PackedFloat64Array) -> float:
	var total := 0.0
	for i in a.size():
		total += a[i] * b[i]
	return total


static func _zeros(n: int) -> PackedFloat64Array:
	var array := PackedFloat64Array()
	array.resize(n)
	array.fill(0.0)
	return array
