extends "res://src/lessons/shadows_and_gi.gd"
## Root script of scenes/lessons/19_sky_and_time_of_day.tscn.
##
## Extends src/lessons/shadows_and_gi.gd (Lesson 18), so every key of
## the Lesson 18 scene still works. The scene adds two nodes and changes the
## Environment:
##   DayCycle    a DayCycle (src/sky/day_cycle.gd): the clock; moves the
##               Sun node (sun by day, moon by night) and writes the sky
##               shader's uniforms
##   HollowFog   a FogVolume with shaders/sky/hollow_fog.gdshader in the
##               hollow in front of the climbing face
##   Environment sky = data/sky/atmosphere_sky_material.tres; fog colored
##               by the sky (aerial perspective) and thicker low down
##               (height fog); volumetric fog on, with no global density
## This script adds:
##   /     next time scale (stopped, x60, x600, x3600)
##   , .   held: run time backward / forward, 2 hours per second
##   F10   next sky: the atmosphere shader, Godot's PhysicalSkyMaterial,
##         the ProceduralSkyMaterial of Lessons 03-18
##   ;     volumetric fog on / off
## and two lines on HUD/LightLabel.

const SKY_NAMES: Array[String] = ["atmosphere (Lesson 19)", "PhysicalSkyMaterial", "ProceduralSkyMaterial (Lesson 18)"]

## The skies F10 steps through, in the order of SKY_NAMES.
@export var sky_materials: Array[Material] = []

@onready var _day_cycle: DayCycle = $DayCycle

## Index into sky_materials of the sky in use.
var sky_index := 0


func _unhandled_input(event: InputEvent) -> void:
	super(event)
	if _day_cycle == null:
		return
	if event.is_action_pressed("cycle_time_scale"):
		_day_cycle.cycle_time_scale()
	elif event.is_action_pressed("cycle_sky_model"):
		cycle_sky()
	elif event.is_action_pressed("toggle_volumetric_fog"):
		_environment.volumetric_fog_enabled = not _environment.volumetric_fog_enabled


## Q: Why read the scrub keys here, every frame, and not in
##    _unhandled_input()?
## A: A scrub lasts as long as the key is held. _unhandled_input() sees the
##    press and the release (and key repeats at the keyboard's rate);
##    polling Input.get_action_strength() once per frame moves the clock by
##    an amount proportional to the frame's duration, whatever the repeat
##    rate. A key's strength is 1 while it is held and 0 otherwise.
func _process(delta: float) -> void:
	super(delta)
	if _day_cycle == null:
		return
	var direction := Input.get_action_strength("scrub_time_forward") - Input.get_action_strength("scrub_time_back")
	if direction != 0.0:
		_day_cycle.scrub(signf(direction), delta)


func cycle_sky() -> void:
	if sky_materials.is_empty():
		return
	sky_index = (sky_index + 1) % sky_materials.size()
	_environment.sky.sky_material = sky_materials[sky_index]


func _update_hud() -> void:
	super()
	if _day_cycle == null or _light_label == null:
		return
	var minutes := int(round(_day_cycle.hour * 60.0)) % (24 * 60)
	_light_label.text += "\ntime %02d:%02d, day %d, latitude %.1f°, sunrise %s, sunset %s   x%d   [/]   scrub [, .]\nsun %.1f° azimuth %.0f°   light: %s, linear color (%.2f, %.2f, %.2f) x %.2f   sky: %s   [F10]   volumetric fog: %s   [;]" % [
		minutes / 60,
		minutes % 60,
		int(_day_cycle.day_of_year),
		_day_cycle.latitude_degrees,
		_clock(_day_cycle.sunrise_hour()),
		_clock(_day_cycle.sunset_hour()),
		int(_day_cycle.time_scale()),
		rad_to_deg(_day_cycle.sun_elevation),
		rad_to_deg(SolarPosition.azimuth(_day_cycle.sun_direction)),
		DayCycle.BODY_NAMES[_day_cycle.key_body],
		_day_cycle.light_color().r,
		_day_cycle.light_color().g,
		_day_cycle.light_color().b,
		_day_cycle.light_energy(),
		SKY_NAMES[sky_index] if sky_index < SKY_NAMES.size() else str(sky_index),
		"on" if _environment.volumetric_fog_enabled else "off",
	]


## Q: Why clamp and not wrap, as the time of day does?
## A: On a polar day sunrise_hour() is 0 and sunset_hour() is 24. Wrapped,
##    24 would print as 00:00, a day of no length; clamped it prints 24:00.
static func _clock(h: float) -> String:
	var minutes := clampi(int(round(h * 60.0)), 0, 24 * 60)
	return "%02d:%02d" % [minutes / 60, minutes % 60]
