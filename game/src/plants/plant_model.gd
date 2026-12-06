@tool
class_name PlantModel
extends Resource
## Lesson 26: the shape of one kind of plant, as data. Subclasses build
## mesh arrays for a numbered variant at a level of detail.
##
## How the files relate:
##   LSystemPlant, ColonizedPlant, GrassClump   the three subclasses
##   PlantLayer   (data/plants/*_layer.tres) names one model and how many
##                variants of it to make
##   PlantField   calls build() on a worker thread, once per variant and
##                level of detail, and turns the arrays into ArrayMeshes
##
## Q: Why a seed per variant instead of one random generator for all?
## A: Variant v of a model always comes from seed + v, so a plant does not
##    change when another variant, another layer or the scene changes. The
##    same seed gives the same arrays on every run (tested).

## Base seed. Variant v uses seed + v.
@export var seed: int = 1

## Statistics of the last build() call: segments, leaves, vertices,
## triangles, milliseconds, and model-specific entries.
var last_stats := {}


## Mesh arrays (Mesh.ARRAY_MAX entries) of variant v at level of detail
## lod (0 near, 1 far). Subclasses override this.
func build(_variant: int, _lod: int) -> Array:
	return []


## Mesh format flags for ArrayMesh.add_surface_from_arrays().
func format_flags() -> int:
	return PlantMesher.CUSTOM0_FORMAT


func describe() -> String:
	return resource_path.get_file()
