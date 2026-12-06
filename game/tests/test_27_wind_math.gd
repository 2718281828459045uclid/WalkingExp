extends SceneTree
## Lesson 27: the math of the wind, without a scene.
##   1. One field, two copies: the globals declared in
##      shaders/wind/wind_field.gdshaderinc, WindMath.GLOBAL_NAMES and
##      project.godot [shader_globals] are the same names with the same
##      types; WindField.pack() fills all but the texture; the constants
##      shared with the shaders (8 waves in two vec4 lanes, the 64 s time
##      wrap, the reference speed and the bend limit) agree; the shader
##      functions read the globals as WindMath does.
##   2. plant_wind.gdshader keeps Lesson 26's uniforms, varyings, ramp(),
##      band() and fragment body unchanged (whitespace aside).
##   3. The waves: wavelengths in their strata, |K| = 2π/λ, directions
##      within the spread, variance Σ a²/2 = gust_amount²; the measured
##      standard deviation of g over space and time is close to it; the
##      same seed draws the same waves.
##   4. The mean wind: the map is exact at its nodes, bilinear between
##      them, clamped outside; U = s((1 − β)U0 + βM).
##   5. Time: without drift the pattern is frozen and carried by the wind
##      (g(p, t) = g(p − Vt, 0)); gust(tau) equals the phases moved by tau;
##      WindDriver's stepped phases equal phases_at(t), and a change of
##      strength leaves them in place.
##   6. The oscillator: RK4 and semi-implicit Euler against the closed-form
##      step response; the measured resonance peak against ω√(1 − 2ζ²) and
##      1/(2ζ√(1 − ζ²)); gain() and lag() at 0, ω and far above.
##   7. The stateless response: an oscillator started on the steady state
##      and driven by the gust waves stays on WindMath.response() for each
##      of the three StemResponse resources; bend() and plant_frequency().
## Run: Godot --headless --path game -s res://tests/test_27_wind_math.gd

const INCLUDE := "res://shaders/wind/wind_field.gdshaderinc"
const PLANT_WIND := "res://shaders/plants/plant_wind.gdshader"
const PLANT_26 := "res://shaders/plants/plant.gdshader"
const FIELD := "res://data/wind/valley_wind.tres"
const SWAYS := ["res://data/wind/grass_sway.tres", "res://data/wind/scrub_sway.tres", "res://data/wind/tree_sway.tres"]

var _failures := 0


func _initialize() -> void:
	_check_globals()
	_check_lesson_26_pieces()
	_check_waves()
	_check_mean()
	await _check_time()
	_check_oscillator()
	_check_response()
	print("test_27_wind_math: %s" % ("ok" if _failures == 0 else "%d failure(s)" % _failures))
	quit(0 if _failures == 0 else 1)


func _check_globals() -> void:
	# 1. Names and types in the three places.
	var include := FileAccess.get_file_as_string(INCLUDE)
	var regex := RegEx.create_from_string("(?m)^global uniform (\\w+) (\\w+)")
	var declared := {}
	for m in regex.search_all(include):
		declared[StringName(m.get_string(2))] = m.get_string(1)
	var names: Array = WindMath.GLOBAL_NAMES.duplicate()
	var keys: Array = declared.keys()
	names.sort()
	keys.sort()
	_expect(keys == names, "the include declares WindMath.GLOBAL_NAMES and no other globals (%d)" % keys.size())
	var types_ok := true
	for global_name in WindMath.GLOBAL_NAMES:
		var setting: Variant = ProjectSettings.get_setting("shader_globals/" + String(global_name))
		types_ok = types_ok and setting is Dictionary and (setting as Dictionary).get("type") == declared.get(global_name)
	_expect(types_ok, "project.godot [shader_globals] declares each with the include's type (vec4, sampler2D, float)")

	var field := load(FIELD) as WindField
	field.build_waves()
	var packed := field.pack(2.0, 0.0, Vector4(0, 0, 1, 1), field.phases_at(0.0, field.omegas(Vector2(4, 0))), field.omegas(Vector2(4, 0)), 70.0)
	var expected: Array = WindMath.GLOBAL_NAMES.filter(func(n: StringName) -> bool: return n != &"wind_map")
	var packed_keys: Array = packed.keys()
	expected.sort()
	packed_keys.sort()
	var kinds_ok := true
	for key in packed:
		var want := TYPE_FLOAT if key == &"wind_time" else TYPE_VECTOR4
		kinds_ok = kinds_ok and typeof(packed[key]) == want and declared[key] == ("float" if want == TYPE_FLOAT else "vec4")
	_expect(packed_keys == expected and kinds_ok, "pack() fills every global but the texture wind_map, as Vector4 (vec4) and float")
	_expect(is_equal_approx(packed[&"wind_time"], 70.0 - WindMath.TIME_WRAP), "wind_time wraps at TIME_WRAP = %.0f s (70 → %.1f)" % [WindMath.TIME_WRAP, packed[&"wind_time"]])

	# Shared constants.
	var lanes := 0
	for global_name in declared:
		if String(global_name).begins_with("wind_phase_") and declared[global_name] == "vec4":
			lanes += 1
	_expect(lanes * 4 == WindMath.WAVES, "two vec4 lanes of phases in the shader = WindMath.WAVES (%d)" % WindMath.WAVES)
	var plant := FileAccess.get_file_as_string(PLANT_WIND)
	var wrap := "%.1f" % WindMath.TIME_WRAP
	_expect(plant.contains("* %s) / %s" % [wrap, wrap]), "flutter frequencies rounded to multiples of 1/%s Hz in plant_wind.gdshader (TIME_WRAP)" % wrap)
	var sway := SwayingPlantField.new()
	_expect(_uniform_default(plant, "wind_reference_speed") == sway.reference_speed() and _uniform_default(plant, "wind_max_bend") == sway.max_bend(), "shader defaults wind_reference_speed %.1f and wind_max_bend %.1f = SwayingPlantField's fallbacks" % [sway.reference_speed(), sway.max_bend()])
	sway.free()
	# The shader's formulas read the globals in WindMath's way: the
	# texts below are the lines that carry each formula.
	var formulas := [
		"vec4 psi_a = wind_kx_a * p.x + wind_kz_a * p.y + wind_phase_a;",
		"return dot(wind_amplitude_a, cos(psi_a)) + dot(wind_amplitude_b, cos(psi_b));",
		"return wind_mean.w * mix(wind_mean.xy, designed, wind_mean.z);",
		"vec2 s = (p - wind_map_rect.xy) / wind_map_rect.z;",
		"return w2 / sqrt(a * a + b * b);",
		"return atan(2.0 * zeta * omega * frequency, omega * omega - frequency * frequency);",
		"return 1.0 + 2.0 * (dot(sum_a, vec4(1.0)) + dot(sum_b, vec4(1.0)));",
	]
	var missing := formulas.filter(func(f: String) -> bool: return not include.contains(f))
	_expect(missing.is_empty(), "the include's gust, mean, map, gain, lag and response lines are the formulas of WindMath (missing: %s)" % [missing])


func _uniform_default(text: String, uniform_name: String) -> float:
	var m := RegEx.create_from_string("uniform float " + uniform_name + "\\s*=\\s*([0-9.]+)").search(text)
	return float(m.get_string(1)) if m != null else NAN


func _check_lesson_26_pieces() -> void:
	# 2. The copied parts of Lesson 26's shader.
	var old := FileAccess.get_file_as_string(PLANT_26)
	var new := FileAccess.get_file_as_string(PLANT_WIND)
	var lines_ok := true
	for line in old.split("\n"):
		var t := line.strip_edges()
		if t.begins_with("uniform ") or t.begins_with("varying ") or t.begins_with("render_mode"):
			lines_ok = lines_ok and new.contains(t)
	_expect(lines_ok, "every uniform, varying and render_mode line of Lesson 26's shader is in plant_wind.gdshader")
	_expect(_squash(_block(old, "vec3 ramp(")) == _squash(_block(new, "vec3 ramp(")) and _squash(_block(old, "vec3 band(")) == _squash(_block(new, "vec3 band(")), "ramp() and band() unchanged")
	var body := _block(old, "void fragment()")
	body = body.substr(body.find("{") + 1)
	body = body.substr(0, body.rfind("}"))
	var begin := new.find("// FRAGMENT 26 BEGIN")
	var end := new.find("// FRAGMENT 26 END")
	var copied := new.substr(new.find("\n", begin) + 1, end - new.find("\n", begin) - 1) if begin >= 0 and end > begin else ""
	_expect(not copied.is_empty() and _squash(copied) == _squash(body), "fragment(): Lesson 26's body unchanged between the FRAGMENT 26 markers")


## The text of a function from its signature to its matching closing brace.
func _block(text: String, signature: String) -> String:
	var start := text.find(signature)
	if start < 0:
		return ""
	var depth := 0
	for i in range(text.find("{", start), text.length()):
		if text[i] == "{":
			depth += 1
		elif text[i] == "}":
			depth -= 1
			if depth == 0:
				return text.substr(start, i - start + 1)
	return ""


## The text with all whitespace removed.
func _squash(text: String) -> String:
	return RegEx.create_from_string("\\s+").sub(text, "", true)


func _check_waves() -> void:
	# 3. The waves of the scene's field.
	var field := load(FIELD) as WindField
	field.build_waves()
	var ratio := field.wavelength_max / field.wavelength_min
	var strata_ok := true
	var vectors_ok := true
	var power := 0.0
	var direction := field.velocity.normalized()
	for k in WindMath.WAVES:
		var stratum := log(field.wavelengths[k] / field.wavelength_min) / log(ratio) * WindMath.WAVES
		strata_ok = strata_ok and stratum >= k and stratum < k + 1
		var kv := field.wave_vectors[k]
		vectors_ok = vectors_ok and absf(kv.length() - TAU / field.wavelengths[k]) < 1e-5 and rad_to_deg(absf(direction.angle_to(kv))) <= field.spread_degrees + 1e-3
		power += field.amplitudes[k] * field.amplitudes[k] * 0.5
	_expect(strata_ok, "wave k's wavelength lies in log stratum k of [%.0f, %.0f] m" % [field.wavelength_min, field.wavelength_max])
	_expect(vectors_ok, "|K_k| = 2π/λ_k; every direction within ±%.0f° of the base wind" % field.spread_degrees)
	_expect(absf(power - field.gust_amount * field.gust_amount) < 1e-12, "Σ a_k²/2 = gust_amount² = %.3f (P1)" % (field.gust_amount * field.gust_amount))
	_expect(field.amplitudes[WindMath.WAVES - 1] > field.amplitudes[0], "longer waves are stronger (a ∝ λ^(1/3)): a_0 %.4f, a_7 %.4f" % [field.amplitudes[0], field.amplitudes[WindMath.WAVES - 1]])

	# The measured standard deviation of g over a 400 m square and 400 s.
	var omegas := field.omegas(field.velocity)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var sum := 0.0
	var sum2 := 0.0
	var n := 40000
	for i in n:
		var t := rng.randf_range(0.0, 400.0)
		var globals := field.pack(1.0, 0.0, Vector4(0, 0, 1, 1), field.phases_at(t, omegas), omegas, t)
		var g := WindMath.gust(globals, Vector2(rng.randf_range(-200.0, 200.0), rng.randf_range(-200.0, 200.0)))
		sum += g
		sum2 += g * g
	var mean := sum / n
	var std := sqrt(sum2 / n - mean * mean)
	_expect(absf(std - field.gust_amount) < 0.01 and absf(mean) < 0.01, "measured over space and time: mean of g %+.4f, standard deviation %.4f (gust_amount %.2f)" % [mean, std, field.gust_amount])

	var again := load(FIELD).duplicate() as WindField
	again.build_waves()
	_expect(again.wave_vectors == field.wave_vectors and again.start_phases == field.start_phases, "the same seed draws the same waves")


func _check_mean() -> void:
	# 4. A 3 × 3 map, origin (10, 20), spacing 2.
	var map := PackedVector2Array()
	for j in 3:
		for i in 3:
			map.append(Vector2(i, 10 * j))
	var rect := Vector4(10, 20, 2, 3)
	var nodes_ok := true
	for j in 3:
		for i in 3:
			nodes_ok = nodes_ok and WindMath.design_velocity(map, rect, Vector2(10 + 2 * i, 20 + 2 * j)) == map[i + 3 * j]
	_expect(nodes_ok, "the map returns its node values at the nodes")
	_expect(WindMath.design_velocity(map, rect, Vector2(11.5, 23.0)).is_equal_approx(Vector2(0.75, 15.0)), "between nodes: bilinear (0.75, 15) at (11.5, 23)")
	_expect(WindMath.design_velocity(map, rect, Vector2(-100, 500)) == Vector2(0, 20) and WindMath.design_velocity(map, rect, Vector2(100, -5)) == Vector2(2, 0), "outside: the nearest edge value")

	var globals := {&"wind_mean": Vector4(3, 1, 0.0, 2.0), &"wind_map_rect": rect}
	var p := Vector2(11.5, 23.0)
	var u0 := WindMath.mean_velocity(globals, map, p)
	globals[&"wind_mean"] = Vector4(3, 1, 1.0, 2.0)
	var u1 := WindMath.mean_velocity(globals, map, p)
	globals[&"wind_mean"] = Vector4(3, 1, 0.25, 2.0)
	var uq := WindMath.mean_velocity(globals, map, p)
	_expect(u0.is_equal_approx(Vector2(6, 2)) and u1.is_equal_approx(Vector2(1.5, 30)) and uq.is_equal_approx(0.75 * u0 + 0.25 * u1), "U = s((1 − β)U0 + βM): β 0 → s U0, β 1 → s M, β 0.25 → the blend")


func _check_time() -> void:
	# 5. Frozen turbulence: no drift.
	var field := (load(FIELD) as WindField).duplicate() as WindField
	field.drift = 0.0
	field.build_waves()
	var v := Vector2(3.0, 0.5)
	var omegas := field.omegas(v)
	var g0 := field.pack(1.0, 0.0, Vector4(0, 0, 1, 1), field.phases_at(0.0, omegas), omegas, 0.0)
	var worst := 0.0
	for t in [1.0, 7.5, 40.0]:
		var gt := field.pack(1.0, 0.0, Vector4(0, 0, 1, 1), field.phases_at(t, omegas), omegas, t)
		for p in [Vector2(0, 0), Vector2(13, -4), Vector2(-30, 22)]:
			worst = maxf(worst, absf(WindMath.gust(gt, p) - WindMath.gust(g0, p - v * t)))
	_expect(worst < 1e-5, "drift 0: g(p, t) = g(p − V t, 0), the pattern carried by the wind (largest difference %s)" % _sci(worst))

	field = load(FIELD) as WindField
	field.build_waves()
	omegas = field.omegas(field.velocity * 2.0)
	var at_3 := field.pack(1.0, 0.0, Vector4(0, 0, 1, 1), field.phases_at(3.0, omegas), omegas, 3.0)
	var at_3_25 := field.pack(1.0, 0.0, Vector4(0, 0, 1, 1), field.phases_at(3.25, omegas), omegas, 3.25)
	var q := Vector2(5, 9)
	_expect(absf(WindMath.gust(at_3, q, 0.25) - WindMath.gust(at_3_25, q)) < 1e-5, "gust(p, tau = 0.25) equals the gust with the phases 0.25 s later")

	# WindDriver's stepped phases (no SurfaceFlow: the base wind only).
	var driver := WindDriver.new()
	driver.field = (load(FIELD) as WindField).duplicate() as WindField
	root.add_child(driver)
	await process_frame
	for i in 600:
		driver.advance(1.0 / 60.0)
	var expected := driver.field.phases_at(driver.time, driver.omega_values)
	var phase_error := 0.0
	for k in WindMath.WAVES:
		phase_error = maxf(phase_error, absf(angle_difference(driver.phases[k], expected[k])))
	_expect(driver.is_ready() and is_equal_approx(driver.time, 10.0) and phase_error < 1e-9, "WindDriver: 600 steps of 1/60 s give phases_at(10 s) (largest difference %s rad)" % _sci(phase_error))
	var in_range := true
	for k in WindMath.WAVES:
		in_range = in_range and driver.phases[k] >= 0.0 and driver.phases[k] < TAU
	var wave_phase: Vector4 = driver.globals[&"wind_phase_a"]
	_expect(in_range and is_equal_approx(wave_phase.x, driver.phases[0]), "phases wrapped to [0, 2π) and packed into wind_phase_a/b")
	var before := driver.phases.duplicate()
	driver.cycle_strength()
	driver.advance(0.0)
	_expect(driver.phases == before and driver.strength() == WindDriver.STRENGTHS[3], "Delete changes the strength without moving the phases (no jump)")
	driver.free()


func _check_oscillator() -> void:
	# 6. Step response, ω = 2π · 1.8 rad/s, ζ = 0.3, f = ω² from rest.
	var w := TAU * 1.8
	var z := 0.3
	var errors := []
	for method in [StemOscillator.Method.RK4, StemOscillator.Method.SEMI_IMPLICIT_EULER]:
		var osc := StemOscillator.new(w, z)
		osc.method = method
		var dt := 1.0 / 60.0
		var worst := 0.0
		for i in 300:
			osc.step(func(_tau: float) -> float: return w * w, dt)
			worst = maxf(worst, absf(osc.position - StemOscillator.step_response(w, z, (i + 1) * dt)))
		errors.append(worst)
	_expect(errors[0] < 1e-4, "RK4, dt 1/60 s: step response within %s of the closed form over 5 s" % _sci(errors[0]))
	_expect(errors[1] > 100.0 * errors[0] and errors[1] < 0.1, "semi-implicit Euler, dt 1/60 s: within %.3f (more than 100 times RK4's error)" % errors[1])
	var overshoot := 0.0
	var osc2 := StemOscillator.new(w, z)
	for i in 120:
		osc2.step(func(_tau: float) -> float: return w * w, 1.0 / 240.0)
		overshoot = maxf(overshoot, osc2.position - 1.0)
	var predicted := exp(-PI * z / sqrt(1.0 - z * z))
	_expect(absf(overshoot - predicted) < 2e-3, "overshoot %.4f, predicted e^(−πζ/√(1−ζ²)) = %.4f" % [overshoot, predicted])

	# Resonance, ω = 2π, ζ = 0.1: drive at Ω, wait, read the amplitude.
	w = TAU
	z = 0.1
	var best_frequency := 0.0
	var best_amplitude := 0.0
	var sweep := 0.90
	while sweep <= 1.06:
		var big_omega := w * sweep
		var osc := StemOscillator.new(w, z)
		var dt := 1.0 / 240.0
		var amplitude := 0.0
		var t := 0.0
		for i in 240 * 40:
			var start := t
			osc.step(func(tau: float) -> float: return w * w * cos(big_omega * (start + tau)), dt)
			t += dt
			if t > 30.0:
				amplitude = maxf(amplitude, absf(osc.position))
		if amplitude > best_amplitude:
			best_amplitude = amplitude
			best_frequency = big_omega
		sweep += 0.002
	var resonance := StemOscillator.resonance_frequency(w, z)
	_expect(absf(best_frequency / resonance - 1.0) < 0.003, "measured peak at Ω = %.4f ω, predicted ω√(1 − 2ζ²) = %.4f ω" % [best_frequency / w, resonance / w])
	_expect(absf(best_amplitude / StemOscillator.peak_gain(z) - 1.0) < 0.01, "measured peak gain %.3f, predicted 1/(2ζ√(1 − ζ²)) = %.3f" % [best_amplitude, StemOscillator.peak_gain(z)])
	_expect(is_equal_approx(WindMath.gain(w, z, 0.0), 1.0) and is_equal_approx(WindMath.gain(w, z, w), 1.0 / (2.0 * z)) and absf(WindMath.gain(w, z, 10.0 * w) - 1.0 / 99.0) < 1e-4, "gain: 1 at Ω = 0, 1/(2ζ) at Ω = ω, about (ω/Ω)² far above")
	_expect(is_zero_approx(WindMath.lag(w, z, 0.0)) and is_equal_approx(WindMath.lag(w, z, w), PI / 2.0) and WindMath.lag(w, z, 10.0 * w) > 3.1 and WindMath.lag(w, z, -w) < 0.0, "lag: 0 at Ω = 0, π/2 at ω, near π far above, negative for Ω < 0")


func _check_response() -> void:
	# 7. The steady state of the gust waves, integrated, for each layer.
	var field := load(FIELD) as WindField
	field.build_waves()
	var omegas := field.omegas(field.velocity * 2.0)
	var p := Vector2(-12.0, 31.0)
	var dt := 1.0 / 60.0
	for path in SWAYS:
		var response := load(path) as StemResponse
		var w := TAU * response.natural_frequency_hz
		var z := response.damping_ratio
		var globals := field.pack(2.0, 0.0, Vector4(0, 0, 1, 1), field.phases_at(0.0, omegas), omegas, 0.0)
		var osc := StemOscillator.new(w, z)
		osc.position = WindMath.response(globals, p, w, z)
		osc.velocity = WindMath.response_rate(globals, p, w, z)
		var worst := 0.0
		var swing := 0.0
		for i in 1200:
			var g := globals
			osc.step(func(tau: float) -> float: return w * w * (1.0 + 2.0 * WindMath.gust(g, p, tau)), dt)
			var t := (i + 1) * dt
			globals = field.pack(2.0, 0.0, Vector4(0, 0, 1, 1), field.phases_at(t, omegas), omegas, t)
			var exact := WindMath.response(globals, p, w, z)
			worst = maxf(worst, absf(osc.position - exact))
			swing = maxf(swing, absf(exact - 1.0))
		_expect(worst < 1e-4 * swing + 1e-6, "%s (%.1f Hz, ζ %.2f): RK4 from the steady state stays within %s of response() over 20 s (response swings ±%.3f)" % [path.get_file(), response.natural_frequency_hz, z, _sci(worst), swing])

	_expect(WindMath.bend(Vector2(8, 0), 1.0, 0.2, 8.0, 1.2).is_equal_approx(Vector2(0.2, 0)) and WindMath.bend(Vector2(0, 4), 1.0, 0.2, 8.0, 1.2).is_equal_approx(Vector2(0, 0.05)), "bend(): θ_ref at the reference speed, a quarter at half the speed, along the wind")
	_expect(is_equal_approx(WindMath.bend(Vector2(30, 0), 1.0, 0.2, 8.0, 1.2).length(), 1.2), "bend(): limited to max_bend")
	_expect(is_equal_approx(WindMath.plant_frequency(TAU, 2.0, 0.5, 0.2), PI) and is_equal_approx(WindMath.plant_frequency(TAU, 1.0, 1.0, 0.2), TAU * 1.2) and is_equal_approx(WindMath.plant_frequency(TAU, 1.0, 0.0, 0.2), TAU * 0.8), "plant_frequency(): ω / scale, spread by ± jitter with the phase")


## x in the form 1.2e-05 (GDScript's format operator has no %e).
func _sci(x: float) -> String:
	if x == 0.0:
		return "0"
	var exponent := floori(log(absf(x)) / log(10.0))
	return "%.1fe%d" % [x / pow(10.0, exponent), exponent]


func _expect(condition: bool, message: String) -> void:
	if condition:
		print("  ok   ", message)
	else:
		_failures += 1
		print("  FAIL ", message)
