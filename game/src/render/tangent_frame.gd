class_name TangentFrame
extends RefCounted
## Tangent frames of a mesh with texture coordinates, and the change of
## basis between tangent space and world space (Lesson 20).
##
## How this file relates to the others:
##   SurfaceTool.generate_tangents()   Godot's own tangents (MikkTSpace);
##                                     tests/test_20_tangent_frames.gd
##                                     compares mesh_tangents() with it
##   shaders/detail/normal_map_swatch.gdshader
##                                     reads the tangents Godot stores
##                                     (TANGENT, BINORMAL) through NORMAL_MAP
##   shaders/detail/triplanar_normals.gdshaderinc
##                                     builds frames from the world axes
##                                     instead, for meshes without UVs
##
## Conventions (measured on Godot 4.6.2, README section 3.2):
##   T  the direction in which u increases on the surface
##   B  the direction in which v DEcreases: the top of the image, since
##      Godot's v runs down the image. Godot computes it in the vertex
##      shader as B = (N x T) w, from the stored tangent (T, w).
##   w  +1 or -1: +1 when (T, B, N) is right-handed, -1 where the UVs are
##      mirrored.


## The two edge directions of a triangle in uv terms: the vectors dP/du
## and dP/dv, from three positions and three texture coordinates.
## Returns [dP/du, dP/dv] (not normalized).
##
## Q: How?
## A: Moving along an edge changes both P and (u, v). For the edges
##    e1 = p1 - p0, e2 = p2 - p0 with uv changes (s1, t1), (s2, t2):
##        e1 = s1 dP/du + t1 dP/dv
##        e2 = s2 dP/du + t2 dP/dv
##    Two vector equations, two unknown vectors. In matrices,
##    [e1 e2] = [dP/du dP/dv] M with M = [[s1, s2], [t1, t2]], so
##    [dP/du dP/dv] = [e1 e2] M^-1, and M^-1 = [[t2, -s2], [-t1, s1]] / det.
##    [dP/du dP/dv] is the Jacobian of the map from the uv plane to the
##    triangle (DDG section 3.5, p. 42). README P2 derives it on paper.
static func triangle_derivatives(p0: Vector3, p1: Vector3, p2: Vector3, uv0: Vector2, uv1: Vector2, uv2: Vector2) -> Array[Vector3]:
	var e1 := p1 - p0
	var e2 := p2 - p0
	var s1 := uv1.x - uv0.x
	var t1 := uv1.y - uv0.y
	var s2 := uv2.x - uv0.x
	var t2 := uv2.y - uv0.y
	var det := s1 * t2 - s2 * t1
	# Q: What if det is 0?
	# A: The triangle's uv image has no area (all three uv points on a
	#    line): u and v do not tell the triangle's points apart, and no
	#    tangent exists. The triangle then contributes nothing.
	if absf(det) < 1e-12:
		return [Vector3.ZERO, Vector3.ZERO]
	var dp_du := (e1 * t2 - e2 * t1) / det
	var dp_dv := (e2 * s1 - e1 * s2) / det
	return [dp_du, dp_dv]


## Makes T perpendicular to N and of unit length (Gram-Schmidt) and
## returns the stored tangent (T.x, T.y, T.z, w) in Godot's convention:
## w = +1 when (N x T) points toward -dP/dv, the top of the image.
static func orthonormal_tangent(n: Vector3, dp_du: Vector3, dp_dv: Vector3) -> Vector4:
	var t := (dp_du - n * n.dot(dp_du)).normalized()
	var w := 1.0 if n.cross(t).dot(-dp_dv) >= 0.0 else -1.0
	return Vector4(t.x, t.y, t.z, w)


## The binormal Godot's vertex shader computes from a stored tangent.
static func binormal(n: Vector3, tangent: Vector4) -> Vector3:
	return n.cross(Vector3(tangent.x, tangent.y, tangent.z)) * tangent.w


## Per-vertex tangents of an indexed triangle mesh, in the layout of
## Mesh.ARRAY_TANGENT (four floats per vertex).
##
## Q: How do per-triangle derivatives become per-vertex frames?
## A: Each vertex sums dP/du and dP/dv of the triangles around it, then
##    orthonormalizes against its own normal (E. Lengyel's 2001 method).
##
## Q: Do larger triangles count more in the sum?
## A: No. dP/du = (t2 e1 - t1 e2) / det is a ratio: scaling a triangle's
##    edges and its uv edges by the same factor k scales the numerator by
##    k^2 and det by k^2, and leaves dP/du unchanged. Each triangle adds
##    its Jacobian columns, whose lengths are meters of surface per unit
##    of u and of v. On a mesh with even texel density every triangle
##    counts the same; a triangle whose uv map is stretched adds longer
##    vectors. MikkTSpace, which Godot uses, weights each triangle by its
##    corner angle at the vertex and splits vertices where frames
##    disagree; on Godot's SphereMesh the two agree within 1 degree
##    (the test measures it).
static func mesh_tangents(positions: PackedVector3Array, normals: PackedVector3Array, uvs: PackedVector2Array, indices: PackedInt32Array) -> PackedFloat32Array:
	var sum_u := PackedVector3Array()
	var sum_v := PackedVector3Array()
	sum_u.resize(positions.size())
	sum_v.resize(positions.size())
	for k in range(0, indices.size(), 3):
		var a := indices[k]
		var b := indices[k + 1]
		var c := indices[k + 2]
		var d := triangle_derivatives(positions[a], positions[b], positions[c], uvs[a], uvs[b], uvs[c])
		for corner: int in 3:
			var i := indices[k + corner]
			sum_u[i] += d[0]
			sum_v[i] += d[1]
	var tangents := PackedFloat32Array()
	tangents.resize(positions.size() * 4)
	for i in positions.size():
		var t := orthonormal_tangent(normals[i], sum_u[i], sum_v[i])
		tangents[4 * i] = t.x
		tangents[4 * i + 1] = t.y
		tangents[4 * i + 2] = t.z
		tangents[4 * i + 3] = t.w
	return tangents


## The change of basis from tangent space to world space: the matrix
## whose columns are T, B, N.
static func tbn(n: Vector3, tangent: Vector4) -> Basis:
	var t := Vector3(tangent.x, tangent.y, tangent.z)
	return Basis(t, binormal(n, tangent), n)


## A tangent-space vector (x, y, z) as a world vector: x T + y B + z N.
static func to_world(frame: Basis, v: Vector3) -> Vector3:
	return frame * v


## A world vector in tangent-space coordinates: the inverse change of
## basis.
##
## Q: Why the inverse and not the transpose?
## A: The transpose is the inverse only when T, B, N are orthonormal.
##    A frame built from raw dP/du and dP/dv (sheared or stretched UVs)
##    is not; its inverse undoes it, its transpose does not
##    (test_20_tangent_frames.gd shows both cases).
static func to_tangent(frame: Basis, v: Vector3) -> Vector3:
	return frame.inverse() * v
