extends SceneTree
## Lesson 19: SolarPosition (src/sky/solar_position.gd), headless.
##   1. The direction vector: unit length; its elevation equals the
##      spherical law of cosines (two derivations of the same angle).
##   2. Noon: the elevation at hour angle 0 equals 90 - |latitude -
##      declination| on a grid of latitudes and declinations, including the
##      southern hemisphere and a noon sun below the horizon; the noon sun
##      stands due south when latitude > declination, due north when
##      latitude < declination.
##   3. Sunrise and sunset: the hours equal 12 -+ acos(-tan(lat) tan(dec))
##      / 15 degrees; the sun's elevation is 0 there, positive between them
##      and negative outside; equator and equinox give 12 hours of day;
##      polar day and polar night; morning sun in the east, afternoon sun in
##      the west.
##   4. Declination at the solstices and equinoxes.
##   5. The DayCycle defaults (latitude 34, day 274, 15.56 h) put the sun
##      within 0.5 degrees of the Sun of the Lesson 18 scene.
## Run: Godot --headless --path game -s res://tests/test_19_solar_position.gd

const LESSON_18_SCENE := "res://scenes/lessons/18_shadows_and_gi.tscn"

var _failures := 0


func _initialize() -> void:
	_check_direction()
	_check_noon()
	_check_sunrise_sunset()
	_check_declination()
	_check_lesson_18_sun()
	print("test_19_solar_position: %s" % ("ok" if _failures == 0 else "%d failure(s)" % _failures))
	quit(0 if _failures == 0 else 1)


func _check_direction() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 19
	var worst_length := 0.0
	var worst_angle := 0.0
	for k in 2000:
		var lat := deg_to_rad(rng.randf_range(-89.0, 89.0))
		var dec := deg_to_rad(rng.randf_range(-23.44, 23.44))
		var h := rng.randf_range(-PI, PI)
		var d := SolarPosition.direction(lat, dec, h)
		worst_length = maxf(worst_length, absf(d.length() - 1.0))
		worst_angle = maxf(worst_angle, absf(asin(clampf(d.y, -1.0, 1.0)) - SolarPosition.elevation(lat, dec, h)))
	_expect(worst_length < 1e-6, "direction() is a unit vector (2000 random cases, worst |length - 1| %s)" % _sci(worst_length))
	_expect(worst_angle < 1e-5, "asin(direction().y) equals elevation() (law of cosines), worst %s rad" % _sci(worst_angle))


func _check_noon() -> void:
	var worst := 0.0
	var count := 0
	for lat_degrees in range(-80, 81, 10):
		for dec_degrees in [-23.44, -15.0, -5.0, 0.0, 5.0, 15.0, 23.44]:
			var lat := deg_to_rad(lat_degrees)
			var dec := deg_to_rad(dec_degrees)
			var expected := PI / 2.0 - absf(lat - dec)
			worst = maxf(worst, absf(SolarPosition.elevation(lat, dec, 0.0) - expected))
			worst = maxf(worst, absf(SolarPosition.noon_elevation(lat, dec) - expected))
			count += 1
	_expect(worst < 1e-9, "noon elevation = 90 - |lat - dec| at %d (lat, dec) pairs, worst %s rad" % [count, _sci(worst)])
	var polar := rad_to_deg(SolarPosition.elevation(deg_to_rad(80.0), deg_to_rad(-20.0), 0.0))
	_expect(is_equal_approx(polar, -10.0), "latitude 80, declination -20: the noon sun stands at %.3f deg (below the horizon)" % polar)
	var south := SolarPosition.direction(deg_to_rad(34.0), deg_to_rad(10.0), 0.0)
	var north := SolarPosition.direction(deg_to_rad(10.0), deg_to_rad(23.0), 0.0)
	var south_hemisphere := SolarPosition.direction(deg_to_rad(-34.0), deg_to_rad(10.0), 0.0)
	_expect(is_equal_approx(rad_to_deg(SolarPosition.azimuth(south)), 180.0) and absf(south.x) < 1e-6, "lat 34 > dec 10: noon sun due south (azimuth 180)")
	_expect(absf(rad_to_deg(SolarPosition.azimuth(north))) < 1e-3 and absf(north.x) < 1e-6, "lat 10 < dec 23: noon sun due north (azimuth 0)")
	_expect(absf(rad_to_deg(SolarPosition.azimuth(south_hemisphere))) < 1e-3, "lat -34 < dec 10: noon sun due north")


func _check_sunrise_sunset() -> void:
	var worst_hour := 0.0
	var worst_elevation := 0.0
	var sign_errors := 0
	var samples := 0
	for lat_degrees in [-60.0, -34.0, 0.0, 20.0, 34.0, 51.5, 65.0]:
		for dec_degrees in [-23.44, -10.0, 0.0, 10.0, 23.44]:
			var lat := deg_to_rad(lat_degrees)
			var dec := deg_to_rad(dec_degrees)
			var c := -tan(lat) * tan(dec)
			if absf(c) >= 1.0:
				continue
			var h0_hours := rad_to_deg(acos(c)) / 15.0
			var rise := SolarPosition.sunrise_hour(lat, dec)
			var set := SolarPosition.sunset_hour(lat, dec)
			worst_hour = maxf(worst_hour, maxf(absf(rise - (12.0 - h0_hours)), absf(set - (12.0 + h0_hours))))
			worst_elevation = maxf(worst_elevation, absf(SolarPosition.elevation(lat, dec, SolarPosition.hour_angle(rise))))
			worst_elevation = maxf(worst_elevation, absf(SolarPosition.elevation(lat, dec, SolarPosition.hour_angle(set))))
			# Above the horizon between sunrise and sunset (ends excluded), below outside.
			for k in 96:
				var hour := (k + 0.5) * 0.25
				if absf(hour - rise) < 0.02 or absf(hour - set) < 0.02:
					continue
				var up := SolarPosition.elevation(lat, dec, SolarPosition.hour_angle(hour)) > 0.0
				if up != (hour > rise and hour < set):
					sign_errors += 1
				samples += 1
	_expect(worst_hour < 1e-9, "sunrise, sunset = 12 -+ acos(-tan lat tan dec) / 15 deg, worst %s h" % _sci(worst_hour))
	_expect(worst_elevation < 1e-9, "elevation 0 at sunrise and sunset, worst %s rad" % _sci(worst_elevation))
	_expect(sign_errors == 0, "sun above the horizon only between sunrise and sunset (%d samples)" % samples)
	var equator := SolarPosition.sunset_hour(0.0, deg_to_rad(23.44)) - SolarPosition.sunrise_hour(0.0, deg_to_rad(23.44))
	var equinox := SolarPosition.sunset_hour(deg_to_rad(51.5), 0.0) - SolarPosition.sunrise_hour(deg_to_rad(51.5), 0.0)
	_expect(is_equal_approx(equator, 12.0) and is_equal_approx(equinox, 12.0), "12 hours of day at the equator (%.6f) and at the equinox (%.6f)" % [equator, equinox])
	var polar_day := SolarPosition.sunset_hour_angle(deg_to_rad(80.0), deg_to_rad(20.0))
	var polar_night := SolarPosition.sunset_hour_angle(deg_to_rad(80.0), deg_to_rad(-20.0))
	var lowest := SolarPosition.elevation(deg_to_rad(80.0), deg_to_rad(20.0), PI)
	var highest := SolarPosition.elevation(deg_to_rad(80.0), deg_to_rad(-20.0), 0.0)
	_expect(polar_day == PI and lowest > 0.0, "latitude 80, declination 20: polar day (midnight sun at %.1f deg)" % rad_to_deg(lowest))
	_expect(polar_night == 0.0 and highest < 0.0, "latitude 80, declination -20: polar night (noon sun at %.1f deg)" % rad_to_deg(highest))
	var lat34 := deg_to_rad(34.0)
	var dec := SolarPosition.declination(274.0)
	var morning := SolarPosition.direction(lat34, dec, SolarPosition.hour_angle(9.0))
	var afternoon := SolarPosition.direction(lat34, dec, SolarPosition.hour_angle(15.0))
	_expect(morning.x > 0.0 and afternoon.x < 0.0 and is_equal_approx(morning.y, afternoon.y), "morning sun east (+x), afternoon sun west, same height at 9:00 and 15:00")
	print("      latitude 34, day 274 (declination %.2f deg): sunrise %s, sunset %s, day %.2f h" % [rad_to_deg(dec), _clock(SolarPosition.sunrise_hour(lat34, dec)), _clock(SolarPosition.sunset_hour(lat34, dec)), SolarPosition.sunset_hour(lat34, dec) - SolarPosition.sunrise_hour(lat34, dec)])


func _check_declination() -> void:
	var june := rad_to_deg(SolarPosition.declination(172.0))
	var december := rad_to_deg(SolarPosition.declination(355.0))
	var march := rad_to_deg(SolarPosition.declination(81.0))
	var september := rad_to_deg(SolarPosition.declination(264.0))
	_expect(absf(june - 23.44) < 0.1 and absf(december + 23.44) < 0.01, "declination: 21 June %.2f deg, 21 December %.2f deg" % [june, december])
	_expect(absf(march) < 1.0 and absf(september) < 1.0, "declination near the equinoxes: day 81 %.2f deg, day 264 %.2f deg" % [march, september])


func _check_lesson_18_sun() -> void:
	var day_cycle := DayCycle.new()
	var dec := SolarPosition.declination(day_cycle.day_of_year)
	var d := SolarPosition.direction(deg_to_rad(day_cycle.latitude_degrees), dec, SolarPosition.hour_angle(day_cycle.hour))
	var old: Node = (load(LESSON_18_SCENE) as PackedScene).instantiate()
	var lesson_18 := (old.get_node("Sun") as DirectionalLight3D).transform.basis.z.normalized()
	old.free()
	var angle := rad_to_deg(d.angle_to(lesson_18))
	_expect(angle < 0.5, "DayCycle defaults (lat %.0f, day %d, %.2f h): sun %.2f deg from the Lesson 18 Sun (elevation %.2f, azimuth %.1f)" % [day_cycle.latitude_degrees, int(day_cycle.day_of_year), day_cycle.hour, angle, rad_to_deg(asin(d.y)), rad_to_deg(SolarPosition.azimuth(d))])
	day_cycle.free()


## A small number in scientific notation (GDScript's % has no %e).
static func _sci(x: float) -> String:
	if x == 0.0:
		return "0"
	var e := floori(log(absf(x)) / log(10.0))
	return "%.1fe%d" % [x / pow(10.0, e), e]


static func _clock(h: float) -> String:
	var minutes := int(round(h * 60.0))
	return "%02d:%02d" % [minutes / 60, minutes % 60]


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("FAIL: " + message)
	else:
		print("ok    " + message)
