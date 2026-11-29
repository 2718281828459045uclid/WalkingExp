class_name StreamlineTracer
extends RefCounted
## Follows a piecewise constant (per face) tangent field across the
## triangles of a mesh, from a starting point until the path stops (Lesson
## 24, README P6, section 3.5).
##
## How the files relate:
##   FaceGeometry   hat gradients (for barycentric rates), normals, positions
##   TangentField   the field, FACE storage (convert other storages first)
##   SurfaceFlow    traces water from springs and from seeds; its stop
##                  callable ends rock paths at the ground or where the rock
##                  faces downward
##   CriticalPoints the vertices where gradient paths end (minima) are the
##                  sinks found here
##
## Inside a face the field is one vector d, so the path is a straight
## segment. In barycentric coordinates b (b_c = φ_c at the point) the motion
## p + t d changes b_c at the rate ∇φ_c · d; the path leaves the face where
## the first decreasing b_c reaches 0, on the edge opposite that corner.
##
## At the edge, three cases (README P6):
##   the next face's field points into the next face   cross the edge
##   it points back or along the edge                  slide along the edge
##                                                     (a valley: both
##                                                     fields push the water
##                                                     onto the edge) to its
##                                                     lower end
##   there is no next face                             stop: BOUNDARY
## At a vertex, the path leaves along the fastest way out: a face whose
## field points into its corner wedge, or a valley edge. With no way out the
## vertex is a SINK. For a gradient field −∇h this is steepest descent on
## the piecewise linear surface, and the sinks are its local minima.

enum Reason {
	## At a vertex with no way out: a local minimum for −∇h.
	SINK,
	## Left the mesh across a boundary edge, or stuck at a boundary vertex.
	BOUNDARY,
	## The field is shorter than min_speed (or both sides of a valley
	## cancel along it).
	FLAT,
	## max_steps reached (closed orbits of fields that are not gradients).
	STEPS,
	## Came back to a vertex it had passed.
	CYCLE,
	## The stop callable returned a nonzero code (stop_code).
	STOPPED,
}
const REASON_NAMES: Array[String] = ["sink", "boundary", "flat", "steps", "cycle", "stopped"]

## One traced path, in the mesh's coordinates.
class Streamline:
	extends RefCounted
	var points := PackedVector3Array()
	## The surface normal at each point (face or vertex normal).
	var normals := PackedVector3Array()
	var reason: int = Reason.SINK
	var end_vertex := -1
	var end_face := -1
	var stop_code := 0
	var length := 0.0
	var steps := 0

	func end_point() -> Vector3:
		return points[points.size() - 1] if not points.is_empty() else Vector3.ZERO


var geometry: FaceGeometry
var field := PackedVector3Array()
var max_steps := 5000
var min_speed := 1e-9
## Called at every new point as stop.call(point, face) with face −1 at a
## vertex; a nonzero return value stops the path (reason STOPPED).
var stop := Callable()

const _EPSILON := 1e-9


func _init(geo: FaceGeometry, face_vectors: PackedVector3Array) -> void:
	geometry = geo
	field = face_vectors


## From the point with barycentric coordinates b in face f.
func from_point(f: int, b: Vector3) -> Streamline:
	var line := Streamline.new()
	_add(line, geometry.point(f, b), geometry.normals[f])
	_run(line, f, b, -1)
	return line


## From vertex v.
func from_vertex(v: int) -> Streamline:
	var line := Streamline.new()
	_add(line, geometry.mesh.positions[v], geometry.vertex_normals[v])
	_run(line, -1, Vector3.ZERO, v)
	return line


## The state is either "in face f at b" (v = −1) or "at vertex v".
func _run(line: Streamline, f: int, b: Vector3, v: int) -> void:
	var mesh := geometry.mesh
	var visited := {}
	while true:
		if line.steps >= max_steps:
			line.reason = Reason.STEPS
			line.end_face = f
			line.end_vertex = v
			return
		line.steps += 1
		if v >= 0:
			# --- At a vertex ---
			if visited.has(v):
				line.reason = Reason.CYCLE
				line.end_vertex = v
				return
			visited[v] = true
			var way := _way_out(v)
			if way.is_empty():
				line.reason = Reason.BOUNDARY if mesh.is_boundary_vertex(v) else Reason.SINK
				line.end_vertex = v
				return
			if way[0] == 0:
				# Into face way[1] from its corner way[2].
				f = way[1]
				b = Vector3.ZERO
				b[way[2]] = 1.0
				v = -1
			else:
				# Along a valley edge to vertex way[1].
				v = way[1]
				if _add_and_check(line, mesh.positions[v], geometry.vertex_normals[v], -1):
					return
			continue

		# --- In a face ---
		var d := field[f]
		if d.length() < min_speed:
			line.reason = Reason.FLAT
			line.end_face = f
			return
		var rate := Vector3(geometry.hat_gradient(f, 0).dot(d), geometry.hat_gradient(f, 1).dot(d), geometry.hat_gradient(f, 2).dot(d))
		# Q: Where does the segment leave the face?
		# A: Where the first decreasing barycentric coordinate reaches 0:
		#    t_c = b_c / (−rate_c) for each c with rate_c < 0; the smallest t
		#    wins, and the exit lies on the edge opposite that corner.
		var exit_corner := -1
		var t := INF
		for c in 3:
			if rate[c] < 0.0:
				var tc := maxf(b[c], 0.0) / -rate[c]
				if tc < t:
					t = tc
					exit_corner = c
		if exit_corner < 0:
			line.reason = Reason.FLAT
			line.end_face = f
			return
		b += t * rate
		b[exit_corner] = 0.0
		for c in 3:
			b[c] = maxf(b[c], 0.0)
		b /= b.x + b.y + b.z
		if _add_and_check(line, geometry.point(f, b), geometry.normals[f], f):
			return
		# Arrived at a corner: two coordinates are within _EPSILON of zero.
		var corner := -1
		for c in 3:
			if b[c] > 1.0 - _EPSILON:
				corner = c
		if corner >= 0:
			v = mesh.origin[3 * f + corner]
			continue
		# The exit edge runs from corner exit+1 to corner exit+2 (halfedge h).
		var a := (exit_corner + 1) % 3
		var c2 := (exit_corner + 2) % 3
		var h := 3 * f + a
		var twin := mesh.twin[h]
		var g := mesh.face[twin]
		if g < 0:
			line.reason = Reason.BOUNDARY
			line.end_face = f
			return
		# In g the twin leaves corner cg (the vertex at f's corner c2) and
		# runs to corner cg + 1 (f's corner a); the corner opposite the edge
		# is cg + 2.
		var cg := twin - 3 * g
		var opposite := (cg + 2) % 3
		var dg := field[g]
		var inward := geometry.hat_gradient(g, opposite).dot(dg)
		if inward > _EPSILON * dg.length() * geometry.hat_gradient(g, opposite).length():
			var bg := Vector3.ZERO
			bg[cg] = b[c2]
			bg[(cg + 1) % 3] = b[a]
			f = g
			b = bg
			continue
		# A valley edge: slide to the end the two fields point toward.
		var p_a := mesh.positions[mesh.origin[h]]
		var p_c := mesh.positions[mesh.origin[twin]]
		var along := (d + dg).dot((p_c - p_a).normalized())
		if absf(along) < min_speed:
			line.reason = Reason.FLAT
			line.end_face = f
			return
		v = mesh.origin[twin] if along > 0.0 else mesh.origin[h]
		if _add_and_check(line, mesh.positions[v], geometry.vertex_normals[v], -1):
			return


## The fastest way out of vertex v: [0, face, corner] into a face, [1, w]
## along a valley edge to w, or [] for none.
##
## Q: When does a face's field point into its corner wedge?
## A: Moving from the corner c along d, the other two barycentric
##    coordinates change at the rates ∇φ_a · d and ∇φ_b · d. Both must grow,
##    or the path would leave the face at once across one of the two edges
##    at the corner.
func _way_out(v: int) -> Array:
	var mesh := geometry.mesh
	var best: Array = []
	var best_speed := min_speed
	var on_boundary := mesh.is_boundary_vertex(v)
	for h in mesh.outgoing_halfedges(v):
		var f := mesh.face[h]
		if f >= 0:
			var c := h - 3 * f
			var d := field[f]
			var ra := geometry.hat_gradient(f, (c + 1) % 3).dot(d)
			var rb := geometry.hat_gradient(f, (c + 2) % 3).dot(d)
			if ra > 0.0 and rb > 0.0 and d.length() > best_speed:
				best_speed = d.length()
				best = [0, f, c]
		# The edge from v to w along h: a valley if no side's field points
		# away from the edge into its own face.
		var w := mesh.origin[mesh.twin[h]]
		var u := (mesh.positions[w] - mesh.positions[v]).normalized()
		var along := 0.0
		var sides := 0
		var valley := true
		for side in [h, mesh.twin[h]]:
			var g: int = mesh.face[side]
			if g < 0:
				continue
			# The corner of g opposite the edge.
			var opposite: int = (side - 3 * g + 2) % 3
			var dg := field[g]
			if geometry.hat_gradient(g, opposite).dot(dg) > 0.0:
				valley = false
			along += dg.dot(u)
			sides += 1
		if valley and sides > 0 and along / sides > best_speed:
			best_speed = along / sides
			best = [1, w]
	# Q: Why stop at a boundary vertex unless a face leads inward?
	# A: Sliding along the boundary would follow the edge of the mesh, not
	#    the surface: on the terrain the water leaves the map there.
	if on_boundary and (best.is_empty() or best[0] == 1 and mesh.is_boundary_vertex(best[1])):
		return []
	return best


func _add(line: Streamline, p: Vector3, n: Vector3) -> void:
	if not line.points.is_empty():
		line.length += line.points[line.points.size() - 1].distance_to(p)
	line.points.append(p)
	line.normals.append(n)


## Adds the point and asks the stop callable; true if the path ends here.
func _add_and_check(line: Streamline, p: Vector3, n: Vector3, f: int) -> bool:
	_add(line, p, n)
	if stop.is_valid():
		var code: int = stop.call(p, f)
		if code != 0:
			line.reason = Reason.STOPPED
			line.stop_code = code
			line.end_face = f
			return true
	return false
