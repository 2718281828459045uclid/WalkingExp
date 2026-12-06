class_name BeatPulse
extends Control
## A HUD disc that flashes on every beat of SuperCollider's score
## (Lesson 28). It reads BeatFollower.pulse_value() each frame: the disc
## grows and brightens at the moment a beat sounds and fades with the
## follower's pulse_decay. The ring stays visible so the disc's place is
## known while no beat arrives.

@export var follower: BeatFollower
@export var radius: float = 14.0
@export var color := Color(1.0, 0.85, 0.35)
@export var ring := Color(1, 1, 1, 0.5)


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	var c := size * 0.5
	var value := follower.pulse_value() if follower != null else 0.0
	draw_arc(c, radius, 0.0, TAU, 32, ring, 2.0)
	if value > 0.01:
		draw_circle(c, radius * (0.35 + 0.65 * value), Color(color, value))
