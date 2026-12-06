@tool
class_name ColonizedPlant
extends PlantModel
## Lesson 26: a small tree grown by space colonization
## (data/plants/desert_willow.tres).
##
## How the files relate:
##   SpaceColonization   grows the nodes toward the attraction points
##   PlantMesher         turns the skeleton into tubes and leaf cards
##
## The crown is an ellipsoid: center crown_center, half axes crown_radii.
## Its attraction points are drawn uniformly inside it with the variant's
## seed.

@export var crown_center := Vector3(0.0, 2.6, 0.0)
@export var crown_radii := Vector3(1.8, 1.3, 1.8)
@export_range(10, 5000) var point_count: int = 400
@export_group("Growth")
## Segment length D, m.
@export var segment_length: float = 0.18
## Influence distance d_i, m.
@export var influence_distance: float = 1.2
## Kill distance d_k, m.
@export var kill_distance: float = 0.36
@export var max_iterations: int = 200
@export var tip_radius: float = 0.006
@export var pipe_exponent: float = 2.2
@export_group("Mesh")
@export var leaf_size: float = 0.2
## Leaves at each twig tip.
@export var leaves_per_tip: int = 4
@export var bark_color := Color(0.28, 0.22, 0.17)
@export var leaf_color := Color(0.24, 0.34, 0.14)
@export var leaf_width: float = 0.25
@export var sides := PackedInt32Array([5, 3])
@export var leaf_strides := PackedInt32Array([1, 2])

## The last growth, for tests and tools.
var last_colonization: SpaceColonization


## Q: How is a point drawn uniformly inside an ellipsoid?
## A: Draw it uniformly in the cube [−1, 1]³ and keep it only when it lies
##    in the unit ball (|q| ≤ 1); then stretch by the half axes. Rejection
##    keeps every volume element equally likely; stretching multiplies
##    every volume by the same factor, so it stays uniform. About
##    π/6 = 52 % of the draws are kept.
func attraction_points(rng: RandomNumberGenerator) -> PackedVector3Array:
	var points := PackedVector3Array()
	while points.size() < point_count:
		var q := Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0))
		if q.length_squared() <= 1.0:
			points.append(crown_center + q * crown_radii)
	return points


func colonize(variant: int) -> SpaceColonization:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed + variant
	var sc := SpaceColonization.new()
	sc.segment_length = segment_length
	sc.influence_distance = influence_distance
	sc.kill_distance = kill_distance
	sc.max_iterations = max_iterations
	sc.tip_radius = tip_radius
	sc.pipe_exponent = pipe_exponent
	sc.grow(attraction_points(rng))
	last_colonization = sc
	return sc


func build(variant: int, lod: int) -> Array:
	var started := Time.get_ticks_usec()
	var sc := colonize(variant)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed + variant
	var s := sc.to_skeleton(leaf_size, leaves_per_tip, rng)
	var level := clampi(lod, 0, sides.size() - 1)
	var b := PlantMesher.skeleton_arrays(s, sides[level], bark_color, leaf_color, leaf_width, leaf_strides[mini(level, leaf_strides.size() - 1)])
	var arrays := b.to_arrays()
	last_stats = {
		"segments": s.segment_count(),
		"leaves": s.leaf_count(),
		"vertices": b.vertex_count(),
		"triangles": PlantMesher.triangle_count(arrays),
		"height": s.bounds().end.y,
		"iterations": sc.iterations,
		"points_left": sc.points_left,
		"ending": SpaceColonization.ENDING_NAMES[sc.ending],
		"milliseconds": (Time.get_ticks_usec() - started) / 1000.0,
	}
	return arrays
