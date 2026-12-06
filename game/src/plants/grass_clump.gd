@tool
class_name GrassClump
extends PlantModel
## Lesson 26: a tuft of grass blades (data/plants/grass_clump.tres). The
## field draws one tuft per instance.
##
## How the files relate:
##   PlantMesher.grass_arrays()   builds the blades
##   PlantField                   colors each instance (the vertex colors
##                                are shades of gray, darker at the base;
##                                the instance color gives the hue)

@export_range(1, 64) var blades: int = 9
## Shortest and tallest blade, m.
@export var height := Vector2(0.25, 0.5)
@export var width: float = 0.025
@export var radius: float = 0.12
@export var lean_degrees: float = 20.0
@export var curl_degrees: float = 35.0
## Quads along each blade per level of detail: [near, far].
@export var segments := PackedInt32Array([4, 2])
## Vertex shade at the base (the tip is 1).
@export var base_shade: float = 0.45


func build(variant: int, lod: int) -> Array:
	var started := Time.get_ticks_usec()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed + variant
	var level := clampi(lod, 0, segments.size() - 1)
	var b := PlantMesher.grass_arrays(rng, blades, height, width, radius, lean_degrees, curl_degrees, segments[level], base_shade)
	var arrays := b.to_arrays()
	last_stats = {
		"segments": 0,
		"leaves": blades,
		"vertices": b.vertex_count(),
		"triangles": PlantMesher.triangle_count(arrays),
		"height": height.y,
		"milliseconds": (Time.get_ticks_usec() - started) / 1000.0,
	}
	return arrays
