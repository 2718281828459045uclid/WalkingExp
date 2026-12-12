extends "res://src/lessons/generative_score.gd"
## Root script of scenes/lessons/29_mix_and_space.tscn.
##
## Extends src/lessons/generative_score.gd (Lesson 28), so every key of
## the Lesson 28 scene still works. The scene is the Lesson 28 scene with:
##   bus_layout       data/audio/mix_bus_layout.tres (MixBusLayout, written
##                    by tools/mix_godot.sh fit): Master with a limiter,
##                    Voice, one reverb bus per zone; set on the
##                    AudioServer when the scene starts
##   CrawlGap/ReverbZone, HollowFog/ReverbZone, ClimbFace/ReverbZone,
##   Zones/OpenField  four ReverbZone areas (src/mix/reverb_zone.gd) on
##                    physics layer 20
##   ZoneAudio        a ZoneReporter (src/audio/zone_reporter.gd): the
##                    zones' shares at the player as /env/zone, 10 per second
##   Voice            a VoiceLine (src/mix/voice_line.gd) with the sample
##                    data/audio/vo_murmur_01.tres (a VoiceSample that
##                    points at assets/audio/samples/vo_murmur_01.wav)
##   HUD/MixLabel     below ScoreLabel, shown with LightLabel (F7)
## The mix itself is audio/supercollider/29_mix.scd (blocks 1-4, server
## booted, after the source files' blocks). This script adds:
##   F11 or keypad Enter         play the voice line
##   Shift+F11 or Shift+keypad Enter   next voice route (auto,
##                               SuperCollider, Godot)

## The Godot bus layout of this lesson. Earlier scenes keep the default
## layout (one Master bus).
@export var bus_layout: AudioBusLayout

@onready var _zone_audio: ZoneReporter = $ZoneAudio
@onready var _voice: VoiceLine = $Voice
@onready var _mix_label: Label = $HUD/MixLabel


func _ready() -> void:
	# Q: Why set the layout before super()?
	# A: Nodes that look up a bus by name (VoiceLine's player, the zones'
	#    reverb buses) find it from the first frame on.
	if bus_layout != null:
		AudioServer.set_bus_layout(bus_layout)
	super()


func _unhandled_input(event: InputEvent) -> void:
	super(event)
	if _voice == null:
		return
	if event.is_action_pressed("play_voice_line"):
		# Shift read from the event, as Shift+Delete in Lesson 27.
		var key := event as InputEventKey
		if key != null and key.shift_pressed:
			_voice.cycle_route()
		else:
			_voice.play()


func _update_hud() -> void:
	super()
	if _mix_label == null or _zone_audio == null:
		return
	_mix_label.visible = _light_label.visible
	if not _mix_label.visible:
		return
	# Q: Why cut WaterLabel while Lesson 24's view is on?
	# A: With its ten lines, the left column (WaterLabel, StreamLabel,
	#    PlantLabel, WindLabel, ScoreLabel, MixLabel) would reach LightLabel
	#    at the bottom of the 1280 × 720 window: MixLabel's box would
	#    overlap LightLabel's by 13 px, and Lesson 30's AssetLabel would lie
	#    on LightLabel's second line. WaterLabel's numbers belong to the
	#    Lesson 24 scene, which shows them in full, as Lesson 28 cut
	#    StreamLabel and PlantLabel to their key lines. The key line stays,
	#    and so does the "last:" line, which describes the newest water path
	#    (a spring's until Shift+Space adds one). The labels below move up
	#    with it.
	if _water_label.visible:
		var kept := PackedStringArray()
		for line in _water_label.text.split("\n"):
			if kept.is_empty() or line.begins_with("  last: "):
				kept.append(line)
		_water_label.text = "\n".join(kept)
		_water_label.size.y = 0.0
		_stream_label.position.y = _water_label.position.y + _water_label.size.y + 8.0
		_plant_label.position.y = _stream_label.position.y + _stream_label.size.y + 8.0
		_wind_label.position.y = _plant_label.position.y + _plant_label.size.y + 8.0
		_score_label.position.y = _wind_label.position.y + _wind_label.size.y + 8.0
		if _beat_pulse != null:
			_beat_pulse.position = Vector2(_score_label.position.x + _score_label.size.x + 8.0, _score_label.position.y)
	# Below ScoreLabel, as each lesson's label sits below the last one. With
	# WaterLabel cut, the column ends above LightLabel in 1280 × 720 (Lesson
	# 29 README, section 3).
	_mix_label.position.y = _score_label.position.y + _score_label.size.y + 8.0
	var lines := PackedStringArray()
	lines.append("mix (Lesson 29): zones at the player: %s" % _zone_audio.describe())
	var zone := _zone_audio.dominant()
	if zone != null:
		var reverb := MixBusLayout.reverb_on(ReverbZone.bus_name_for(zone.zone_name))
		var godot := "Godot reverb: room %.2f, damping %.2f" % [reverb.room_size, reverb.damping] if reverb != null else "no Godot reverb bus"
		lines.append("  /env/zone bundles sent %d; %s" % [_zone_audio.sends, godot])
	if _voice != null:
		lines.append("  " + _voice.describe())
	var text := "\n".join(lines)
	# As ScoreLabel (Lesson 28): with Lesson 24's view on, the first line only.
	if _water_label.visible:
		text = lines[0]
	_mix_label.text = text
	_mix_label.size.y = 0.0
