extends "res://src/lessons/flow_on_surfaces.gd"
## Root script of scenes/lessons/25_flowing_water.tscn.
##
## Extends src/lessons/flow_on_surfaces.gd (Lesson 24), so every key of
## the Lesson 24 scene still works. The scene is the Lesson 24 scene with:
##   Terrain.field   data/terrain/valley_height_field.tres (a
##                   ValleyHeightField): Lesson 01's terrain with a
##                   meandering valley north of the mound
##   SurfaceFlow     a first spring at the valley's head, (62, −43); its
##                   water path (water_paths[0]) runs the valley's length
##   StreamStones    an SdfMesher (CurvatureMesher, Lesson 09) with three
##                   small tors standing in the stream
##   Stream          a StreamSurface (src/water/stream_surface.gd): the
##                   water surface, its channel map and its foam
##   Emitters/Water  a SoundEmitter of kind \stream (Lesson 06), moved to
##                   the nearest water by WaterAudio
##   WaterAudio      a WaterAudioReporter: /env/water to SuperCollider
##   HUD/StreamLabel below WaterLabel, shown with LightLabel (F7)
##   Player          on the stream's south bank, the camera turned west,
##                   upstream of the stones, toward the low sun
## This script adds:
##   PageUp          next view of the water (lit, flow, phases, stretch,
##                   foam, depth)
##   PageDown        next technique (two phases, one phase, still, sheet
##                   flow)

## Where the camera looks at the start, world (x, z).
@export var look_at_xz := Vector2(10.0, -38.5)

@onready var _stream: StreamSurface = $Stream
@onready var _water_audio: WaterAudioReporter = $WaterAudio
@onready var _stream_label: Label = $HUD/StreamLabel


func _ready() -> void:
	super()
	if _stream == null:
		return
	# Q: Why turn the camera again after Lesson 24's _ready() turned it?
	# A: Lesson 24 turns it south from the mound. Here the player stands on
	#    the stream's bank; the rotation is relative to the pivot's current
	#    angle, so the earlier turn does not matter.
	var d := Vector3(look_at_xz.x, 0.0, look_at_xz.y) - _player.global_position
	var pivot := _player.get_node("CameraPivot") as Node3D
	_player._rotate_camera(atan2(-d.x, -d.z) - pivot.rotation.y, 0.0)


func _unhandled_input(event: InputEvent) -> void:
	super(event)
	if _stream == null:
		return
	if event.is_action_pressed("cycle_water_view"):
		_stream.cycle_view()
	elif event.is_action_pressed("cycle_water_technique"):
		_stream.cycle_technique()


func _update_hud() -> void:
	super()
	if _stream == null or _stream_label == null:
		return
	_stream_label.visible = _light_label.visible
	if not _stream_label.visible:
		return
	# Q: Why place the label from WaterLabel's height every frame?
	# A: WaterLabel grows with its text (more lines once Lesson 24's
	#    computation ends); the stream's lines go below it, 8 pixels lower.
	_stream_label.position.y = _water_label.position.y + _water_label.size.y + 8.0
	var text := _stream.describe()
	if _water_audio != null and not _water_audio.last_state.is_empty():
		var s := _water_audio.last_state
		text += "\n  audio: /env/water speed %.2f m/s, flow %.2f, foam %.2f, distance %.1f m (%d sent)" % [s["speed"], s["flow"], s["foam"], s["distance"], _water_audio.sends]
	_stream_label.text = text
