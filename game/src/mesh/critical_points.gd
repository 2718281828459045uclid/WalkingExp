class_name CriticalPoints
extends RefCounted
## Minima, maxima and saddles of a piecewise linear function on a triangle
## mesh, and their indices (Lesson 24, README P8; Banchoff 1967).
##
## How the files relate:
##   HalfedgeMesh      (Lesson 21) the rotation order of each vertex's
##                     neighbors
##   SurfaceFlow       counts the critical points of the height on each rock
##                     and on the terrain; the minima are where the water's
##                     streamlines end (StreamlineTracer, SINK)
##
## At an interior vertex v, walk once around its neighbors and mark each as
## lower (−) or higher (+) than v. Count the sign changes k (an even
## number):
##   k = 0, all higher     minimum      index +1
##   k = 0, all lower      maximum      index +1
##   k = 2                 regular      index 0
##   k = 4                 saddle       index −1
##   k = 2m + 2            m-fold saddle (a monkey saddle has m = 2)
## index = 1 − k / 2. On a closed surface the indices add up to the Euler
## characteristic χ, as the angle defects of Lesson 22 add up to 2πχ
## (Poincaré–Hopf, DDG §8.3.7).
##
## Ties are broken by the vertex index, so that no two vertices are equal:
## "a lower than b" means h_a < h_b, or h_a = h_b and a < b.

class Census:
	extends RefCounted
	## Per vertex: 1 − k/2 inside, 0 on the boundary (not classified).
	var index := PackedInt32Array()
	var minima := PackedInt32Array()
	var maxima := PackedInt32Array()
	var saddles := PackedInt32Array()
	## Σ of the saddles' multiplicities m (a monkey saddle counts 2).
	var saddle_multiplicity := 0
	## Σ index over the interior vertices.
	var index_sum := 0
	var boundary_vertices := 0


static func classify(mesh: HalfedgeMesh, h: PackedFloat64Array) -> Census:
	var census := Census.new()
	census.index.resize(mesh.vertex_count())
	census.index.fill(0)
	for v in mesh.vertex_count():
		if mesh.vertex_halfedge[v] < 0:
			continue
		if mesh.is_boundary_vertex(v):
			census.boundary_vertices += 1
			continue
		var neighbors := mesh.vertex_neighbors(v)
		var changes := 0
		var lower_count := 0
		var count := neighbors.size()
		for k in count:
			var a := is_lower(h, neighbors[k], v)
			var b := is_lower(h, neighbors[(k + 1) % count], v)
			if a != b:
				changes += 1
			if a:
				lower_count += 1
		var index := 1 - changes / 2
		census.index[v] = index
		census.index_sum += index
		if changes == 0:
			if lower_count == 0:
				census.minima.append(v)
			else:
				census.maxima.append(v)
		elif changes >= 4:
			census.saddles.append(v)
			census.saddle_multiplicity += changes / 2 - 1
	return census


static func is_lower(h: PackedFloat64Array, a: int, b: int) -> bool:
	return h[a] < h[b] or (h[a] == h[b] and a < b)
