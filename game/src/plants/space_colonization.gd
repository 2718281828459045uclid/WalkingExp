class_name SpaceColonization
extends RefCounted
## Lesson 26: growing a branching structure toward free space (Runions,
## Lane, Prusinkiewicz, "Modeling Trees with a Space Colonization
## Algorithm", 2007).
##
## How the files relate:
##   ColonizedPlant  (data/plants/*.tres) holds the settings, makes the
##                   attraction points inside a crown and calls grow()
##   PlantSkeleton   receives the result through to_skeleton()
##
## The idea: the crown's volume is filled with attraction points, markers
## of space that a branch could still occupy. The tree grows in steps. In
## each step:
##   1. Every attraction point finds the tree node closest to it. If that
##      node lies within the influence distance d_i, the point pulls on it.
##   2. Every node pulled by at least one point grows one new node, at the
##      segment length D, in the direction of the sum of the unit vectors
##      toward its points.
##   3. Every point that now has a node within the kill distance d_k is
##      removed: that space is taken.
## Growth stops in one of four ways:
##   NO_POINTS    no point is left
##   NO_PULL      no node is pulled: every remaining point lies farther
##                than d_i from every node
##   NO_NEW_NODE  nodes are pulled, but none of them can grow: each new
##                node would land within 0.1 D of an existing node (read
##                the Q/A in _step()), or its pulls cancel; the willow's
##                variants end this way (README P5(c))
##   ITERATIONS   max_iterations steps have run
##
## Before the first step a trunk grows straight up from the root, one node
## at a time, until some point lies within d_i of its top.
##
## Branch radii follow the pipe model: a tip has tip_radius, and a node
## with children has r^n = Σ r_child^n (n = pipe_exponent).

enum Ending {NO_POINTS, NO_PULL, NO_NEW_NODE, ITERATIONS}
const ENDING_NAMES: Array[String] = ["all points removed", "no node within reach of a point", "pulled nodes could not grow", "iteration limit"]
## What one growth step did.
enum Step {GREW, NO_PULL, NO_NEW_NODE}

## Positions of the tree's nodes; node 0 is the root at the origin.
var nodes := PackedVector3Array()
## Parent node of each node (-1 for the root); always a smaller index.
var parents := PackedInt32Array()
var child_counts := PackedInt32Array()
var radii := PackedFloat64Array()
var points_start := 0
var points_left := 0
var iterations := 0
var ending: Ending = Ending.ITERATIONS
var milliseconds := 0.0

var segment_length := 0.15
var influence_distance := 1.0
var kill_distance := 0.3
var max_iterations := 200
var tip_radius := 0.004
var pipe_exponent := 2.5

## Cell size of both spatial hashes: the larger of the influence and kill
## distances, so that every node within reach of a point lies in the
## 3 × 3 × 3 cells around it.
var _cell := 1.0
var _node_cells := {}
var _point_cells := {}
var _points := PackedVector3Array()
var _alive := PackedByteArray()


func grow(attraction_points: PackedVector3Array) -> void:
	var started := Time.get_ticks_usec()
	_cell = maxf(influence_distance, kill_distance)
	_points = attraction_points.duplicate()
	_alive.resize(_points.size())
	_alive.fill(1)
	points_start = _points.size()
	points_left = points_start
	for i in _points.size():
		_hash_add(_point_cells, _points[i], i)
	nodes = PackedVector3Array()
	parents = PackedInt32Array()
	_add_node(Vector3.ZERO, -1)
	_kill_near(0)
	_grow_trunk()
	iterations = 0
	ending = Ending.ITERATIONS
	while iterations < max_iterations:
		if points_left == 0:
			ending = Ending.NO_POINTS
			break
		var step := _step()
		if step == Step.NO_PULL:
			ending = Ending.NO_PULL
			break
		if step == Step.NO_NEW_NODE:
			ending = Ending.NO_NEW_NODE
			break
		iterations += 1
	_pipe_radii()
	milliseconds = (Time.get_ticks_usec() - started) / 1000.0


## Q: Why grow the trunk before the main loop?
## A: Usually the crown floats above the ground, farther than d_i from the
##    root: no point would pull the root and growth would end at once. The
##    trunk climbs straight up until its top is within reach of a point.
##    The limit stops a trunk below an empty or unreachable crown.
func _grow_trunk() -> void:
	var limit := 200
	while limit > 0 and _closest_point_distance(nodes[nodes.size() - 1]) > influence_distance:
		var top := nodes.size() - 1
		_add_node(nodes[top] + Vector3.UP * segment_length, top)
		_kill_near(nodes.size() - 1)
		limit -= 1


## One growth step. Returns GREW when at least one node was added,
## NO_PULL when no point pulled a node, NO_NEW_NODE when nodes were pulled
## but none could grow.
func _step() -> Step:
	# 1. Each living point pulls on its closest node within d_i.
	var pulls := {}
	for i in _points.size():
		if _alive[i] == 0:
			continue
		var closest := _closest_node(_points[i])
		if closest < 0:
			continue
		var toward := (_points[i] - nodes[closest]).normalized()
		pulls[closest] = (pulls.get(closest, Vector3.ZERO) as Vector3) + toward
	if pulls.is_empty():
		return Step.NO_PULL
	# 2. Each pulled node grows one node along the summed direction.
	var grew := false
	var first_new := nodes.size()
	for node in pulls:
		var direction: Vector3 = pulls[node]
		# Q: What if the pulls cancel?
		# A: Two points on opposite sides give a sum near zero and no
		#    direction. That node does not grow in this step; the points
		#    may pull other nodes later.
		if direction.length() < 1e-6:
			continue
		var p: Vector3 = nodes[node] + direction.normalized() * segment_length
		# Q: Why refuse a node that would sit on an existing one?
		# A: A point that lies between two nodes can pull the same node in
		#    the same direction step after step, and nothing would kill the
		#    point if the new node lands where an old one already is. The
		#    check keeps the tree from stacking nodes in one place.
		if _has_node_near(p, 0.1 * segment_length):
			continue
		_add_node(p, node)
		grew = true
	# 3. Points within d_k of a new node are removed.
	for k in range(first_new, nodes.size()):
		_kill_near(k)
	return Step.GREW if grew else Step.NO_NEW_NODE


## The attraction points still alive after grow(): the space that no
## branch reached.
func remaining_points() -> PackedVector3Array:
	var left := PackedVector3Array()
	for i in _points.size():
		if _alive[i] == 1:
			left.append(_points[i])
	return left


func _add_node(p: Vector3, parent: int) -> void:
	nodes.append(p)
	parents.append(parent)
	child_counts.append(0)
	if parent >= 0:
		child_counts[parent] += 1
	_hash_add(_node_cells, p, nodes.size() - 1)


func _kill_near(node: int) -> void:
	var p := nodes[node]
	for i in _nearby(_point_cells, p):
		if _alive[i] == 1 and _points[i].distance_to(p) < kill_distance:
			_alive[i] = 0
			points_left -= 1


func _closest_node(p: Vector3) -> int:
	var best := -1
	var best_d := influence_distance
	for k in _nearby(_node_cells, p):
		var d := nodes[k].distance_to(p)
		if d < best_d:
			best_d = d
			best = k
	return best


func _closest_point_distance(p: Vector3) -> float:
	var best := INF
	for i in _nearby(_point_cells, p):
		if _alive[i] == 1:
			best = minf(best, _points[i].distance_to(p))
	return best


func _has_node_near(p: Vector3, d: float) -> bool:
	for k in _nearby(_node_cells, p):
		if nodes[k].distance_to(p) < d:
			return true
	return false


## Q: How are the radii found from the tips down?
## A: Every child has a larger index than its parent, so a pass from the
##    last node to the first visits all children of a node before the node
##    itself. Each node adds r^n of itself to its parent's sum; a node with
##    no children starts at tip_radius.
func _pipe_radii() -> void:
	var n := nodes.size()
	var sums := PackedFloat64Array()
	sums.resize(n)
	sums.fill(0.0)
	radii.resize(n)
	for k in range(n - 1, -1, -1):
		radii[k] = tip_radius if child_counts[k] == 0 else pow(sums[k], 1.0 / pipe_exponent)
		if parents[k] >= 0:
			sums[parents[k]] += pow(radii[k], pipe_exponent)


## Q: Which child of a node continues its branch, and which start new ones?
## A: The child with the thickest radius continues (same order); every
##    other child starts a branch of order + 1, with its pivot at the node.
## The segment of node k (k > 0) runs from its parent to it; its index in
## the skeleton is k − 1.
func to_skeleton(leaf_size: float = 0.0, leaf_count: int = 0, rng: RandomNumberGenerator = null) -> PlantSkeleton:
	var skeleton := PlantSkeleton.new()
	var n := nodes.size()
	var thickest := PackedInt32Array()
	thickest.resize(n)
	thickest.fill(-1)
	for k in range(1, n):
		var p := parents[k]
		if thickest[p] < 0 or radii[k] > radii[thickest[p]]:
			thickest[p] = k
	var path := PackedFloat64Array()
	path.resize(n)
	path[0] = 0.0
	var order := PackedInt32Array()
	order.resize(n)
	var pivot := PackedVector3Array()
	pivot.resize(n)
	var pivot_path := PackedFloat64Array()
	pivot_path.resize(n)
	order[0] = 0
	pivot[0] = Vector3.ZERO
	pivot_path[0] = 0.0
	for k in range(1, n):
		var p := parents[k]
		path[k] = path[p] + nodes[p].distance_to(nodes[k])
		if p == 0 or thickest[p] == k:
			order[k] = order[p]
			pivot[k] = pivot[p]
			pivot_path[k] = pivot_path[p]
		else:
			order[k] = order[p] + 1
			pivot[k] = nodes[p]
			pivot_path[k] = path[p]
		var parent_segment := p - 1
		skeleton.add_segment(nodes[p], nodes[k], radii[p], radii[k], parent_segment, order[k], path[p], pivot[k], pivot_path[k])
	if leaf_size > 0.0 and leaf_count > 0:
		for k in range(1, n):
			if child_counts[k] != 0:
				continue
			var h := (nodes[k] - nodes[parents[k]]).normalized()
			for j in leaf_count:
				var turn := Basis(h, TAU * (float(j) + (rng.randf() if rng else 0.0)) / leaf_count)
				var side := turn * _perpendicular(h)
				# Each leaf leans 50° out from the twig's direction.
				var along := (h * cos(deg_to_rad(50.0)) + side * sin(deg_to_rad(50.0))).normalized()
				var across := along.cross(side).normalized()
				var normal := across.cross(along).normalized()
				skeleton.add_leaf(nodes[k], Basis(across, along, normal), leaf_size, order[k] + 1, path[k])
	return skeleton


static func _perpendicular(v: Vector3) -> Vector3:
	var a := Vector3.RIGHT if absf(v.x) < 0.9 else Vector3.BACK
	return v.cross(a).normalized()


func _key(p: Vector3) -> Vector3i:
	return Vector3i(floori(p.x / _cell), floori(p.y / _cell), floori(p.z / _cell))


## Q: Why cells[key].append() and not (cells[key] as PackedInt32Array).append()?
## A: Measured on Godot 4.6.2: the cast makes a copy of the packed array,
##    and the append changes the copy, not the array in the Dictionary.
##    Calling append() on cells[key] itself, or on a typed local assigned
##    from it, changes the stored array.
func _hash_add(cells: Dictionary, p: Vector3, index: int) -> void:
	var key := _key(p)
	if not cells.has(key):
		cells[key] = PackedInt32Array()
	cells[key].append(index)


## Indices stored in the 27 cells around p.
func _nearby(cells: Dictionary, p: Vector3) -> PackedInt32Array:
	var found := PackedInt32Array()
	var key := _key(p)
	for dz in range(-1, 2):
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				var bucket: Variant = cells.get(key + Vector3i(dx, dy, dz))
				if bucket != null:
					found.append_array(bucket)
	return found
