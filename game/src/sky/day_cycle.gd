class_name DayCycle
extends Node
## Runs the clock of the Lesson 19 scene and moves the sun, the moon, the
## key light and the sky with it.
##
## How this file relates to the others:
##   SolarPosition (src/sky/solar_position.gd)   time of day -> direction
##   Atmosphere (src/sky/atmosphere.gd)          direction -> light color
##                                               (transmittance_to_space())
##                                               and the sky's parameters
##   shaders/sky/atmosphere.gdshader             the sky; this node writes
##                                               its uniforms
##   src/lessons/sky_and_time_of_day.gd          the scene root: keys for
##                                               the time scale and the
##                                               scrub, HUD lines
##
## Each frame (update()):
##   hour -> declination, hour angle -> sun direction (moon: opposite)
##        -> key light: the sun while any of its disc is above the horizon,
##           else the moon; pointed along the body's light, colored by the
##           transmittance of the atmosphere along the ray toward it
##        -> sky material: sun and moon directions and energies
##
## Q: Why one light for the sun and the moon?
## A: The scene's DirectionalLight3D "Sun" carries Lesson 18's shadow
##    presets (F8) and is what Lesson 17's HUD and the PhysicalSkyMaterial
##    read. A second shadowed directional light would also share the
##    shadow atlas with the first (Godot splits the atlas between them).
##    The sun and a full moon are never both above the horizon (the moon
##    stands opposite the sun), so one light can take the role of
##    whichever is up. At the switch the sun's light has faded to zero
##    (its disc has set) and the moon's is a few thousandths.

enum Body { SUN, MOON }
const BODY_NAMES: Array[String] = ["sun", "moon"]

## The scene's key light; it shows the sun by day and the moon by night.
@export var light: DirectionalLight3D
## The atmosphere: its transmittance colors the light, its parameters go
## into sky_material.
@export var atmosphere: Atmosphere
## The ShaderMaterial of shaders/sky/atmosphere.gdshader. Its uniforms are
## written whether or not it is the sky in use, so switching to it later
## shows the right sky at once.
@export var sky_material: ShaderMaterial

@export_group("Place and date")
## Latitude, degrees north (negative: south). Joshua Tree: 34.
@export_range(-90.0, 90.0, 0.1) var latitude_degrees: float = 34.0
## Day of the year, 1 = 1 January. 274 (1 October) puts the sun at the
## start hour where the Lesson 18 scene has it.
@export_range(1.0, 365.0, 1.0) var day_of_year: float = 274.0
## Local solar time in hours, 0-24; 12 is noon. Read and written at run
## time; the scene's value is the start.
@export_range(0.0, 24.0, 0.01) var hour: float = 15.56

@export_group("Clock")
## Game seconds per real second that the cycle key steps through.
## 0 stops the clock; 60 makes a day last 24 minutes.
@export var time_scales: PackedFloat32Array = PackedFloat32Array([0.0, 60.0, 600.0, 3600.0])
## Index into time_scales at the start.
@export var time_scale_index: int = 1
## Hours per real second while a scrub key is held.
@export var scrub_hours_per_second: float = 2.0

@export_group("Sun and moon")
## Energy of the DirectionalLight3D for the sun above the atmosphere.
@export var sun_energy: float = 1.0
## The sun's color above the atmosphere, linear (not sRGB): the sky shader
## reads it as it is, and the light receives it times the transmittance,
## encoded (_write_light()).
@export var sun_color: Color = Color(1.0, 1.0, 1.0)
## Energy of the light when it shows the full moon above the atmosphere.
## Full moonlight is about 400 000 times weaker than sunlight; a game needs
## a night that can be seen, so this is far above that.
@export var moon_energy: float = 0.12
## The moon's color above the atmosphere, linear like sun_color: bluer than
## the sun's, as night scenes are drawn (in dim light the eye's rods shift
## what we see toward blue), although moonlight itself is a little redder
## than sunlight.
@export var moon_color: Color = Color(0.7, 0.8, 1.0)
## Angular radius of both discs, degrees (about 0.53 / 2 for each).
@export var disc_radius_degrees: float = 0.265
## Midpoint steps of the CPU transmittance along the ray toward the light.
@export var transmittance_steps: int = 64

## The body the light shows now.
var key_body := Body.SUN
## Unit vectors toward the sun and the moon (world space).
var sun_direction := Vector3.UP
var moon_direction := Vector3.DOWN
## Elevations above the horizon, radians.
var sun_elevation := 0.0
var moon_elevation := 0.0
## Transmittance of the atmosphere toward each body (red, green, blue).
var sun_transmittance := Vector3.ONE
var moon_transmittance := Vector3.ONE
## Time spent in the last update(), microseconds.
var update_microseconds := 0


func _ready() -> void:
	if atmosphere != null:
		atmosphere.changed.connect(_on_atmosphere_changed)
	_write_atmosphere()
	update()


func _process(delta: float) -> void:
	advance(delta)


## Game seconds per real second in force.
func time_scale() -> float:
	if time_scales.is_empty():
		return 0.0
	return time_scales[clampi(time_scale_index, 0, time_scales.size() - 1)]


func cycle_time_scale() -> void:
	if not time_scales.is_empty():
		time_scale_index = (time_scale_index + 1) % time_scales.size()


## Moves the clock by `real_seconds` of real time at the current scale.
func advance(real_seconds: float) -> void:
	set_hour(hour + real_seconds * time_scale() / 3600.0)


## Moves the clock by scrub_hours_per_second * real_seconds, forward
## (direction 1) or backward (direction -1), whatever the time scale.
func scrub(direction: float, real_seconds: float) -> void:
	set_hour(hour + direction * scrub_hours_per_second * real_seconds)


## Sets the time of day (wrapped into [0, 24)) and updates the sky.
func set_hour(value: float) -> void:
	hour = fposmod(value, 24.0)
	update()


func latitude() -> float:
	return deg_to_rad(latitude_degrees)


func declination() -> float:
	return SolarPosition.declination(day_of_year)


## Hours of today's sunrise and sunset (solar time, disc center).
func sunrise_hour() -> float:
	return SolarPosition.sunrise_hour(latitude(), declination())


func sunset_hour() -> float:
	return SolarPosition.sunset_hour(latitude(), declination())


## Q: What fraction of a disc of angular radius a stands above the
##    horizon when its center is at elevation e?
## A: The exact answer is the area of a circle's segment; a smoothstep from
##    -a to +a has the same end values (0 and 1) and the same value at
##    e = 0 (one half), which is all the fade of the light needs.
static func disc_fraction(elevation: float, radius: float) -> float:
	return smoothstep(-radius, radius, elevation)


## Recomputes the directions, the light and the sky's uniforms for `hour`.
func update() -> void:
	var start := Time.get_ticks_usec()
	var h := SolarPosition.hour_angle(hour)
	sun_direction = SolarPosition.direction(latitude(), declination(), h)
	moon_direction = -sun_direction
	sun_elevation = SolarPosition.elevation(latitude(), declination(), h)
	moon_elevation = -sun_elevation
	var radius := deg_to_rad(disc_radius_degrees)
	if atmosphere != null:
		sun_transmittance = atmosphere.transmittance_toward(sun_elevation, transmittance_steps) * disc_fraction(sun_elevation, radius)
		moon_transmittance = atmosphere.transmittance_toward(moon_elevation, transmittance_steps) * disc_fraction(moon_elevation, radius)
	key_body = Body.SUN if sun_elevation > -radius else Body.MOON
	_write_light()
	_write_sky()
	update_microseconds = Time.get_ticks_usec() - start


## The light's color and energy for the body it shows (also when
## `light` is unset; the tests read it). The color is linear: the
## transmittance times the body's linear color. _write_light() encodes it
## before the light receives it.
func light_color() -> Color:
	var t := sun_transmittance if key_body == Body.SUN else moon_transmittance
	var c := sun_color if key_body == Body.SUN else moon_color
	return Color(c.r * t.x, c.g * t.y, c.b * t.z)


func light_energy() -> float:
	return sun_energy if key_body == Body.SUN else moon_energy


## Direction toward the body the light shows.
func key_direction() -> Vector3:
	return sun_direction if key_body == Body.SUN else moon_direction


## Q: How is a DirectionalLight3D pointed?
## A: It shines along its local -z axis, so its basis z must point toward
##    the body. Basis.looking_at(target) builds a basis whose -z points at
##    target; looking at -direction gives +z toward the body. The second
##    argument is the "up" hint; it must not be parallel to the direction,
##    so near the zenith north is used instead of up.
##
## Q: Why is the color encoded with linear_to_srgb()?
## A: Godot treats DirectionalLight3D.light_color as an sRGB color and
##    decodes it to linear before lighting. Measured (README section 3.5):
##    a light_color of 0.5 lights a white surface to 0.214, which is
##    srgb_to_linear(0.5). light_color() is already linear, so it is
##    encoded here, and the renderer's decoding returns it unchanged.
func _write_light() -> void:
	if light == null:
		return
	var toward := key_direction()
	var up := Vector3.UP if absf(toward.y) < 0.999 else Vector3(0.0, 0.0, -1.0)
	light.global_basis = Basis.looking_at(-toward, up)
	light.light_color = light_color().linear_to_srgb()
	light.light_energy = light_energy()


func _write_sky() -> void:
	if sky_material == null:
		return
	_set_uniform("sun_direction", sun_direction)
	_set_uniform("sun_energy", sun_energy)
	_set_uniform("sun_color", sun_color)
	_set_uniform("moon_direction", moon_direction)
	_set_uniform("moon_energy", moon_energy)
	_set_uniform("moon_color", moon_color)
	var radius := deg_to_rad(disc_radius_degrees)
	_set_uniform("sun_angular_radius", radius)
	_set_uniform("moon_angular_radius", radius)


## Q: Why compare a uniform with its stored value before writing it?
## A: Each set_shader_parameter() marks the material as changed, and a
##    changed sky material makes Godot render the radiance cubemap again,
##    even when the new value equals the old one. With the clock stopped
##    every value stays the same, nothing is written, and the cubemap is
##    rendered once (README section 3.6).
func _set_uniform(uniform_name: String, value: Variant) -> void:
	if sky_material.get_shader_parameter(uniform_name) != value:
		sky_material.set_shader_parameter(uniform_name, value)


func _write_atmosphere() -> void:
	if sky_material == null or atmosphere == null:
		return
	var parameters := atmosphere.shader_parameters()
	for key in parameters:
		sky_material.set_shader_parameter(key, parameters[key])


## A changed atmosphere (an edit in the Remote inspector) changes both the
## sky and the light's color.
func _on_atmosphere_changed() -> void:
	_write_atmosphere()
	update()
