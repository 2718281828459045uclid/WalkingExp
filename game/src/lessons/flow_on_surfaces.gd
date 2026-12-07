extends "res://src/lessons/laplacian_and_flow.gd"
## Root script of scenes/lessons/24_flow_on_surfaces.tscn.
##
## Extends src/lessons/laplacian_and_flow.gd (Lesson 23), so every key of
## the Lesson 23 scene still works. The scene is the Lesson 23 scene plus:
##   SurfaceFlow     a SurfaceFlow (src/water/surface_flow.gd): −∇h on the
##                   terrain (Lesson 01's height field sampled into a
##                   HalfedgeMesh) and on the rocks (Lesson 21's cached
##                   meshes), water paths from the springs, a census of
##                   sinks from a grid of seeds, the flow map for Lesson 25,
##                   and a designed wind field with its Hodge decomposition
##   HUD/WaterLabel  top left, in the place of Lesson 23's FlowLabel (hidden
##                   here), shown with LightLabel (F7)
##   Player          on top of the mound, the camera pitched 28° down and
##                   turned south, down the slope toward the two piles
##   export start_pitch_degrees −28 (Lesson 23 scene: 8)
## This script adds:
##   Space           next view: water paths, −∇h arrows, seed census,
##                   designed wind, its exact and co-exact parts, off
##   Shift+Space     water from the vertex under the crosshair

@onready var _surface_flow: SurfaceFlow = $SurfaceFlow
@onready var _water_label: Label = $HUD/WaterLabel


func _ready() -> void:
	super()
	if _surface_flow == null:
		return
	# Turn the camera from the piles (Lesson 23) to look down the mound's
	# slope toward them, over the springs.
	var target := Vector3(6.0, 0.0, 31.0)
	var d := target - _player.global_position
	var pivot := _player.get_node("CameraPivot") as Node3D
	_player._rotate_camera(atan2(-d.x, -d.z) - pivot.rotation.y, 0.0)


func _unhandled_input(event: InputEvent) -> void:
	super(event)
	if _surface_flow == null:
		return
	# Q: Why does Shift+Space not need its own action?
	# A: As for Shift+Return (Lesson 23): Godot matches the action's key
	#    with extra modifiers held, and the event says whether Shift was
	#    down.
	if event.is_action_pressed("cycle_flow_view"):
		var key := event as InputEventKey
		if key != null and key.shift_pressed:
			_surface_flow.drop_water()
		else:
			_surface_flow.cycle_view()


func _update_hud() -> void:
	super()
	if _surface_flow == null or _water_label == null:
		return
	# Q: Why hide Lesson 23's FlowLabel?
	# A: Both labels sit at the top left, where Lessons 01-16 put theirs.
	#    The weathered copy still flows here; its numbers are those of the
	#    Lesson 23 scene, which shows them.
	_flow_label.visible = false
	_water_label.visible = _light_label.visible
	if _water_label.visible:
		_water_label.text = _surface_flow.describe()
