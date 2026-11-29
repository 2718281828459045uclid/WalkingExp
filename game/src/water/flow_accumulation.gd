class_name FlowAccumulation
extends RefCounted
## How much surface drains through each vertex, if every vertex sends its
## water to its steepest lower neighbor (Lesson 24, README section 3.8;
## the "D8" rule of O'Callaghan and Mark 1984, on mesh edges).
##
## How the files relate:
##   HalfedgeMesh  (Lesson 21) neighbors of each vertex
##   FaceGeometry  barycentric vertex areas: the water each vertex collects
##   FlowMap       writes the accumulated area into the blue channel
##   SurfaceFlow   runs it on the terrain mesh
##
## The steps:
##   1. Each vertex v picks downstream[v]: the neighbor w with the largest
##      slope (h_v − h_w) / |p_v − p_w| > 0, or −1 if no neighbor is lower.
##      The vertices without a lower neighbor are the minima (sinks), or
##      boundary vertices where the water leaves (outlets).
##   2. The downstream links form a forest whose roots are the sinks and
##      outlets. upstream[v] = A_v + Σ upstream[u] over the u that drain into
##      v.
##   3. Q: In which order can the sums be formed?
##      A: A vertex is ready when every vertex that drains into it is done.
##         Count the incoming links of each vertex; start with the vertices
##         that have none (ridges, peaks) and pass each finished vertex's sum
##         downstream, as in a topological sort (Kahn's algorithm). No sort
##         by height is needed, and each vertex is visited once.
##
## These paths run along edges only, while StreamlineTracer crosses faces:
## the two agree on where water ends (the vertices without a lower
## neighbor are the local minima of the piecewise linear surface), not on
## the exact path.

var downstream := PackedInt32Array()
## Area drained through each vertex, m².
var upstream := PackedFloat64Array()
## Interior vertices without a lower neighbor.
var sinks := PackedInt32Array()
## Boundary vertices without a lower neighbor.
var outlets := PackedInt32Array()
var milliseconds := 0.0


static func compute(geometry: FaceGeometry, heights: PackedFloat64Array) -> FlowAccumulation:
	var result := FlowAccumulation.new()
	result._compute(geometry, heights)
	return result


func _compute(geometry: FaceGeometry, heights: PackedFloat64Array) -> void:
	var started := Time.get_ticks_usec()
	var mesh := geometry.mesh
	var n := mesh.vertex_count()
	downstream.resize(n)
	downstream.fill(-1)
	var incoming := PackedInt32Array()
	incoming.resize(n)
	incoming.fill(0)
	for v in n:
		var best := -1
		var best_slope := 0.0
		for w in mesh.vertex_neighbors(v):
			if not CriticalPoints.is_lower(heights, w, v):
				continue
			var slope := (heights[v] - heights[w]) / mesh.positions[v].distance_to(mesh.positions[w])
			# Equal heights (slope 0) still drain to the lower index, as the
			# tie rule of CriticalPoints says.
			if best < 0 or slope > best_slope:
				best = w
				best_slope = slope
		downstream[v] = best
		if best >= 0:
			incoming[best] += 1
		elif mesh.vertex_halfedge[v] >= 0:
			if mesh.is_boundary_vertex(v):
				outlets.append(v)
			else:
				sinks.append(v)
	upstream = geometry.vertex_areas.duplicate()
	var ready := PackedInt32Array()
	for v in n:
		if incoming[v] == 0:
			ready.append(v)
	var k := 0
	while k < ready.size():
		var v := ready[k]
		k += 1
		var w := downstream[v]
		if w < 0:
			continue
		upstream[w] += upstream[v]
		incoming[w] -= 1
		if incoming[w] == 0:
			ready.append(w)
	milliseconds = (Time.get_ticks_usec() - started) / 1000.0
