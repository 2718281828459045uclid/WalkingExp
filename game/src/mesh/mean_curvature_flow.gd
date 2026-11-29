class_name MeanCurvatureFlow
extends RefCounted
## Mean curvature flow of a triangle mesh, f_t = Δf, by backward Euler
## (implicit) or forward Euler (explicit) steps, with an optional volume
## restoration (Lesson 23, DDG §6.6).
##
## How the files relate:
##   HalfedgeMesh       (Lesson 21) the source mesh; read, never changed.
##                      The flow keeps a shallow copy whose connectivity
##                      arrays are shared with the source and whose
##                      positions are its own (_with_positions())
##   DiscreteCurvature  (Lesson 22) cotan weights and vertex areas of the
##                      current positions, recomputed at every step
##   CotanLaplacian     L and M from those weights and areas
##   SparseMatrix       M − hL
##   ConjugateGradient  one solve per coordinate
##   WeatheredRock      runs steps on a worker thread and draws the result
##
## The flow (README section 2):
##   Δf = −2HN       H the mean of the principal curvatures, H > 0 on a
##                   sphere with outward N (Lessons 09 and 22). DDG §6.6
##                   writes Δf = 2HN; README section 2 explains the sign
##   f_t = Δf        each point moves against its normal at speed 2H:
##                   bumps sink, hollows rise. On a sphere of radius r,
##                   r' = −2/r, so r² = r0² − 4t. Time t is in m².
##   explicit        f' = f + h M⁻¹ L f
##   implicit        (M − hL) f' = M f, solved here for the change
##                   d = f' − f:   (M − hL) d = h L f
##   restoration     one uniform scale about the centroid, s = ∛(V0 / V),
##                   puts the enclosed volume back to its first value;
##                   then (keep_base) a vertical shift returns the lowest
##                   vertex to its first height, so the rock stays on the
##                   ground. This is the rescaling of Desbrun et al. 1999.

enum Scheme {IMPLICIT, EXPLICIT}
const SCHEME_NAMES: Array[String] = ["implicit (backward Euler)", "explicit (forward Euler)"]

enum Restore {
	## Let the rock shrink, as the flow does.
	NONE,
	## Scale back to the first enclosed volume after every step.
	VOLUME,
}
const RESTORE_NAMES: Array[String] = ["none", "volume (uniform scale)"]

## What one step did, for the HUD, the tools and the tests.
class StepReport:
	extends RefCounted
	var scheme := 0
	var h := 0.0
	## CG iterations and final relative residual per coordinate (x, y, z);
	## empty for an explicit step.
	var iterations := PackedInt32Array()
	var residuals := PackedFloat64Array()
	var converged := true
	var weights_milliseconds := 0.0
	var assemble_milliseconds := 0.0
	var solve_milliseconds := 0.0
	var restore_milliseconds := 0.0
	var total_milliseconds := 0.0
	## Enclosed volume after the flow, before and after the restoration.
	var volume_flowed := 0.0
	var volume := 0.0
	var scale := 1.0
	var shift := 0.0
	## Largest and mean distance a vertex moved in this step (meters).
	var max_displacement := 0.0
	var mean_displacement := 0.0
	## False when the step produced coordinates that are not finite or
	## moved a vertex farther than divergence_limit; the step was undone.
	var finite := true


var source: HalfedgeMesh
var mesh: HalfedgeMesh
var area_rule: DiscreteCurvature.AreaRule = DiscreteCurvature.AreaRule.MIXED
var boundary: CotanLaplacian.Boundary = CotanLaplacian.Boundary.NEUMANN
var restore: Restore = Restore.NONE
var keep_base := false
var tolerance := 1e-8
var max_iterations := 2000
var preconditioned := true
## A step that moves a vertex farther than this (meters) is undone.
var divergence_limit := 1000.0

## Current coordinates, 64-bit.
var x := PackedFloat64Array()
var y := PackedFloat64Array()
var z := PackedFloat64Array()
var time := 0.0
var steps := 0
var initial_volume := 0.0
var initial_lowest := 0.0
## The Laplacian of the positions before the last step.
var laplacian: CotanLaplacian
var last: StepReport


func _init(halfedges: HalfedgeMesh) -> void:
	source = halfedges
	reset()


## Back to the source positions.
func reset() -> void:
	mesh = _with_positions(source, source.positions.duplicate())
	var n := source.vertex_count()
	x.resize(n)
	y.resize(n)
	z.resize(n)
	for v in n:
		var p := source.positions[v]
		x[v] = p.x
		y[v] = p.y
		z[v] = p.z
	time = 0.0
	steps = 0
	initial_volume = enclosed_volume()
	initial_lowest = lowest()
	laplacian = null
	last = null


## Q: Why copy every property instead of building a new HalfedgeMesh?
## A: A new build from the triangles would pair the two triangles of each
##    length-2 boundary loop of the pile (Lesson 21) and change the
##    topology. The copy shares the connectivity arrays with the source: a
##    packed array assigned to a second object is the same array, not a
##    copy, and a write into it would reach the source. Nothing in the
##    flow writes them. The positions are a new array, so the source mesh,
##    which Lessons 21-22 cache and draw, keeps its own.
static func _with_positions(from: HalfedgeMesh, new_positions: PackedVector3Array) -> HalfedgeMesh:
	var copy := HalfedgeMesh.new()
	for property in from.get_property_list():
		if property.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
			copy.set(property.name, from.get(property.name))
	copy.positions = new_positions
	return copy


## One flow step of length h (m²).
func step(h: float, scheme: Scheme = Scheme.IMPLICIT) -> StepReport:
	var report := StepReport.new()
	report.scheme = scheme
	report.h = h
	var started := Time.get_ticks_usec()
	var n := mesh.vertex_count()

	# Step 1. Cotan weights and vertex areas of the current positions.
	var curvature := DiscreteCurvature.compute(mesh, area_rule)
	laplacian = CotanLaplacian.build(curvature)
	report.weights_milliseconds = (Time.get_ticks_usec() - started) / 1000.0

	# Q: Which vertices do not move?
	# A: With Dirichlet conditions, the boundary vertices. Always, the
	#    vertices without area (no faces, or only degenerate ones): their
	#    rows of M − hL are zero, and the system would be singular there.
	var fixed := PackedByteArray()
	fixed.resize(n)
	for v in n:
		var pinned := boundary == CotanLaplacian.Boundary.DIRICHLET and laplacian.on_boundary[v] == 1
		fixed[v] = 1 if pinned or laplacian.masses[v] <= 0.0 else 0

	var coordinates: Array[PackedFloat64Array] = [x, y, z]
	var changes: Array[PackedFloat64Array] = []
	if scheme == Scheme.IMPLICIT:
		var assemble_started := Time.get_ticks_usec()
		var system := _implicit_system(h, fixed)
		report.assemble_milliseconds = (Time.get_ticks_usec() - assemble_started) / 1000.0
		var solve_started := Time.get_ticks_usec()
		for c in coordinates:
			# Q: Why solve for the change d instead of for f' itself?
			# A: (M − hL) f' = M f and (M − hL) d = h L f are the same
			#    equation (subtract (M − hL) f from both sides). The
			#    right-hand side h L f is small, of the size of the step's
			#    motion weighted by the masses, so CG's relative tolerance
			#    is measured against it, and not against M f, which
			#    carries coordinates meters from the origin.
			var rhs := laplacian.apply(c)
			for v in n:
				rhs[v] = 0.0 if fixed[v] else h * rhs[v]
			var solve := ConjugateGradient.solve(system, rhs, PackedFloat64Array(), tolerance, max_iterations, preconditioned)
			report.iterations.append(solve.iterations)
			report.residuals.append(solve.residual)
			report.converged = report.converged and solve.converged
			changes.append(solve.x)
		report.solve_milliseconds = (Time.get_ticks_usec() - solve_started) / 1000.0
	else:
		for c in coordinates:
			var lc := laplacian.apply(c)
			for v in n:
				lc[v] = 0.0 if fixed[v] else h * lc[v] / laplacian.masses[v]
			changes.append(lc)

	# Step 2. Move, unless the step diverged.
	var largest := 0.0
	var sum := 0.0
	for v in n:
		var d := sqrt(changes[0][v] * changes[0][v] + changes[1][v] * changes[1][v] + changes[2][v] * changes[2][v])
		if not is_finite(d):
			largest = INF
			break
		largest = maxf(largest, d)
		sum += d
	report.max_displacement = largest
	report.mean_displacement = sum / maxi(n, 1)
	if largest > divergence_limit:
		report.finite = false
		report.total_milliseconds = (Time.get_ticks_usec() - started) / 1000.0
		last = report
		return report
	for v in n:
		x[v] += changes[0][v]
		y[v] += changes[1][v]
		z[v] += changes[2][v]

	# Step 3. Restore the volume and the base.
	var restore_started := Time.get_ticks_usec()
	report.volume_flowed = enclosed_volume()
	if restore == Restore.VOLUME:
		_restore_volume(report)
	if keep_base:
		report.shift = initial_lowest - lowest()
		for v in n:
			y[v] += report.shift
	report.volume = enclosed_volume()
	report.restore_milliseconds = (Time.get_ticks_usec() - restore_started) / 1000.0

	# Q: Why assign the whole array once, at the end?
	# A: x, y, z are the 64-bit state, and the restoration and the base
	#    shift change them after the move. One conversion to 32-bit after
	#    the last change gives the positions that the next step's
	#    DiscreteCurvature reads. (Element writes into mesh.positions would
	#    not reach the source either way: reset() gave the copy its own
	#    array with duplicate().)
	mesh.positions = positions()
	time += h
	steps += 1
	report.total_milliseconds = (Time.get_ticks_usec() - started) / 1000.0
	last = report
	return report


## M − hL with Dirichlet rows and columns replaced by the identity.
##
## Q: Why may the columns of fixed vertices be zeroed without changing the
##    right-hand side?
## A: The unknown is the change d, and d = 0 at a fixed vertex: the terms
##    A_ij d_j with j fixed are 0 (DDG §6.7.1 with g = 0). Zeroing the
##    column as well as the row keeps the matrix symmetric for CG.
func _implicit_system(h: float, fixed: PackedByteArray) -> SparseMatrix:
	var system := laplacian.matrix.scaled_plus_diagonal(-h, laplacian.masses)
	for i in system.size:
		for k in range(system.row_starts[i], system.row_starts[i + 1]):
			var j := system.columns[k]
			if fixed[i] or fixed[j]:
				system.values[k] = 1.0 if i == j else 0.0
	return system


## s = ∛(V0 / V) about the centroid. Skipped when the volume has fallen
## below a millionth of V0: the mesh has collapsed to near a point, and
## the scale would blow up its round-off.
func _restore_volume(report: StepReport) -> void:
	var volume := report.volume_flowed
	if initial_volume <= 0.0 or volume <= initial_volume * 1e-6:
		return
	report.scale = pow(initial_volume / volume, 1.0 / 3.0)
	var c := centroid()
	for v in x.size():
		x[v] = c.x + report.scale * (x[v] - c.x)
		y[v] = c.y + report.scale * (y[v] - c.y)
		z[v] = c.z + report.scale * (z[v] - c.z)


# --- Measurements of the current positions ---

## The volume enclosed by the faces, by the divergence theorem: each
## triangle and the centroid c span a tetrahedron of signed volume
## (p0 − c) · ((p1 − c) × (p2 − c)) / 6.
##
## Q: Why the minus sign?
## A: Godot's triangles run clockwise seen from outside, so (p1 − p0) ×
##    (p2 − p0) points inward, and the triple products of an outward
##    oriented closed surface sum to −6V. On a surface with small holes
##    (the pile's cut) the sum still measures the enclosed volume up to
##    the volume of the cones over the holes.
func enclosed_volume() -> float:
	var c := centroid()
	var total := 0.0
	for f in mesh.face_count():
		var h := mesh.face_halfedge[f]
		var a := mesh.origin[h]
		var b := mesh.origin[h + 1]
		var d := mesh.origin[h + 2]
		var ax := x[a] - c.x
		var ay := y[a] - c.y
		var az := z[a] - c.z
		var bx := x[b] - c.x
		var by := y[b] - c.y
		var bz := z[b] - c.z
		var dx := x[d] - c.x
		var dy := y[d] - c.y
		var dz := z[d] - c.z
		total += ax * (by * dz - bz * dy) + ay * (bz * dx - bx * dz) + az * (bx * dy - by * dx)
	return -total / 6.0


## The mean of the vertex positions (64-bit sums, returned as Vector3).
func centroid() -> Vector3:
	var n := x.size()
	if n == 0:
		return Vector3.ZERO
	var sx := 0.0
	var sy := 0.0
	var sz := 0.0
	for v in n:
		sx += x[v]
		sy += y[v]
		sz += z[v]
	return Vector3(sx / n, sy / n, sz / n)


## The lowest y of the vertices that belong to a face.
func lowest() -> float:
	var low := INF
	for v in x.size():
		if mesh.vertex_halfedge[v] >= 0:
			low = minf(low, y[v])
	return low


## The total area of the faces (64-bit).
func surface_area() -> float:
	var total := 0.0
	for f in mesh.face_count():
		var h := mesh.face_halfedge[f]
		var a := mesh.origin[h]
		var b := mesh.origin[h + 1]
		var d := mesh.origin[h + 2]
		var ux := x[b] - x[a]
		var uy := y[b] - y[a]
		var uz := z[b] - z[a]
		var wx := x[d] - x[a]
		var wy := y[d] - y[a]
		var wz := z[d] - z[a]
		var cx := uy * wz - uz * wy
		var cy := uz * wx - ux * wz
		var cz := ux * wy - uy * wx
		total += 0.5 * sqrt(cx * cx + cy * cy + cz * cz)
	return total


## The mean distance of the vertices from their centroid; on a sphere mesh
## its radius.
func mean_radius() -> float:
	var c := centroid()
	var total := 0.0
	for v in x.size():
		total += Vector3(x[v] - c.x, y[v] - c.y, z[v] - c.z).length()
	return total / maxi(x.size(), 1)


func positions() -> PackedVector3Array:
	var result := PackedVector3Array()
	result.resize(x.size())
	for v in x.size():
		result[v] = Vector3(x[v], y[v], z[v])
	return result


## Unit vertex normals for drawing: the sum of the outward face normals
## weighted by face area (Lesson 22's vector-area normal), in 32-bit.
##
## Q: Why not DiscreteCurvature.vertex_normals?
## A: compute() would also measure every angle, area and curvature, which
##    the drawing does not need. This loop does one cross product per face.
func normals() -> PackedVector3Array:
	var result := PackedVector3Array()
	result.resize(x.size())
	result.fill(Vector3.ZERO)
	var p := positions()
	for f in mesh.face_count():
		var h := mesh.face_halfedge[f]
		var a := mesh.origin[h]
		var b := mesh.origin[h + 1]
		var d := mesh.origin[h + 2]
		# Clockwise corners: (b − a) × (d − a) points inward; its length is
		# twice the area.
		var inward := (p[b] - p[a]).cross(p[d] - p[a])
		result[a] -= inward
		result[b] -= inward
		result[d] -= inward
	for v in result.size():
		result[v] = result[v].normalized() if result[v].length_squared() > 0.0 else Vector3.UP
	return result
