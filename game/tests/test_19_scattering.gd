extends SceneTree
## Lesson 19: Atmosphere (src/sky/atmosphere.gd) and the two shaders,
## headless.
##   1. Phase functions integrate to 1 over the sphere (a midpoint sum over
##      theta with 20 000 steps and the area element sin(theta) dtheta,
##      times 2 pi for the phi integral): Rayleigh,
##      Henyey-Greenstein and Cornette-Shanks at several g; the mean cosine
##      of Henyey-Greenstein is g; Cornette-Shanks at g = 0 is Rayleigh.
##   2. Wavelength dependence: the Rayleigh coefficients of red and blue
##      are the green one times (550 / lambda)^4.
##   3. Ray geometry: exits and ground hits against closed forms, near the
##      ground included.
##   4. Transmittance: at the zenith equal to the closed form of an
##      exponential atmosphere; decreasing with the zenith angle at every
##      step of 1 degree, in every channel; red > green > blue; zero below the horizon;
##      higher for a higher observer.
##   5. Single scattering: in a thin atmosphere the zenith radiance tends to
##      beta H P (the optical-depth limit); a blue zenith at noon; a red
##      horizon toward a low sun.
##   6. The shaders compile; every Atmosphere.shader_parameters() name is a
##      uniform of atmosphere.gdshader.
## Run: Godot --headless --path game -s res://tests/test_19_scattering.gd

var _failures := 0


func _initialize() -> void:
	_check_phase_functions()
	_check_wavelengths()
	_check_ray_geometry()
	_check_transmittance()
	_check_single_scattering()
	_check_shaders()
	print("test_19_scattering: %s" % ("ok" if _failures == 0 else "%d failure(s)" % _failures))
	quit(0 if _failures == 0 else 1)


## Integral over the unit sphere of f(cos theta) * weight(cos theta), with
## the area element sin(theta) dtheta dphi (DDG section 4.5.2); the phi
## integral of a function of theta alone is 2 pi times the integrand.
func _sphere_integral(f: Callable, weight: Callable, steps: int) -> float:
	var total := 0.0
	var d_theta := PI / steps
	for i in steps:
		var theta := (i + 0.5) * d_theta
		var c := cos(theta)
		total += f.call(c) * weight.call(c) * sin(theta) * d_theta
	return TAU * total


func _check_phase_functions() -> void:
	var one := func(_c: float) -> float: return 1.0
	var cosine := func(c: float) -> float: return c
	var steps := 20000
	var r := _sphere_integral(Atmosphere.rayleigh_phase, one, steps)
	_expect(absf(r - 1.0) < 1e-6, "Rayleigh phase integrates to %.8f" % r)
	for g in [0.0, 0.5, 0.8, 0.9, -0.5]:
		var hg := _sphere_integral(func(c: float) -> float: return Atmosphere.henyey_greenstein(c, g), one, steps)
		var mean := _sphere_integral(func(c: float) -> float: return Atmosphere.henyey_greenstein(c, g), cosine, steps)
		_expect(absf(hg - 1.0) < 1e-4 and absf(mean - g) < 1e-4, "Henyey-Greenstein g = %.1f integrates to %.6f, mean cosine %.6f" % [g, hg, mean])
	for g in [0.0, 0.5, 0.8, 0.9]:
		var cs := _sphere_integral(func(c: float) -> float: return Atmosphere.cornette_shanks(c, g), one, steps)
		_expect(absf(cs - 1.0) < 1e-4, "Cornette-Shanks g = %.1f integrates to %.6f" % [g, cs])
	var same := true
	for k in 21:
		var c := -1.0 + k * 0.1
		same = same and is_equal_approx(Atmosphere.cornette_shanks(c, 0.0), Atmosphere.rayleigh_phase(c))
	_expect(same and is_equal_approx(Atmosphere.henyey_greenstein(0.3, 0.0), 1.0 / (4.0 * PI)), "Cornette-Shanks at g = 0 equals Rayleigh; Henyey-Greenstein at g = 0 equals 1 / 4 pi")


func _check_wavelengths() -> void:
	var a := Atmosphere.new()
	var beta := a.rayleigh_scattering()
	var red := beta.x / beta.y
	var blue := beta.z / beta.y
	_expect(absf(red - pow(550.0 / 680.0, 4.0)) < 1e-6 and absf(blue - pow(550.0 / 440.0, 4.0)) < 1e-6, "Rayleigh red / green %.4f, blue / green %.4f: (550 / lambda)^4" % [red, blue])
	_expect(is_equal_approx(a.mie_extinction(), a.mie_scattering / a.mie_albedo), "Mie extinction = scattering / albedo")


func _check_ray_geometry() -> void:
	var a := Atmosphere.new()
	var radius := a.planet_radius_km
	var top := a.top_radius_km()
	_expect(is_equal_approx(Atmosphere.distance_to_exit(radius, 1.0, top), a.atmosphere_height_km), "vertical exit = atmosphere height")
	var horizontal := sqrt(top * top - radius * radius)
	_expect(absf(Atmosphere.distance_to_exit(radius, 0.0, top) - horizontal) < 1e-9, "horizontal exit from the ground = sqrt(top^2 - R^2) = %.1f km" % horizontal)
	_expect(absf(Atmosphere.distance_to_ground(radius + 30.0, -1.0, radius) - 30.0) < 1e-9, "straight down from 30 km: ground at 30 km")
	var h := 0.002
	var hit := Atmosphere.distance_to_ground(radius + h, -0.5, radius)
	var exact := (radius + h) * 0.5 - sqrt((radius + h) * (radius + h) * 0.25 - h * (2.0 * radius + h))
	_expect(absf(hit - exact) < 1e-9 and absf(hit - 0.004) < 1e-5, "eye 2 m up, 30 deg down: ground at %.6f km" % hit)
	_expect(Atmosphere.distance_to_ground(radius + h, 0.01, radius) == INF, "a ray above the horizon misses the ground")
	_expect(absf(a.height_along(radius, 0.0, horizontal) - a.atmosphere_height_km) < 1e-6, "height_along() at the horizontal exit = 60 km")


func _check_transmittance() -> void:
	var a := Atmosphere.new()
	var beta := a.rayleigh_scattering()
	var tau := beta * a.rayleigh_scale_height_km * (1.0 - exp(-a.atmosphere_height_km / a.rayleigh_scale_height_km)) \
		+ Vector3.ONE * a.mie_extinction() * a.mie_scale_height_km * (1.0 - exp(-a.atmosphere_height_km / a.mie_scale_height_km))
	var expected := Vector3(exp(-tau.x), exp(-tau.y), exp(-tau.z))
	var fine := a.transmittance_toward(PI / 2.0, 2000)
	var coarse := a.transmittance_toward(PI / 2.0, 64)
	_expect(_largest(fine - expected) < 1e-5, "zenith transmittance %s equals the closed form %s (2000 steps)" % [fine, expected])
	_expect(_largest(coarse - expected) < 2e-3, "zenith transmittance with 64 steps within 2e-3: %s" % coarse)
	var monotone := true
	var ordered := true
	var previous := Vector3.ONE * 2.0
	for k in 91:
		var t := a.transmittance_to_space(a.planet_radius_km, cos(deg_to_rad(k)), 256)
		monotone = monotone and t.x < previous.x and t.y < previous.y and t.z < previous.z
		ordered = ordered and t.x > t.y and t.y > t.z
		previous = t
	_expect(monotone, "transmittance decreases at every step of the zenith angle from 0 to 90 deg in red, green, blue")
	_expect(ordered, "red > green > blue at every zenith angle 0-90 deg")
	_expect(a.transmittance_to_space(a.planet_radius_km, cos(deg_to_rad(90.5)), 64) == Vector3.ZERO, "zero below the horizon (the ray meets the ground)")
	var high := Atmosphere.new()
	high.observer_altitude_km = 1.2
	var better := true
	for e in [90.0, 30.0, 10.0, 2.0]:
		better = better and high.transmittance_toward(deg_to_rad(e)).z > a.transmittance_toward(deg_to_rad(e)).z
	_expect(better, "an observer 1.2 km up receives more light at elevations 90, 30, 10, 2 deg")


func _check_single_scattering() -> void:
	# In an atmosphere 10 000 times thinner, transmittance is 1 everywhere
	# and the zenith radiance is the integral of beta(h) P dh = beta H P.
	var thin := Atmosphere.new()
	thin.rayleigh_scattering_green *= 1e-4
	thin.mie_scattering *= 1e-4
	var sun := Vector3(0.0, 1.0, 0.0)
	var up := Vector3(0.0, 1.0, 0.0)
	var radiance := thin.sky_radiance(up, sun, 2000, 8)
	var p_r := Atmosphere.rayleigh_phase(1.0)
	var p_m := thin.mie_phase_value(1.0)
	var expected := thin.rayleigh_scattering() * thin.rayleigh_scale_height_km * (1.0 - exp(-60.0 / 8.0)) * p_r \
		+ Vector3.ONE * thin.mie_scattering * thin.mie_scale_height_km * (1.0 - exp(-60.0 / 1.2)) * p_m
	_expect(_largest((radiance - expected) / expected) < 1e-3, "thin atmosphere: zenith radiance %s = beta H P %s within 0.1 %%" % [radiance, expected])
	var a := Atmosphere.new()
	var noon := a.sky_radiance(up, Vector3(0.0, sin(deg_to_rad(60.0)), cos(deg_to_rad(60.0))), 16, 8)
	_expect(noon.z > noon.y and noon.y > noon.x, "sun 60 deg high: zenith blue > green > red %s" % noon)
	var low_sun := Vector3(cos(deg_to_rad(2.0)), sin(deg_to_rad(2.0)), 0.0)
	var horizon := a.sky_radiance(Vector3(cos(deg_to_rad(1.0)), sin(deg_to_rad(1.0)), 0.0), low_sun, 16, 8)
	_expect(horizon.x > horizon.y and horizon.y > horizon.z, "sun 2 deg high: horizon toward the sun red > green > blue %s" % horizon)


func _check_shaders() -> void:
	var sky := load("res://shaders/sky/atmosphere.gdshader") as Shader
	var names := sky.get_shader_uniform_list().map(func(u: Dictionary) -> String: return u.name)
	_expect(names.size() >= 20 and names.has("use_half_res") and names.has("sun_direction"), "atmosphere.gdshader compiles (%d uniforms)" % names.size())
	var missing := []
	for key in Atmosphere.new().shader_parameters():
		if not names.has(key):
			missing.append(key)
	_expect(missing.is_empty(), "every Atmosphere.shader_parameters() name is a uniform of the sky shader %s" % [missing])
	var fog := load("res://shaders/sky/hollow_fog.gdshader") as Shader
	var fog_names := fog.get_shader_uniform_list().map(func(u: Dictionary) -> String: return u.name)
	_expect(fog_names.has("density") and fog_names.has("scale_height") and fog_names.has("wind"), "hollow_fog.gdshader compiles %s" % [fog_names])


## Largest absolute component.
static func _largest(v: Vector3) -> float:
	return maxf(absf(v.x), maxf(absf(v.y), absf(v.z)))


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("FAIL: " + message)
	else:
		print("ok    " + message)
