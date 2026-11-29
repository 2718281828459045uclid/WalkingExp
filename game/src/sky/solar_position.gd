class_name SolarPosition
extends RefCounted
## The sun's direction in the sky from latitude, day of the year and time
## of day (Lesson 19). Static functions only; angles in radians unless a
## name says degrees.
##
## How this file relates to the others:
##   src/sky/day_cycle.gd            calls direction() every frame and turns
##                                   the scene's DirectionalLight3D toward it
##   tests/test_19_solar_position.gd checks noon elevation, sunrise and
##                                   sunset against the formulas below
##
## World convention (Lesson 19, section 3.1):
##   +x east, +y up, -z north (Godot's "forward"), so +z is south.
##   Azimuth is measured from north, clockwise seen from above:
##   0 north, 90 east, 180 south, 270 west.
##
## The model (README P1-P3):
##   The Earth turns once a day about its axis. Seen from the ground, the
##   sky turns about the celestial pole, a direction that stands
##   `latitude` above the northern horizon. The sun sits on that turning
##   sphere at angle `declination` north of the celestial equator, so in
##   one day it runs around a circle (a cone about the pole). The hour
##   angle H says how far along the circle it is: 0 at local noon,
##   15 degrees per hour, positive in the afternoon.
##
## Simplifications, stated once:
##   - Local solar time: noon is when the sun crosses the meridian. Clock
##     time differs by the longitude offset within the time zone and by
##     the "equation of time" (up to about 16 minutes); both are ignored.
##   - Declination is a smooth function of the day (declination()), with
##     no year-to-year change.
##   - No refraction: "sunrise" is the moment the center of the sun's disc
##     crosses the geometric horizon.

## Tilt of the Earth's axis against the plane of its orbit.
const AXIAL_TILT_DEGREES := 23.44
## The hour angle advances 360 degrees in 24 hours.
const RADIANS_PER_HOUR := TAU / 24.0


## Q: How does the declination change over a year?
## A: The axis keeps its direction in space while the Earth goes around
##    the sun, so the sun appears north of the equator for half the year
##    and south for the other half, between +tilt and -tilt. A cosine
##    with its minimum at the December solstice (about day 355, that is
##    10 days before day 365) is accurate to about a degree:
##        delta(n) = -tilt * cos(2 pi (n + 10) / 365)
##    with n the day of the year (1 = 1 January).
static func declination(day_of_year: float) -> float:
	return -deg_to_rad(AXIAL_TILT_DEGREES) * cos(TAU * (day_of_year + 10.0) / 365.0)


## 0 at noon, negative in the morning, positive in the afternoon.
static func hour_angle(solar_hour: float) -> float:
	return (solar_hour - 12.0) * RADIANS_PER_HOUR


## Inverse of hour_angle().
static func hour_from_angle(angle: float) -> float:
	return 12.0 + angle / RADIANS_PER_HOUR


## Q: How is the direction built?
## A: From three unit vectors that do not change during the day:
##      p  the celestial pole: latitude above the north horizon,
##         p = cos(lat) * north + sin(lat) * up
##      m  the point where the meridian crosses the celestial equator,
##         perpendicular to p and above the southern horizon,
##         m = cos(lat) * up - sin(lat) * north
##      w  west, perpendicular to both.
##    The sun turns about p on a circle at angle delta from the equator:
##        s = sin(delta) p + cos(delta) (cos(H) m + sin(H) w)
##    At H = 0 it lies in the meridian plane (noon); for H > 0 it has moved
##    toward the west. The vectors are unit and perpendicular, so s is a
##    unit vector for every H.
static func direction(latitude: float, declination_angle: float, hour: float) -> Vector3:
	var north := Vector3(0.0, 0.0, -1.0)
	var up := Vector3.UP
	var west := Vector3(-1.0, 0.0, 0.0)
	var p := cos(latitude) * north + sin(latitude) * up
	var m := cos(latitude) * up - sin(latitude) * north
	return sin(declination_angle) * p + cos(declination_angle) * (cos(hour) * m + sin(hour) * west)


## Q: What is the elevation without building the vector?
## A: The y component of direction(): p.y = sin(lat), m.y = cos(lat),
##    w.y = 0, so
##        sin(e) = sin(lat) sin(delta) + cos(lat) cos(delta) cos(H)
##    the spherical law of cosines in the triangle zenith - pole - sun
##    (README P2). Computed here in 64-bit floats; direction() returns a
##    Vector3 of 32-bit floats.
static func elevation(latitude: float, declination_angle: float, hour: float) -> float:
	var s := sin(latitude) * sin(declination_angle) + cos(latitude) * cos(declination_angle) * cos(hour)
	return asin(clampf(s, -1.0, 1.0))


## Azimuth of a direction, clockwise from north, in [0, 2 pi).
static func azimuth(dir: Vector3) -> float:
	return fposmod(atan2(dir.x, -dir.z), TAU)


## Q: How high does the sun climb at noon?
## A: At H = 0 the formula of elevation() becomes cos(lat - delta), so
##    sin(e) = cos(lat - delta) and e = 90 degrees - |lat - delta|.
static func noon_elevation(latitude: float, declination_angle: float) -> float:
	return PI / 2.0 - absf(latitude - declination_angle)


## Q: At which hour angle does the sun cross the horizon?
## A: Set sin(e) = 0 in the formula of elevation():
##        cos(H0) = -tan(lat) tan(delta)
##    The sun rises at -H0 and sets at +H0. When the right side lies
##    outside [-1, 1] there is no crossing: above 1 the sun stays below
##    the horizon all day (polar night, returned as 0), below -1 it stays
##    above (polar day, returned as pi).
static func sunset_hour_angle(latitude: float, declination_angle: float) -> float:
	var c := -tan(latitude) * tan(declination_angle)
	if c >= 1.0:
		return 0.0
	if c <= -1.0:
		return PI
	return acos(c)


static func sunrise_hour(latitude: float, declination_angle: float) -> float:
	return hour_from_angle(-sunset_hour_angle(latitude, declination_angle))


static func sunset_hour(latitude: float, declination_angle: float) -> float:
	return hour_from_angle(sunset_hour_angle(latitude, declination_angle))
