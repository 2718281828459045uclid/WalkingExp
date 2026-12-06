extends SceneTree
## Fits and checks Godot's side of the Lesson 29 mix. Called by
## tools/mix_godot.sh. Godot mixes audio in headless runs too (the Dummy
## driver, 44.1 kHz, in real time); AudioEffectCapture on a bus hands the
## mixed frames to this script, and AudioMeasure measures them as it
## measures SuperCollider's renders.
##
##   fit <dir>      per zone of game/assets/audio/ir/ir_manifest.json:
##                  1. the AudioEffectReverb room size (bisection, damping
##                     0.5, or 1.0 when the target lies below what 0.5
##                     reaches) whose RT60 (T20) matches the zone's
##                  2. the reverb's impulse energy E and the first bus
##                     volume -10 log10 E + wet_db (MixBusLayout.volume_for)
##                  3. the voice line through VoiceLine's wet player into
##                     that bus, in LUFS, against SuperCollider's return of
##                     the same line in <dir>/voice.wav (tools/mix_nrt.sh);
##                     the difference corrects the bus volume
##                  Builds the buses with MixBusLayout and saves the layout
##                  to game/data/audio/mix_bus_layout.tres
##   check <dir>    loads that layout and measures it: each reverb bus's
##                  RT60 and impulse energy; the voice line through
##                  VoiceLine's players, dry and per zone wet, in LUFS
##                  against voice.wav. FAIL beyond 5 % (RT60) or 1 LU
##
## Exit code: the number of failed checks.

const LAYOUT_PATH := "res://data/audio/mix_bus_layout.tres"
const IR_DIR := "res://assets/audio/ir/"
## The voice line as the Lesson 29 scene assigns it (a VoiceSample).
const SAMPLE_PATH := "res://data/audio/vo_murmur_01.tres"
const TOLERANCE := 0.05

var _failures := 0
var _capture: AudioEffectCapture
var _left := PackedFloat32Array()
var _right := PackedFloat32Array()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var mode := args[0] if args.size() > 0 else "fit"
	match mode:
		"fit":
			await _fit(args[1] if args.size() > 1 else "")
		"check":
			await _check_layout(args[1] if args.size() > 1 else "")
		_:
			_check(false, "unknown mode %s" % mode)
	print("RESULT %s: %d failed" % [mode, _failures])
	quit(_failures)


func _check(ok: bool, text: String) -> void:
	if not ok:
		_failures += 1
		print("FAIL " + text)


static func _manifest() -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(IR_DIR + "ir_manifest.json"))
	return parsed if parsed is Dictionary else {}


## A one-sample impulse of full scale at the mix rate.
static func _impulse() -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = int(AudioServer.get_mix_rate())
	var data := PackedByteArray()
	data.resize(512)
	data.encode_s16(0, 32767)
	wav.data = data
	return wav


## Plays `players` together and captures `seconds` of the capture bus.
func _record(players: Array, seconds: float) -> void:
	for i in 3:
		await process_frame
	_capture.clear_buffer()
	_left = PackedFloat32Array()
	_right = PackedFloat32Array()
	for p: AudioStreamPlayer in players:
		p.play()
	var start := Time.get_ticks_msec()
	while Time.get_ticks_msec() - start < int(seconds * 1000.0):
		await process_frame
		_drain()
	_drain()
	for p: AudioStreamPlayer in players:
		p.stop()


func _drain() -> void:
	var n := _capture.get_frames_available()
	if n <= 0:
		return
	for frame in _capture.get_buffer(n):
		_left.append(frame.x)
		_right.append(frame.y)


func _both() -> Array[PackedFloat32Array]:
	var out: Array[PackedFloat32Array] = [_left, _right]
	return out


## Adds a capture effect at the end of bus `index`.
func _attach_capture(index: int) -> void:
	_capture = AudioEffectCapture.new()
	_capture.buffer_length = 10.0
	AudioServer.add_bus_effect(index, _capture)


func _player(stream: AudioStream, bus: StringName) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.bus = bus
	root.add_child(p)
	return p


# --- fit -------------------------------------------------------------------

func _fit(dir: String) -> void:
	var table := _manifest()
	_check(not table.is_empty(), "no manifest")
	var reference := _sc_voice(dir, table)
	if reference.is_empty():
		return
	AudioServer.add_bus()
	var probe := AudioServer.bus_count - 1
	AudioServer.set_bus_name(probe, &"Probe")
	var reverb := AudioEffectReverb.new()
	AudioServer.add_bus_effect(probe, reverb)
	_attach_capture(probe)
	var impulse := _player(_impulse(), &"Probe")
	var fits: Array = []
	for zone: Dictionary in table.get("zones", []):
		var target := float(zone["rt60"])
		var fit := {"name": zone["name"], "predelay_ms": 1000.0 * float(zone["predelay"]), "damping": 0.5, "room_size": 0.0}
		# Q: What if the target lies below what damping 0.5 can reach?
		# A: Room size 0 is the shortest decay; more damping shortens it
		#    further (measured at room size 0: 0.701 s at damping 0.5,
		#    0.635 s at 1.0, README 3.4).
		var low_rt: float = (await _measure(reverb, impulse, fit, target))["rt60"]
		if low_rt > target:
			fit["damping"] = 1.0
		var low := 0.0
		var high := 1.0
		# Q: Why bisection?
		# A: RT60 grows with room size (README 3.4, measured table), so
		#    the sign of measured - target says which half holds the match.
		#    Eight halvings leave an interval of 1/256 in room size.
		for step in 8:
			fit["room_size"] = 0.5 * (low + high)
			var rt: float = (await _measure(reverb, impulse, fit, target))["rt60"]
			if rt > target:
				high = fit["room_size"]
			else:
				low = fit["room_size"]
		fit["room_size"] = snappedf(0.5 * (low + high), 0.001)
		var result := await _measure(reverb, impulse, fit, target)
		fit["volume_db"] = snappedf(MixBusLayout.volume_for(result["energy"], float(zone["wet_db"])), 0.01)
		var error := (float(result["rt60"]) - target) / target
		print("FIT %-13s target %.2f s (room 0, damping 0.5: %.3f s): room %.3f damping %.1f predelay %.0f ms -> RT60 %.3f s (%+.1f %%), impulse energy %.3f, bus volume %+.2f dB (wet %.0f dB)" % [
			zone["name"], target, low_rt, fit["room_size"], fit["damping"], fit["predelay_ms"], result["rt60"], 100.0 * error,
			result["energy"], fit["volume_db"], zone["wet_db"]])
		_check(absf(error) <= TOLERANCE, "%s Godot RT60 off by more than 5 %%" % zone["name"])
		fits.append(fit)
	impulse.queue_free()
	MixBusLayout.build(fits)
	# Stage 3: equal impulse energy is not equal loudness (README 3.9).
	# The voice's wet loudness against SuperCollider's corrects each bus.
	_attach_capture(0)
	var voice := await _setup_voice(table)
	AudioServer.set_bus_mute(AudioServer.get_bus_index(MixBusLayout.VOICE), true)
	for k in fits.size():
		var zone: Dictionary = table["zones"][k]
		var godot := await _voice_wet(voice, int(zone["id"]), float(zone["rt60"]))
		var sc: float = reference["wet"][k]
		var bus := AudioServer.get_bus_index(ReverbZone.bus_name_for(StringName(zone["name"])))
		var corrected := snappedf(float(fits[k]["volume_db"]) + sc - godot, 0.01)
		print("FIT %-13s voice wet: Godot %.1f LUFS at %+.2f dB, SuperCollider %.1f LUFS -> bus volume %+.2f dB (%+.2f dB)" % [
			zone["name"], godot, fits[k]["volume_db"], sc, corrected, corrected - float(fits[k]["volume_db"])])
		AudioServer.set_bus_volume_db(bus, corrected)
	AudioServer.set_bus_mute(AudioServer.get_bus_index(MixBusLayout.VOICE), false)
	# The capture effect is a tool of this script, not part of the layout.
	AudioServer.remove_bus_effect(0, AudioServer.get_bus_effect_count(0) - 1)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(LAYOUT_PATH.get_base_dir()))
	var saved := ResourceSaver.save(AudioServer.generate_bus_layout(), LAYOUT_PATH)
	_check(saved == OK, "could not save %s (error %d)" % [LAYOUT_PATH, saved])
	print("LAYOUT %d buses -> %s" % [AudioServer.bus_count, LAYOUT_PATH])


## The RT60 (T20) and the energy per channel of the reverb's response to
## a unit impulse, with the settings of `fit`.
func _measure(reverb: AudioEffectReverb, impulse: AudioStreamPlayer, fit: Dictionary, target: float) -> Dictionary:
	var settings := MixBusLayout.reverb_for(fit)
	for property in ["dry", "wet", "room_size", "damping", "predelay_msec", "predelay_feedback", "spread", "hipass"]:
		reverb.set(property, settings.get(property))
	# Let the previous tail die out before the next impulse.
	await _record([], 0.5)
	await _record([impulse], 0.3 + 1.6 * target)
	var both := _both()
	var curve := AudioMeasure.energy_decay_db(both)
	var t20: Dictionary = AudioMeasure.decay_fit(curve, AudioServer.get_mix_rate(), -5.0, -25.0)
	# The impulse is 32767 / 32768, not 1.
	var unit := pow(32767.0 / 32768.0, 2.0)
	var energy := 0.5 * (AudioMeasure.energy(_left) + AudioMeasure.energy(_right)) / unit
	return {"rt60": t20["rt60"], "energy": energy}


# --- check -----------------------------------------------------------------

func _check_layout(dir: String) -> void:
	var layout := load(LAYOUT_PATH) as AudioBusLayout
	_check(layout != null, "no layout at %s" % LAYOUT_PATH)
	if layout == null:
		return
	var table := _manifest()
	var reference := _sc_voice(dir, table)
	if reference.is_empty():
		return
	AudioServer.set_bus_layout(layout)
	_attach_capture(0)
	var rate := AudioServer.get_mix_rate()
	# 1. Each reverb bus alone: RT60 and impulse energy after the bus volume.
	var impulse_stream := _impulse()
	for zone: Dictionary in table.get("zones", []):
		var bus := ReverbZone.bus_name_for(StringName(zone["name"]))
		var p := _player(impulse_stream, bus)
		await _record([], 0.5)
		await _record([p], 0.3 + 1.6 * float(zone["rt60"]))
		p.queue_free()
		var t20: Dictionary = AudioMeasure.decay_fit(AudioMeasure.energy_decay_db(_both()), rate, -5.0, -25.0)
		var energy_db := 10.0 * log(0.5 * (AudioMeasure.energy(_left) + AudioMeasure.energy(_right)) / pow(32767.0 / 32768.0, 2.0)) / log(10.0)
		var target := float(zone["rt60"])
		var error := (float(t20["rt60"]) - target) / target
		print("GODOT %-13s RT60 %.3f s (target %.2f s, %+.1f %%), impulse energy %.2f dB (wet %.0f dB)" % [
			zone["name"], t20["rt60"], target, 100.0 * error, energy_db, zone["wet_db"]])
		_check(absf(error) <= TOLERANCE, "%s Godot RT60 off by more than 5 %%" % zone["name"])
	# 2. The voice line through VoiceLine, against SuperCollider's voice.wav.
	var voice := await _setup_voice(table)
	var dry := await _voice_dry(voice)
	print("VOICE dry: Godot %.1f LUFS, SuperCollider %.1f LUFS (%+.1f LU)" % [dry, reference["dry"], dry - float(reference["dry"])])
	_check(absf(dry - float(reference["dry"])) <= 1.0, "Godot dry voice %.1f LU off" % (dry - float(reference["dry"])))
	var voice_bus := AudioServer.get_bus_index(MixBusLayout.VOICE)
	AudioServer.set_bus_mute(voice_bus, true)
	for k in table["zones"].size():
		var zone: Dictionary = table["zones"][k]
		var wet := await _voice_wet(voice, int(zone["id"]), float(zone["rt60"]))
		var sc: float = reference["wet"][k]
		print("VOICE wet %-13s Godot %.1f LUFS, SuperCollider %.1f LUFS (%+.1f LU)" % [zone["name"], wet, sc, wet - sc])
		_check(absf(wet - sc) <= 1.0, "%s Godot wet voice %.1f LU off" % [zone["name"], wet - sc])
	AudioServer.set_bus_mute(voice_bus, false)


# --- the voice line ----------------------------------------------------------

## Seconds of each voice measurement, from the line's start. voice.wav
## starts the line 0.25 s into each 4.5 s section, so its windows run from
## 0.25 s to the section's end: the same length.
const VOICE_WINDOW := 4.25


## SuperCollider's voice loudness from <dir>/voice.wav: dry (channels 0-1
## of the first section) and the return of each zone (channels 2-3 of
## section id). Empty when the file is missing.
func _sc_voice(dir: String, table: Dictionary) -> Dictionary:
	var sc := WavFile.read(dir.path_join("voice.wav"))
	_check(sc.error.is_empty(), "no SuperCollider render (run tools/mix_nrt.sh first): %s" % sc.error)
	if not sc.error.is_empty():
		return {}
	var rate := float(sc.sample_rate)
	var wet: Array[float] = []
	for zone: Dictionary in table.get("zones", []):
		var start := 4.5 * int(zone["id"]) + 0.25
		wet.append(AudioMeasure.loudness(_slice_pair(sc, 2, start, start + VOICE_WINDOW), rate))
	return {"dry": AudioMeasure.loudness(_slice_pair(sc, 0, 0.25, 0.25 + VOICE_WINDOW), rate), "wet": wet}


## A VoiceLine on the Godot route, with zones and a reporter whose shares
## this script sets (the reporter has no player, so it leaves them alone).
func _setup_voice(table: Dictionary) -> VoiceLine:
	var reporter := ZoneReporter.new()
	var zone_nodes: Array[ReverbZone] = []
	for zone: Dictionary in table.get("zones", []):
		var z := ReverbZone.new()
		z.zone_id = int(zone["id"])
		z.zone_name = StringName(zone["name"])
		zone_nodes.append(z)
		root.add_child(z)
	reporter.zones = zone_nodes
	root.add_child(reporter)
	var voice := VoiceLine.new()
	voice.sample = load(SAMPLE_PATH) as VoiceSample
	voice.zone_reporter = reporter
	voice.route = VoiceLine.Route.GODOT
	voice.volume_db = float(table["voice_gain_db"])
	voice.send_db = float(table["voice_send_db"])
	root.add_child(voice)
	await process_frame
	return voice


## The dry line: every share 0, so the wet players are silent.
func _voice_dry(voice: VoiceLine) -> float:
	voice.zone_reporter.shares = PackedFloat64Array([0.0, 0.0, 0.0, 0.0])
	await _record([], 0.5)
	await _play_voice(voice, VOICE_WINDOW)
	return AudioMeasure.loudness(_both(), AudioServer.get_mix_rate())


## One zone's return of the line (share 1), the dry bus muted by the caller.
func _voice_wet(voice: VoiceLine, id: int, rt60: float) -> float:
	var shares := PackedFloat64Array([0.0, 0.0, 0.0, 0.0])
	shares[id] = 1.0
	voice.zone_reporter.shares = shares
	await _record([], 1.0 + rt60)
	await _play_voice(voice, VOICE_WINDOW)
	return AudioMeasure.loudness(_both(), AudioServer.get_mix_rate())


## VoiceLine.play() through its Godot path, then `seconds` of capture.
func _play_voice(voice: VoiceLine, seconds: float) -> void:
	_capture.clear_buffer()
	_left = PackedFloat32Array()
	_right = PackedFloat32Array()
	voice.play()
	var start := Time.get_ticks_msec()
	while Time.get_ticks_msec() - start < int(seconds * 1000.0):
		await process_frame
		_drain()
	_drain()


static func _slice_pair(wav: WavFile, first: int, start: float, stop: float) -> Array[PackedFloat32Array]:
	var from := int(start * wav.sample_rate)
	var to := mini(int(stop * wav.sample_rate), wav.frames)
	var out: Array[PackedFloat32Array] = [wav.channel(first).slice(from, to), wav.channel(first + 1).slice(from, to)]
	return out
