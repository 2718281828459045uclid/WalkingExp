extends SceneTree
## Measurements for Lesson 27 (README sections 4, 5, 6 and 8). Headless.
## Called by tools/wind.sh; prints lines, changes nothing.
##
## Arguments after "--": [field|correlation|oscillator|response|scene|tweaks|all]
##   field        the waves of data/wind/valley_wind.tres: wavelength,
##                direction, amplitude, Ω and period at strengths 1-3; the
##                standard deviation and range of g; how often 1 + g and
##                1 + 2g fall below 0; 32-bit spacing of phases (P1, P4, P10)
##   correlation  measured correlation of g in space (along and across the
##                wind), in time at a point, and in a frame moving with the
##                mean wind, against Σ a²/2 cos(...) (P2, P3, O3)
##   oscillator   step response errors of semi-implicit Euler and RK4,
##                Euler's frequency error against (ω dt)²/24 and its
##                stability limit, resonance peaks (P5–P7, O4)
##   response     per layer: gain and lag at the wave frequencies, the
##                amplification at strengths 1-3 and plant scales, settling
##                from rest against the steady start, quadratic against
##                linearized drag (P7, P8, O5)
##   scene        the Lesson 27 scene: the designed field (range, calm and
##                fast spots, the mean), the wind at the player's start,
##                bends and clamped plants per layer and strength, foliage
##                and edge along a line, timings (P11, P12, O1, O6, O7)
##   tweaks       the numbers of the Tweak answers (T1–T7)

const SCENE := "res://scenes/lessons/27_wind.tscn"
const FIELD := "res://data/wind/valley_wind.tres"
const SWAYS := ["res://data/wind/grass_sway.tres", "res://data/wind/scrub_sway.tres", "res://data/wind/tree_sway.tres"]
const RECT := Vector4(0, 0, 1, 1)

var _what := "all"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_what = args[0] if args.size() > 0 else "all"
	if _what in ["field", "all"]:
		_field()
	if _what in ["correlation", "all"]:
		_correlation()
	if _what in ["oscillator", "all"]:
		_oscillator()
	if _what in ["response", "all"]:
		_response()
	if _what in ["tweaks", "all"]:
		_tweaks()
	if _what in ["scene", "all"]:
		await _scene()
	quit(0)


func _field_of() -> WindField:
	var field := (load(FIELD) as WindField).duplicate() as WindField
	field.build_waves()
	return field


func _globals(field: WindField, v: Vector2, t: float) -> Dictionary:
	var omegas := field.omegas(v)
	return field.pack(1.0, 0.0, RECT, field.phases_at(t, omegas), omegas, t)


## Statistics of g over a 400 m square and 400 s: [mean, std, min, max,
## fraction 1 + g < 0, fraction 1 + 2g < 0].
func _gust_statistics(field: WindField, samples: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var s1 := 0.0
	var s2 := 0.0
	var lo := INF
	var hi := -INF
	var neg1 := 0
	var neg2 := 0
	for i in samples:
		var g := WindMath.gust(_globals(field, field.velocity, rng.randf_range(0.0, 400.0)), Vector2(rng.randf_range(-200, 200), rng.randf_range(-200, 200)))
		s1 += g
		s2 += g * g
		lo = minf(lo, g)
		hi = maxf(hi, g)
		neg1 += 1 if 1.0 + g < 0.0 else 0
		neg2 += 1 if 1.0 + 2.0 * g < 0.0 else 0
	var mean := s1 / samples
	return [mean, sqrt(s2 / samples - mean * mean), lo, hi, float(neg1) / samples, float(neg2) / samples]


func _field() -> void:
	var field := _field_of()
	var direction := field.velocity.normalized()
	var sum_a := 0.0
	print("FIELD base wind %s m/s (%.2f m/s), gust_amount %.2f, wavelengths %.0f..%.0f m, spread ±%.0f°, drift ±%.2f, seed %d" % [field.velocity, field.velocity.length(), field.gust_amount, field.wavelength_min, field.wavelength_max, field.spread_degrees, field.drift, field.seed])
	print("FIELD wave  lambda m  |K| rad/m  angle°  amplitude  drift   Omega rad/s and period s at strength 1, 2, 3 (base wind)")
	for k in WindMath.WAVES:
		var kv := field.wave_vectors[k]
		var line := "FIELD %4d  %8.2f  %9.4f  %6.1f  %9.4f  %+.3f " % [k, field.wavelengths[k], kv.length(), rad_to_deg(direction.angle_to(kv)), field.amplitudes[k], field.drifts[k]]
		for s in [1.0, 2.0, 3.0]:
			var om := kv.dot(field.velocity * s) * (1.0 + field.drifts[k])
			line += "  %6.3f (%5.2f s)" % [om, TAU / absf(om)]
		print(line)
		sum_a += field.amplitudes[k]
	print("FIELD neighbor wavelength ratio (48/4)^(1/8) = %.3f; a_7 / a_0 = %.3f; (λ_7/λ_0)^(1/3) = %.3f" % [pow(field.wavelength_max / field.wavelength_min, 1.0 / WindMath.WAVES), field.amplitudes[7] / field.amplitudes[0], pow(field.wavelengths[7] / field.wavelengths[0], 1.0 / 3.0)])
	var stats := _gust_statistics(field, 200000)
	print("FIELD g over 200000 samples: mean %+.4f, std %.4f, min %+.3f, max %+.3f; bound Σa = %.3f; 1 + g < 0 in %.4f %%, 1 + 2g < 0 in %.3f %%" % [stats[0], stats[1], stats[2], stats[3], sum_a, 100.0 * stats[4], 100.0 * stats[5]])
	# The Gaussian prediction for P(g < −1/2) at std 0.2.
	print("FIELD Gaussian P(g < -0.5) at std %.2f: %.3f %%" % [field.gust_amount, 100.0 * 0.5 * _erfc(0.5 / (field.gust_amount * sqrt(2.0)))])
	for x in [TAU, 100.0, 21600.0]:
		print("FIELD 32-bit spacing at %.1f rad: %s rad" % [x, _sci(_ulp32(x))])
	var om_max := 0.0
	for k in WindMath.WAVES:
		om_max = maxf(om_max, absf(field.wave_vectors[k].dot(field.velocity * 3.0) * (1.0 + field.drifts[k])))
	print("FIELD largest |Omega| at gale on the base wind %.3f rad/s: after 1 h Omega t = %.0f rad, 32-bit spacing %s rad" % [om_max, om_max * 3600.0, _sci(_ulp32(om_max * 3600.0))])
	# Stored as a 32-bit float, how far is a wrapped phase from its 64-bit value?
	var packed := PackedFloat32Array([0.0])
	var worst := 0.0
	for i in 1000:
		var phase := fposmod(2.123456789 - om_max * i * 3.7, TAU)
		packed[0] = phase
		worst = maxf(worst, absf(packed[0] - phase))
	print("FIELD wrapped phases stored in 32 bits: largest rounding %s rad over 1000 values" % _sci(worst))


func _correlation() -> void:
	var field := _field_of()
	var v := field.velocity * 2.0
	var along := v.normalized()
	var across := along.orthogonal()
	var omegas := field.omegas(v)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var n := 40000
	var var0 := field.gust_amount * field.gust_amount
	print("CORR strength 2 on the base wind (|V| %.2f m/s); C normalized by gust_amount² = %.4f; %d sample pairs per entry" % [v.length(), var0, n])
	for dir_name in ["along", "across"]:
		var d := along if dir_name == "along" else across
		var line := "CORR space %-6s r m: measured / formula" % dir_name
		for r in [0.0, 2.0, 4.0, 8.0, 12.0, 16.0, 24.0, 32.0]:
			var acc := 0.0
			for i in n:
				var t := rng.randf_range(0.0, 400.0)
				var g := _globals(field, v, t)
				var p := Vector2(rng.randf_range(-200, 200), rng.randf_range(-200, 200))
				acc += WindMath.gust(g, p) * WindMath.gust(g, p + d * r)
			var formula := 0.0
			for k in WindMath.WAVES:
				formula += field.amplitudes[k] * field.amplitudes[k] * 0.5 * cos(field.wave_vectors[k].dot(d * r))
			line += "  %.0f: %+.3f/%+.3f" % [r, acc / n / var0, formula / var0]
		print(line)
	print("CORR space first zero of the formula: along %.2f m, across %.2f m" % [_first_zero(field, along, 0.0, v, false), _first_zero(field, across, 0.0, v, false)])
	for frame in ["fixed", "moving"]:
		var line := "CORR time %-6s tau s: measured / formula" % frame
		for tau in [0.0, 0.5, 1.0, 2.0, 4.0, 8.0, 16.0]:
			var acc := 0.0
			for i in n / 4:
				var t := rng.randf_range(0.0, 400.0)
				var p := Vector2(rng.randf_range(-200, 200), rng.randf_range(-200, 200))
				var q: Vector2 = p + (v * tau if frame == "moving" else Vector2.ZERO)
				acc += WindMath.gust(_globals(field, v, t), p) * WindMath.gust(_globals(field, v, t + tau), q)
			var formula := 0.0
			for k in WindMath.WAVES:
				var rate := omegas[k] - (field.wave_vectors[k].dot(v) if frame == "moving" else 0.0)
				formula += field.amplitudes[k] * field.amplitudes[k] * 0.5 * cos(rate * tau)
			line += "  %.1f: %+.3f/%+.3f" % [tau, acc / (n / 4) / var0, formula / var0]
		print(line)
	print("CORR time first zero of the formula: fixed point %.2f s, moving frame %.1f s" % [_first_zero(field, Vector2.ZERO, 1.0, v, false), _first_zero(field, Vector2.ZERO, 1.0, v, true)])


## The first r (direction d, time_weight 0) or τ (time_weight 1) where the
## correlation formula crosses 0, searched in steps of 0.01.
func _first_zero(field: WindField, d: Vector2, time_weight: float, v: Vector2, moving: bool) -> float:
	var omegas := field.omegas(v)
	var x := 0.0
	while x < 400.0:
		x += 0.01
		var c := 0.0
		for k in WindMath.WAVES:
			var arg := field.wave_vectors[k].dot(d * x) if time_weight == 0.0 else (omegas[k] - (field.wave_vectors[k].dot(v) if moving else 0.0)) * x
			c += field.amplitudes[k] * field.amplitudes[k] * cos(arg)
		if c < 0.0:
			return x
	return INF


func _oscillator() -> void:
	for path in SWAYS:
		var r := load(path) as StemResponse
		var w := TAU * r.natural_frequency_hz
		var z := r.damping_ratio
		var line := "OSC %-15s f %.1f Hz ζ %.2f: ω_d %.3f rad/s, settling (1 %%) %.2f s, overshoot %.3f;" % [path.get_file(), r.natural_frequency_hz, z, StemOscillator.damped_frequency(w, z), StemOscillator.settling_time(w, z), exp(-PI * z / sqrt(1.0 - z * z))]
		for dt in [1.0 / 120.0, 1.0 / 60.0, 1.0 / 30.0]:
			line += "  dt 1/%.0f: Euler %s RK4 %s" % [1.0 / dt, _sci(_step_error(w, z, dt, StemOscillator.Method.SEMI_IMPLICIT_EULER)), _sci(_step_error(w, z, dt, StemOscillator.Method.RK4))]
		print(line)
	# Euler's frequency error, undamped.
	for wdt in [0.1, 0.2, 0.5, 1.0, 1.9, 2.0, 2.1]:
		var w: float = wdt * 60.0
		var osc := StemOscillator.new(w, 0.0)
		osc.method = StemOscillator.Method.SEMI_IMPLICIT_EULER
		osc.position = 1.0
		var crossings := []
		var previous := 1.0
		var peak := 1.0
		for i in 6000:
			osc.step(func(_tau: float) -> float: return 0.0, 1.0 / 60.0)
			peak = maxf(peak, absf(osc.position))
			if previous > 0.0 and osc.position <= 0.0:
				# Linear interpolation of the crossing time.
				crossings.append((i + previous / (previous - osc.position)) / 60.0)
			previous = osc.position
			if peak > 1e6:
				break
		var measured := NAN
		if crossings.size() > 2:
			measured = TAU * (crossings.size() - 1) / (crossings[-1] - crossings[0])
		var exact := acos(1.0 - wdt * wdt / 2.0) * 60.0 if wdt < 2.0 else NAN
		print("OSC Euler undamped ω dt %.1f: measured frequency / ω - 1 = %s, exact discrete %s, (ω dt)²/24 = %s, largest |x| %s" % [wdt, _sci(measured / w - 1.0), _sci(exact / w - 1.0), _sci(wdt * wdt / 24.0), _sci(peak)])
	for z in [0.05, 0.1, 0.15, 0.3, 0.5, 0.7]:
		var w: float = TAU
		print("OSC resonance ζ %.2f: peak at Ω/ω = %.4f, peak gain %.3f (1/(2ζ) = %.3f), gain at Ω = 2ω %.3f, lag at Ω = ω/2 %.1f°, at 2ω %.1f°" % [z, StemOscillator.resonance_frequency(w, z) / w, StemOscillator.peak_gain(z), 1.0 / (2.0 * z), WindMath.gain(w, z, 2.0 * w), rad_to_deg(WindMath.lag(w, z, 0.5 * w)), rad_to_deg(WindMath.lag(w, z, 2.0 * w))])


func _step_error(w: float, z: float, dt: float, method: StemOscillator.Method) -> float:
	var osc := StemOscillator.new(w, z)
	osc.method = method
	var worst := 0.0
	for i in int(5.0 / dt):
		osc.step(func(_tau: float) -> float: return w * w, dt)
		worst = maxf(worst, absf(osc.position - StemOscillator.step_response(w, z, (i + 1) * dt)))
	return worst


func _response() -> void:
	var field := _field_of()
	for path in SWAYS:
		var r := load(path) as StemResponse
		var w := TAU * r.natural_frequency_hz
		var z := r.damping_ratio
		var line := "RESP %-15s ω %.2f rad/s ζ %.2f; amplification at strength 1/2/3 for scale 0.7, 1, 1.4:" % [path.get_file(), w, z]
		for scale in [0.7, 1.0, 1.4]:
			line += "  s%.1f:" % scale
			for s in [1.0, 2.0, 3.0]:
				var g := _globals(field, field.velocity * s, 0.0)
				line += " %.2f" % WindMath.amplification(g, w / scale, z)
		print(line)
		var g2 := _globals(field, field.velocity * 2.0, 0.0)
		var gains := "RESP %-15s strength 2, per wave Ω/ω, gain, lag°:" % path.get_file()
		for k in WindMath.WAVES:
			var om: float = (g2[&"wind_omega_a"] if k < 4 else g2[&"wind_omega_b"])[k % 4]
			gains += "  %.2f %.2f %.0f" % [om / w, WindMath.gain(w, z, om), rad_to_deg(WindMath.lag(w, z, om))]
		print(gains)
		# Settling: from rest (x = 0), from the static bend (x = 1, v = 0),
		# and from the steady state, at strength 2 and p = (−12, 31).
		var p := Vector2(-12.0, 31.0)
		var omegas := field.omegas(field.velocity * 2.0)
		var starts := "RESP %-15s time until |x - response| stays below 0.01 of the static bend, over 60 s:" % path.get_file()
		for start in ["rest", "static", "steady"]:
			var globals := field.pack(1.0, 0.0, RECT, field.phases_at(0.0, omegas), omegas, 0.0)
			var osc := StemOscillator.new(w, z)
			if start == "static":
				osc.position = 1.0
			elif start == "steady":
				osc.position = WindMath.response(globals, p, w, z)
				osc.velocity = WindMath.response_rate(globals, p, w, z)
			var last_bad := 0.0
			var dt := 1.0 / 120.0
			for i in 7200:
				var gg := globals
				osc.step(func(tau: float) -> float: return w * w * (1.0 + 2.0 * WindMath.gust(gg, p, tau)), dt)
				var t := (i + 1) * dt
				globals = field.pack(1.0, 0.0, RECT, field.phases_at(t, omegas), omegas, t)
				if absf(osc.position - WindMath.response(globals, p, w, z)) > 0.01:
					last_bad = t
			starts += "  %s %.2f s" % [start, last_bad]
		print(starts + "  (settling_time %.2f s)" % StemOscillator.settling_time(w, z))
		# Quadratic drag (1 + g)² against the linearized 1 + 2g, 120 s: the
		# measurement of the P8(d) answer, and the reference for Exercise
		# E6 (one plant outside the scene; E6 does it for the sample plants
		# on the HUD).
		var lin := StemOscillator.new(w, z)
		var quad := StemOscillator.new(w, z)
		var globals2 := field.pack(1.0, 0.0, RECT, field.phases_at(0.0, omegas), omegas, 0.0)
		lin.position = WindMath.response(globals2, p, w, z)
		lin.velocity = WindMath.response_rate(globals2, p, w, z)
		quad.position = lin.position
		quad.velocity = lin.velocity
		var sum_lin := 0.0
		var sum_quad := 0.0
		var sum_diff2 := 0.0
		var sum_fluct2 := 0.0
		var count := 0
		for i in 14400:
			var gg := globals2
			lin.step(func(tau: float) -> float: return w * w * (1.0 + 2.0 * WindMath.gust(gg, p, tau)), 1.0 / 120.0)
			quad.step(func(tau: float) -> float:
				var x := 1.0 + WindMath.gust(gg, p, tau)
				return w * w * x * x, 1.0 / 120.0)
			var t := (i + 1) / 120.0
			globals2 = field.pack(1.0, 0.0, RECT, field.phases_at(t, omegas), omegas, t)
			if t > 20.0:
				sum_lin += lin.position
				sum_quad += quad.position
				sum_diff2 += (quad.position - lin.position) * (quad.position - lin.position)
				sum_fluct2 += (lin.position - 1.0) * (lin.position - 1.0)
				count += 1
		print("RESP %-15s quadratic against linearized drag, 100 s: mean bend %.4f against %.4f (+%.1f %%); RMS difference %.4f, %.1f %% of the RMS gust response %.4f" % [path.get_file(), sum_quad / count, sum_lin / count, 100.0 * (sum_quad / sum_lin - 1.0), sqrt(sum_diff2 / count), 100.0 * sqrt(sum_diff2 / sum_fluct2), sqrt(sum_fluct2 / count)])


func _scene() -> void:
	var scene: Node = (load(SCENE) as PackedScene).instantiate()
	root.add_child(scene)
	var wind := scene.get_node("Wind") as WindDriver
	var plants := scene.get_node("Plants") as SwayingPlantField
	var audio := scene.get_node("WindAudio") as WindAudioReporter
	var frames := 0
	var design_frame := -1
	var started := Time.get_ticks_msec()
	var design_ms := 0
	while frames < 8000 and not (plants.is_ready() and wind.is_ready() and wind.design_weight >= wind.field.design_weight):
		await process_frame
		frames += 1
		if design_frame < 0 and wind.is_ready():
			design_frame = frames
			design_ms = Time.get_ticks_msec() - started
	print("SCENE design map after %d frames (%.1f s), plants and fade done after %d frames (%.1f s)" % [design_frame, design_ms / 1000.0, frames, (Time.get_ticks_msec() - started) / 1000.0])
	wind.time_scale = 0.0

	# The designed field.
	var n := int(wind.map_rect.w)
	var lo := INF
	var hi := 0.0
	var lo_at := Vector2.ZERO
	var hi_at := Vector2.ZERO
	var sum := 0.0
	var dir_sum := Vector2.ZERO
	for j in n:
		for i in n:
			var m := wind.design_map[i + j * n]
			var at := Vector2(wind.map_rect.x + i * wind.map_rect.z, wind.map_rect.y + j * wind.map_rect.z)
			sum += m.length()
			dir_sum += m
			if m.length() < lo:
				lo = m.length()
				lo_at = at
			if m.length() > hi:
				hi = m.length()
				hi_at = at
	print("SCENE design |M| over %d nodes: mean %.3f m/s, min %.4f at %s, max %.3f at %s; area mean M %s (%.3f m/s, toward %.0f° from +x)" % [n * n, sum / (n * n), lo, lo_at, hi, hi_at, wind.design_mean, wind.design_mean.length(), rad_to_deg(wind.design_mean.angle())])
	var interior_lo := INF
	var interior_at := Vector2.ZERO
	for j in range(4, n - 4):
		for i in range(4, n - 4):
			var m := wind.design_map[i + j * n]
			if m.length() < interior_lo:
				interior_lo = m.length()
				interior_at = Vector2(wind.map_rect.x + i * wind.map_rect.z, wind.map_rect.y + j * wind.map_rect.z)
	print("SCENE calmest node at least 16 m inside the edge: |M| %.4f m/s at %s" % [interior_lo, interior_at])
	print("SCENE base wind U0 %s (%.2f m/s); advection at strength 2: %s (%.3f m/s)" % [wind.field.velocity, wind.field.velocity.length(), wind.advection(), wind.advection().length()])
	var player := scene.get_node("Player") as Node3D
	var camera := scene.get_node("Player/CameraPivot/SpringArm3D/Camera3D") as Node3D
	for s_index in 4:
		wind.strength_index = s_index
		wind.advance(0.0)
		var at_player := wind.sample(player.global_position)
		var line := "SCENE strength %s: at the player |U| %.2f m/s, g %+.3f, |w| %.2f m/s; static bend per layer (scale 1):" % [WindDriver.STRENGTH_NAMES[s_index], at_player.mean.length(), at_player.gust, at_player.speed()]
		for k in plants.responses.size():
			var r := plants.responses[k]
			line += " %s %.1f°" % [plants.layers[k].title, r.bend_degrees * at_player.mean.length_squared() / 64.0]
		print(line)
	wind.strength_index = 2
	wind.advance(0.0)
	var p_player := Vector2(player.global_position.x, player.global_position.z)
	var m_player := WindMath.design_velocity(wind.design_map, wind.map_rect, p_player)
	print("SCENE at the player %s: designed M %s (%.2f m/s); U0 %s; U at β 0.5, strength 2: %.2f m/s" % [p_player, m_player, m_player.length(), wind.field.velocity, (2.0 * wind.field.velocity.lerp(m_player, 0.5)).length()])
	# /wind strength at the player over 600 s of wind, strength windy.
	var series_globals := wind.globals.duplicate()
	var speeds := PackedFloat64Array()
	for i in 6000:
		var tau := i * 0.1
		speeds.append(WindMath.velocity(series_globals, wind.design_map, p_player, tau).length())
	var above_12 := 0
	var above_6 := 0
	var smin := INF
	var smax := 0.0
	for u in speeds:
		above_12 += 1 if u > 12.0 else 0
		above_6 += 1 if u > 6.0 else 0
		smin = minf(smin, u)
		smax = maxf(smax, u)
	print("SCENE |w| at the player over 600 s, windy: %.2f..%.2f m/s; above 12 m/s %.1f %%, above 6 m/s %.1f %% of the time" % [smin, smax, 100.0 * above_12 / speeds.size(), 100.0 * above_6 / speeds.size()])

	# Bends of all plants now, and how many reach the clamp.
	for s_index in [1, 2, 3]:
		wind.strength_index = s_index
		wind.advance(0.0)
		var line := "SCENE strength %s, all plants now:" % WindDriver.STRENGTH_NAMES[s_index]
		for k in plants.results.size():
			var r := plants.responses[k]
			var result := plants.results[k]
			var clamped := 0
			var largest := 0.0
			var total := 0.0
			for i in result.count():
				var p := Vector2(result.positions[i].x, result.positions[i].z)
				var mean := WindMath.mean_velocity(wind.globals, wind.design_map, p)
				var w := WindMath.plant_frequency(TAU * r.natural_frequency_hz, result.scales[i], plants.plant_phase(k, i), r.frequency_jitter)
				var angle := deg_to_rad(r.bend_degrees) * mean.length_squared() / 64.0 * WindMath.response(wind.globals, p, w, r.damping_ratio)
				if absf(angle) >= plants.max_bend():
					clamped += 1
				largest = maxf(largest, absf(angle))
				total += angle
			line += "  %s mean %.1f° max %.1f° clamped %d of %d" % [result.layer.title, rad_to_deg(total / result.count()), rad_to_deg(largest), clamped, result.count()]
		print(line)
	wind.strength_index = 2
	wind.advance(0.0)

	# Natural frequencies of the plants.
	for k in plants.results.size():
		var r := plants.responses[k]
		var result := plants.results[k]
		var flo := INF
		var fhi := 0.0
		var amp_hi := 0.0
		var scale_lo := INF
		var scale_hi := 0.0
		for i in result.count():
			scale_lo = minf(scale_lo, result.scales[i])
			scale_hi = maxf(scale_hi, result.scales[i])
			var w := WindMath.plant_frequency(TAU * r.natural_frequency_hz, result.scales[i], plants.plant_phase(k, i), r.frequency_jitter)
			flo = minf(flo, w / TAU)
			fhi = maxf(fhi, w / TAU)
			amp_hi = maxf(amp_hi, WindMath.amplification(wind.globals, w, r.damping_ratio))
		print("SCENE %s: scales %.2f..%.2f (scale_range %.2f..%.2f times the moisture factor), natural frequencies %.2f..%.2f Hz, largest amplification at strength 2: %.2f; cull margin %.2f m" % [result.layer.title, scale_lo, scale_hi, result.layer.scale_range.x, result.layer.scale_range.y, flo, fhi, amp_hi, result.instances[0].extra_cull_margin])
	var om_line := "SCENE wave frequencies at strength 2 on the scene's advection, Hz:"
	for k in WindMath.WAVES:
		om_line += " %.3f" % (absf(wind.omega_values[k]) / TAU)
	print(om_line)

	# Foliage and edge along a line through the player's start.
	# Q: Why wait here?
	# A: WindAudioReporter sorts the plants into cells in the first physics
	#    tick after the plants are ready; before that foliage_at() returns
	#    0. The wait loop above counts process frames, which need not have
	#    run a physics tick since the plants became ready. Seven more ticks
	#    also pass one send period (10 Hz), so last_state is current.
	var waited := 0
	while not audio.is_ready() and waited < 600:
		await physics_frame
		waited += 1
	for i in 7:
		await physics_frame
	var start := player.global_position
	var line_text := "SCENE along x from the player's start (z %.1f): x foliage edge |" % start.z
	for dx in range(-20, 21, 4):
		var q := start + Vector3(dx, 0, 0)
		line_text += " %+d: %.2f %.2f |" % [dx, audio.foliage_at(q), audio.edge_at(q)]
	print(line_text)
	var best_edge := 0.0
	var best_at := Vector3.ZERO
	for result in plants.results:
		for p in result.positions:
			var e := audio.edge_at(p)
			if e > best_edge:
				best_edge = e
				best_at = p
	print("SCENE /env/wind at the camera now: %s" % [audio.last_state])
	print("SCENE Strouhal f = 0.2 u / d at the listener's (camera's) |w| = |U| (1 + g) per strength: 4 mm / 6.5 mm edges:")
	for s_index in 4:
		wind.strength_index = s_index
		wind.advance(0.0)
		var u := wind.sample(camera.global_position).speed()
		print("SCENE   %-12s u %.2f m/s: %.0f Hz / %.0f Hz" % [WindDriver.STRENGTH_NAMES[s_index], u, 0.2 * u / 0.004, 0.2 * u / 0.0065])
	wind.strength_index = 2
	wind.advance(0.0)

	# Timings.
	var t0 := Time.get_ticks_usec()
	for i in 1000:
		wind.advance(1.0 / 60.0)
	var advance_us := (Time.get_ticks_usec() - t0) / 1000.0
	t0 = Time.get_ticks_usec()
	for i in 1000:
		wind.sample(start + Vector3(i % 20, 0, 0))
	var sample_us := (Time.get_ticks_usec() - t0) / 1000.0
	t0 = Time.get_ticks_usec()
	for i in 1000:
		WindMath.gust(wind.globals, Vector2(i, 0))
	var gust_us := (Time.get_ticks_usec() - t0) / 1000.0
	t0 = Time.get_ticks_usec()
	for i in 1000:
		WindMath.response(wind.globals, Vector2(i, 0), 6.0, 0.2)
	var response_us := (Time.get_ticks_usec() - t0) / 1000.0
	t0 = Time.get_ticks_usec()
	for i in 200:
		audio.foliage_at(start + Vector3(i % 20, 0, 0))
	var foliage_us := (Time.get_ticks_usec() - t0) / 200.0
	t0 = Time.get_ticks_usec()
	for i in 200:
		audio.edge_at(start + Vector3(i % 20, 0, 0))
	var edge_us := (Time.get_ticks_usec() - t0) / 200.0
	t0 = Time.get_ticks_usec()
	for i in 200:
		plants._process(1.0 / 60.0)
	var sway_us := (Time.get_ticks_usec() - t0) / 200.0
	print("SCENE timings (µs per call, GDScript): WindDriver.advance %.1f, sample %.1f, WindMath.gust %.1f, WindMath.response %.1f, foliage_at %.1f, edge_at %.1f, SwayingPlantField._process (3 samples, with PlantField's) %.1f" % [advance_us, sample_us, gust_us, response_us, foliage_us, edge_us, sway_us])
	scene.queue_free()
	await process_frame


func _tweaks() -> void:
	# T1: gust_amount 0.4: std, 1 + 2g < 0.
	var field := (load(FIELD) as WindField).duplicate() as WindField
	field.gust_amount = 0.4
	field.build_waves()
	var stats := _gust_statistics(field, 100000)
	print("TWEAK T1 gust_amount 0.4: std %.3f, min %+.3f, max %+.3f, 1 + g < 0 in %.2f %%, 1 + 2g < 0 in %.2f %%" % [stats[1], stats[2], stats[3], 100.0 * stats[4], 100.0 * stats[5]])
	# T2: amplitude_exponent 0 (all waves equal) and 1.
	for e in [0.0, 1.0 / 3.0, 1.0]:
		field = (load(FIELD) as WindField).duplicate() as WindField
		field.amplitude_exponent = e
		field.build_waves()
		var v := field.velocity * 2.0
		print("TWEAK T2 amplitude_exponent %.2f: a_0 %.4f, a_7 %.4f; first zero of the correlation along the wind %.2f m, in time at a point %.2f s" % [e, field.amplitudes[0], field.amplitudes[7], _first_zero(field, v.normalized(), 0.0, v, false), _first_zero(field, Vector2.ZERO, 1.0, v, false)])
	# T3: drift 0 and 0.5: moving-frame decorrelation.
	for d in [0.0, 0.15, 0.5]:
		field = (load(FIELD) as WindField).duplicate() as WindField
		field.drift = d
		field.build_waves()
		var v := field.velocity * 2.0
		var zero := _first_zero(field, Vector2.ZERO, 1.0, v, true)
		print("TWEAK T3 drift %.2f: first zero of the correlation in the moving frame %s" % [d, "none within 400 s" if zero == INF else "%.1f s" % zero])
	# T4: tree damping 0.1 → 0.02 and 0.5: peak gain, amplification at
	# strength 2 for scale 1.
	field = _field_of()
	for z in [0.02, 0.1, 0.5]:
		var w: float = TAU * 0.5
		var amps := ""
		for s in [1.0, 2.0, 3.0]:
			amps += " %.2f" % WindMath.amplification(_globals(field, field.velocity * s, 0.0), w, z)
		print("TWEAK T4 tree ζ %.2f: peak gain %.2f, settling %.1f s, amplification at strengths 1/2/3%s" % [z, StemOscillator.peak_gain(z) if z < 0.7 else 1.0, StemOscillator.settling_time(w, z), amps])
	# T5: grass at 0.5 Hz (as soft as a tree).
	for f in [1.8, 0.5, 4.0]:
		var w: float = TAU * f
		print("TWEAK T5 grass at %.1f Hz, ζ 0.3: amplification at strength 2 %.2f, at 3 %.2f" % [f, WindMath.amplification(_globals(field, field.velocity * 2.0, 0.0), w, 0.3), WindMath.amplification(_globals(field, field.velocity * 3.0, 0.0), w, 0.3)])
	# T6: Euler at a 30 Hz tick against RK4 for the grass.
	var gw := TAU * 1.8
	print("TWEAK T6 grass step response over 5 s: Euler dt 1/30 %s, dt 1/60 %s; RK4 dt 1/30 %s; Euler unstable above ω = %.0f rad/s (%.0f Hz) at dt 1/60" % [_sci(_step_error(gw, 0.3, 1.0 / 30.0, StemOscillator.Method.SEMI_IMPLICIT_EULER)), _sci(_step_error(gw, 0.3, 1.0 / 60.0, StemOscillator.Method.SEMI_IMPLICIT_EULER)), _sci(_step_error(gw, 0.3, 1.0 / 30.0, StemOscillator.Method.RK4)), 2.0 * 60.0, 120.0 / TAU])


## The spacing of 32-bit floats near x.
func _ulp32(x: float) -> float:
	return pow(2.0, floorf(log(absf(x)) / log(2.0)) - 23.0)


## The complementary error function (Abramowitz and Stegun 7.1.26).
func _erfc(x: float) -> float:
	var t := 1.0 / (1.0 + 0.3275911 * x)
	var y := t * (0.254829592 + t * (-0.284496736 + t * (1.421413741 + t * (-1.453152027 + t * 1.061405429))))
	return y * exp(-x * x)


func _sci(x: float) -> String:
	if x == 0.0:
		return "0"
	if is_nan(x):
		return "nan"
	var exponent := floori(log(absf(x)) / log(10.0))
	return "%.2fe%d" % [x / pow(10.0, exponent), exponent]
