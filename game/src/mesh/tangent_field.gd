class_name TangentField
extends RefCounted
## A tangent vector field on a triangle mesh, stored in one of three ways,
## with conversions between them (Lesson 24, README P2, section 3.2).
##
## How the files relate:
##   FaceGeometry       areas, normals, hat gradients of the mesh; this class
##                      keeps a reference and reads them
##   DiscreteForms      d0, d1 and the Hodge stars act on EDGE storage
##                      (discrete 1-forms, DDG §4.8)
##   HodgeDecomposition, StreamlineTracer, FlowMap take FACE storage
##   FieldDisplay       draws FACE or VERTEX storage as arrows
##
## The three storages:
##   FACE    one vector per face, in the plane of the face. Piecewise
##           constant: what the gradient of a piecewise linear function is.
##           Jumps across edges.
##   VERTEX  one vector per vertex, in the vertex's tangent plane. Linear
##           inside each face when interpolated: continuous, for display and
##           for the flow map.
##   EDGE    one number per edge: ∫ X · t ds along the edge from origin to tip
##           of edge_halfedge[e]. A discrete 1-form (DDG §4.8.1): the
##           circulation of X along the edge.
##
## Conversions (each returns a new TangentField):
##   FACE → EDGE    the mean of X_f · (p_tip − p_origin) over the edge's faces
##   EDGE → FACE    the Whitney field at the face's barycenter (README P2(c))
##   FACE → VERTEX  area-weighted mean of the faces at the vertex, projected
##                  onto the vertex's tangent plane
##   VERTEX → FACE  mean of the three corners, projected onto the face plane
##   VERTEX → EDGE  trapezoid rule: ½ (Y_i + Y_j) · (p_j − p_i)
## FACE → EDGE → FACE and EDGE → FACE → EDGE return a gradient field
## unchanged (test_24_surface_fields.gd); for other fields they lose
## the part a piecewise constant field cannot hold.

enum Storage {FACE, VERTEX, EDGE}
const STORAGE_NAMES: Array[String] = ["per face", "per vertex", "per edge (1-form)"]

var geometry: FaceGeometry
var storage: Storage = Storage.FACE
## FACE or VERTEX storage.
var vectors := PackedVector3Array()
## EDGE storage, 64-bit.
var values := PackedFloat64Array()


static func on_faces(geo: FaceGeometry, face_vectors: PackedVector3Array) -> TangentField:
	var field := TangentField.new()
	field.geometry = geo
	field.storage = Storage.FACE
	field.vectors = face_vectors
	return field


static func on_vertices(geo: FaceGeometry, vertex_vectors: PackedVector3Array) -> TangentField:
	var field := TangentField.new()
	field.geometry = geo
	field.storage = Storage.VERTEX
	field.vectors = vertex_vectors
	return field


static func on_edges(geo: FaceGeometry, edge_values: PackedFloat64Array) -> TangentField:
	var field := TangentField.new()
	field.geometry = geo
	field.storage = Storage.EDGE
	field.values = edge_values
	return field


## −∇u per face: the field water follows on a surface whose height is u.
static func downhill(geo: FaceGeometry, u: PackedFloat64Array) -> TangentField:
	var g := geo.gradient(u)
	for f in g.size():
		g[f] = -g[f]
	return on_faces(geo, g)


func to_faces() -> TangentField:
	match storage:
		Storage.FACE:
			return on_faces(geometry, vectors.duplicate())
		Storage.VERTEX:
			return on_faces(geometry, _vertices_to_faces())
		_:
			return on_faces(geometry, _edges_to_faces())


func to_vertices() -> TangentField:
	match storage:
		Storage.VERTEX:
			return on_vertices(geometry, vectors.duplicate())
		Storage.FACE:
			return on_vertices(geometry, _faces_to_vertices(vectors))
		_:
			return on_vertices(geometry, _faces_to_vertices(_edges_to_faces()))


func to_edges() -> TangentField:
	match storage:
		Storage.EDGE:
			return on_edges(geometry, values.duplicate())
		Storage.FACE:
			return on_edges(geometry, _faces_to_edges())
		_:
			return on_edges(geometry, _vertices_to_edges())


## The vector at barycentric coordinates b of face f, in the face plane.
func sample(f: int, b: Vector3) -> Vector3:
	var mesh := geometry.mesh
	var h0 := 3 * f
	match storage:
		Storage.FACE:
			return vectors[f]
		Storage.VERTEX:
			var y := b.x * vectors[mesh.origin[h0]] + b.y * vectors[mesh.origin[h0 + 1]] + b.z * vectors[mesh.origin[h0 + 2]]
			var n := geometry.normals[f]
			return y - n * n.dot(y)
		_:
			return _whitney(f, b)


func vector_count() -> int:
	return vectors.size() if storage != Storage.EDGE else values.size()


# --- Conversions ---

func _faces_to_edges() -> PackedFloat64Array:
	var mesh := geometry.mesh
	var result := PackedFloat64Array()
	result.resize(mesh.edge_count())
	for e in mesh.edge_count():
		var h := mesh.edge_halfedge[e]
		var t := mesh.twin[h]
		var d := mesh.positions[mesh.origin[t]] - mesh.positions[mesh.origin[h]]
		var total := 0.0
		var count := 0
		for side in [h, t]:
			var f: int = mesh.face[side]
			if f >= 0:
				total += vectors[f].dot(d)
				count += 1
		result[e] = total / count if count > 0 else 0.0
	return result


## Q: What is the Whitney field, and why evaluate it at the barycenter?
## A: Whitney's interpolation turns the three edge values of a face into the
##    field W = Σ_edges ω_ab (φ_a ∇φ_b − φ_b ∇φ_a), linear in the face, whose
##    circulation along each edge is ω on that edge (README P2(c)).
##    At the barycenter every φ is 1/3, which leaves
##    (1/3) Σ ω_ab (∇φ_b − ∇φ_a): one vector per face. For ω = d0 u it is
##    ∇u.
func _edges_to_faces() -> PackedVector3Array:
	var result := PackedVector3Array()
	result.resize(geometry.mesh.face_count())
	for f in result.size():
		result[f] = _whitney(f, Vector3(1.0, 1.0, 1.0) / 3.0)
	return result


func _whitney(f: int, b: Vector3) -> Vector3:
	var mesh := geometry.mesh
	var total := Vector3.ZERO
	for c in 3:
		var h := 3 * f + c
		var a := c
		var d := (c + 1) % 3
		# The halfedge h runs from corner a to corner d; the edge's value is
		# stored for edge_halfedge, which runs one way or the other.
		var omega := values[mesh.edge[h]] * DiscreteForms.edge_sign(mesh, h)
		total += omega * (b[a] * geometry.hat_gradient(f, d) - b[d] * geometry.hat_gradient(f, a))
	return total


func _faces_to_vertices(face_vectors: PackedVector3Array) -> PackedVector3Array:
	var mesh := geometry.mesh
	var sums := PackedVector3Array()
	sums.resize(mesh.vertex_count())
	sums.fill(Vector3.ZERO)
	for f in mesh.face_count():
		for c in 3:
			var v := mesh.origin[3 * f + c]
			sums[v] += geometry.areas[f] * face_vectors[f]
	for v in sums.size():
		var n := geometry.vertex_normals[v]
		var area := 3.0 * geometry.vertex_areas[v]
		var y := sums[v] / area if area > 0.0 else Vector3.ZERO
		sums[v] = y - n * n.dot(y)
	return sums


func _vertices_to_faces() -> PackedVector3Array:
	var result := PackedVector3Array()
	result.resize(geometry.mesh.face_count())
	for f in result.size():
		result[f] = sample(f, Vector3(1.0, 1.0, 1.0) / 3.0)
	return result


func _vertices_to_edges() -> PackedFloat64Array:
	var mesh := geometry.mesh
	var result := PackedFloat64Array()
	result.resize(mesh.edge_count())
	for e in mesh.edge_count():
		var ends := mesh.edge_vertices(e)
		var d := mesh.positions[ends.y] - mesh.positions[ends.x]
		result[e] = 0.5 * (vectors[ends.x] + vectors[ends.y]).dot(d)
	return result
