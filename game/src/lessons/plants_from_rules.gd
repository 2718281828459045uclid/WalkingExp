extends "res://src/lessons/flowing_water.gd"
## Root script of scenes/lessons/26_plants_from_rules.tscn.
##
## Extends src/lessons/flowing_water.gd (Lesson 25), so every key of
## the Lesson 25 scene still works. The scene is the Lesson 25 scene with:
##   Plants          a PlantField (src/plants/plant_field.gd) with three
##                   layers from data/plants/: grass tufts, L-system scrub
##                   (creosote.tres) and space-colonized trees
##                   (desert_willow.tres); it waits for the stream, then
##                   places and draws them
##   HUD/PlantLabel  below StreamLabel, shown with LightLabel (F7); while
##                   Lesson 24's water view is off (Space), WaterLabel is
##                   hidden and StreamLabel moves to the top; while it is
##                   on, PlantLabel shows its key line only
## This script adds:
##   Home            next plant view (lit, root weight, branch weight,
##                   branch order, instance phase, moisture)
##   End             next layer set (all, each layer alone, none)
##   Insert          distance culling and levels of detail on or off

@onready var _plants: PlantField = $Plants
@onready var _plant_label: Label = $HUD/PlantLabel


func _unhandled_input(event: InputEvent) -> void:
	super(event)
	if _plants == null:
		return
	if event.is_action_pressed("cycle_plant_view"):
		_plants.cycle_view()
	elif event.is_action_pressed("cycle_plant_layers"):
		_plants.cycle_layers()
	elif event.is_action_pressed("toggle_plant_culling"):
		_plants.toggle_culling()


func _update_hud() -> void:
	super()
	if _plants == null or _plant_label == null:
		return
	_plant_label.visible = _light_label.visible
	if not _plant_label.visible:
		return
	# Q: Why hide Lesson 24's WaterLabel while its view is off?
	# A: The three labels at the top left would reach the light label at
	#    the bottom. WaterLabel's numbers describe the terrain's flow, which
	#    the Lesson 24 and 25 scenes show; here it appears again with the
	#    water view (Space), as Lesson 24 hid Lesson 23's FlowLabel.
	if _surface_flow.view == SurfaceFlow.View.OFF:
		_water_label.visible = false
		_stream_label.position.y = _water_label.position.y
	# StreamLabel moves with WaterLabel's height (Lesson 25); the plant
	# lines go 8 pixels below it.
	_plant_label.position.y = _stream_label.position.y + _stream_label.size.y + 8.0
	var text := _plants.describe()
	# Q: Why only the key line while WaterLabel is shown?
	# A: With WaterLabel back (Space), StreamLabel sits lower, and the full
	#    plant lines would run over LightLabel in the project's 1280 × 720
	#    window. The keys stay readable; the counts return when Lesson 24's
	#    view is off again.
	if _water_label.visible:
		text = text.get_slice("\n", 0) + "  (counts: Lesson 24's view off, Space)"
	_plant_label.text = text
	# A Label grows with longer text but does not shrink with shorter text;
	# a height of 0 is raised to the height its text needs.
	_plant_label.size.y = 0.0
