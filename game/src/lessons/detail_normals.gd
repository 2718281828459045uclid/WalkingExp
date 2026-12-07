extends "res://src/lessons/sky_and_time_of_day.gd"
## Root script of scenes/lessons/20_detail_normals.tscn.
##
## Extends src/lessons/sky_and_time_of_day.gd (Lesson 19), so every key of
## the Lesson 19 scene still works. The scene differs from the Lesson 19
## scene in these places:
##   Boulders, ClimbFace, Gallery (rocks)
##               material data/rocks/detail_rock_material.tres
##               (shaders/detail/rock_detail.gdshader: the Lesson 09 colors
##               plus procedural normal detail)
##   DayCycle    stopped at 17:30 on day 172 (21 June): the sun stands
##               19° high in the west-northwest and grazes the climbing
##               face, which faces north and gets no direct sun on day 274
##   Player      in the hollow in front of the climbing face
##   Swatches    three spheres: a normal map through UVs and NORMAL_MAP, the
##               same map with green flipped, the triplanar procedural detail
##   DetailSwitch
##               a DetailNormalSwitch (src/render/detail_normal_switch.gd)
## This script adds:
##   [    next detail source: none, procedural (analytic gradient),
##        procedural (finite differences), baked texture
##   ]    next blend: swizzle, UDN, whiteout, reoriented
##   '    next debug view: lit, detail normal, weights, height, octaves,
##        tilt, finite-difference error
##   \    octave fading (or mipmaps) on / off
## and one line on HUD/LightLabel.

@onready var _detail: DetailNormalSwitch = $DetailSwitch
@onready var _swatches: Node3D = $Swatches


func _ready() -> void:
	super()
	# Q: Why place each swatch on its own?
	# A: The ground under the three spheres is not level. Each sphere's
	#    center is put one radius above the terrain under it.
	for swatch in _swatches.get_children():
		var sphere := swatch as MeshInstance3D
		if sphere == null or not sphere.mesh is SphereMesh:
			continue
		var p := sphere.global_position
		sphere.global_position.y = _terrain.height_at(p.x, p.z) + (sphere.mesh as SphereMesh).radius
	# Turn the camera from the gallery (Lesson 17) to the climbing face.
	var d := _face.global_position - _player.global_position
	var pivot := _player.get_node("CameraPivot") as Node3D
	_player._rotate_camera(atan2(-d.x, -d.z) - pivot.rotation.y, 0.0)


func _unhandled_input(event: InputEvent) -> void:
	super(event)
	if _detail == null:
		return
	if event.is_action_pressed("cycle_detail_source"):
		_detail.cycle_source()
	elif event.is_action_pressed("cycle_detail_blend"):
		_detail.cycle_blend()
	elif event.is_action_pressed("cycle_detail_view"):
		_detail.cycle_view()
	elif event.is_action_pressed("toggle_detail_filter"):
		_detail.toggle_filter()


func _update_hud() -> void:
	super()
	if _detail == null or _light_label == null:
		return
	_light_label.text += "\n%s   [ [ ] ' \\ ]" % _detail.describe()
