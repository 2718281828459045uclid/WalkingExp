class_name MeshPrimitives
extends RefCounted
## Small meshes of known topology, built in code (Lesson 21).
##
## How the files relate:
##   this file          returns IndexedTriangles with shared vertices
##                      (no seams), every triangle clockwise seen from
##                      outside (Godot's front face)
##   HalfedgeMesh       the tests build halfedge meshes from these and
##                      compare V, E, F, χ, genus and boundary loops with
##                      the values derived on paper
##   Lessons 22-24      can test curvature, the Laplacian and vector
##                      fields on the same shapes
##
## Expected topology:
##   tetrahedron()   V 4, E 6, F 4, χ 2, genus 0, closed
##   cube()          V 8, E 18, F 12, χ 2, genus 0, closed
##   torus(m, n)     V mn, E 3mn, F 2mn, χ 0, genus 1, closed
##   grid(m, n)      V (m+1)(n+1), E 3mn + m + n, F 2mn, χ 1, one boundary loop


## The regular tetrahedron with corners at alternate corners of the cube
## [-s, s]³.
static func tetrahedron(s: float = 1.0) -> IndexedTriangles:
	var positions := PackedVector3Array([
		Vector3(s, s, s), Vector3(s, -s, -s), Vector3(-s, s, -s), Vector3(-s, -s, s),
	])
	# Each face omits one corner and runs clockwise seen from outside.
	var indices := PackedInt32Array([
		0, 2, 1,
		0, 1, 3,
		0, 3, 2,
		1, 2, 3,
	])
	return IndexedTriangles.new(positions, indices)


## The cube [-s, s]³, each square split into two triangles along one
## diagonal.
##
## Q: How is the corner index built?
## A: Bit 0 is +x, bit 1 is +y, bit 2 is +z, as in Lesson 08's cell
##    corners: corner 5 = 0b101 is (+s, -s, +s).
static func cube(s: float = 1.0) -> IndexedTriangles:
	var positions := PackedVector3Array()
	for i in 8:
		positions.append(Vector3(s if i & 1 else -s, s if i & 2 else -s, s if i & 4 else -s))
	# Each square as four corners in clockwise order seen from outside.
	var squares: Array[PackedInt32Array] = [
		PackedInt32Array([1, 5, 7, 3]),  # +x
		PackedInt32Array([0, 2, 6, 4]),  # -x
		PackedInt32Array([2, 3, 7, 6]),  # +y
		PackedInt32Array([0, 4, 5, 1]),  # -y
		PackedInt32Array([4, 6, 7, 5]),  # +z
		PackedInt32Array([0, 1, 3, 2]),  # -z
	]
	var indices := PackedInt32Array()
	for q in squares:
		indices.append_array([q[0], q[1], q[2], q[0], q[2], q[3]])
	return IndexedTriangles.new(positions, indices)


## A torus about the y axis: `rings` steps around the axis, `sides` steps
## around the tube, radii `major` and `minor`.
##
## Q: Where does the torus close up?
## A: Vertex (i, j) sits at angle 2πi / rings around the axis and 2πj /
##    sides around the tube. Index i + 1 = rings wraps to 0, and so does
##    j + 1 = sides: the last ring of quads reuses the first ring of
##    vertices. No vertex is duplicated, so no weld is needed.
static func torus(rings: int = 24, sides: int = 12, major: float = 1.0, minor: float = 0.35) -> IndexedTriangles:
	var positions := PackedVector3Array()
	for i in rings:
		var u := TAU * i / rings
		for j in sides:
			var w := TAU * j / sides
			var radius := major + minor * cos(w)
			positions.append(Vector3(radius * cos(u), minor * sin(w), radius * sin(u)))
	var indices := PackedInt32Array()
	for i in rings:
		for j in sides:
			var a := i * sides + j
			var b := ((i + 1) % rings) * sides + j
			var c := ((i + 1) % rings) * sides + (j + 1) % sides
			var d := i * sides + (j + 1) % sides
			indices.append_array([a, b, c, a, c, d])
	return IndexedTriangles.new(positions, indices)


## A flat grid of `columns` x `rows` squares of side `spacing` in the xz
## plane, starting at the origin, front facing +y: a topological disk.
static func grid(columns: int = 4, rows: int = 4, spacing: float = 1.0) -> IndexedTriangles:
	var positions := PackedVector3Array()
	for k in rows + 1:
		for i in columns + 1:
			positions.append(Vector3(i * spacing, 0.0, k * spacing))
	var indices := PackedInt32Array()
	for k in rows:
		for i in columns:
			var a := k * (columns + 1) + i
			# (a, a + x, a + x + z) runs clockwise seen from above, as the
			# terrain's first triangle (Lesson 01, section 3.2).
			indices.append_array([a, a + 1, a + columns + 2, a, a + columns + 2, a + columns + 1])
	return IndexedTriangles.new(positions, indices)
