@tool
class_name ReverbZone
extends Area3D
## A region of the world with its own reverb (Lesson 29): a box with a
## soft edge. ZoneReporter reads weight_at(player) of every zone and sends
## the shares as /env/zone; 29_mix.scd crossfades the zones' convolution
## reverbs by them. VoiceLine's Godot path crossfades the Godot reverb
## buses (Reverb_<zone_name>, MixBusLayout) by the same shares.
##
## How the files relate:
##   zone_blend.gd        composites the weights of overlapping zones
##   zone_reporter.gd     samples weight_at() at the player, 10 times a second
##   mix_bus_layout.gd    builds the reverb bus named by bus_name_for()
##   29_mix.scd block 1   ~mix.zones: the same ids and names, the impulse
##                        responses of game/assets/audio/ir/
##
## The weight (README P6): 1 inside the core box |p_i| <= half_i, 0 beyond
## |p_i| = half_i + fade_i, a smoothstep between, per axis, multiplied:
##
##   weight   1 ┤━━━━━━━━━━┓
##              │          ┃╲
##          0.5 ┤          ┃ ╲      ← the CollisionShape3D's face
##              │          ┃  ╲
##            0 ┤──────────┸───━━━━━━━━━━
##              0        half   half + fade      |p_i| (local meters)
##
## The collision box has half extents half + fade / 2, the 0.5 contour of
## each axis: the editor draws it, and a physics query on layer 20 finds
## the zones whose factor is at least 0.5 on every axis. The weight is a
## product, so inside the box it can be lower: 0.5 on a face, 0.25 on an
## edge (two axes at 0.5), 0.125 at a corner.
##
## Q: Why not Area3D's own reverb (reverb_bus_enabled)?
## A: An AudioStreamPlayer3D sends to the reverb bus of one area at its
##    position. Where areas overlap (every zone lies inside the open
##    field), measured with Jolt: the area chosen follows the order in
##    which the areas entered the tree, not their priority (README 3.4).
##    It also switches buses in one step at the area's face. The shares
##    give a crossfade and a defined choice.
##
## Q: Why its own physics layer?
## A: Areas on layer 1 would be seen by every query of the player and the
##    camera that sets collide_with_areas. On layer 20 only masks that ask
##    for layer 20 see them.

## Physics layer 20 (bit 19): reverb zones only.
const AUDIO_LAYER := 1 << 19
const BUS_PREFIX := "Reverb_"

## The zone's index in ~mix.zones of 29_mix.scd and in /env/zone.
@export var zone_id: int = 0
## Matches ~mix.zones[zone_id].name; also names the Godot reverb bus.
@export var zone_name: StringName = &"open_field"
## Half the size of the core box, where the weight is 1 (local meters).
@export var half_extents := Vector3(1.0, 1.0, 1.0):
	set(value):
		half_extents = value.max(Vector3.ZERO)
		_apply()
## Width of the soft edge per axis (local meters).
@export var fade_meters := Vector3(1.0, 1.0, 1.0):
	set(value):
		fade_meters = value.max(Vector3(0.001, 0.001, 0.001))
		_apply()
## The zone that takes whatever weight the other zones leave (the open
## field). ZoneReporter ignores its box for the weight.
@export var is_default := false

var _shape: CollisionShape3D


func _ready() -> void:
	collision_layer = AUDIO_LAYER
	collision_mask = 0
	monitoring = false
	monitorable = true
	_apply()


## The bus name of a zone's Godot reverb.
static func bus_name_for(name: StringName) -> StringName:
	return StringName(BUS_PREFIX + String(name))


## The weight of a local point for a box with a soft edge.
static func box_weight(local_point: Vector3, half: Vector3, fade: Vector3) -> float:
	var weight := 1.0
	for axis in 3:
		# Q: How far outside the core box is the point along this axis?
		# A: |p| - half; zero or less means inside, weight 1 on this axis.
		var outside := absf(local_point[axis]) - half[axis]
		weight *= 1.0 - smoothstep(0.0, fade[axis], outside)
	return weight


## The weight at a point in world coordinates.
func weight_at(world_point: Vector3) -> float:
	return box_weight(global_transform.affine_inverse() * world_point, half_extents, fade_meters)


## The half extents of the collision box: the 0.5 contour of each axis.
func shape_half_extents() -> Vector3:
	return half_extents + fade_meters * 0.5


func _apply() -> void:
	if not is_inside_tree():
		return
	if _shape == null:
		_shape = CollisionShape3D.new()
		_shape.name = "ZoneShape"
		_shape.shape = BoxShape3D.new()
		add_child(_shape, false, Node.INTERNAL_MODE_FRONT)
	(_shape.shape as BoxShape3D).size = shape_half_extents() * 2.0
