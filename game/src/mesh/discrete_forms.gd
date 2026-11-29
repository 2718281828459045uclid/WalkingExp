class_name DiscreteForms
extends RefCounted
## The operators of discrete exterior calculus on a triangle mesh, applied
## element by element to arrays (Lesson 24, DDG §4.8.3–4.8.4, §8.1.3).
##
## How the files relate:
##   HalfedgeMesh       (Lesson 21) orientation: edge e runs along
##                      edge_halfedge[e]; face f runs along its halfedges
##                      3f, 3f + 1, 3f + 2
##   DiscreteCurvature  (Lesson 22) the cotan weights and vertex areas, which
##                      are the diagonal Hodge stars ⋆1 and ⋆0
##   CotanLaplacian     (Lesson 23) L; d0ᵀ ⋆1 d0 = −L (Lesson 23 P1(f))
##   TangentField       EDGE storage is a discrete 1-form
##   HodgeDecomposition exact_potential_of_form() solves DDG's first system
##
## Discrete k-forms are arrays: a 0-form one value per vertex, a 1-form one
## per edge, a 2-form one per face.
##   d0: 0-forms → 1-forms   (d0 u)_e = u_tip − u_origin
##   d1: 1-forms → 2-forms   (d1 ω)_f = Σ over the face's halfedges of ±ω_e,
##                           + where the halfedge runs along the edge
##   ⋆0 = A_i (vertex area), ⋆1 = w_e = |e*| / |e| = ½(cot α + cot β),
##   ⋆2 = 1 / A_f
## d1 d0 = 0: around a face the differences u_tip − u_origin cancel.
##
## No matrix is formed: each operator is a loop over the edges or faces.
## The incidence matrices of DDG §2.4 as lists of triples are Lesson 21's
## exercise E3, which stays open.

## +1 if halfedge h runs along its edge's orientation (edge_halfedge), −1
## if against it.
static func edge_sign(mesh: HalfedgeMesh, h: int) -> float:
	return 1.0 if mesh.edge_halfedge[mesh.edge[h]] == h else -1.0


static func d0(mesh: HalfedgeMesh, u: PackedFloat64Array) -> PackedFloat64Array:
	var result := PackedFloat64Array()
	result.resize(mesh.edge_count())
	for e in mesh.edge_count():
		var h := mesh.edge_halfedge[e]
		result[e] = u[mesh.origin[mesh.twin[h]]] - u[mesh.origin[h]]
	return result


static func d1(mesh: HalfedgeMesh, omega: PackedFloat64Array) -> PackedFloat64Array:
	var result := PackedFloat64Array()
	result.resize(mesh.face_count())
	for f in mesh.face_count():
		var total := 0.0
		for c in 3:
			var h := 3 * f + c
			total += edge_sign(mesh, h) * omega[mesh.edge[h]]
		result[f] = total
	return result


## d0ᵀ: each edge's value is added at its tip and subtracted at its origin.
static func d0_transpose(mesh: HalfedgeMesh, omega: PackedFloat64Array) -> PackedFloat64Array:
	var result := PackedFloat64Array()
	result.resize(mesh.vertex_count())
	result.fill(0.0)
	for e in mesh.edge_count():
		var h := mesh.edge_halfedge[e]
		result[mesh.origin[mesh.twin[h]]] += omega[e]
		result[mesh.origin[h]] -= omega[e]
	return result


## d1ᵀ: each face's value is added to its three edges with the face's sign.
static func d1_transpose(mesh: HalfedgeMesh, face_values: PackedFloat64Array) -> PackedFloat64Array:
	var result := PackedFloat64Array()
	result.resize(mesh.edge_count())
	result.fill(0.0)
	for f in mesh.face_count():
		for c in 3:
			var h := 3 * f + c
			result[mesh.edge[h]] += edge_sign(mesh, h) * face_values[f]
	return result


static func star0(curvature: DiscreteCurvature) -> PackedFloat64Array:
	return curvature.vertex_areas.duplicate()


## ⋆1, the cotan weight of each edge. Q: Is it positive?
## A: Only where α + β < π. On the rock meshes 16–18 % of the edges have
##    α + β > π (Lesson 22), and on a flat grid split along diagonals every
##    diagonal has α = β = 90° and weight 0. ⋆1 can then not be inverted,
##    and the inner product aᵀ ⋆1 b is not positive (README P4).
static func star1(curvature: DiscreteCurvature) -> PackedFloat64Array:
	return curvature.edge_weights.duplicate()


static func star2(curvature: DiscreteCurvature) -> PackedFloat64Array:
	var result := PackedFloat64Array()
	result.resize(curvature.face_areas.size())
	for f in result.size():
		var area := curvature.face_areas[f]
		result[f] = 1.0 / area if area > 0.0 else 0.0
	return result


## aᵀ diag(weights) b.
static func weighted_product(a: PackedFloat64Array, b: PackedFloat64Array, weights: PackedFloat64Array) -> float:
	var total := 0.0
	for i in a.size():
		total += a[i] * weights[i] * b[i]
	return total


static func multiply(a: PackedFloat64Array, weights: PackedFloat64Array) -> PackedFloat64Array:
	var result := a.duplicate()
	for i in result.size():
		result[i] *= weights[i]
	return result
