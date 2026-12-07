extends "res://src/lessons/detail_normals.gd"
## Root script of scenes/lessons/21_halfedge_mesh.tscn.
##
## Extends src/lessons/detail_normals.gd (Lesson 20), so every key of
## the Lesson 20 scene still works. The scene is the Lesson 20 scene plus:
##   Halfedges     a HalfedgeInspector (src/mesh/halfedge_inspector.gd):
##                 builds a HalfedgeMesh of the Terrain, the Boulders or
##                 the ClimbFace when the crosshair first lands on it, and
##                 draws the star, closure and link of the nearest vertex
##   HUD/MeshLabel top right: the topology of the picked mesh
##   export start_pitch_degrees 8 (Lesson 20: -5), so that the crosshair
##                 starts on the climbing face
##   HUD/Crosshair four ticks around an open center where the pick ray goes
##                 (Halfedges.aim: above the screen center, where the
##                 player's head is)
## This script adds:
##   -    next halfedge view: off, star / closure / link, the same plus
##        boundary loops and cut edges
##   =    pin the selection (walk around it) or release it

@onready var _halfedges: HalfedgeInspector = $Halfedges
@onready var _mesh_label: Label = $HUD/MeshLabel
@onready var _crosshair: Control = $HUD/Crosshair


func _unhandled_input(event: InputEvent) -> void:
	super(event)
	if _halfedges == null:
		return
	if event.is_action_pressed("cycle_halfedge_view"):
		_halfedges.cycle_view()
	elif event.is_action_pressed("toggle_halfedge_pin"):
		_halfedges.toggle_pin()


func _update_hud() -> void:
	super()
	if _halfedges == null or _mesh_label == null:
		return
	var shown := _halfedges.view != HalfedgeInspector.View.OFF
	_crosshair.visible = shown
	_crosshair.position = get_viewport().get_visible_rect().size * _halfedges.aim - _crosshair.size * 0.5
	# Q: Why hide the label while F7 shows the labels of Lessons 01-16?
	# A: HUD/RockLabel (Lesson 08) occupies the same corner.
	_mesh_label.visible = shown and _light_label.visible
	if shown:
		_mesh_label.text = _halfedges.describe()
