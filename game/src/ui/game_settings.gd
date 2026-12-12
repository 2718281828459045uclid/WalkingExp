class_name GameSettings
extends Node
## The game's settings: which exist, where their defaults come from, and
## what each one changes (Lesson 33, README sections 3.3 and 3.4).
##
## How the files relate:
##   SettingsStore (settings_store.gd)   the list, the values, the file
##   GameSettings (this file)            defines the list, applies each
##                                       value to the scene's objects
##   minimal_ui.gd (the lesson root)     copies the Lesson 14 responses
##                                       and calls start() with the copies
##   SettingsMenu (settings_menu.gd)     shows the list and calls
##                                       set_value(), reset(), save()
##
## What each section changes:
##   [stick]     inner_deadzone, outer_deadzone, exponent of the player's
##               StickResponse (Lesson 02) and of the AxialStickResponse
##               of Lesson 14's key 8: one setting for both shapes
##   [trigger]   inner_deadzone, outer_deadzone of the StanceController's
##               TriggerResponse (Lesson 14); start_slope rewrites its
##               two-point Curve (TriggerCurve)
##   [look]      sensitivity, invert_x, invert_y of the SettingsPlayer
##   [audio]     master_db, voice_db, reverb_db: offsets on the Godot buses
##               of Lesson 29 (Master; Voice; every Reverb_ bus gets
##               voice_db + reverb_db, since it carries the voice's wet
##               copies); master_db, voice_db, music_db also go to
##               SuperCollider as /mix/level name dB
##               (audio/supercollider/33_menu.scd). The lowest value mutes.
##   [dialogue]  characters_per_second of the DialogueBox (Lesson 32)
##
## Defaults: the values the scene's objects hold when start() runs, so
## the .tres files of Lessons 02, 14 and 32 stay the one place where the
## tuned values live. Look and audio defaults are neutral (sensitivity 1,
## no inversion, 0 dB offsets).

## Emitted after a value reached its target objects.
signal applied(section: StringName, key: StringName, value: Variant)

const LEVEL_ADDRESS := "/mix/level"
const READY_ADDRESS := "/mix/ready"
## Audio slider range, dB. The lowest value mutes.
const AUDIO_MIN_DB := -40.0
const AUDIO_MAX_DB := 6.0
## The level sent to SuperCollider for a muted slider.
const MUTE_DB := -120.0
## The audio settings sent to SuperCollider and the name each one goes by.
const SUPERCOLLIDER_LEVELS := {&"master_db": &"master", &"voice_db": &"voice", &"music_db": &"music"}

## Where the values are saved. Tests use a name of their own.
@export var settings_path := "user://settings.cfg"
## Read the file in start(). Off: start from the defaults.
@export var load_on_start := true
@export var player: Player
@export var stance: StanceController
@export var box: DialogueBox
## Lesson 28's receiver (MusicIn). Each /mix/ready from SuperCollider
## sends the levels again, so a mix started after the game gets them.
@export var receiver: OscReceiver

var store := SettingsStore.new()
var stick_responses: Array[StickResponse] = []
var trigger_response: TriggerResponse
var sender: OscSender
## Bus name -> volume in dB before any offset (Lesson 29's layout).
var bus_base_db := {}
var started := false
var level_messages := 0
var saves := 0


func _ready() -> void:
	if sender == null:
		sender = get_node_or_null("/root/Osc") as OscSender


func _exit_tree() -> void:
	if receiver != null:
		receiver.unregister(READY_ADDRESS, _on_mix_ready)


## Defines the settings from the objects' current values, reads the file
## (load_on_start), and applies every value. `responses`: the stick
## responses to edit together (radial and axial); `trigger`: the
## trigger response.
func start(responses: Array[StickResponse], trigger: TriggerResponse) -> void:
	stick_responses = responses
	trigger_response = trigger
	_capture_buses()
	_define()
	store.changed.connect(_on_changed)
	if load_on_start:
		store.load(settings_path)
	apply_all()
	if receiver != null:
		receiver.register(READY_ADDRESS, _on_mix_ready)
	started = true


func value(section: StringName, key: StringName) -> Variant:
	return store.value(section, key)


func set_value(section: StringName, key: StringName, new_value: Variant) -> bool:
	return store.set_value(section, key, new_value)


## Every setting back to its default, applied at once (not saved).
func reset() -> void:
	store.reset()


func save() -> Error:
	saves += 1
	return store.save(settings_path)


func load_file() -> Error:
	return store.load(settings_path)


## Writes every value to its target objects.
func apply_all() -> void:
	for spec in store.specs():
		_apply(spec.section, spec.key, store.value(spec.section, spec.key))


## The first stick response (the radial one), for the plot.
func stick_response() -> StickResponse:
	return stick_responses[0] if not stick_responses.is_empty() else null


## Sends /mix/level for every SuperCollider level.
func send_levels() -> void:
	for key in SUPERCOLLIDER_LEVELS:
		_send_level(key, float(store.value(&"audio", key)))


## dB for an audio slider value: the lowest value means muted.
static func level_db(slider_db: float) -> float:
	return MUTE_DB if slider_db <= AUDIO_MIN_DB else slider_db


## One line for the HUD: where the values came from.
func describe() -> String:
	match store.status:
		SettingsStore.Status.LOADED:
			if store.rejected.is_empty():
				return "settings: loaded from file"
			return "settings: loaded, %d value(s) refused" % store.rejected.size()
		SettingsStore.Status.CORRUPT:
			return "settings: defaults (%s)" % error_string(store.last_error)
		SettingsStore.Status.MISSING:
			return "settings: defaults (no file yet)"
	return "settings: defaults"


func _define() -> void:
	var radial := stick_response()
	var stick_inner := radial.inner_deadzone if radial != null else 0.15
	var stick_outer := radial.outer_deadzone if radial != null else 1.0
	var stick_exponent := radial.exponent if radial != null else 1.0
	# Q: Why the ranges of the @export_range lines in stick_response.gd?
	# A: They are the ranges the Inspector already allows. The two
	#    deadzone ranges meet at 0.5, so inner never exceeds outer.
	store.define(&"stick", &"inner_deadzone", "Inner deadzone", stick_inner, 0.0, 0.5, 0.01)
	store.define(&"stick", &"outer_deadzone", "Outer deadzone", stick_outer, 0.5, 1.0, 0.01)
	store.define(&"stick", &"exponent", "Exponent", stick_exponent, 0.25, 4.0, 0.05)

	var trigger_inner := trigger_response.inner_deadzone if trigger_response != null else 0.05
	var trigger_outer := trigger_response.outer_deadzone if trigger_response != null else 0.95
	var slope := TriggerCurve.start_slope(trigger_response.curve) if trigger_response != null else 1.0
	if is_nan(slope):
		slope = 1.0
	store.define(&"trigger", &"inner_deadzone", "Inner deadzone", trigger_inner, 0.0, 0.5, 0.01)
	store.define(&"trigger", &"outer_deadzone", "Outer deadzone", trigger_outer, 0.5, 1.0, 0.01)
	store.define(&"trigger", &"start_slope", "Start slope", slope, TriggerCurve.MIN_SLOPE, TriggerCurve.MAX_SLOPE, 0.05)

	store.define(&"look", &"sensitivity", "Sensitivity", 1.0, 0.25, 3.0, 0.05, "%.2f x")
	store.define_bool(&"look", &"invert_x", "Invert horizontal", false)
	store.define_bool(&"look", &"invert_y", "Invert vertical", false)

	store.define(&"audio", &"master_db", "Master", 0.0, AUDIO_MIN_DB, AUDIO_MAX_DB, 1.0, "%+.0f dB")
	store.define(&"audio", &"voice_db", "Voice", 0.0, AUDIO_MIN_DB, AUDIO_MAX_DB, 1.0, "%+.0f dB")
	store.define(&"audio", &"reverb_db", "Reverb (Godot)", 0.0, AUDIO_MIN_DB, AUDIO_MAX_DB, 1.0, "%+.0f dB")
	store.define(&"audio", &"music_db", "Music (SuperCollider)", 0.0, AUDIO_MIN_DB, AUDIO_MAX_DB, 1.0, "%+.0f dB")

	var rate := box.characters_per_second if box != null else 30.0
	store.define(&"dialogue", &"characters_per_second", "Text speed", rate, 5.0, 120.0, 1.0, "%.0f /s")


func _capture_buses() -> void:
	bus_base_db.clear()
	for index in AudioServer.bus_count:
		bus_base_db[AudioServer.get_bus_name(index)] = AudioServer.get_bus_volume_db(index)


func _on_changed(section: StringName, key: StringName, new_value: Variant) -> void:
	_apply(section, key, new_value)


func _apply(section: StringName, key: StringName, new_value: Variant) -> void:
	match section:
		&"stick":
			# The property names are the keys: inner_deadzone, outer_deadzone,
			# exponent.
			for response in stick_responses:
				response.set(key, new_value)
		&"trigger":
			if trigger_response == null:
				return
			if key == &"start_slope":
				# Q: What if the response has no curve?
				# A: Then it maps t to t, which is start slope 1. A new
				#    two-point curve takes the slider's value from here on.
				if trigger_response.curve == null:
					trigger_response.curve = Curve.new()
				TriggerCurve.set_start_slope(trigger_response.curve, new_value)
			else:
				trigger_response.set(key, new_value)
		&"look":
			var property: StringName = {&"sensitivity": &"look_sensitivity", &"invert_x": &"invert_look_x", &"invert_y": &"invert_look_y"}[key]
			if player != null and property in player:
				player.set(property, new_value)
		&"audio":
			_apply_audio(key, float(new_value))
		&"dialogue":
			if box != null:
				box.characters_per_second = new_value
	applied.emit(section, key, new_value)


## Godot side: volume = base + offset, muted at the lowest value; the
## Reverb_ buses take voice_db + reverb_db. SuperCollider side:
## /mix/level for master, voice, music.
func _apply_audio(key: StringName, offset_db: float) -> void:
	match key:
		&"master_db":
			_set_bus("Master", offset_db, offset_db <= AUDIO_MIN_DB)
		&"voice_db", &"reverb_db":
			# Q: Why does the Voice slider change the Reverb_ buses too?
			# A: The Reverb_ buses carry only VoiceLine's wet copies of the
			#    voice (Lesson 29), and they send to Master, not through the
			#    Voice bus. In SuperCollider the voice fader comes before the
			#    reverb send (\mixStrip), so /mix/level voice lowers dry and
			#    wet together. Adding voice_db to every Reverb_ bus does the
			#    same in Godot; reverb_db is a second offset on top, and
			#    either slider at the lowest value mutes the reverbs.
			var voice := float(store.value(&"audio", &"voice_db"))
			var reverb := float(store.value(&"audio", &"reverb_db"))
			_set_bus(String(MixBusLayout.VOICE), voice, voice <= AUDIO_MIN_DB)
			for bus_name: String in bus_base_db:
				if bus_name.begins_with(ReverbZone.BUS_PREFIX):
					_set_bus(bus_name, voice + reverb, voice <= AUDIO_MIN_DB or reverb <= AUDIO_MIN_DB)
	if SUPERCOLLIDER_LEVELS.has(key):
		_send_level(key, offset_db)


## Sets a Godot bus to its base volume plus offset_db, and its mute flag.
func _set_bus(bus_name: String, offset_db: float, muted: bool) -> void:
	var index := AudioServer.get_bus_index(bus_name)
	if index < 0:
		return
	AudioServer.set_bus_volume_db(index, float(bus_base_db.get(bus_name, 0.0)) + offset_db)
	AudioServer.set_bus_mute(index, muted)


func _send_level(key: StringName, offset_db: float) -> void:
	if sender == null:
		return
	sender.send(LEVEL_ADDRESS, [String(SUPERCOLLIDER_LEVELS[key]), level_db(offset_db)])
	level_messages += 1


func _on_mix_ready(_message: OscDecoder.Message) -> void:
	send_levels()
