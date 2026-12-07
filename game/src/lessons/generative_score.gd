extends "res://src/lessons/wind.gd"
## Root script of scenes/lessons/28_generative_score.tscn.
##
## Extends src/lessons/wind.gd (Lesson 27), so every key of the
## Lesson 27 scene still works. The scene is the Lesson 27 scene with:
##   Score            a ScoreMapper (src/music/score_mapper.gd) with
##                    data/music/score_mapping.tres: traversal state ->
##                    /music/controls and /music/traversal to SuperCollider
##   MusicIn          an OscReceiver (src/audio/osc_receiver.gd) bound to
##                    UDP port 9000: the return channel
##   Beat             a BeatFollower (src/music/beat_follower.gd): reads
##                    /music/beat and /music/bar from MusicIn, schedules a
##                    pulse at each beat's time, measures latency and jitter
##   HUD/ScoreLabel   below WindLabel, shown with LightLabel (F7)
##   HUD/BeatPulse    a BeatPulse disc beside ScoreLabel's first line
## The music itself comes from audio/supercollider/28_score.scd (blocks
## 1-4, server booted). This script adds no key.

@onready var _score: ScoreMapper = $Score
@onready var _beat: BeatFollower = $Beat
@onready var _music_in: OscReceiver = $MusicIn
@onready var _score_label: Label = $HUD/ScoreLabel
@onready var _beat_pulse: BeatPulse = $HUD/BeatPulse


func _update_hud() -> void:
	super()
	if _score == null or _score_label == null:
		return
	_score_label.visible = _light_label.visible
	if _beat_pulse != null:
		_beat_pulse.visible = _score_label.visible
	if not _score_label.visible:
		return
	# Q: Why cut the stream and plant labels to their key lines?
	# A: The left column is full at 1280 × 720 (Lesson 27 placed WindLabel
	#    just above LightLabel). The score's lines need the room, and the
	#    stream's and plants' numbers belong to Lessons 25 and 26, whose
	#    scenes show them in full; their keys still work and stay listed.
	#    Lesson 24 hid Lesson 23's FlowLabel for the same reason.
	for label: Label in [_stream_label, _plant_label]:
		if label.visible:
			label.text = label.text.get_slice("\n", 0)
			label.size.y = 0.0
	_plant_label.position.y = _stream_label.position.y + _stream_label.size.y + 8.0
	_wind_label.position.y = _plant_label.position.y + _plant_label.size.y + 8.0
	_score_label.position.y = _wind_label.position.y + _wind_label.size.y + 8.0
	var lines := _score.describe()
	var port := "port %d" % _music_in.port if _music_in.bound else "not listening: %s" % _music_in.last_error
	lines.append("  from SuperCollider (%s): %s" % [port, _beat.describe()])
	var text := "\n".join(lines)
	# As WindLabel (Lesson 27): with Lesson 24's view on, the first line only.
	if _water_label.visible:
		text = lines[0]
	_score_label.text = text
	_score_label.size.y = 0.0
	if _beat_pulse != null:
		_beat_pulse.position = Vector2(_score_label.position.x + _score_label.size.x + 8.0, _score_label.position.y)
