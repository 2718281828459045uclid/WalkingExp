extends SceneTree
## Lesson 21: HalfedgeMesh, MeshWeld, MeshPrimitives, IndexedTriangles.
##   1. Closed shapes of known topology: tetrahedron (χ 2), cube (χ 2),
##      torus (χ 0, genus 1); an open grid (χ 1, one boundary loop of
##      2(m + n) edges); an annulus (χ 0, two loops); two tetrahedra in one
##      input (two components).
##   2. Invariants on every mesh: validate() empty, twin(twin(h)) = h,
##      twin(h) != h, every face cycle of length 3, sum of valences = 2E.
##   3. Traversal: rotation order about a vertex, star / link / closed star
##      counts at interior and boundary vertices, face and edge queries.
##   4. Input that is not a manifold surface: an edge in three triangles,
##      a bowtie vertex, two triangles of opposite orientation, a Möbius
##      band, a degenerate triangle, an isolated vertex: each reported,
##      and the result still valid.
##   5. Welding: Godot's BoxMesh and SphereMesh (seams) before and after.
## Run: Godot --headless --path game -s res://tests/test_21_halfedge_mesh.gd

var _failures := 0


func _initialize() -> void:
	_check_closed_shapes()
	_check_open_shapes()
	_check_traversal()
	_check_non_manifold()
	_check_weld()
	print("test_21_halfedge_mesh: %s" % ("ok" if _failures == 0 else "%d failure(s)" % _failures))
	quit(0 if _failures == 0 else 1)


func _check_closed_shapes() -> void:
	_check_topology("tetrahedron", HalfedgeMesh.from_triangles(MeshPrimitives.tetrahedron(), 0.0), 4, 6, 4, [[2, 0, 0]])
	_check_topology("cube", HalfedgeMesh.from_triangles(MeshPrimitives.cube(), 0.0), 8, 18, 12, [[2, 0, 0]])
	var torus := HalfedgeMesh.from_triangles(MeshPrimitives.torus(24, 12), 0.0)
	_check_topology("torus 24 x 12", torus, 288, 864, 576, [[0, 1, 0]])
	_check_topology("torus 5 x 3", HalfedgeMesh.from_triangles(MeshPrimitives.torus(5, 3), 0.0), 15, 45, 30, [[0, 1, 0]])
	# Two tetrahedra in one input: the second one's indices shifted by 4.
	var one := MeshPrimitives.tetrahedron()
	var positions := one.positions.duplicate()
	var indices := one.indices.duplicate()
	for p in one.positions:
		positions.append(p + Vector3(5, 0, 0))
	for i in one.indices:
		indices.append(i + 4)
	_check_topology("two tetrahedra", HalfedgeMesh.from_triangles(IndexedTriangles.new(positions, indices), 0.0), 8, 12, 8, [[2, 0, 0], [2, 0, 0]])


func _check_open_shapes() -> void:
	var grid := HalfedgeMesh.from_triangles(MeshPrimitives.grid(4, 3), 0.0)
	_check_topology("grid 4 x 3", grid, 20, 3 * 12 + 4 + 3, 24, [[1, 0, 1]])
	_expect(grid.boundary_loops.size() == 1 and grid.boundary_loops[0].size() == 2 * (4 + 3), "grid boundary loop has 2(m + n) = 14 halfedges: %d" % grid.boundary_loops[0].size())
	var on_rim := true
	for b in grid.boundary_loops[0]:
		var p := grid.positions[grid.origin[b]]
		on_rim = on_rim and (is_zero_approx(p.x) or is_zero_approx(p.z) or is_equal_approx(p.x, 4.0) or is_equal_approx(p.z, 3.0))
		on_rim = on_rim and grid.face[b] == -1 and grid.is_boundary_vertex(grid.origin[b])
	_expect(on_rim, "every boundary halfedge has face -1 and leaves a vertex on the rim")
	var interior_boundary := 0
	for v in grid.vertex_count():
		var p := grid.positions[v]
		var rim := is_zero_approx(p.x) or is_zero_approx(p.z) or is_equal_approx(p.x, 4.0) or is_equal_approx(p.z, 3.0)
		if rim != grid.is_boundary_vertex(v):
			interior_boundary += 1
	_expect(interior_boundary == 0, "is_boundary_vertex() is true on the rim and nowhere else")
	# Annulus: the 3 x 3 grid without its middle square (triangles 8 and 9).
	var square := MeshPrimitives.grid(3, 3)
	var ring := PackedInt32Array()
	for t in square.triangle_count():
		if t != 8 and t != 9:
			ring.append_array(square.indices.slice(3 * t, 3 * t + 3))
	var annulus := HalfedgeMesh.from_triangles(IndexedTriangles.new(square.positions, ring), 0.0)
	_check_topology("annulus", annulus, 16, 32, 16, [[0, 0, 2]])
	var lengths := [annulus.boundary_loops[0].size(), annulus.boundary_loops[1].size()]
	lengths.sort()
	_expect(lengths == [4, 12], "annulus loops of 4 (hole) and 12 (rim) halfedges: %s" % [lengths])


func _check_traversal() -> void:
	# Rotation order about the center of a 2 x 2 grid, seen from above
	# (the front): angles of the neighbors in the xz plane, with -z up.
	var grid := HalfedgeMesh.from_triangles(MeshPrimitives.grid(2, 2), 0.0)
	var center := 4
	var angles: Array[float] = []
	for n in grid.vertex_neighbors(center):
		var d := grid.positions[n] - grid.positions[center]
		angles.append(atan2(-d.z, d.x))
	var turns := 0.0
	for k in angles.size():
		turns += wrapf(angles[(k + 1) % angles.size()] - angles[k], -PI, PI)
	_expect(angles.size() == 6 and is_equal_approx(turns, TAU), "next(twin(h)) turns counterclockwise seen from the front: total %.3f rad over %d neighbors" % [turns, angles.size()])

	var tet := HalfedgeMesh.from_triangles(MeshPrimitives.tetrahedron(), 0.0)
	var st := tet.star(0)
	var lk := tet.link(0)
	var cl := tet.closed_star(0)
	_expect(tet.valence(0) == 3 and st.vertices.size() == 1 and st.edges.size() == 3 and st.faces.size() == 3, "tetrahedron St(0): 1 vertex, 3 edges, 3 faces")
	_expect(lk.vertices.size() == 3 and lk.edges.size() == 3, "tetrahedron Lk(0): a loop of 3 vertices and 3 edges")
	_expect(cl.vertices.size() == 4 and cl.edges.size() == 6 and cl.faces.size() == 3, "tetrahedron Cl(St(0)): 4 vertices, 6 edges, 3 faces")
	var link_opposite := true
	for e in lk.edges:
		var ends := tet.edge_vertices(e)
		link_opposite = link_opposite and ends.x != 0 and ends.y != 0
	_expect(link_opposite, "no link edge contains the vertex")

	var torus := HalfedgeMesh.from_triangles(MeshPrimitives.torus(), 0.0)
	var all_six := true
	for v in torus.vertex_count():
		var l := torus.link(v)
		all_six = all_six and torus.valence(v) == 6 and l.edges.size() == 6 and l.vertices.size() == 6
	_expect(all_six, "every torus vertex has valence 6 and a link loop of 6 edges (E = 3V)")

	# Grid corners: (0, 0) has two faces, (4, 0) one; both boundary, both
	# links paths (one edge fewer than vertices).
	var g4 := HalfedgeMesh.from_triangles(MeshPrimitives.grid(4, 4), 0.0)
	var l0 := g4.link(0)
	var l4 := g4.link(4)
	_expect(g4.is_boundary_vertex(0) and g4.valence(0) == 3 and g4.vertex_faces(0).size() == 2 and l0.vertices.size() == 3 and l0.edges.size() == 2, "corner (0, 0): valence 3, 2 faces, link a path of 2 edges")
	_expect(g4.valence(4) == 2 and g4.vertex_faces(4).size() == 1 and l4.vertices.size() == 2 and l4.edges.size() == 1, "corner (4, 0): valence 2, 1 face, link a path of 1 edge")
	_expect(g4.face[g4.vertex_halfedge[0]] == -1, "a boundary vertex's halfedge is its boundary halfedge")

	var cube := HalfedgeMesh.from_triangles(MeshPrimitives.cube(), 0.0)
	_expect(cube.face_vertices(0) == PackedInt32Array([1, 5, 7]), "face_vertices keeps the input order: %s" % cube.face_vertices(0))
	var edges_ok := true
	for e in cube.edge_count():
		var ends := cube.edge_vertices(e)
		var sides := cube.edge_faces(e)
		for f in [sides.x, sides.y]:
			edges_ok = edges_ok and f >= 0 and cube.face_vertices(f).has(ends.x) and cube.face_vertices(f).has(ends.y)
		edges_ok = edges_ok and sides.x != sides.y and not cube.is_boundary_edge(e)
	_expect(edges_ok, "edge_faces(): two different faces, each containing both endpoints")
	var neighbors_ok := true
	for f in tet.face_count():
		var around := tet.face_neighbors(f)
		neighbors_ok = neighbors_ok and around.size() == 3 and not around.has(f) and not around.has(-1) and around[0] != around[1] and around[1] != around[2] and around[0] != around[2]
	_expect(neighbors_ok, "each tetrahedron face has three different neighbor faces")
	var reused := HalfedgeMesh.from_triangles(MeshPrimitives.cube(), 0.0)
	var tet_input := MeshPrimitives.tetrahedron()
	reused.build(tet_input.positions, tet_input.indices)
	_expect(reused.vertex_count() == 4 and reused.halfedge_count() == 12 and reused.input_vertex.size() == 4 and reused.validate().is_empty(), "build() on a used object starts from empty arrays (cube, then tetrahedron)")
	var again := HalfedgeMesh.from_triangles(torus.to_triangles(), 0.0)
	_expect(again.vertex_count() == torus.vertex_count() and again.edge_count() == torus.edge_count() and again.euler_characteristic() == 0, "to_triangles() rebuilds the same torus")
	var ints := 0
	for array: PackedInt32Array in [torus.twin, torus.next, torus.origin, torus.edge, torus.face, torus.vertex_halfedge, torus.face_halfedge, torus.edge_halfedge, torus.input_vertex, torus.input_face, torus.vertex_component, torus.face_component]:
		ints += array.size()
	_expect(torus.memory_bytes() == 4 * ints + 12 * torus.vertex_count(), "memory_bytes() = 4 per int + 12 per position: %d" % torus.memory_bytes())


func _check_non_manifold() -> void:
	var p := PackedVector3Array()
	for k in 8:
		p.append(Vector3(cos(k), sin(k), 0.1 * k))

	# Three triangles on the edge {0, 1}.
	var book := HalfedgeMesh.new()
	book.build(p.slice(0, 5), PackedInt32Array([0, 1, 2, 1, 0, 3, 1, 0, 4]))
	_expect(book.non_manifold_edges == [Vector2i(0, 1)], "edge in three triangles reported: %s" % [book.non_manifold_edges])
	_expect(book.non_manifold_vertices == PackedInt32Array([0, 1]) or book.non_manifold_vertices == PackedInt32Array([1, 0]), "its two ends reported as split vertices: %s" % book.non_manifold_vertices)
	_expect(book.input_euler_characteristic == 5 - 7 + 3, "input χ counts the edge once: %d" % book.input_euler_characteristic)
	_check_topology("book of three triangles, cut", book, 5 + 4, 9, 3, [[1, 0, 1], [1, 0, 1], [1, 0, 1]], false)

	# Bowtie: two triangles share vertex 0 and nothing else.
	var bowtie := HalfedgeMesh.new()
	bowtie.build(p.slice(0, 5), PackedInt32Array([0, 1, 2, 0, 3, 4]))
	_expect(bowtie.non_manifold_edges.is_empty() and bowtie.non_manifold_vertices == PackedInt32Array([0]), "bowtie: vertex 0 split, no edge cut")
	_expect(bowtie.input_vertex[bowtie.vertex_count() - 1] == 0 and bowtie.positions[bowtie.vertex_count() - 1] == p[0], "the copy remembers input vertex 0 and its position")
	_check_topology("bowtie, split", bowtie, 6, 6, 2, [[1, 0, 1], [1, 0, 1]], false)

	# Two triangles that run the same way along their shared edge 0 -> 1.
	var flipped := HalfedgeMesh.new()
	flipped.build(p.slice(0, 4), PackedInt32Array([0, 1, 2, 0, 1, 3]))
	_expect(flipped.inconsistent_edges == [Vector2i(0, 1)] and flipped.non_manifold_edges.is_empty(), "opposite orientations reported: %s" % [flipped.inconsistent_edges])
	_expect(not flipped.is_manifold_input(), "is_manifold_input() is false")

	# Möbius band: a strip of 6 squares whose ends are glued with a half
	# twist (top 5 to bottom 0, bottom 5 to top 0).
	var n := 6
	var strip := PackedVector3Array()
	for k in 2 * n:
		strip.append(Vector3(cos(TAU * (k % n) / n), 0.3 if k < n else -0.3, sin(TAU * (k % n) / n)))
	var band := PackedInt32Array()
	for i in n:
		var q := PackedInt32Array([i, i + 1, n + i + 1, n + i])
		if i == n - 1:
			q = PackedInt32Array([n - 1, n, 0, 2 * n - 1])
		band.append_array([q[0], q[1], q[2], q[0], q[2], q[3]])
	var mobius := HalfedgeMesh.new()
	mobius.build(strip, band)
	_expect(mobius.input_euler_characteristic == 0, "Möbius band input χ = 12 - 24 + 12 = 0: %d" % mobius.input_euler_characteristic)
	_expect(mobius.inconsistent_edges.size() == 1, "Möbius band: one edge where the orientation cannot agree: %s" % [mobius.inconsistent_edges])
	_check_topology("Möbius band, cut into a disk", mobius, 14, 25, 12, [[1, 0, 1]], false)

	# A degenerate triangle and an isolated vertex.
	var odd := HalfedgeMesh.new()
	odd.build(p, PackedInt32Array([0, 1, 2, 3, 3, 4, 2, 1, 5]))
	_expect(odd.degenerate_faces == PackedInt32Array([1]) and odd.face_count() == 2 and odd.input_face == PackedInt32Array([0, 2]), "triangle (3, 3, 4) dropped; input_face maps faces to input triangles")
	_expect(odd.isolated_vertices == PackedInt32Array([3, 4, 6, 7]) and odd.vertex_halfedge[6] == -1 and odd.outgoing_halfedges(6).is_empty(), "isolated vertices reported, no halfedge, empty one-ring")
	var isolated_components := 0
	for c in odd.components:
		if c.faces == 0:
			isolated_components += 1
			_expect(c.vertices == 1 and c.genus == -1, "an isolated vertex is a component with genus -1")
	_expect(isolated_components == 4 and odd.validate().is_empty(), "four isolated components; the rest valid")


func _check_weld() -> void:
	var box := IndexedTriangles.from_mesh(BoxMesh.new())
	var raw := HalfedgeMesh.from_triangles(box, 0.0)
	_expect(box.positions.size() == 24 and raw.component_count() == 6 and raw.euler_characteristic() == 6, "BoxMesh unwelded: 24 vertices, six separate squares, χ 6")
	var welded := MeshWeld.weld(box)
	_expect(welded.merged == 16 and welded.triangles.positions.size() == 8, "weld merges 16 of 24 vertices")
	_check_topology("BoxMesh welded", HalfedgeMesh.from_triangles(box), 8, 18, 12, [[2, 0, 0]])

	var sphere_mesh := SphereMesh.new()
	var sphere := IndexedTriangles.from_mesh(sphere_mesh)
	var open := HalfedgeMesh.from_triangles(sphere, 0.0)
	_expect(open.component_count() == 1 and open.boundary_loops.size() == 1 and open.euler_characteristic() == 1, "SphereMesh unwelded: one disk (seam and poles open), χ 1")
	var closed := HalfedgeMesh.from_triangles(sphere)
	_expect(closed.degenerate_faces.size() == 2 * sphere_mesh.radial_segments, "welding collapses %d pole triangles: %d" % [2 * sphere_mesh.radial_segments, closed.degenerate_faces.size()])
	_check_topology("SphereMesh welded", closed, closed.vertex_count(), closed.edge_count(), closed.face_count(), [[2, 0, 0]])

	var near := IndexedTriangles.new(PackedVector3Array([Vector3(1, 2, 3), Vector3(1, 2, 3) + Vector3(2e-6, -2e-6, 1e-6), Vector3(4, 0, 0)]), PackedInt32Array())
	var w := MeshWeld.weld(near, 1e-5)
	_expect(w.remap == PackedInt32Array([0, 0, 1]), "points 3e-6 m apart in one rounding cell merge: %s" % w.remap)
	var arrays := IndexedTriangles.from_arrays([PackedVector3Array([Vector3.ZERO, Vector3.RIGHT, Vector3.BACK]), null, null, null, null, null, null, null, null, null, null, null, null])
	_expect(arrays.indices == PackedInt32Array([0, 1, 2]), "a surface without an index array gets 0, 1, 2, ...")


## Counts, invariants and, per component, [χ, genus, boundary loops].
func _check_topology(name: String, m: HalfedgeMesh, v: int, e: int, f: int, expected: Array, manifold: bool = true) -> void:
	_expect(m.vertex_count() == v and m.edge_count() == e and m.face_count() == f, "%s: V %d E %d F %d (expected %d %d %d)" % [name, m.vertex_count(), m.edge_count(), m.face_count(), v, e, f])
	_expect(m.euler_characteristic() == v - e + f and m.halfedge_count() == 2 * e, "%s: χ = V - E + F = %d, H = 2E = %d" % [name, m.euler_characteristic(), m.halfedge_count()])
	var found := []
	for c in m.components:
		found.append([c.euler_characteristic, c.genus, c.boundary_loops])
	found.sort()
	var wanted := expected.duplicate()
	wanted.sort()
	_expect(found == wanted, "%s: components [χ, genus, b] %s" % [name, found])
	_expect(m.is_manifold_input() == manifold, "%s: manifold input %s" % [name, manifold])
	var problems := m.validate()
	_expect(problems.is_empty(), "%s: validate() %s" % [name, "empty" if problems.is_empty() else problems[0]])
	var twins := true
	var cycles := true
	for h in m.halfedge_count():
		twins = twins and m.twin[m.twin[h]] == h and m.twin[h] != h
		if m.face[h] >= 0:
			cycles = cycles and m.next[h] != h and m.next[m.next[h]] != h and m.next[m.next[m.next[h]]] == h
	_expect(twins and cycles, "%s: twin(twin(h)) = h and every next cycle of a face has length 3" % name)
	var valences := 0
	for vertex in m.vertex_count():
		valences += m.valence(vertex)
	_expect(valences == 2 * m.edge_count(), "%s: sum of valences = 2E = %d" % [name, valences])


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("FAIL: " + message)
	else:
		print("ok    " + message)
