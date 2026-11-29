class_name CurvatureShapes
extends RefCounted
## Meshes of known curvature, built in code (Lesson 22).
##
## How the files relate:
##   MeshPrimitives     (Lesson 21) tetrahedron, cube, torus, grid; the
##                      Lesson 22 tests use its cube (corners of known angle
##                      defect), torus (known K and H) and grid (flat)
##   this file          adds a sphere of near-equilateral triangles, and
##                      the closed-form curvatures the tests compare with
##   DiscreteCurvature  is checked against these values in
##                      tests/test_22_discrete_curvature.gd
##
## Every triangle is clockwise seen from outside (Godot's front face), and
## vertices are shared, as in MeshPrimitives.


## The icosahedron, each triangle split into four `subdivisions` times, all
## vertices pushed out to the sphere of the given radius.
## V = 10 · 4^n + 2, F = 20 · 4^n, χ 2.
##
## Q: Why an icosahedron and not latitude-longitude rings?
## A: Rings crowd thin triangles at the poles, where angles near 0 make the
##    cotangents large. The subdivided icosahedron has 12 vertices of
##    valence 5 and all others of valence 6, with near-equilateral
##    triangles: a regular mesh to compare the surface-nets mesh with.
static func icosphere(subdivisions: int = 3, radius: float = 1.0) -> IndexedTriangles:
	var t := (1.0 + sqrt(5.0)) / 2.0
	var positions := PackedVector3Array([
		Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0),
		Vector3(0, -1, t), Vector3(0, 1, t), Vector3(0, -1, -t), Vector3(0, 1, -t),
		Vector3(t, 0, -1), Vector3(t, 0, 1), Vector3(-t, 0, -1), Vector3(-t, 0, 1),
	])
	var indices := PackedInt32Array([
		0, 11, 5, 0, 5, 1, 0, 1, 7, 0, 7, 10, 0, 10, 11,
		1, 5, 9, 5, 11, 4, 11, 10, 2, 10, 7, 6, 7, 1, 8,
		3, 9, 4, 3, 4, 2, 3, 2, 6, 3, 6, 8, 3, 8, 9,
		4, 9, 5, 2, 4, 11, 6, 2, 10, 8, 6, 7, 9, 8, 1,
	])
	for i in positions.size():
		positions[i] = positions[i].normalized()
	for level in subdivisions:
		var midpoint := {}
		var finer := PackedInt32Array()
		for f in indices.size() / 3:
			var a := indices[3 * f]
			var b := indices[3 * f + 1]
			var c := indices[3 * f + 2]
			var ab := _midpoint(positions, midpoint, a, b)
			var bc := _midpoint(positions, midpoint, b, c)
			var ca := _midpoint(positions, midpoint, c, a)
			finer.append_array([a, ab, ca, b, bc, ab, c, ca, bc, ab, bc, ca])
		indices = finer
	# Q: Which way do these triangles turn?
	# A: The table lists them counterclockwise seen from outside. Each is
	#    reversed once, here, to Godot's clockwise front face.
	for f in indices.size() / 3:
		var swap := indices[3 * f + 1]
		indices[3 * f + 1] = indices[3 * f + 2]
		indices[3 * f + 2] = swap
	for i in positions.size():
		positions[i] *= radius
	return IndexedTriangles.new(positions, indices)


## Q: Why a dictionary of midpoints?
## A: Two triangles share each edge. Both ask for its midpoint; the second
##    must get the vertex the first one made, or the sphere splits into
##    separate triangles with duplicated vertices along every edge.
static func _midpoint(positions: PackedVector3Array, cache: Dictionary, a: int, b: int) -> int:
	var key := Vector2i(mini(a, b), maxi(a, b))
	if cache.has(key):
		return cache[key]
	positions.append(((positions[a] + positions[b]) * 0.5).normalized())
	cache[key] = positions.size() - 1
	return positions.size() - 1


## The tube angle θ of a point on MeshPrimitives.torus(): 0 on the outer
## equator, π on the inner one. Used with ImplicitCurvature.torus_curvatures().
static func torus_angle(p: Vector3, major: float) -> float:
	var ring := Vector2(p.x, p.z).length() - major
	return atan2(p.y, ring)
