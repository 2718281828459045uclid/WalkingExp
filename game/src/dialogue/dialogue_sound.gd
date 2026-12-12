class_name DialogueSound
extends Node
## The sound of the dialogue (Lesson 32): a line's recorded voice, or
## typewriter blips while its text is revealed. Both go through Lesson 29's
## voice path, so that the duck of 29_mix.scd lowers music, ambience and
## wind while the dialogue speaks.
##
## How the files relate (README section 3.8):
##   DialogueRunner.line_started ──▶ a line with `voice`: voice_line.play()
##                                   with that VoiceSample (VoiceLine routes
##                                   it: SuperCollider while /mix/ready
##                                   arrives, otherwise Godot's players)
##   DialogueBox.characters_revealed ──▶ a line without voice: one blip per
##                                   blip_every revealed characters (spaces
##                                   not counted), at most one per frame
##   blips, SuperCollider route   /dialogue/blip f (frequency, Hz) to sclang;
##                                audio/supercollider/32_dialogue.scd plays
##                                \dialogueBlip on the voice family's bus:
##                                voice strip, voice key, duck
##   blips, Godot route           an internal AudioStreamPlayer on the bus
##                                Voice (MixBusLayout) plays a blip made in
##                                code (make_blip()); Godot plays no music,
##                                so nothing ducks there
##
## The route follows voice_line.engine_now(): Shift+F11 (Lesson 29) cycles
## it for the voice and the blips together.
##
## Q: Why does VoiceLine keep its own sample here?
## A: play_voice() puts the line's VoiceSample into voice_line.sample, plays,
##    and puts the old one back, so F11 still plays Lesson 29's line. A
##    plain VoiceLine copies the stream into its players once (Lesson 30);
##    only SwappableVoiceLine (the Voice of the scenes from Lesson 30 on)
##    hands them a new stream. The sample conversation uses the same
##    VoiceSample as F11, data/audio/vo_murmur_01.tres.

const BLIP_ADDRESS := "/dialogue/blip"
## Semitones above blip_frequency: a major pentatonic scale. Each blip's
## step is the character's code modulo 5, so a line has a fixed melody.
const SCALE_STEPS: PackedFloat64Array = [0.0, 2.0, 4.0, 7.0, 9.0]
## Sample rate of the Godot blip (the headless dummy driver mixes at
## 44.1 kHz; a stream at another rate is resampled).
const BLIP_RATE := 44100

@export var runner: DialogueRunner
@export var box: DialogueBox
## Lesson 29's voice line (the scene's Voice).
@export var voice_line: VoiceLine
## One blip per this many revealed characters, spaces not counted.
@export_range(1, 8) var blip_every := 2
## Frequency of scale step 0, Hz.
@export var blip_frequency := 440.0
## Length of one blip, seconds.
@export var blip_seconds := 0.06
## Level of the Godot player, dB (the blip itself peaks at -6 dBFS): a
## copy of the voice fader, voice_gain_db of ir_manifest.json
## (test_32_dialogue_scene.gd checks it).
@export var blip_volume_db := -11.1

var sender: OscSender
var blips_supercollider := 0
var blips_godot := 0
var voices_played := 0
## "SuperCollider" or "Godot", the engine of the last sound; "" before.
var last_engine := ""
var _player: AudioStreamPlayer
var _since_blip := 0
var _line_has_voice := false
## The parsed text of the line being revealed, read once per line.
var _parsed := ""


func _ready() -> void:
	if sender == null:
		sender = get_node_or_null("/root/Osc") as OscSender
	_player = AudioStreamPlayer.new()
	_player.name = "BlipPlayer"
	_player.stream = make_blip(blip_frequency, blip_seconds, BLIP_RATE)
	_player.volume_db = blip_volume_db
	_player.max_polyphony = 2
	# The bus Voice exists when Lesson 29's layout is set (MixAndSpaceLesson
	# does it before its children's _ready()); otherwise Master.
	_player.bus = MixBusLayout.VOICE if AudioServer.get_bus_index(MixBusLayout.VOICE) >= 0 else &"Master"
	add_child(_player, false, Node.INTERNAL_MODE_FRONT)
	if runner != null:
		runner.line_started.connect(_on_line_started)
	if box != null:
		box.characters_revealed.connect(_on_characters_revealed)


## The pitch ratio of a character: 2^(step / 12), step from SCALE_STEPS.
static func blip_ratio(code: int) -> float:
	var step := SCALE_STEPS[absi(code) % SCALE_STEPS.size()]
	return pow(2.0, step / 12.0)


## A blip as 16-bit mono PCM: a sine with a quieter octave, 2 ms attack,
## exponential decay to -43 dB at the end (time constant seconds / 5),
## peak 0.5 (-6 dBFS).
static func make_blip(frequency: float, seconds: float, rate: int) -> AudioStreamWAV:
	var frames := maxi(1, int(seconds * rate))
	var samples := PackedFloat64Array()
	samples.resize(frames)
	var tau := seconds / 5.0
	var peak := 0.0
	for n in frames:
		var t := float(n) / rate
		var envelope := (1.0 - exp(-t / 0.002)) * exp(-t / tau)
		samples[n] = envelope * (sin(TAU * frequency * t) + 0.25 * sin(2.0 * TAU * frequency * t))
		peak = maxf(peak, absf(samples[n]))
	var data := PackedByteArray()
	data.resize(frames * 2)
	var scale := 0.5 / peak if peak > 0.0 else 0.0
	for n in frames:
		data.encode_s16(n * 2, int(round(clampf(samples[n] * scale, -1.0, 1.0) * 32767.0)))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.stereo = false
	stream.data = data
	return stream


## Plays `sample` through voice_line. Returns the engine, or -1 without a
## voice line.
func play_voice(sample: VoiceSample) -> int:
	if voice_line == null or sample == null:
		return -1
	var kept := voice_line.sample
	voice_line.sample = sample
	var engine := voice_line.play()
	voice_line.sample = kept
	voices_played += 1
	last_engine = VoiceLine.ROUTE_NAMES[engine]
	return engine


## One blip for the character with this code. Returns the engine.
func blip(code: int) -> int:
	var ratio := blip_ratio(code)
	var engine := voice_line.engine_now() if voice_line != null else VoiceLine.Route.GODOT
	if engine == VoiceLine.Route.SUPERCOLLIDER and sender != null:
		sender.send(BLIP_ADDRESS, [blip_frequency * ratio])
		blips_supercollider += 1
	else:
		engine = VoiceLine.Route.GODOT
		# Q: Why pitch_scale and not one stream per step?
		# A: pitch_scale resamples the one blip: frequency times the ratio,
		#    length divided by it. Five steps span a ratio of 1.68; the
		#    shortest blip is 36 ms. Lesson 32 tweak T6 compares.
		_player.pitch_scale = ratio
		_player.play()
		blips_godot += 1
	last_engine = VoiceLine.ROUTE_NAMES[engine]
	return engine


func describe() -> String:
	return "blips: %d SuperCollider, %d Godot; voices %d%s" % [
		blips_supercollider, blips_godot, voices_played,
		", last by %s" % last_engine if last_engine != "" else ""]


func _on_line_started(_id: StringName, line: DialogueLine) -> void:
	_since_blip = 0
	_line_has_voice = line.voice != null
	if line.voice != null:
		play_voice(line.voice)


func _on_characters_revealed(from: int, to: int, skipped: bool) -> void:
	# Q: Why no blips for a skipped reveal?
	# A: Skipping reveals the rest of the line in one frame; a blip for it
	#    would mark a reveal the player did not wait for.
	if skipped or _line_has_voice or box == null:
		return
	# Q: Why read the parsed text only when `from` is 0?
	# A: get_parsed_text() builds a new String at each call, and this
	#    handler runs about once per frame during a reveal. The box copies a
	#    line's text when the line opens, so the text does not change during
	#    the reveal, and every reveal starts at 0.
	if from == 0:
		_parsed = box.parsed_text()
	var due_code := -1
	for i in range(from, mini(to, _parsed.length())):
		var code := _parsed.unicode_at(i)
		# Spaces, tabs and line breaks (codes up to 32) are not counted.
		if code <= 32:
			continue
		_since_blip += 1
		if _since_blip >= blip_every:
			_since_blip = 0
			due_code = code
	# Q: Why at most one blip per call?
	# A: A slow frame reveals several characters at once. Blips started in
	#    the same frame begin together and sound as one louder blip.
	if due_code >= 0:
		blip(due_code)
