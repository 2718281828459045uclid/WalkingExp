class_name FocusChain
extends RefCounted
## Keyboard and gamepad focus through a list of controls, in order, with
## wrap-around (Lesson 33, README section 3.6).
##
## How the files relate:
##   PauseMenu, SettingsMenu   call link() on their buttons, sliders and
##                             check buttons after building them
##   tests                     call walk() to follow the chain without
##                             sending key events
##
## Godot moves the focus on ui_up / ui_down / ui_left / ui_right by
## focus_neighbor_top / _bottom / _left / _right when they are set, and by
## a search for the nearest control in that direction when they are not.
## On Tab and Shift+Tab (ui_focus_next / ui_focus_prev) it uses
## focus_next / focus_previous. link() sets the top, bottom, next and
## previous neighbors along the list, so the order is the list's order
## whatever the layout, and the last control leads back to the first. The
## left and right neighbors point at the control itself.
##
## Q: Why not rely on the search?
## A: It found nothing below a slider whose neighbors were not set
##    (measured: ui_down left the focus where it was), and it cannot wrap
##    from the bottom of a list to its top. Lesson 32's choice buttons set
##    their neighbors for the same reason.
##
## Q: Why do Left and Right point at the control itself?
## A: A focused HSlider takes ui_left and ui_right to change its value by
##    one step, before the viewport would move the focus, so for a slider
##    the left and right neighbors are never read. On a CheckButton or a
##    Button nothing takes them, and an unset neighbor starts the search:
##    Right on the settings page's "Invert horizontal" found the
##    sensitivity slider of the row above, and a second Right moved that
##    slider (measured). A neighbor that is the control itself keeps the
##    focus where it is. A page whose buttons sit side by side sets their
##    left and right neighbors after link().


## Links `controls` top to bottom. With `wrap`, down from the last goes
## to the first and up from the first to the last; without it, the ends
## point at themselves. Left and right point at each control itself.
static func link(controls: Array[Control], wrap := true) -> void:
	var count := controls.size()
	for i in count:
		var control := controls[i]
		var previous := controls[(i - 1 + count) % count] if (wrap or i > 0) else control
		var next := controls[(i + 1) % count] if (wrap or i < count - 1) else control
		control.focus_mode = Control.FOCUS_ALL
		control.focus_neighbor_top = control.get_path_to(previous)
		control.focus_neighbor_bottom = control.get_path_to(next)
		control.focus_previous = control.get_path_to(previous)
		control.focus_next = control.get_path_to(next)
		control.focus_neighbor_left = control.get_path_to(control)
		control.focus_neighbor_right = control.get_path_to(control)


## The controls met by following focus_neighbor_bottom from `start`,
## `steps` times; the first entry is `start`. A missing neighbor ends the
## walk early.
static func walk(start: Control, steps: int) -> Array[Control]:
	var out: Array[Control] = [start]
	var current := start
	for i in steps:
		if current.focus_neighbor_bottom.is_empty():
			break
		var next := current.get_node_or_null(current.focus_neighbor_bottom) as Control
		if next == null:
			break
		out.append(next)
		current = next
	return out
