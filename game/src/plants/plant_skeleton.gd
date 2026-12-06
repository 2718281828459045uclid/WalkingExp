class_name PlantSkeleton
extends RefCounted
## Lesson 26: a plant as a tree of straight segments and a list of leaves,
## in the plant's own coordinates (root at the origin, +y up).
##
## How the files relate:
##   PlantTurtle        writes one from an L-system word
##   SpaceColonization  writes one from its grown nodes
##   PlantMesher        turns one into mesh arrays (tubes and leaf cards)
##
## Per segment k:
##   starts[k], ends[k]      end points, m
##   radii_start/end[k]      tube radius at each end, m
##   parents[k]              the segment this one continues from (-1: it
##                           starts at the root); always smaller than k
##   orders[k]               branch order: 0 for the axis that starts at the
##                           root, +1 for each branching off
##   path_start/end[k]       distance from the root along the segments, m
##   pivots[k]               the point where this segment's branch began
##                           (the first segment of its order), m
##   branch_start[k]         distance from the root to that pivot, m
## A branch is a chain of segments of one order. Its length is not known
## while segments are added; branch_ends() finds it afterwards (the path
## distance at the end of each segment's branch).
##
## Per leaf j: leaf_positions[j] (attachment point), leaf_frames[j] (a
## Basis: x across the leaf, y along it, z its face normal), leaf_sizes[j]
## (length, m), leaf_orders[j], leaf_paths[j] (distance from the root to the
## attachment point).

var starts := PackedVector3Array()
var ends := PackedVector3Array()
var radii_start := PackedFloat64Array()
var radii_end := PackedFloat64Array()
var parents := PackedInt32Array()
var orders := PackedInt32Array()
var path_start := PackedFloat64Array()
var path_end := PackedFloat64Array()
var pivots := PackedVector3Array()
var branch_start := PackedFloat64Array()

var leaf_positions := PackedVector3Array()
var leaf_frames: Array[Basis] = []
var leaf_sizes := PackedFloat64Array()
var leaf_orders := PackedInt32Array()
var leaf_paths := PackedFloat64Array()


## Adds a segment and returns its index. pivot and pivot_path describe the
## base of its branch.
func add_segment(a: Vector3, b: Vector3, r0: float, r1: float, parent: int, order: int,
		path0: float, pivot: Vector3, pivot_path: float) -> int:
	starts.append(a)
	ends.append(b)
	radii_start.append(r0)
	radii_end.append(r1)
	parents.append(parent)
	orders.append(order)
	path_start.append(path0)
	path_end.append(path0 + a.distance_to(b))
	pivots.append(pivot)
	branch_start.append(pivot_path)
	return starts.size() - 1


func add_leaf(position: Vector3, frame: Basis, size: float, order: int, path: float) -> void:
	leaf_positions.append(position)
	leaf_frames.append(frame)
	leaf_sizes.append(size)
	leaf_orders.append(order)
	leaf_paths.append(path)


func segment_count() -> int:
	return starts.size()


func leaf_count() -> int:
	return leaf_positions.size()


## The longest distance from the root to a segment end or a leaf tip, m.
func longest_path() -> float:
	var longest := 0.0
	for p in path_end:
		longest = maxf(longest, p)
	for j in leaf_count():
		longest = maxf(longest, leaf_paths[j] + leaf_sizes[j])
	return longest


## Q: How long is the branch that segment k belongs to?
## A: Follow the chain of children of the same order from k to its last
##    segment and take that segment's path_end minus the branch's
##    branch_start. Children are found through parents[], so the result
##    for every segment is collected in one backward pass: a segment's
##    branch end is the largest path_end among itself and its same-order
##    descendants.
## Returns, per segment, the path distance at the end of its branch.
func branch_ends() -> PackedFloat64Array:
	var result := path_end.duplicate()
	for k in range(segment_count() - 1, -1, -1):
		var p := parents[k]
		if p >= 0 and orders[p] == orders[k]:
			result[p] = maxf(result[p], result[k])
	return result


## Q: Does every segment connect to the root?
## A: Each segment's start must equal its parent's end (or the root, the
##    origin, when it has no parent), and every parent index must be
##    smaller than the segment's own, so that following parents always
##    ends at -1. Returns the number of segments that break the rule.
func disconnected_count(tolerance: float = 1e-4) -> int:
	var bad := 0
	for k in segment_count():
		var p := parents[k]
		if p >= k:
			bad += 1
		elif p < 0:
			if starts[k].length() > tolerance:
				bad += 1
		elif starts[k].distance_to(ends[p]) > tolerance:
			bad += 1
	return bad


func bounds() -> AABB:
	var box := AABB()
	var first := true
	for points in [starts, ends, leaf_positions]:
		for p in points:
			if first:
				box = AABB(p, Vector3.ZERO)
				first = false
			else:
				box = box.expand(p)
	return box
