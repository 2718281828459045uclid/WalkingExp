extends SceneTree
## Lesson 29: the mix's math on the CPU, without a scene or an audio device.
##   1. ReverbZone.box_weight: 1 in the core box, 0 beyond the soft edge,
##      0.5 at half + fade / 2 on one axis, the smoothstep between, the
##      product over axes.
##   2. ZoneBlend.composite: shares sum to 1, the higher priority paints
##      over the lower, ties keep the given order, the default zone takes
##      the rest; gains sqrt(share) keep the summed power at 1.
##   3. /env/zone: ZoneReporter.message_for encoded by OscEncoder, byte by
##      byte; the bundle of four zones (192 bytes) and its round trip
##      through OscDecoder.
##   4. The impulse-response generator's decay (ImpulseResponse, the CPU
##      twin of \mixImpulseResponse): a(RT60) = 10^-3, tau = RT60 / (3 ln 10);
##      noise tails of three RT60s measured with Schroeder's integral (T20
##      and T30) within 2 %; the onset equals Env([0, 0, 1], [p, r],
##      [0, 2]) of the SynthDef; taps added, energy normalized to 1.
##   5. Loudness (AudioMeasure): the K-weighting coefficients at 48 kHz
##      equal BS.1770-4's published ones; a 997 Hz sine of amplitude 1 on
##      one channel reads -3.01 LUFS; a gain of g dB moves the loudness by g.
## Run: Godot --headless --path game -s res://tests/test_29_mix_math.gd

var _failures := 0


func _initialize() -> void:
	_check_box_weight()
	_check_composite()
	_check_osc()
	_check_decay()
	_check_loudness()
	print("test_29_mix_math: %s" % ("ok" if _failures == 0 else "%d failure(s)" % _failures))
	quit(0 if _failures == 0 else 1)


func _check_box_weight() -> void:
	var half := Vector3(2.0, 1.0, 3.0)
	var fade := Vector3(1.0, 0.5, 2.0)
	_expect(ReverbZone.box_weight(Vector3.ZERO, half, fade) == 1.0, "weight 1 at the center")
	_expect(ReverbZone.box_weight(Vector3(2.0, -1.0, 3.0), half, fade) == 1.0, "weight 1 on the core box's corner")
	_expect(ReverbZone.box_weight(Vector3(3.0, 0.0, 0.0), half, fade) == 0.0, "weight 0 at half + fade (x)")
	_expect(ReverbZone.box_weight(Vector3(0.0, 0.0, -9.0), half, fade) == 0.0, "weight 0 far outside (z)")
	_expect(is_equal_approx(ReverbZone.box_weight(Vector3(2.5, 0.0, 0.0), half, fade), 0.5), "weight 0.5 at half + fade / 2 (x)")
	_expect(is_equal_approx(ReverbZone.box_weight(Vector3(0.0, 1.25, 0.0), half, fade), 0.5), "weight 0.5 at half + fade / 2 (y)")
	# smoothstep(0, 1, 0.25) = 3 (0.25)^2 - 2 (0.25)^3 = 0.15625.
	_expect(is_equal_approx(ReverbZone.box_weight(Vector3(2.25, 0.0, 0.0), half, fade), 1.0 - 0.15625), "weight 0.84375 a quarter into the edge")
	_expect(is_equal_approx(ReverbZone.box_weight(Vector3(2.5, 1.25, 0.0), half, fade), 0.25), "weights multiply over axes: 0.5 * 0.5")
	var zone := ReverbZone.new()
	zone.half_extents = half
	zone.fade_meters = fade
	_expect(zone.shape_half_extents() == Vector3(2.5, 1.25, 4.0), "collision box at the 0.5 contour of each axis")
	zone.free()


func _check_composite() -> void:
	# Zones: 0 open field (default), 1 crawl gap (priority 3), 2 hollow (1),
	# 3 climbing face (2).
	var priorities := PackedFloat64Array([0.0, 3.0, 1.0, 2.0])
	var shares := ZoneBlend.composite(PackedFloat64Array([0.7, 0.0, 0.4, 0.0]), priorities, 0)
	_expect(_close(shares, [0.6, 0.0, 0.4, 0.0]), "hollow edge alone: hollow 0.4, open field 0.6 (raw default weight ignored)")
	shares = ZoneBlend.composite(PackedFloat64Array([1.0, 0.0, 1.0, 0.5]), priorities, 0)
	_expect(_close(shares, [0.0, 0.0, 0.5, 0.5]), "face 0.5 over hollow 1: face 0.5, hollow 0.5")
	shares = ZoneBlend.composite(PackedFloat64Array([1.0, 0.5, 0.8, 0.5]), priorities, 0)
	# Gap 0.5; face 0.5 * 0.5 = 0.25; hollow 0.8 * 0.25 = 0.2; rest 0.05.
	_expect(_close(shares, [0.05, 0.5, 0.2, 0.25]), "three zones painted in priority order")
	_expect(is_equal_approx(_sum(shares), 1.0), "shares sum to 1")
	shares = ZoneBlend.composite(PackedFloat64Array([0.0, 0.6, 0.6, 0.0]), PackedFloat64Array([0.0, 1.0, 1.0, 1.0]), 0)
	_expect(_close(shares, [0.16, 0.6, 0.24, 0.0]), "equal priorities: the given order decides")
	shares = ZoneBlend.composite(PackedFloat64Array([0.0, -0.3, 1.7, 0.0]), priorities, 0)
	_expect(_close(shares, [0.0, 0.0, 1.0, 0.0]), "raw weights clamped to [0, 1]")
	var gains := ZoneBlend.gains(PackedFloat64Array([0.05, 0.5, 0.2, 0.25]))
	var power := 0.0
	for g in gains:
		power += g * g
	_expect(is_equal_approx(power, 1.0), "gains sqrt(share): summed power 1")
	_expect(ZoneBlend.dominant(PackedFloat64Array([0.05, 0.5, 0.2, 0.25])) == 1, "dominant zone: the largest share")
	_expect(VoiceLine.wet_volume_db(-11.1, -12.0, 1.0) == -23.1 and is_equal_approx(VoiceLine.wet_volume_db(-11.1, -12.0, 0.5), -23.1 - 3.0103), "voice wet volume: fader + send + 10 log10(share)")
	_expect(VoiceLine.wet_volume_db(-11.1, -12.0, 0.0) == VoiceLine.SILENT_DB, "voice wet volume of share 0: silent")


func _check_osc() -> void:
	var message := ZoneReporter.message_for(1, 0.25, &"crawl_gap")
	var bytes := OscEncoder.encode_message(message[0], message[1])
	var expected := PackedByteArray()
	expected.append_array("/env/zone".to_ascii_buffer())
	expected.append_array(PackedByteArray([0, 0, 0]))
	expected.append_array(",ifs".to_ascii_buffer())
	expected.append_array(PackedByteArray([0, 0, 0, 0]))
	expected.append_array(PackedByteArray([0, 0, 0, 1]))
	# 0.25 = 2^-2: sign 0, exponent 125 (0x7D), mantissa 0 -> 0x3E800000.
	expected.append_array(PackedByteArray([0x3E, 0x80, 0, 0]))
	expected.append_array("crawl_gap".to_ascii_buffer())
	expected.append_array(PackedByteArray([0, 0, 0]))
	_expect(bytes == expected, "/env/zone 1 0.25 crawl_gap: 40 bytes, tags ifs, big-endian")
	var encoded: Array[PackedByteArray] = []
	var names := ["open_field", "crawl_gap", "hollow", "climbing_face"]
	var weights := [0.125, 0.5, 0.125, 0.25]
	for i in 4:
		var m := ZoneReporter.message_for(i, weights[i], StringName(names[i]))
		encoded.append(OscEncoder.encode_message(m[0], m[1]))
	var bundle := OscBundle.encode_bundle(0.0, encoded)
	# 16 (#bundle, time tag) + 4 sizes + 40 + 40 + 36 + 44.
	_expect(bundle.size() == 192, "the bundle of four zones: %d bytes (192)" % bundle.size())
	var result := OscDecoder.decode(bundle)
	var ok := result.ok() and result.messages.size() == 4
	for i in result.messages.size():
		var d := result.messages[i]
		ok = ok and d.address == "/env/zone" and d.tags == "ifs" and d.args[0] == i and d.args[1] == weights[i] and d.args[2] == names[i]
	_expect(ok, "a bundle of four /env/zone messages decodes to the same ids, weights, names")


func _check_decay() -> void:
	_expect(is_equal_approx(ImpulseResponse.decay_amplitude(1.5, 1.5), 0.001), "a(RT60) = 10^-3 (-60 dB)")
	_expect(is_equal_approx(ImpulseResponse.time_constant(1.2), 1.2 / 6.907755278982137), "tau = RT60 / (3 ln 10)")
	_expect(is_equal_approx(ImpulseResponse.decay_amplitude(ImpulseResponse.time_constant(0.8), 0.8), exp(-1.0)), "a(tau) = 1/e")
	var rate := 16000.0
	for rt60: float in [0.7, 1.2, 1.8]:
		var tail := ImpulseResponse.tail(rt60, 1.5 * rt60, rate, 29, 0.02, 0.02)
		var both: Array[PackedFloat32Array] = [tail]
		var curve := AudioMeasure.energy_decay_db(both)
		var t20: Dictionary = AudioMeasure.decay_fit(curve, rate, -5.0, -25.0)
		var t30: Dictionary = AudioMeasure.decay_fit(curve, rate, -5.0, -35.0)
		var e20 := absf(float(t20["rt60"]) - rt60) / rt60
		var e30 := absf(float(t30["rt60"]) - rt60) / rt60
		_expect(e20 < 0.02 and e30 < 0.02, "tail RT60 %.1f s: T20 %.3f s, T30 %.3f s (within 2 %%)" % [rt60, t20["rt60"], t30["rt60"]])
	# Env([0, 0, 1], [0.03, 0.05], [0, 2]).at(t) printed by sclang 3.13:
	# 0.1015, 0.2689 and 0.5449 at t = 0.0425, 0.055 and 0.0675 s.
	var onset_ok := ImpulseResponse.onset(0.02, 0.03, 0.05) == 0.0 and ImpulseResponse.onset(0.09, 0.03, 0.05) == 1.0
	for pair: Array in [[0.0425, 0.1015], [0.055, 0.2689], [0.0675, 0.5449]]:
		onset_ok = onset_ok and absf(ImpulseResponse.onset(pair[0], 0.03, 0.05) - pair[1]) < 1e-4
	_expect(onset_ok, "onset: 0 before the predelay, Env curve 2 during the rise (0.2689 at its middle), 1 after")
	var a := ImpulseResponse.tail(1.0, 0.5, rate, 1)
	var b := ImpulseResponse.tail(1.0, 0.5, rate, 1)
	_expect(a == b, "same seed, same samples")
	var tapped := ImpulseResponse.tail(1.0, 1.0, rate, 2, 0.03, 0.01)
	ImpulseResponse.add_taps(tapped, rate, PackedFloat64Array([0.005, 0.0123]), PackedFloat64Array([0.8, 0.4]))
	_expect(is_equal_approx(tapped[80], 0.8) and tapped[197] != 0.0, "taps at round(delay * rate), before the tail's onset")
	ImpulseResponse.normalize_energy(tapped)
	_expect(absf(AudioMeasure.energy(tapped) - 1.0) < 1e-5, "energy normalized to 1")


func _check_loudness() -> void:
	# BS.1770-4, Table 1 and Table 2 (48 kHz).
	var stages := AudioMeasure.k_weighting(48000.0)
	var shelf := [1.53512485958697, -2.69169618940638, 1.19839281085285, -1.69065929318241, 0.73248077421585]
	var high_pass := [1.0, -2.0, 1.0, -1.99004745483398, 0.99007225036621]
	var ok := true
	for i in 5:
		ok = ok and absf(float(stages[0][i]) - shelf[i]) < 1e-9 and absf(float(stages[1][i]) - high_pass[i]) < 1e-9
	_expect(ok, "K-weighting at 48 kHz: BS.1770-4's coefficients within 1e-9")
	var rate := 48000.0
	var sine := PackedFloat32Array()
	sine.resize(int(rate * 2.0))
	for i in sine.size():
		sine[i] = sin(TAU * 997.0 * i / rate)
	var one: Array[PackedFloat32Array] = [sine]
	var lufs := AudioMeasure.loudness(one, rate)
	_expect(absf(lufs + 3.01) < 0.01, "997 Hz sine, amplitude 1, one channel: %.3f LUFS (-3.01)" % lufs)
	var quieter := PackedFloat32Array()
	quieter.resize(sine.size())
	var g := pow(10.0, -12.0 / 20.0)
	for i in sine.size():
		quieter[i] = sine[i] * g
	var q: Array[PackedFloat32Array] = [quieter]
	_expect(absf(AudioMeasure.loudness(q, rate) - (lufs - 12.0)) < 0.01, "-12 dB of gain: -12 LU")


func _close(values: PackedFloat64Array, expected: Array) -> bool:
	if values.size() != expected.size():
		return false
	for i in values.size():
		if absf(values[i] - float(expected[i])) > 1e-9:
			return false
	return true


func _sum(values: PackedFloat64Array) -> float:
	var total := 0.0
	for v in values:
		total += v
	return total


func _expect(condition: bool, message: String) -> void:
	if condition:
		print("  ok   ", message)
	else:
		print("  FAIL ", message)
		_failures += 1
