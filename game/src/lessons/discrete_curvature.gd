extends "res://src/lessons/halfedge_mesh.gd"
## Root script of scenes/lessons/22_discrete_curvature.tscn.
##
## Extends src/lessons/halfedge_mesh.gd (Lesson 21), so every key of
## the Lesson 21 scene still works. The scene is the Lesson 21 scene plus:
##   Curvature          a CurvatureMap (src/mesh/curvature_map.gd): colors
##                      the Boulders and the ClimbFace by their discrete
##                      curvature, computed by DiscreteCurvature on the
##                      Lesson 21 halfedge meshes; starts on K
##   HUD/CurvatureLabel top right, below HUD/CurvatureBar (both below
##                      MeshLabel while that is shown): the quantity, the
##                      color range, the values under the crosshair (discrete
##                      and implicit), Gauss-Bonnet per rock
##   HUD/CurvatureBar   the colormap, left end to right end
##   Halfedges          start_view 0 (Lesson 21: 1), so that the star does
##                      not cover the colors; - still turns it on
## This script adds:
##   `    next curvature quantity: K, H, k1, k2, off
##   F12  next source: discrete, implicit (Lesson 09), |difference|
## and shows the crosshair while the map is on.

@onready var _curvature: CurvatureMap = $Curvature
@onready var _curvature_label: Label = $HUD/CurvatureLabel
@onready var _curvature_bar: TextureRect = $HUD/CurvatureBar
var _bar_source := -1


func _unhandled_input(event: InputEvent) -> void:
	super(event)
	if _curvature == null:
		return
	if event.is_action_pressed("cycle_curvature_map"):
		_curvature.cycle_quantity()
	elif event.is_action_pressed("cycle_curvature_source"):
		_curvature.cycle_source()


func _update_hud() -> void:
	super()
	if _curvature == null or _curvature_label == null:
		return
	var on := _curvature.quantity != CurvatureMap.Quantity.OFF
	if on:
		_crosshair.visible = true
	# Q: Why follow LightLabel's visibility?
	# A: F7 (Lesson 17) swaps the lesson labels for those of Lessons 01-16;
	#    MeshLabel (Lesson 21) follows the same rule.
	_curvature_label.visible = on and _light_label.visible
	_curvature_bar.visible = _curvature_label.visible
	if not on:
		return
	# Q: Why move the bar and the label?
	# A: They share the top right corner with MeshLabel (Lesson 21, key -).
	#    While MeshLabel is shown, they move below it.
	var top := 16.0
	if _mesh_label.visible:
		top = _mesh_label.position.y + _mesh_label.size.y + 8.0
	_curvature_bar.position.y = top
	_curvature_label.position.y = top + 20.0
	_curvature_label.text = _curvature.describe()
	if _bar_source != _curvature.source:
		_bar_source = _curvature.source
		_curvature_bar.texture = ImageTexture.create_from_image(_curvature.legend_image())
