@tool
class_name LSystemPlant
extends PlantModel
## Lesson 26: a plant from a parametric, stochastic L-system and a 3D
## turtle (data/plants/creosote.tres).
##
## How the files relate:
##   LSystem       parses axiom and rules, rewrites `generations` times
##   PlantTurtle   draws the word into a PlantSkeleton
##   PlantMesher   turns the skeleton into tubes and leaf cards
##
## The axiom, the rules and the constants are text and numbers in the
## .tres file: editing them in the Inspector changes the plant without
## touching code. Rule syntax: header of src/plants/l_system.gd.

@export var axiom := "A"
@export var rules := PackedStringArray()
## Names usable in every expression of the rules, with their values.
@export var constants := {}
@export_range(0, 12) var generations: int = 4
@export_group("Turtle")
@export var angle_degrees: float = 25.0
@export var step: float = 0.1
@export var radius: float = 0.01
@export var width_ratio: float = 0.7
@export var segment_taper: float = 1.0
@export var tropism := Vector3.ZERO
@export var tropism_strength: float = 0.0
@export var leaf_size: float = 0.1
@export_group("Mesh")
@export var bark_color := Color(0.30, 0.24, 0.18)
@export var leaf_color := Color(0.22, 0.30, 0.12)
@export var leaf_width: float = 0.35
## Tube sides per level of detail: [near, far].
@export var sides := PackedInt32Array([5, 3])
## Leaf stride per level of detail: [near, far] (PlantMesher.skeleton_arrays).
@export var leaf_strides := PackedInt32Array([1, 2])


## The rewritten word of variant v.
func word(variant: int) -> Array:
	var system := LSystem.new()
	system.set_constants(constants)
	system.rng.seed = seed + variant
	for text in rules:
		var error := system.add_rule(text)
		if not error.is_empty():
			push_error("LSystemPlant %s: %s" % [resource_path, error])
	return system.rewrite(system.parse_word(axiom), generations)


func skeleton(variant: int) -> PlantSkeleton:
	var turtle := PlantTurtle.new()
	turtle.angle_degrees = angle_degrees
	turtle.step = step
	turtle.radius = radius
	turtle.width_ratio = width_ratio
	turtle.segment_taper = segment_taper
	turtle.tropism = tropism
	turtle.tropism_strength = tropism_strength
	turtle.leaf_size = leaf_size
	return turtle.interpret(word(variant))


func build(variant: int, lod: int) -> Array:
	var started := Time.get_ticks_usec()
	var s := skeleton(variant)
	var level := clampi(lod, 0, sides.size() - 1)
	var b := PlantMesher.skeleton_arrays(s, sides[level], bark_color, leaf_color, leaf_width, leaf_strides[mini(level, leaf_strides.size() - 1)])
	var arrays := b.to_arrays()
	last_stats = {
		"segments": s.segment_count(),
		"leaves": s.leaf_count(),
		"vertices": b.vertex_count(),
		"triangles": PlantMesher.triangle_count(arrays),
		"height": s.bounds().end.y,
		"milliseconds": (Time.get_ticks_usec() - started) / 1000.0,
	}
	return arrays
