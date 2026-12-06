@tool
class_name PlantLayer
extends Resource
## Lesson 26: one layer of vegetation as data: which model, how dense,
## where it may grow, how its instances vary, how far it is drawn
## (data/plants/grass_layer.tres, scrub_layer.tres, tree_layer.tres).
##
## How the files relate:
##   PlantModel   the shape of one plant (model)
##   PlantWorld   answers what the world is like at a point (a Site)
##   PlantField   draws candidates with PoissonDisk, asks evaluate() about
##                each, and draws the kept ones with MultiMeshInstance3D
##
## The rules, in the order evaluate() applies them:
##   1. path     inside a keep-clear box (the climbing face's base, the
##               crawl gap, the slab, ...): rejected
##   2. water    closer than water_clearance to the water's edge, or in
##               the water (negative distance): rejected
##   3. rock     closer than rock_clearance to a rock's surface, or inside
##               (Lesson 07's signed distance): rejected
##   4. slope    steeper than max_slope_degrees: rejected; between
##               max − softness and max the chance falls to 0
##   5. thinned  kept with probability
##                 density · lerp(dry_density, wet_density, moisture)
##                       · clamp(1 − curvature_weight · H, 0, 1)
##                       · (the slope factor of 4)
##               moisture and H (mean curvature, 1/m, H > 0 on crests)
##               come from the Site
## Thinning a Poisson-disk set removes points and never moves one, so the
## kept points still keep the spacing (P8(d)).

enum Reason {KEPT, PATH, WATER, ROCK, SLOPE, THINNED}
const REASON_NAMES: Array[String] = ["kept", "path", "water", "rock", "slope", "thinned"]

@export var title := "plants"
@export var model: PlantModel
@export_range(1, 8) var variants: int = 3
@export var seed: int = 26
@export_group("Placement")
## Poisson-disk radius r: no two candidates closer than this, m.
@export var spacing: float = 2.0
## Side of a periodic Poisson tile repeated over the terrain, m. 0: one
## Bridson pass over the whole terrain.
@export var tile_size: float = 0.0
## Candidates tried around each active point (Bridson's k).
@export var attempts: int = 30
@export_range(0.0, 1.0) var density: float = 1.0
@export var dry_density: float = 1.0
@export var wet_density: float = 1.0
## m (H is in 1/m, so curvature_weight · H has no unit). Positive: fewer
## plants on crests (H > 0); negative: fewer in hollows.
@export var curvature_weight: float = 0.0
@export_range(0.0, 90.0) var max_slope_degrees: float = 35.0
@export_range(0.0, 45.0) var slope_softness_degrees: float = 8.0
## Distance from the water's edge, m.
@export var water_clearance: float = 0.5
## Distance from a rock's surface, m.
@export var rock_clearance: float = 0.5
@export var avoid_paths := true
@export_group("Instances")
## Scale of an instance: lerp(x, y, random), times lerp(1 − moisture_scale, 1, moisture).
@export var scale_range := Vector2(0.8, 1.2)
@export_range(0.0, 1.0) var moisture_scale: float = 0.0
## 0: upright; 1: along the terrain's normal.
@export_range(0.0, 1.0) var align_to_ground: float = 0.0
## How far below the ground the root goes, m (hides the root on slopes).
@export var sink: float = 0.03
@export var dry_color := Color(1, 1, 1)
@export var wet_color := Color(1, 1, 1)
## Random brightness change of each instance, ±.
@export_range(0.0, 0.5) var color_jitter: float = 0.08
@export_group("Drawing")
## Side of the square chunks that become one MultiMeshInstance3D each, m.
@export var chunk_size: float = 16.0
## Distance at which a chunk stops being drawn, m (0: always drawn).
@export var visibility_end: float = 60.0
@export var visibility_margin: float = 2.0
## Distance at which the far level of detail replaces the near one, m
## (0: one level).
@export var lod_distance: float = 0.0
@export var cast_shadows := true


## Q: Why return a reason instead of true or false?
## A: The counts of each reason are the lesson's measurements: how many
##    candidates each rule removed (HUD, README O1). The caller draws the
##    random number for thinning, so that evaluate() stays a pure function
##    of the site and that number, easy to test.
func evaluate(site: PlantWorld.Site, random: float) -> Reason:
	if avoid_paths and site.on_path:
		return Reason.PATH
	if site.water_distance < water_clearance:
		return Reason.WATER
	if site.rock_distance < rock_clearance:
		return Reason.ROCK
	if site.slope_degrees > max_slope_degrees:
		return Reason.SLOPE
	if random >= keep_probability(site):
		return Reason.THINNED
	return Reason.KEPT


func keep_probability(site: PlantWorld.Site) -> float:
	var p := density * lerpf(dry_density, wet_density, site.moisture)
	p *= clampf(1.0 - curvature_weight * site.mean_curvature, 0.0, 1.0)
	if slope_softness_degrees > 0.0:
		p *= 1.0 - smoothstep(max_slope_degrees - slope_softness_degrees, max_slope_degrees, site.slope_degrees)
	return clampf(p, 0.0, 1.0)
