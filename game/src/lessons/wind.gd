extends "res://src/lessons/plants_from_rules.gd"
## Root script of scenes/lessons/27_wind.tscn.
##
## Extends src/lessons/plants_from_rules.gd (Lesson 26), so every key of
## the Lesson 26 scene still works. The scene is the Lesson 26 scene with:
##   Wind             a WindDriver (src/wind/wind_driver.gd) with
##                    data/wind/valley_wind.tres: the one wind field, sent
##                    to every shader as global shader parameters; it takes
##                    Lesson 24's designed wind (SurfaceFlow) as its map
##   Plants           script SwayingPlantField (a PlantField subclass),
##                    material data/plants/plant_wind_material.tres, one
##                    StemResponse per layer (data/wind/*_sway.tres)
##   SpatialReporter  script FieldWindReporter (a SpatialAudioReporter
##                    subclass): /wind from the field at the listener
##   WindAudio        a WindAudioReporter: /env/wind to SuperCollider
##   HUD/WindLabel    below PlantLabel, shown with LightLabel (F7)
## This script adds:
##   Delete           next wind strength (calm, as designed, windy, gale)
##   Shift+Delete     next wind view of the plants (off, gust factor, bend
##                    angle, dynamic amplification)

@onready var _wind: WindDriver = $Wind
@onready var _wind_audio: WindAudioReporter = $WindAudio
@onready var _wind_label: Label = $HUD/WindLabel


func _unhandled_input(event: InputEvent) -> void:
	super(event)
	if _wind == null:
		return
	if event.is_action_pressed("cycle_wind_strength"):
		# Q: Why read Shift from the event instead of a second action?
		# A: Godot matches the action while Shift is held, so Shift+Delete
		#    needs no action of its own; the event says whether Shift was
		#    down. Lessons 23 and 24 do the same with Return and Space.
		var key := event as InputEventKey
		var sway := _plants as SwayingPlantField
		if key != null and key.shift_pressed:
			if sway != null:
				sway.cycle_wind_view()
		else:
			_wind.cycle_strength()


func _update_hud() -> void:
	super()
	if _wind == null or _wind_label == null or _plant_label == null:
		return
	_wind_label.visible = _plant_label.visible
	if not _wind_label.visible:
		return
	_wind_label.position.y = _plant_label.position.y + _plant_label.size.y + 8.0
	var sway := _plants as SwayingPlantField
	var lines := PackedStringArray()
	lines.append("wind (Lesson 27): [Delete] %s  [Shift+Delete] view: %s" % [_wind.describe(), SwayingPlantField.WIND_VIEW_NAMES[sway.wind_view] if sway != null else "-"])
	var here := _wind.sample(_player.global_position)
	var line := "  at the player: %.2f m/s toward %s, gust %+.2f" % [here.speed(), _compass(here.velocity), here.gust]
	# Q: Why are the audio values labelled "at the camera"?
	# A: The audio is computed at the listener, the camera, a few meters
	#    behind the player, where the field has other values. /wind
	#    strength is |w| / full_speed (12 m/s) there, not at the player.
	var spatial := get_node_or_null("SpatialReporter") as SpatialAudioReporter
	var field_reporter := spatial as FieldWindReporter
	var audio := PackedStringArray()
	if field_reporter != null:
		audio.append("|w| %.2f m/s" % field_reporter.field_velocity.length())
	if spatial != null:
		audio.append("/wind strength %.2f" % spatial.wind_strength)
	if _wind_audio != null and not _wind_audio.last_state.is_empty():
		var s := _wind_audio.last_state
		audio.append("/env/wind foliage %.2f, edge %.2f" % [s["foliage"], s["edge"]])
	if not audio.is_empty():
		line += "; at the camera (listener): " + ", ".join(audio)
	lines.append(line)
	if sway != null:
		lines.append("  " + sway.describe_wind())
	var text := "\n".join(lines)
	# As PlantLabel (Lesson 26): with Lesson 24's view on, the key line only.
	if _water_label.visible:
		text = lines[0]
	_wind_label.text = text
	_wind_label.size.y = 0.0


## A compass direction for a world (x, z) vector: north is −z, east +x
## (Lesson 19's axes).
static func _compass(v: Vector2) -> String:
	if v.length() < 1e-6:
		return "-"
	var azimuth := fposmod(rad_to_deg(atan2(v.x, -v.y)), 360.0)
	var names := ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
	return "%s (%.0f°)" % [names[int(round(azimuth / 45.0)) % 8], azimuth]
