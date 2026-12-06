class_name ResponsePlot
extends Control
## Draws a response curve (Lesson 02's StickResponse.shape() or Lesson
## 14's TriggerResponse.apply()), input on x, output on y, both from 0 to
## 1, and a dot at the live input (Lesson 33, README section 3.5).
##
## How the files relate:
##   SettingsMenu (settings_menu.gd)   sets `response` (a Callable that
##                                     maps a raw value to the shaped one),
##                                     `deadzones` and `live_input`, and
##                                     calls queue_redraw() when a setting
##                                     moves
##   GameSettings                      owns the StickResponse and
##                                     TriggerResponse copies the Callables
##                                     read, so the plot shows the values
##                                     the player is using
##   UiThemeBuilder                    the colors: items of the type
##                                     "ResponsePlot" in the theme
##
## _draw() runs when Godot redraws the control: after queue_redraw(), or
## when its size changes. It draws in the control's own coordinates,
## (0, 0) at the top left, y downward. The plot maps a point (u, v) of the
## unit square to
##
##   x = left + u · width        y = bottom - v · height
##
## so that v = 1 is at the top, as on paper.
##
##   1 +-----------------------+
##     |######            .-'' |   ###  deadzones (no output, or full)
##     |######         .-'     |   ---  the response
##     |######      .-'    ··  |   ···  the diagonal y = x, for reference
##     |######   .-'   ··      |    o   the live input on the curve
##     |######.-'  ··          |
##   0 +---------o-------------+
##     0       inner     outer 1

## Maps a raw input in [0, 1] to the output in [0, 1].
var response: Callable
## (inner, outer) deadzones, drawn as shaded bands below inner and above outer.
var deadzones := Vector2(0.0, 1.0)
## Returns the live raw input in [0, 1], or a negative number for none.
var live_input: Callable
## Text in the top left corner.
var caption := ""
## Number of straight pieces the curve is drawn with.
@export_range(8, 512) var segments := 96
## Inner margin in pixels around the unit square.
@export var margin := 10.0

var _last_live := -1.0


func _process(_delta: float) -> void:
	# Q: Why redraw from _process when the input moves?
	# A: Nothing tells the plot that a trigger moved: Input is polled. A
	#    redraw costs little, but only a change is worth one.
	# Q: Why is_visible_in_tree() and not `visible`?
	# A: `visible` is the plot's own flag, and it stays true when the
	#    settings page or the menu above it is hidden. PauseLayer processes
	#    always, so with `visible` the plot polled the stick during play
	#    (measured: it recorded 0.60 with the menu closed).
	#    is_visible_in_tree() is false when any ancestor is hidden.
	if not is_visible_in_tree() or not live_input.is_valid():
		return
	var live: float = live_input.call()
	if absf(live - _last_live) > 0.002:
		_last_live = live
		queue_redraw()


## The square the unit interval is drawn in, inside the margin.
func plot_rect() -> Rect2:
	return Rect2(Vector2(margin, margin), size - Vector2(2.0 * margin, 2.0 * margin))


## (u, v) in the unit square to the control's pixels.
func to_pixels(point: Vector2) -> Vector2:
	var rect := plot_rect()
	return Vector2(rect.position.x + point.x * rect.size.x, rect.end.y - point.y * rect.size.y)


## The curve as segments + 1 points (u, response(u)), u from 0 to 1.
func samples() -> PackedVector2Array:
	var points := PackedVector2Array()
	if not response.is_valid():
		return points
	for i in segments + 1:
		var u := float(i) / segments
		points.append(Vector2(u, float(response.call(u))))
	return points


func _draw() -> void:
	var rect := plot_rect()
	draw_rect(Rect2(Vector2.ZERO, size), _color(&"background"))
	# Grid lines every quarter.
	for i in 5:
		var f := i / 4.0
		draw_line(to_pixels(Vector2(f, 0.0)), to_pixels(Vector2(f, 1.0)), _color(&"grid"))
		draw_line(to_pixels(Vector2(0.0, f)), to_pixels(Vector2(1.0, f)), _color(&"grid"))
	# Deadzones: [0, inner] gives 0, [outer, 1] gives 1.
	var shade := _color(&"deadzone")
	draw_rect(Rect2(to_pixels(Vector2(0.0, 1.0)), Vector2(deadzones.x * rect.size.x, rect.size.y)), shade)
	draw_rect(Rect2(to_pixels(Vector2(deadzones.y, 1.0)), Vector2((1.0 - deadzones.y) * rect.size.x, rect.size.y)), shade)
	draw_dashed_line(to_pixels(Vector2.ZERO), to_pixels(Vector2.ONE), _color(&"diagonal"), 1.0, 4.0)

	var points := samples()
	if points.size() >= 2:
		var pixels := PackedVector2Array()
		for point in points:
			pixels.append(to_pixels(point))
		draw_polyline(pixels, _color(&"curve"), 2.0, true)

	var font := get_theme_default_font()
	var font_size := get_theme_font_size(&"font_size", UiThemeBuilder.PLOT_TYPE)
	if caption != "":
		draw_string(font, rect.position + Vector2(4.0, font_size + 2.0), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, _color(&"text"))

	if live_input.is_valid() and response.is_valid():
		var raw := clampf(float(live_input.call()), -1.0, 1.0)
		if raw >= 0.0:
			var shaped := float(response.call(raw))
			var dot := to_pixels(Vector2(raw, shaped))
			draw_line(to_pixels(Vector2(raw, 0.0)), dot, Color(_color(&"marker"), 0.4))
			draw_circle(dot, 4.0, _color(&"marker"))
			var readout := "%.2f -> %.2f" % [raw, shaped]
			draw_string(font, Vector2(rect.end.x - 96.0, rect.end.y - 6.0), readout, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, _color(&"marker"))


func _color(item: StringName) -> Color:
	return get_theme_color(item, UiThemeBuilder.PLOT_TYPE)
