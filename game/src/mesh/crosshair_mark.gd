class_name CrosshairMark
extends Control
## Four short ticks around an empty center (Lesson 21). The center stays
## open so that the picked vertex under it remains visible. The mark is
## drawn about the control's center; HalfedgeInspector.aim says where the
## lesson root places it.

@export var gap: float = 9.0
@export var tick_length: float = 7.0
@export var width: float = 2.0
@export var color := Color(1, 1, 1, 0.9)
@export var outline := Color(0, 0, 0, 0.8)


func _draw() -> void:
	var c := size * 0.5
	for d: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
		draw_line(c + d * gap, c + d * (gap + tick_length), outline, width + 2.0)
	for d: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
		draw_line(c + d * gap, c + d * (gap + tick_length), color, width)
