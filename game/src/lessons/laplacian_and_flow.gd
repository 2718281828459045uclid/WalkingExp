extends "res://src/lessons/discrete_curvature.gd"
## Root script of scenes/lessons/23_laplacian_and_flow.tscn.
##
## Extends src/lessons/discrete_curvature.gd (Lesson 22), so every key of
## the Lesson 22 scene still works. The scene is the Lesson 22 scene plus:
##   Weathered      a WeatheredRock (src/mesh/weathered_rock.gd): a copy of
##                  the Boulders mesh rounded by implicit mean curvature
##                  flow (MeanCurvatureFlow on Lesson 21's HalfedgeMesh with
##                  Lesson 22's cotan weights), standing beside the
##                  original; its collision is a trimesh of the flowed
##                  triangles
##   HUD/FlowLabel  top left, shown with LightLabel (F7): steps, flow time,
##                  CG iterations and the largest residual, timings,
##                  volume, the explicit step bound
##   Curvature      start_quantity 0 = OFF (the Lesson 22 scene starts on
##                  1 = K), so both rocks show their material; ` still
##                  turns the map on
##   Player         on the hillside north of the two rocks, the camera
##                  turned toward them
## This script adds:
##   Return         one implicit flow step (Shift+Return: one explicit
##                  step of the same length)
##   Backspace      reset the copy to the unflowed mesh
## and places Weathered on the terrain.

@onready var _weathered: WeatheredRock = $Weathered
@onready var _flow_label: Label = $HUD/FlowLabel


func _ready() -> void:
	super()
	if _weathered == null:
		return
	# Q: Why set the copy's height here?
	# A: As for Rocks (Lesson 07): the copy's origin, the floor of the
	#    pile's shape, is put on the terrain under it.
	var p := _weathered.global_position
	_weathered.global_position.y = _terrain.height_at(p.x, p.z)
	# Turn the camera from the climbing face (Lesson 20) to the point
	# halfway between the two piles.
	var rocks := $Rocks as Node3D
	var middle := (rocks.global_position + _weathered.global_position) * 0.5 + Vector3(1.5, 0.0, 0.0)
	var d := middle - _player.global_position
	var pivot := _player.get_node("CameraPivot") as Node3D
	_player._rotate_camera(atan2(-d.x, -d.z) - pivot.rotation.y, 0.0)


func _unhandled_input(event: InputEvent) -> void:
	super(event)
	if _weathered == null:
		return
	# Q: Why does Shift+Return not need its own action?
	# A: Godot matches an action's key while extra modifiers are held, so
	#    Shift+Return also presses step_flow. The event says whether Shift
	#    was down, as for the pushes of Lesson 13.
	if event.is_action_pressed("step_flow"):
		var key := event as InputEventKey
		var explicit := key != null and key.shift_pressed
		_weathered.step(MeanCurvatureFlow.Scheme.EXPLICIT if explicit else MeanCurvatureFlow.Scheme.IMPLICIT)
	elif event.is_action_pressed("reset_flow"):
		_weathered.reset()


func _update_hud() -> void:
	super()
	if _weathered == null or _flow_label == null:
		return
	# Follows LightLabel, as the labels of Lessons 21 and 22 do (F7).
	_flow_label.visible = _light_label.visible
	if _flow_label.visible:
		_flow_label.text = _weathered.describe()
