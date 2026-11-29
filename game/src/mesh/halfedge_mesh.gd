class_name HalfedgeMesh
extends RefCounted
## A triangle mesh with its connectivity: the halfedge mesh of DDG §2.5
## (Lesson 21).
##
## How the files relate:
##   IndexedTriangles   the input: positions and three corners per triangle
##   MeshWeld           from_mesh() welds coincident vertices first
##   this file          builds the halfedges once, answers traversal
##                      queries, reports what is not manifold
##   HalfedgeInspector  picks a vertex under the crosshair and draws its
##                      star, closure and link; shows the topology on the
##                      HUD
##   Lessons 22-24      read this class for per-vertex curvature, the
##                      cotan Laplacian and vector fields. The public names
##                      below are a stable interface (docs/architecture.md).
##
## Storage. Every element is an integer index; every map between elements
## is a PackedInt32Array ("structure of arrays"):
##
##   halfedge h:  twin[h]   the same edge, the other direction   (η in DDG)
##                next[h]   the next halfedge around the face     (ρ in DDG)
##                origin[h] the vertex h leaves
##                edge[h]   the undirected edge h belongs to
##                face[h]   the face h circles, or -1 on a boundary loop
##   vertex v:    vertex_halfedge[v]  one halfedge leaving v (-1: no face)
##                positions[v]
##   face f:      face_halfedge[f] = 3f
##   edge e:      edge_halfedge[e]    one of its two halfedges
##
## Halfedges 0 .. 3F - 1 belong to triangles: halfedge 3f + c leaves corner
## c of face f, so next[h] stays inside one block of three. Halfedges from
## 3F on circle the holes: DDG's "treat each boundary component as a single
## polygon" (p. 21), marked by face = -1. Every halfedge has a twin.
##
## Input that is not a manifold surface is not refused. build() cuts edges
## shared by more than two triangles (or by two triangles of opposite
## orientation) and splits vertices whose triangles form several fans; it
## lists what it cut and split. The result is always a valid halfedge mesh
## of an oriented surface with boundary, the input surface "repaired by
## cutting".

## A set of simplices, by index (DDG §2.2).
class SimplexSet:
	extends RefCounted
	var vertices := PackedInt32Array()
	var edges := PackedInt32Array()
	var faces := PackedInt32Array()

	func size() -> int:
		return vertices.size() + edges.size() + faces.size()


## The topology of one connected component.
class Component:
	extends RefCounted
	var vertices := 0
	var edges := 0
	var faces := 0
	var boundary_loops := 0
	var euler_characteristic := 0
	## (2 - b - χ) / 2. -1 for a component without faces (an isolated
	## vertex), which is not a surface.
	var genus := 0

	func is_closed() -> bool:
		return boundary_loops == 0 and faces > 0


# --- Connectivity (DDG §2.5) ---
var twin := PackedInt32Array()
var next := PackedInt32Array()
var origin := PackedInt32Array()
var edge := PackedInt32Array()
var face := PackedInt32Array()
var vertex_halfedge := PackedInt32Array()
var face_halfedge := PackedInt32Array()
var edge_halfedge := PackedInt32Array()
## One position per vertex. Lesson 23 moves them; the connectivity stays.
var positions := PackedVector3Array()

# --- Where each element came from ---
## input_vertex[v]: the input vertex that vertex v copies. Equal to v for
## every vertex below the input's vertex count; split copies come after.
var input_vertex := PackedInt32Array()
## input_face[f]: the input triangle of face f (degenerate triangles are
## dropped, so the two can differ).
var input_face := PackedInt32Array()

# --- What build() found (input vertex indices) ---
## Edges in more than two triangles: [a, b] with a < b.
var non_manifold_edges: Array[Vector2i] = []
## Edges in two triangles that run the same direction along them: the
## two triangles disagree on orientation (DDG §2.2.1).
var inconsistent_edges: Array[Vector2i] = []
## Vertices whose triangles form more than one fan; each was split into
## one vertex per fan.
var non_manifold_vertices := PackedInt32Array()
## Input triangles with a repeated or out-of-range corner, dropped.
var degenerate_faces := PackedInt32Array()
## Input vertices in no triangle. They stay, with vertex_halfedge -1.
var isolated_vertices := PackedInt32Array()
## V - E + F of the input as a simplicial complex: vertices used by some
## triangle, distinct undirected edges, kept triangles. Before any cut.
var input_euler_characteristic := 0

# --- Components and boundary loops ---
var vertex_component := PackedInt32Array()
var face_component := PackedInt32Array()
var components: Array[Component] = []
## Each loop as its halfedges in `next` order (face = -1 on all of them).
var boundary_loops: Array[PackedInt32Array] = []
var loop_component := PackedInt32Array()

var build_milliseconds := 0.0


## Welds coincident vertices (MeshWeld), then builds. weld_tolerance <= 0
## skips the weld.
static func from_triangles(triangles: IndexedTriangles, weld_tolerance: float = 1e-5) -> HalfedgeMesh:
	var source := triangles
	if weld_tolerance > 0.0:
		source = MeshWeld.weld(triangles, weld_tolerance).triangles
	var mesh := HalfedgeMesh.new()
	mesh.build(source.positions, source.indices)
	return mesh


## From surface `surface` of a Mesh, welded.
static func from_mesh(mesh: Mesh, surface: int = 0, weld_tolerance: float = 1e-5) -> HalfedgeMesh:
	return from_triangles(IndexedTriangles.from_mesh(mesh, surface), weld_tolerance)


func build(input_positions: PackedVector3Array, indices: PackedInt32Array) -> void:
	var started := Time.get_ticks_usec()
	_clear()
	positions = input_positions.duplicate()
	var n := positions.size()
	input_vertex.resize(n)
	for i in n:
		input_vertex[i] = i
	_add_faces(indices, n)
	var face_halfedges := origin.size()
	var used := _count_used_vertices(n)
	var distinct_edges := _pair_twins(n)
	input_euler_characteristic = used - distinct_edges + face_halfedge.size()
	_split_fans(face_halfedges)
	_add_boundary_halfedges(face_halfedges)
	_find_vertex_halfedges()
	_find_components()
	_find_boundary_loops(face_halfedges)
	_count_components()
	build_milliseconds = (Time.get_ticks_usec() - started) / 1000.0


## Q: Why one assignment per array instead of a loop over a list of them?
## A: A loop variable that is assigned a new array names the new array; the
##    member keeps the old one. (clear() through the loop variable would
##    empty the members: a list [twin, next, ...] shares their arrays.)
func _clear() -> void:
	twin = PackedInt32Array()
	next = PackedInt32Array()
	origin = PackedInt32Array()
	edge = PackedInt32Array()
	face = PackedInt32Array()
	vertex_halfedge = PackedInt32Array()
	face_halfedge = PackedInt32Array()
	edge_halfedge = PackedInt32Array()
	input_vertex = PackedInt32Array()
	input_face = PackedInt32Array()
	non_manifold_vertices = PackedInt32Array()
	degenerate_faces = PackedInt32Array()
	isolated_vertices = PackedInt32Array()
	vertex_component = PackedInt32Array()
	face_component = PackedInt32Array()
	loop_component = PackedInt32Array()
	non_manifold_edges.clear()
	inconsistent_edges.clear()
	components.clear()
	boundary_loops.clear()


## Step 1. Three halfedges per triangle: halfedge 3f + c leaves corner c.
func _add_faces(indices: PackedInt32Array, n: int) -> void:
	for t in indices.size() / 3:
		var a := indices[3 * t]
		var b := indices[3 * t + 1]
		var c := indices[3 * t + 2]
		# Q: Why drop a triangle with a repeated corner?
		# A: {a, a, b} is not a 2-simplex: a k-simplex is a set of k + 1
		#    distinct vertices (DDG §2.1). Welding produces such triangles
		#    where a sliver collapses (the poles of a SphereMesh).
		if a == b or b == c or c == a or mini(a, mini(b, c)) < 0 or maxi(a, maxi(b, c)) >= n:
			degenerate_faces.append(t)
			continue
		input_face.append(t)
		face_halfedge.append(origin.size())
		origin.append(a)
		origin.append(b)
		origin.append(c)
	var count := origin.size()
	next.resize(count)
	face.resize(count)
	twin.resize(count)
	twin.fill(-1)
	edge.resize(count)
	edge.fill(-1)
	for h in count:
		# Q: What is the next halfedge of 3f + c?
		# A: 3f + (c + 1) mod 3: corner 0 -> 1 -> 2 -> 0.
		next[h] = h - h % 3 + (h % 3 + 1) % 3
		face[h] = h / 3


func _count_used_vertices(n: int) -> int:
	var used := PackedByteArray()
	used.resize(n)
	for v in origin:
		used[v] = 1
	var count := 0
	for i in n:
		if used[i] == 1:
			count += 1
		else:
			isolated_vertices.append(i)
	return count


## Step 2. Finds each halfedge's twin; returns the number of distinct
## undirected edges of the input.
##
## Q: How are the halfedges of one edge found without comparing every
##    pair?
## A: Give each halfedge a key that ignores direction, lo * n + hi with
##    lo < hi its two vertices, and sort the keys. Halfedges of one edge
##    become neighbors in the sorted list: a "run". Sorting costs
##    H log H, done by the engine; the scan after it is one pass. The
##    halfedge's own index rides along in the low digits of the number
##    (key * H + h), so one sort of 64-bit integers carries both.
##
## Q: What does the length of a run say?
## A: 1: a boundary edge (one triangle). 2, opposite directions: an
##    interior edge; the two are twins. 2, the same direction: the two
##    triangles disagree on orientation. 3 or more: a non-manifold
##    edge, DDG's "three triangles meeting at an edge" (p. 15). Halfedges
##    of the last two cases stay without twin: the edge is cut, and each
##    side becomes a piece of boundary.
func _pair_twins(n: int) -> int:
	var count := origin.size()
	if count == 0:
		return 0
	if float(n) * float(n) * float(count) >= 9.0e18:
		push_error("HalfedgeMesh: too many vertices for 64-bit edge keys")
		return 0
	var keys := PackedInt64Array()
	keys.resize(count)
	for h in count:
		var a := origin[h]
		var b := origin[next[h]]
		keys[h] = (mini(a, b) * n + maxi(a, b)) * count + h
	keys.sort()
	var runs := 0
	var start := 0
	while start < count:
		var key := keys[start] / count
		var stop := start + 1
		while stop < count and keys[stop] / count == key:
			stop += 1
		runs += 1
		var h0 := keys[start] % count
		var lo_hi := Vector2i(key / n, key % n)
		if stop - start == 2:
			var h1 := keys[start + 1] % count
			if origin[h0] != origin[h1]:
				twin[h0] = h1
				twin[h1] = h0
				edge[h0] = edge_halfedge.size()
				edge[h1] = edge_halfedge.size()
				edge_halfedge.append(h0)
			else:
				inconsistent_edges.append(lo_hi)
		elif stop - start > 2:
			non_manifold_edges.append(lo_hi)
		# Every halfedge still without an edge becomes an edge of its own.
		for k in range(start, stop):
			var h := keys[k] % count
			if edge[h] < 0:
				edge[h] = edge_halfedge.size()
				edge_halfedge.append(h)
		start = stop
	return runs


## Step 3. Splits vertices whose triangles form more than one fan.
##
## Q: What is a fan, and why does it matter?
## A: Around a vertex v, step from one triangle to the next across the
##    edges that leave v. The triangles reached form a fan. If every
##    triangle at v lies in one fan, the link of v is one loop (closed
##    fan) or one path (open fan): v is a manifold vertex (DDG §2.3). If
##    not, v is a "cone point" where several disks touch: the "bowtie".
##    Rotation around a vertex (next of twin) could never reach the second
##    fan, so each fan gets a vertex of its own.
func _split_fans(face_halfedges: int) -> void:
	var visited := PackedByteArray()
	visited.resize(face_halfedges)
	var fans_seen := PackedInt32Array()
	fans_seen.resize(positions.size())
	for h0 in face_halfedges:
		if visited[h0] == 1:
			continue
		var v := origin[h0]
		# Walk backward to the start of the fan: the halfedge before g at
		# v is twin(prev(g)); prev(g) = next(next(g)) in a triangle.
		var start := h0
		while true:
			var back := twin[next[next[start]]]
			if back < 0 or back == h0:
				break
			start = back
		var fan_vertex := v
		if fans_seen[v] > 0:
			fan_vertex = positions.size()
			positions.append(positions[v])
			input_vertex.append(v)
			if fans_seen[v] == 1:
				non_manifold_vertices.append(v)
		fans_seen[v] += 1
		# Walk forward: the halfedge after g at v is next(twin(g)).
		var g := start
		while true:
			visited[g] = 1
			origin[g] = fan_vertex
			var t := twin[g]
			if t < 0:
				break
			g = next[t]
			if g == start:
				break


## Step 4. Gives every halfedge without a twin a boundary twin.
##
## Q: What is next of a boundary halfedge?
## A: A boundary halfedge b runs from j to i along a triangle edge i -> j
##    that has no neighbor. Around the hole, the next halfedge leaves i,
##    and after step 3 at most one boundary halfedge leaves any vertex
##    (an open fan has one free edge at each end). So next(b) is "the"
##    boundary halfedge leaving i, found in a table.
func _add_boundary_halfedges(face_halfedges: int) -> void:
	var boundary_out := PackedInt32Array()
	boundary_out.resize(positions.size())
	boundary_out.fill(-1)
	for h in face_halfedges:
		if twin[h] >= 0:
			continue
		var b := origin.size()
		origin.append(origin[next[h]])
		twin.append(h)
		twin[h] = b
		next.append(-1)
		face.append(-1)
		edge.append(edge[h])
		if boundary_out[origin[b]] >= 0:
			push_error("HalfedgeMesh: two boundary halfedges leave vertex %d" % origin[b])
		boundary_out[origin[b]] = b
	for b in range(face_halfedges, origin.size()):
		next[b] = boundary_out[origin[twin[b]]]


## Step 5. One outgoing halfedge per vertex. On the boundary it is the
## boundary halfedge, so is_boundary_vertex() is one lookup and a rotation
## starts at the gap.
func _find_vertex_halfedges() -> void:
	vertex_halfedge.resize(positions.size())
	vertex_halfedge.fill(-1)
	for h in origin.size():
		var v := origin[h]
		if vertex_halfedge[v] < 0 or face[h] < 0:
			vertex_halfedge[v] = h


## Step 6. Connected components, by union-find over the edges.
##
## Q: What does union-find do?
## A: Each vertex points to a "parent"; following parents ends at the
##    representative of its component. An edge joins two components by
##    pointing one representative at the other. Shortening the paths on
##    the way (path halving) keeps every lookup close to constant time.
func _find_components() -> void:
	var count := positions.size()
	var parent := PackedInt32Array()
	parent.resize(count)
	for v in count:
		parent[v] = v
	for e in edge_halfedge.size():
		var h := edge_halfedge[e]
		var a := _find_root(parent, origin[h])
		var b := _find_root(parent, origin[twin[h]])
		if a != b:
			parent[maxi(a, b)] = mini(a, b)
	vertex_component.resize(count)
	var label := {}
	for v in count:
		var root := _find_root(parent, v)
		if not label.has(root):
			label[root] = label.size()
		vertex_component[v] = label[root]
	face_component.resize(face_halfedge.size())
	for f in face_halfedge.size():
		face_component[f] = vertex_component[origin[face_halfedge[f]]]
	for c in label.size():
		components.append(Component.new())


static func _find_root(parent: PackedInt32Array, v: int) -> int:
	while parent[v] != v:
		parent[v] = parent[parent[v]]
		v = parent[v]
	return v


## Step 7. Boundary loops: the orbits of next among boundary halfedges.
func _find_boundary_loops(face_halfedges: int) -> void:
	var visited := PackedByteArray()
	visited.resize(origin.size())
	for b0 in range(face_halfedges, origin.size()):
		if visited[b0] == 1:
			continue
		var loop := PackedInt32Array()
		var b := b0
		while visited[b] == 0:
			visited[b] = 1
			loop.append(b)
			b = next[b]
		boundary_loops.append(loop)
		loop_component.append(vertex_component[origin[b0]])


## Step 8. V, E, F, b, χ and genus per component.
func _count_components() -> void:
	for v in positions.size():
		components[vertex_component[v]].vertices += 1
	for e in edge_halfedge.size():
		components[vertex_component[origin[edge_halfedge[e]]]].edges += 1
	for f in face_halfedge.size():
		components[face_component[f]].faces += 1
	for c in loop_component:
		components[c].boundary_loops += 1
	for c in components:
		c.euler_characteristic = c.vertices - c.edges + c.faces
		# Q: Why is 2 - b - χ even?
		# A: Gluing a disk into each hole adds one face per loop and
		#    closes the surface, so χ + b = 2 - 2g for a closed oriented
		#    surface of genus g (Euler-L'Huilier, DDG p. 22).
		c.genus = (2 - c.boundary_loops - c.euler_characteristic) / 2 if c.faces > 0 else -1


# --- Counts ---

func vertex_count() -> int:
	return positions.size()


func edge_count() -> int:
	return edge_halfedge.size()


func face_count() -> int:
	return face_halfedge.size()


func halfedge_count() -> int:
	return origin.size()


func component_count() -> int:
	return components.size()


## V - E + F of the whole mesh (the sum over components).
func euler_characteristic() -> int:
	return vertex_count() - edge_count() + face_count()


## Was the input a manifold surface with one orientation? (Isolated
## vertices and degenerate triangles do not count against it.)
func is_manifold_input() -> bool:
	return non_manifold_edges.is_empty() and inconsistent_edges.is_empty() and non_manifold_vertices.is_empty()


# --- Elementary queries ---

## The vertex at the end of h.
func tip(h: int) -> int:
	return origin[twin[h]]


## The halfedge before h around its face or loop.
func prev(h: int) -> int:
	var g := h
	while next[g] != h:
		g = next[g]
	return g


func is_boundary_halfedge(h: int) -> bool:
	return face[h] < 0


func is_boundary_edge(e: int) -> bool:
	var h := edge_halfedge[e]
	return face[h] < 0 or face[twin[h]] < 0


func is_boundary_vertex(v: int) -> bool:
	var h := vertex_halfedge[v]
	return h >= 0 and face[h] < 0


# --- Traversal ---

## The halfedges leaving v, in rotation order (next of twin), starting at
## vertex_halfedge[v]. On the boundary the first one is the boundary
## halfedge.
##
## Q: Which way does next(twin(h)) turn, seen from the front of the faces?
## A: Predict P5 asks; the answer is in section 8 of the lesson.
func outgoing_halfedges(v: int) -> PackedInt32Array:
	var result := PackedInt32Array()
	var h0 := vertex_halfedge[v]
	if h0 < 0:
		return result
	var h := h0
	while true:
		result.append(h)
		h = next[twin[h]]
		if h == h0 or result.size() > origin.size():
			break
	return result


## Number of edges at v (DDG p. 23).
func valence(v: int) -> int:
	return outgoing_halfedges(v).size()


## The vertices joined to v by an edge, in rotation order.
func vertex_neighbors(v: int) -> PackedInt32Array:
	var result := PackedInt32Array()
	for h in outgoing_halfedges(v):
		result.append(origin[twin[h]])
	return result


## The faces containing v, in rotation order.
func vertex_faces(v: int) -> PackedInt32Array:
	var result := PackedInt32Array()
	for h in outgoing_halfedges(v):
		if face[h] >= 0:
			result.append(face[h])
	return result


func face_halfedges(f: int) -> PackedInt32Array:
	var h := face_halfedge[f]
	return PackedInt32Array([h, next[h], next[next[h]]])


func face_vertices(f: int) -> PackedInt32Array:
	var h := face_halfedge[f]
	return PackedInt32Array([origin[h], origin[next[h]], origin[next[next[h]]]])


## The faces across the three edges of f; -1 across a boundary edge.
func face_neighbors(f: int) -> PackedInt32Array:
	var result := PackedInt32Array()
	for h in face_halfedges(f):
		result.append(face[twin[h]])
	return result


## The two vertices of e, the first one the origin of edge_halfedge[e].
func edge_vertices(e: int) -> Vector2i:
	var h := edge_halfedge[e]
	return Vector2i(origin[h], origin[twin[h]])


## The faces on the two sides of e; -1 on a boundary side.
func edge_faces(e: int) -> Vector2i:
	var h := edge_halfedge[e]
	return Vector2i(face[h], face[twin[h]])


# --- Star, closure, link of a vertex (DDG §2.2) ---

## St(v): v, the edges that contain v, the faces that contain v. Not a
## simplicial complex: the outer edges of the faces are missing.
func star(v: int) -> SimplexSet:
	var s := SimplexSet.new()
	s.vertices.append(v)
	for h in outgoing_halfedges(v):
		s.edges.append(edge[h])
		if face[h] >= 0:
			s.faces.append(face[h])
	return s


## Lk(v) = Cl(St(v)) \ St(Cl(v)): the edge opposite v in each face of the
## star, and the neighbors of v. A loop for an interior vertex, a path for
## a boundary vertex.
##
## Q: Which edge of face f is opposite v?
## A: If h leaves v in f, then next(h) runs between the other two
##    corners: edge[next[h]].
func link(v: int) -> SimplexSet:
	var s := SimplexSet.new()
	for h in outgoing_halfedges(v):
		s.vertices.append(origin[twin[h]])
		if face[h] >= 0:
			s.edges.append(edge[next[h]])
	return s


## Cl(St(v)): the smallest subcomplex containing the star; the star plus
## the link.
func closed_star(v: int) -> SimplexSet:
	var s := star(v)
	var l := link(v)
	s.vertices.append_array(l.vertices)
	s.edges.append_array(l.edges)
	return s


# --- Checks and output ---

## Local invariants of a halfedge mesh, checked. Returns the problems found
## (empty: no local problem). Cost: linear in the number of halfedges.
## Not checked: edge_halfedge, face_halfedge, and whether next permutes
## the boundary halfedges. An empty result does not prove that the mesh
## describes its input (README T3).
func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	var count := origin.size()
	for h in count:
		var t := twin[h]
		if t < 0 or t >= count or t == h or twin[t] != h:
			problems.append("twin(twin(%d)) != %d" % [h, h])
			continue
		if edge[t] != edge[h]:
			problems.append("edge(%d) != edge(twin)" % h)
		if origin[next[h]] != origin[t]:
			problems.append("next(%d) does not start where %d ends" % [h, h])
		if face[next[h]] != face[h]:
			problems.append("next(%d) leaves the face" % h)
		if face[h] >= 0 and next[next[next[h]]] != h:
			problems.append("face cycle of %d is not of length 3" % h)
		if face[h] >= 0 and origin[h] == origin[next[h]]:
			problems.append("face %d repeats vertex %d" % [face[h], origin[h]])
		if face[h] < 0 and face[t] < 0:
			problems.append("edge of %d has no face" % h)
	for v in positions.size():
		var h := vertex_halfedge[v]
		if h >= 0 and origin[h] != v:
			problems.append("vertex_halfedge(%d) does not leave it" % v)
	return problems


## Bytes held by the arrays of this mesh (4 per int, 12 per Vector3).
func memory_bytes() -> int:
	var ints := 0
	for array: PackedInt32Array in [twin, next, origin, edge, face, vertex_halfedge, face_halfedge, edge_halfedge, input_vertex, input_face, vertex_component, face_component]:
		ints += array.size()
	return 4 * ints + 12 * positions.size()


## Positions and faces as an IndexedTriangles (split vertices are
## separate vertices there too).
func to_triangles() -> IndexedTriangles:
	var indices := PackedInt32Array()
	indices.resize(3 * face_count())
	for f in face_count():
		var h := face_halfedge[f]
		indices[3 * f] = origin[h]
		indices[3 * f + 1] = origin[next[h]]
		indices[3 * f + 2] = origin[next[next[h]]]
	return IndexedTriangles.new(positions.duplicate(), indices)
