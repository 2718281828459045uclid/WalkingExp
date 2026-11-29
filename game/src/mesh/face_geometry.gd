class_name FaceGeometry
extends RefCounted
## Per-face geometry of a triangle mesh for vector fields: areas, outward
## normals, centroids, and the gradients of the three hat functions of every
## face (Lesson 24, README P1–P3).
##
## How the files relate:
##   HalfedgeMesh      (Lesson 21) connectivity and positions; read, never
##                     changed
##   this file         compute() once per mesh; gradient(), rotated(),
##                     divergence(), curl() turn scalars into face fields and
##                     face fields into vertex quantities
##   TangentField      stores a field on faces, vertices or edges and
##                     converts between them with these arrays
##   HodgeDecomposition, FieldDesign, StreamlineTracer read this class
##
## The hat function φ_c of corner c is 1 at that corner, 0 at the other two,
## linear on the face. A function u with values u_c at the corners is
## u = Σ u_c φ_c on the face, and its gradient is constant there:
##   ∇u = Σ_c u_c ∇φ_c,     ∇φ_c = (n̂ × e_c) / (2A),
## e_c the edge opposite corner c, running counterclockwise about n̂
## (README P1 derives it). The three ∇φ_c of a face sum to zero.
##
## Precision: the hat gradients are kept in 64-bit arrays (hat_x, hat_y,
## hat_z); a gradient is summed in 64-bit and rounded once to a Vector3.

var mesh: HalfedgeMesh
## Face areas (m²), 64-bit.
var areas := PackedFloat64Array()
## Unit outward normals (Godot: corners clockwise seen from outside).
var normals := PackedVector3Array()
var centroids := PackedVector3Array()
## ∇φ of corner c of face f at index 3f + c (the face halfedge index), 1/m.
var hat_x := PackedFloat64Array()
var hat_y := PackedFloat64Array()
var hat_z := PackedFloat64Array()
## Area-weighted vertex normals and barycentric vertex areas (A_f / 3 from
## each face).
var vertex_normals := PackedVector3Array()
var vertex_areas := PackedFloat64Array()
var total_area := 0.0
var degenerate_faces := 0
var compute_milliseconds := 0.0


static func compute(halfedges: HalfedgeMesh) -> FaceGeometry:
	var result := FaceGeometry.new()
	result._compute(halfedges)
	return result


func _compute(halfedges: HalfedgeMesh) -> void:
	var started := Time.get_ticks_usec()
	mesh = halfedges
	var faces := mesh.face_count()
	areas.resize(faces)
	normals.resize(faces)
	centroids.resize(faces)
	hat_x.resize(3 * faces)
	hat_y.resize(3 * faces)
	hat_z.resize(3 * faces)
	var nx := _zeros(mesh.vertex_count())
	var ny := _zeros(mesh.vertex_count())
	var nz := _zeros(mesh.vertex_count())
	vertex_areas = _zeros(mesh.vertex_count())
	for f in faces:
		var h0 := 3 * f
		var p := [mesh.positions[mesh.origin[h0]], mesh.positions[mesh.origin[h0 + 1]], mesh.positions[mesh.origin[h0 + 2]]]
		# The corners in 64-bit.
		var x := PackedFloat64Array([p[0].x, p[1].x, p[2].x])
		var y := PackedFloat64Array([p[0].y, p[1].y, p[2].y])
		var z := PackedFloat64Array([p[0].z, p[1].z, p[2].z])
		# c = (p1 − p0) × (p2 − p0). Its length is 2A. Seen from the tip of c
		# the corners run counterclockwise; Godot lists them clockwise seen
		# from outside, so c points inward (as in DiscreteCurvature).
		var ux := x[1] - x[0]
		var uy := y[1] - y[0]
		var uz := z[1] - z[0]
		var wx := x[2] - x[0]
		var wy := y[2] - y[0]
		var wz := z[2] - z[0]
		var cx := uy * wz - uz * wy
		var cy := uz * wx - ux * wz
		var cz := ux * wy - uy * wx
		var c2 := cx * cx + cy * cy + cz * cz
		var area := 0.5 * sqrt(c2)
		areas[f] = area
		total_area += area
		centroids[f] = (p[0] + p[1] + p[2]) / 3.0
		if c2 == 0.0:
			degenerate_faces += 1
			normals[f] = Vector3.ZERO
			for c in 3:
				hat_x[h0 + c] = 0.0
				hat_y[h0 + c] = 0.0
				hat_z[h0 + c] = 0.0
			continue
		normals[f] = Vector3(-cx, -cy, -cz) / sqrt(c2)
		for c in 3:
			# Q: Why (c × e) / |c|², and why does the orientation not matter?
			# A: c / |c| is a unit normal n̂ and |c| = 2A, so this is
			#    (n̂ × e) / (2A). The corners run counterclockwise about c,
			#    so e = p[c+2] − p[c+1] runs counterclockwise about n̂ too,
			#    and n̂ × e points from the edge toward corner c. Reversing
			#    the corner order flips both c and e: the product is the
			#    same (README P1).
			var a := (c + 1) % 3
			var b := (c + 2) % 3
			var ex := x[b] - x[a]
			var ey := y[b] - y[a]
			var ez := z[b] - z[a]
			hat_x[h0 + c] = (cy * ez - cz * ey) / c2
			hat_y[h0 + c] = (cz * ex - cx * ez) / c2
			hat_z[h0 + c] = (cx * ey - cy * ex) / c2
			var v := mesh.origin[h0 + c]
			vertex_areas[v] += area / 3.0
			nx[v] += area * normals[f].x
			ny[v] += area * normals[f].y
			nz[v] += area * normals[f].z
	vertex_normals.resize(mesh.vertex_count())
	for v in mesh.vertex_count():
		vertex_normals[v] = Vector3(nx[v], ny[v], nz[v]).normalized()
	compute_milliseconds = (Time.get_ticks_usec() - started) / 1000.0


## ∇φ of corner c of face f.
func hat_gradient(f: int, c: int) -> Vector3:
	var k := 3 * f + c
	return Vector3(hat_x[k], hat_y[k], hat_z[k])


## The gradient of the piecewise linear function with vertex values u: one
## vector per face, in the plane of the face.
func gradient(u: PackedFloat64Array) -> PackedVector3Array:
	var result := PackedVector3Array()
	result.resize(mesh.face_count())
	for f in mesh.face_count():
		var gx := 0.0
		var gy := 0.0
		var gz := 0.0
		for c in 3:
			var k := 3 * f + c
			var value := u[mesh.origin[k]]
			gx += value * hat_x[k]
			gy += value * hat_y[k]
			gz += value * hat_z[k]
		result[f] = Vector3(gx, gy, gz)
	return result


## J X = n × X per face: each vector turned a quarter turn counterclockwise
## about the outward normal, seen from outside (DDG Exercise 8.6).
func rotated(field: PackedVector3Array) -> PackedVector3Array:
	var result := PackedVector3Array()
	result.resize(field.size())
	for f in field.size():
		result[f] = normals[f].cross(field[f])
	return result


## b_i = Σ_f A_f X_f · ∇φ_i over the faces at vertex i: the right-hand side
## of the normal equations for the gradient part (README P5). For X = ∇u
## it equals (−L u)_i, the cotan stiffness matrix applied to u.
func gradient_rhs(field: PackedVector3Array) -> PackedFloat64Array:
	var b := _zeros(mesh.vertex_count())
	for f in mesh.face_count():
		var x := field[f]
		for c in 3:
			var k := 3 * f + c
			b[mesh.origin[k]] += areas[f] * (x.x * hat_x[k] + x.y * hat_y[k] + x.z * hat_z[k])
	return b


## c_i = Σ_f A_f X_f · J∇φ_i: the right-hand side for the rotated-gradient
## part. For X = J∇ψ it equals (−L ψ)_i.
func rotated_rhs(field: PackedVector3Array) -> PackedFloat64Array:
	var turned := PackedVector3Array()
	turned.resize(field.size())
	# Q: Why turn X backward instead of turning each ∇φ_i forward?
	# A: X · (n × g) = −(n × X) · g. One rotation per face replaces three.
	for f in field.size():
		turned[f] = -normals[f].cross(field[f])
	return gradient_rhs(turned)


## Divergence integrated over each vertex's cell, outflow positive:
## div X_i = −b_i. For X = ∇u it is (L u)_i.
func divergence(field: PackedVector3Array) -> PackedFloat64Array:
	var b := gradient_rhs(field)
	for i in b.size():
		b[i] = -b[i]
	return b


## Curl (circulation) integrated over each vertex's cell, counterclockwise
## seen from outside positive: curl X_i = −c_i. For X = J∇ψ it is (L ψ)_i.
func curl(field: PackedVector3Array) -> PackedFloat64Array:
	var c := rotated_rhs(field)
	for i in c.size():
		c[i] = -c[i]
	return c


## ⟨X, Y⟩ = Σ_f A_f X_f · Y_f: the L² inner product of two face fields.
func inner_product(a: PackedVector3Array, b: PackedVector3Array) -> float:
	var total := 0.0
	for f in a.size():
		total += areas[f] * (float(a[f].x) * b[f].x + float(a[f].y) * b[f].y + float(a[f].z) * b[f].z)
	return total


## The barycentric coordinates of p (in the plane of face f).
func barycentric(f: int, p: Vector3) -> Vector3:
	var h0 := 3 * f
	var q := p - mesh.positions[mesh.origin[h0]]
	# φ_c(p) = φ_c(p0) + ∇φ_c · (p − p0), with φ_c(p0) = 1 for c = 0.
	var b1 := hat_gradient(f, 1).dot(q)
	var b2 := hat_gradient(f, 2).dot(q)
	return Vector3(1.0 - b1 - b2, b1, b2)


## The point with barycentric coordinates b in face f.
func point(f: int, b: Vector3) -> Vector3:
	var h0 := 3 * f
	return b.x * mesh.positions[mesh.origin[h0]] + b.y * mesh.positions[mesh.origin[h0 + 1]] + b.z * mesh.positions[mesh.origin[h0 + 2]]


static func _zeros(n: int) -> PackedFloat64Array:
	var array := PackedFloat64Array()
	array.resize(n)
	array.fill(0.0)
	return array
