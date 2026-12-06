extends SceneTree
## Measures the offline renders of Lesson 29 with AudioMeasure.
## Called by tools/mix_assets.sh (mode ir) and tools/mix_nrt.sh (mode nrt).
##
##   ir           every impulse response listed in
##                game/assets/audio/ir/ir_manifest.json: RT60 from T20 and
##                T30 against the zone's target, C50, energy per channel,
##                peak, NaN; FAIL when T20 or T30 is more than 5 % off
##   nrt <dir>    the files tools/sc/mix_nrt.scd wrote to <dir> (their
##                layout in that script's header): stem loudness against
##                the targets, the zone reverbs (latency, RT60, crossfade
##                level, clicks), the duck (depth, attack, release), the
##                voice, the full mix (peak, loudness, NaN)
##
## Exit code: the number of failed checks.

const IR_DIR := "res://assets/audio/ir/"
const TOLERANCE := 0.05

var _failures := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var mode := args[0] if args.size() > 0 else "ir"
	match mode:
		"ir":
			_measure_irs()
		"nrt":
			_measure_nrt(args[1] if args.size() > 1 else "")
		_:
			print("FAIL unknown mode %s" % mode)
			_failures += 1
	print("RESULT %s: %d failed" % [mode, _failures])
	quit(_failures)


static func manifest() -> Dictionary:
	var text := FileAccess.get_file_as_string(IR_DIR + "ir_manifest.json")
	var parsed: Variant = JSON.parse_string(text)
	return parsed if parsed is Dictionary else {}


func _check(ok: bool, text: String) -> void:
	if not ok:
		_failures += 1
		print("FAIL " + text)


func _measure_irs() -> void:
	var table := manifest()
	_check(not table.is_empty(), "no manifest at %sir_manifest.json" % IR_DIR)
	for zone: Dictionary in table.get("zones", []):
		var wav := WavFile.read(IR_DIR + str(zone["file"]))
		if not wav.error.is_empty():
			_check(false, wav.error)
			continue
		var left := wav.channel(0)
		var right := wav.channel(1)
		var both: Array[PackedFloat32Array] = [left, right]
		var curve := AudioMeasure.energy_decay_db(both)
		var t20: Dictionary = AudioMeasure.decay_fit(curve, wav.sample_rate, -5.0, -25.0)
		var t30: Dictionary = AudioMeasure.decay_fit(curve, wav.sample_rate, -5.0, -35.0)
		var target := float(zone["rt60"])
		var e20 := (float(t20["rt60"]) - target) / target
		var e30 := (float(t30["rt60"]) - target) / target
		var bad := AudioMeasure.bad_count(left) + AudioMeasure.bad_count(right)
		print("IR %-13s %d ch %d Hz %.3f s: target %.2f s, T20 %.3f s (%+.1f %%, r2 %.4f), T30 %.3f s (%+.1f %%), C50 %+.1f dB, energy L %.3f R %.3f, peak %.1f dBFS, bad %d" % [
			zone["name"], wav.channels, wav.sample_rate, wav.duration_seconds(), target,
			t20["rt60"], 100.0 * e20, t20["r2"], t30["rt60"], 100.0 * e30,
			AudioMeasure.clarity_db(both, wav.sample_rate, 50.0),
			AudioMeasure.energy(left), AudioMeasure.energy(right),
			AudioMeasure.to_db(maxf(AudioMeasure.peak(left), AudioMeasure.peak(right))), bad])
		_check(absf(e20) <= TOLERANCE and absf(e30) <= TOLERANCE, "%s RT60 off by more than 5 %%" % zone["name"])
		_check(bad == 0, "%s has NaN or infinite samples" % zone["name"])


func _measure_nrt(dir: String) -> void:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(dir.path_join("mix_nrt.json")))
	if not parsed is Dictionary:
		_check(false, "no mix_nrt.json in %s" % dir)
		return
	var table: Dictionary = parsed
	var wavs := {}
	for name: String in ["stems", "zones", "duck", "master", "voice"]:
		var wav := WavFile.read(dir.path_join(name + ".wav"))
		_check(wav.error.is_empty(), wav.error)
		if not wav.error.is_empty():
			return
		wavs[name] = wav
		var bad := 0
		for c in wav.channels:
			bad += AudioMeasure.bad_count(wav.channel(c))
		_check(bad == 0, "%s.wav has %d NaN or infinite samples" % [name, bad])
	_measure_stems(wavs["stems"], table)
	_measure_zones(wavs["zones"], table)
	_measure_fades(wavs["zones"], table)
	_measure_duck(wavs["duck"], table)
	_measure_voice(wavs["voice"], table)
	_measure_master(wavs["master"], table)


## Channels [first, first + 1] of a file from `start` to `stop` seconds.
static func _pair(wav: WavFile, first: int, start: float, stop: float) -> Array[PackedFloat32Array]:
	var from := int(start * wav.sample_rate)
	var to := mini(int(stop * wav.sample_rate), wav.frames)
	var out: Array[PackedFloat32Array] = [wav.channel(first).slice(from, to), wav.channel(first + 1).slice(from, to)]
	return out


## Stems: each family raw, then the fader that brings it to its target.
## The table's gain_db must be within 0.5 dB of that fader.
func _measure_stems(wav: WavFile, table: Dictionary) -> void:
	for family: Dictionary in table["families"]:
		var pair := _pair(wav, int(family["channel"]), 3.5, 10.0)
		var raw := AudioMeasure.loudness(pair, wav.sample_rate)
		var target := float(family["target_lufs"])
		var gain := float(family["gain_db"])
		var needed := target - raw
		print("STEM %-8s raw %.1f LUFS, fader %+.1f dB -> %.1f LUFS, target %.0f LUFS (fader for target %+.1f dB), peak %.1f dBFS" % [
			family["name"], raw, gain, raw + gain, target, needed,
			AudioMeasure.to_db(maxf(AudioMeasure.peak(pair[0]), AudioMeasure.peak(pair[1])))])
		_check(absf(needed - gain) <= 0.5, "%s fader %.1f dB, target needs %.1f dB" % [family["name"], gain, needed])


## Zone reverbs: the return of one click per zone. Latency against the
## impulse response's own first arrival, RT60 (T20) against the target,
## energy against the zone's wet level.
func _measure_zones(wav: WavFile, table: Dictionary) -> void:
	var rate := float(wav.sample_rate)
	for zone: Dictionary in table["zones"]:
		var click := float(zone["click"])
		var pair := _pair(wav, 0, click, click + 3.4)
		var ir := WavFile.read(IR_DIR + "ir_%s.wav" % zone["name"])
		var ir_first := AudioMeasure.first_arrival(ir.channel(0), -40.0)
		var first := AudioMeasure.first_arrival(pair[0], -40.0)
		var latency := (first - ir_first) / rate
		var t20: Dictionary = AudioMeasure.decay_fit(AudioMeasure.energy_decay_db(pair), rate, -5.0, -25.0)
		var target := float(zone["rt60"])
		var energy_db := 10.0 * log(AudioMeasure.energy(pair[0])) / log(10.0)
		var wet := float(zone["wet_db"])
		print("ZONE %-13s latency %d samples (%.2f ms), RT60 %.3f s (target %.2f s, %+.1f %%), energy %.2f dB (wet %.0f dB)" % [
			zone["name"], first - ir_first, 1000.0 * latency, t20["rt60"], target,
			100.0 * (float(t20["rt60"]) - target) / target, energy_db, wet])
		_check(absf(float(t20["rt60"]) - target) <= TOLERANCE * target, "%s return RT60 off by more than 5 %%" % zone["name"])
		_check(absf(energy_db - wet) <= 0.5, "%s return energy %.2f dB, wet %.0f dB" % [zone["name"], energy_db, wet])


## Crossfades from the open field to the crawl gap under pink noise.
## Prediction: the four returns are uncorrelated, so their powers add.
## With gains sqrt(w) the power is (1 - w) P_open + w P_gap, a straight
## line between the two levels; with gains w (weights squared, the second
## half) it is (1 - w)^2 P_open + w^2 P_gap, which sags in the middle.
## The weights pass the reverb's Lag (0.3 s to -60 dB, one pole at the
## control rate), simulated here so that the prediction follows them.
func _measure_fades(wav: WavFile, _table: Dictionary) -> void:
	var rate := float(wav.sample_rate)
	var block := 64
	var control_rate := rate / block
	var lag_coefficient := exp(log(0.001) / (0.3 * control_rate))
	for half in 2:
		var base := 14.5 + 6.5 * half
		var squared := half == 1
		var p_open := _power(wav, base + 1.5, base + 2.5)
		var p_gap := _power(wav, base + 5.5, base + 6.5)
		# Simulate the lagged weights, one value per control block.
		var w_open := 1.0
		var w_gap := 0.0
		var largest := 0.0
		var sag := 0.0
		var predicted_sag := 0.0
		var window := 0.1
		var t := base + 2.5
		var lag_t := base + 2.5
		while t < base + 5.5 - 1e-9:
			var sum_measured := 0.0
			var sum_predicted := 0.0
			var sum_line := 0.0
			var steps := int(round(window * control_rate))
			for b in steps:
				# The weights sent by then: one step every 0.1 s from base + 2.5.
				var step := clampi(int(floor((lag_t - (base + 2.5)) / 0.1 + 1e-6)) + 1, 0, 20)
				var w := step / 20.0
				var x_open := (1.0 - w) * (1.0 - w) if squared else 1.0 - w
				var x_gap := w * w if squared else w
				w_open = x_open + lag_coefficient * (w_open - x_open)
				w_gap = x_gap + lag_coefficient * (w_gap - x_gap)
				lag_t += 1.0 / control_rate
				sum_predicted += w_open * p_open + w_gap * p_gap
				# The line: the same lag applied to the linear weights.
				var lin := sqrt(w_gap) if squared else w_gap
				sum_line += (1.0 - lin) * p_open + lin * p_gap
			sum_measured = _power(wav, t, t + window)
			var predicted_db := 10.0 * log(sum_predicted / steps) / log(10.0)
			var measured_db := 10.0 * log(sum_measured) / log(10.0)
			var line_db := 10.0 * log(sum_line / steps) / log(10.0)
			largest = maxf(largest, absf(measured_db - predicted_db))
			sag = minf(sag, measured_db - line_db)
			predicted_sag = minf(predicted_sag, predicted_db - line_db)
			t += window
		var label := "amplitude (gains w)" if squared else "equal power (gains sqrt w)"
		print("FADE %-27s open %.1f dB, gap %.1f dB, deepest dip below the power line %.2f dB (predicted %.2f dB), largest error against prediction %.2f dB" % [
			label, 10.0 * log(p_open) / log(10.0), 10.0 * log(p_gap) / log(10.0), sag, predicted_sag, largest])
		_check(largest <= 1.0, "%s crossfade differs from prediction by %.2f dB" % [label, largest])


## Mean power (mean square over both channels) from start to stop seconds.
static func _power(wav: WavFile, start: float, stop: float) -> float:
	var pair := _pair(wav, 0, start, stop)
	var n := pair[0].size()
	return (AudioMeasure.energy(pair[0]) + AudioMeasure.energy(pair[1])) / maxf(1.0, 2.0 * n)


## The duck: depth from the probe's gain, attack and release as the times
## in which the gain in dB covers 90 % of its change; the tone's level
## through the duck confirms the probe.
func _measure_duck(wav: WavFile, table: Dictionary) -> void:
	var rate := float(wav.sample_rate)
	var duck: Dictionary = table["duck"]
	var gain_db := AudioMeasure.db_curve(wav.channel(2))
	var onset := int(1.0 * rate)
	var end := int(3.0 * rate)
	var held := AudioMeasure.mean(gain_db, int(2.5 * rate), end)
	var attack := AudioMeasure.settle_time(gain_db, rate, onset, held, 0.9)
	var release := AudioMeasure.settle_time(gain_db, rate, end, 0.0, 0.9)
	var recovered := INF
	for i in range(end, gain_db.size()):
		if gain_db[i] >= -0.01:
			recovered = (i - end) / rate
			break
	var tone := wav.channel(0)
	var tone_change := AudioMeasure.to_db(AudioMeasure.rms(tone, int(2.5 * rate), end) / AudioMeasure.rms(tone, int(0.2 * rate), onset))
	var key_peak := AudioMeasure.peak(wav.channel(3).slice(onset, end))
	var predicted := (float(duck["slope_above"]) - 1.0) * (AudioMeasure.to_db(key_peak) - float(duck["thresh_db"]))
	print("DUCK test key %.1f dBFS: depth %.2f dB (predicted %.2f dB), tone %.2f dB, attack (90 %% in dB) %.1f ms, release (90 %%) %.0f ms, back to 0 dB after %.0f ms (attack %.0f ms, release %.0f ms set)" % [
		AudioMeasure.to_db(key_peak), held, predicted, tone_change, 1000.0 * attack, 1000.0 * release, 1000.0 * recovered,
		1000.0 * float(duck["attack"]), 1000.0 * float(duck["release"])])
	_check(absf(held - predicted) <= 0.5, "duck depth %.2f dB, predicted %.2f dB" % [held, predicted])
	# The voice as key from 5 s: the duck's mean and deepest gain while it speaks.
	var voice_from := int(5.0 * rate)
	var voice_to := mini(int(7.2 * rate), gain_db.size())
	var deepest := 0.0
	for i in range(voice_from, voice_to):
		deepest = minf(deepest, gain_db[i])
	print("DUCK voice key: mean gain %.2f dB, deepest %.2f dB over 5.0-7.2 s" % [AudioMeasure.mean(gain_db, voice_from, voice_to), deepest])


## The voice's dry level and its reverb return per zone: the reference for
## Godot's voice path (tools/mix_godot.sh check).
func _measure_voice(wav: WavFile, table: Dictionary) -> void:
	var rate := float(wav.sample_rate)
	var dry := AudioMeasure.loudness(_pair(wav, 0, 0.0, 4.5), rate)
	print("VOICE dry %.1f LUFS" % dry)
	for zone: Dictionary in table["zones"]:
		var start := 4.5 * int(zone["id"])
		var wet_pair := _pair(wav, 2, start, start + 4.5)
		var wet := AudioMeasure.loudness(wet_pair, rate)
		var t20: Dictionary = AudioMeasure.decay_fit(AudioMeasure.energy_decay_db(wet_pair), rate, -5.0, -25.0)
		print("VOICE %-13s wet %.1f LUFS (%+.1f LU against dry)" % [zone["name"], wet, wet - dry])


## The full mix: peak under the limiter's ceiling, loudness per zone section.
func _measure_master(wav: WavFile, table: Dictionary) -> void:
	var rate := float(wav.sample_rate)
	var both := _pair(wav, 0, 0.0, 14.5)
	var peak := AudioMeasure.to_db(maxf(AudioMeasure.peak(both[0]), AudioMeasure.peak(both[1])))
	var ceiling := float(table["ceiling_db"])
	print("MASTER peak %.2f dBFS (ceiling %.0f dBFS), integrated %.1f LUFS" % [peak, ceiling, AudioMeasure.loudness(both, rate)])
	for zone: Dictionary in table["zones"]:
		var start := 3.5 * int(zone["id"])
		print("MASTER %-13s %.1f-%.1f s: %.1f LUFS" % [zone["name"], start, start + 3.5, AudioMeasure.loudness(_pair(wav, 0, start, start + 3.5), rate)])
	_check(peak <= ceiling + 0.1, "master peak %.2f dBFS above the ceiling" % peak)
