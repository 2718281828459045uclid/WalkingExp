class_name FieldWindReporter
extends SpatialAudioReporter
## Lesson 27: Lesson 06's SpatialAudioReporter, with /wind taken from the
## scene's wind field at the listener instead of from the player's height.
##
## How the files control each other:
##   SpatialAudioReporter (Lesson 06)   sends /emitter/kind, /emitter/pos
##                     and /wind strength az; computes the strength from
##                     its exports wind_base, wind_per_meter and the
##                     direction from wind_from. Unchanged.
##   wind (WindDriver) sample(listener position): the field's velocity
##   This subclass writes those three exports from the field before each
##   physics tick of the parent, so the parent's own code sends the field:
##     wind_from      = −w (the direction the wind comes from is opposite
##                      to its velocity)
##     wind_base      = clamp(|w| / full_speed, 0, 1)
##     wind_per_meter = 0 (no height term)
##   audio/supercollider/06_spatial_audio.scd   OSCdef(\wind) → \windBed,
##                     unchanged; its Lag (1 s) smooths the gusts
##   WindAudioReporter (/env/wind) sends what /wind cannot carry
##
## Q: Why set the parent's exports instead of overriding its send?
## A: _send_positions() of Lesson 06 builds one bundle with every emitter
##    and the wind. Overriding it would copy the emitter code. The exports
##    are the parent's inputs: written each tick, they make the parent send
##    the field, and Lesson 06's scene, which uses the parent alone, keeps
##    its height rule.

@export var wind: WindDriver
## The wind speed, m/s, that gives strength 1 (\windBed squares the
## strength: 0.5 at 6 m/s is a quarter of the full level).
@export var full_speed := 12.0

## The field's velocity at the listener at the last tick, world (x, z).
var field_velocity := Vector2.ZERO


func _physics_process(delta: float) -> void:
	if wind != null and listener != null:
		var s := wind.sample(listener.global_position)
		field_velocity = s.velocity
		wind_from = -Vector3(s.velocity.x, 0.0, s.velocity.y) if s.speed() > 1e-6 else wind_from
		wind_base = strength_of(s.speed(), full_speed)
		wind_per_meter = 0.0
	super(delta)


## The /wind strength for a wind speed: |w| / full speed, clamped to [0, 1].
static func strength_of(speed: float, full: float) -> float:
	return clampf(speed / full, 0.0, 1.0)
