class_name SettingsMenu
extends PanelContainer
## The settings page of the pause menu (Lesson 33, README section 3.5).
##
## How the files relate:
##   scenes/ui/pause_menu.tscn   holds this page (SettingsPage) with its
##                               fixed parts: title, an empty Rows box in
##                               a ScrollContainer, Reset and Back, two
##                               ResponsePlots
##   SettingsMenu (this file)    fills Rows with one row per setting of
##                               GameSettings.store, in the store's order,
##                               and links the focus through them
##   GameSettings                set_value() on every slider or check
##                               button change: the game changes at once
##   PauseMenu (pause_menu.gd)   shows the page, and shows its own page
##                               again on back_requested
##
## One row:
##   [Inner deadzone      ]  [=======o--------]  [0.12]
##    MenuRowLabel            HSlider            MenuValue
## A bool setting has a CheckButton in place of the slider and the value.
##
## Q: Why build the rows in code when the rest of the page is a scene?
## A: The rows follow the list in GameSettings. A new setting is one
##    define() line there and appears here with its range and label; a
##    row drawn by hand in the scene would be a second list to keep in
##    step with the first.

signal back_requested

## The settings shown. PauseMenu sets it before the page first opens.
var settings: GameSettings
## Every focusable control in focus order: the rows, then Reset and Back.
var focus_controls: Array[Control] = []
## "section/key" -> {control, value_label, name_label, spec}.
var rows := {}
## Joypad motion events of the left stick swallowed by _input().
var swallowed_stick_events := 0

@onready var _rows: VBoxContainer = %Rows
@onready var _scroll: ScrollContainer = %Scroll
@onready var _reset: Button = %Reset
@onready var _back: Button = %Back
@onready var _stick_plot: ResponsePlot = %StickPlot
@onready var _trigger_plot: ResponsePlot = %TriggerPlot

var _built := false


func _ready() -> void:
	_reset.pressed.connect(_on_reset_pressed)
	_back.pressed.connect(_on_back_pressed)
	# Q: Why follow_focus?
	# A: The rows are taller than the window. With follow_focus the scroll
	#    container scrolls to the control that takes the focus, so the
	#    keyboard and the gamepad reach the rows below the fold.
	_scroll.follow_focus = true


## Shows the page and focuses its first control. Builds the rows once.
func open() -> void:
	if not _built:
		build()
	refresh()
	show()
	if not focus_controls.is_empty():
		focus_controls[0].grab_focus()


## Creates the rows and plots from `settings`.
func build() -> void:
	for child in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()
	rows.clear()
	focus_controls.clear()
	var store := settings.store
	var titles := {
		&"stick": "Walk stick (Lessons 02, 14)",
		&"trigger": "Triggers (Lesson 14)",
		&"look": "Look",
		&"audio": "Audio (Lesson 29)",
		&"dialogue": "Dialogue (Lesson 32)",
	}
	for section in store.sections():
		var heading := Label.new()
		heading.text = titles.get(section, String(section))
		heading.theme_type_variation = &"MenuSection"
		_rows.add_child(heading)
		for spec in store.specs():
			if spec.section == section:
				_add_row(spec)
	focus_controls.append(_reset)
	focus_controls.append(_back)
	FocusChain.link(focus_controls)
	# Reset and Back sit side by side in one HBoxContainer, so Right on
	# Reset and Left on Back move between them. link() pointed the other
	# two sides at the buttons themselves.
	_reset.focus_neighbor_right = _reset.get_path_to(_back)
	_back.focus_neighbor_left = _back.get_path_to(_reset)
	# Q: Why scroll to the top when the first row takes the focus?
	# A: follow_focus scrolls only as far as the focused control needs.
	#    The first slider sits below the heading "Walk stick", so after a
	#    wrap from Back the heading stayed 23 px above the view (measured).
	focus_controls[0].focus_entered.connect(func() -> void: _scroll.set_deferred(&"scroll_vertical", 0))
	_setup_plots()
	_built = true


## Sets every row from the store without emitting the controls' signals.
func refresh() -> void:
	for id in rows:
		var row: Dictionary = rows[id]
		var spec: SettingsStore.Spec = row["spec"]
		var current: Variant = settings.value(spec.section, spec.key)
		if spec.is_bool:
			(row["control"] as CheckButton).set_pressed_no_signal(current)
		else:
			(row["control"] as HSlider).set_value_no_signal(current)
			(row["value_label"] as Label).text = spec.format % current
	_redraw_plots()


## The control of one setting (an HSlider or a CheckButton).
func control_for(section: StringName, key: StringName) -> Control:
	var row: Dictionary = rows.get("%s/%s" % [section, key], {})
	return row.get("control")


# Q: Why swallow the left stick here?
# A: Godot's ui_up / ui_down / ui_left / ui_right include the left stick.
#    On this page ui_left and ui_right move a focused slider. Pushing the
#    stick to watch the dot on the stick plot would move the focus and
#    the sliders. _input() runs before the GUI; marking the stick's motion
#    handled keeps it from the GUI, while Input.get_vector(), which the
#    plot polls, still sees the stick. The D-pad and the arrow keys move
#    through the page.
func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	var motion := event as InputEventJoypadMotion
	if motion != null and (motion.axis == JOY_AXIS_LEFT_X or motion.axis == JOY_AXIS_LEFT_Y):
		swallowed_stick_events += 1
		get_viewport().set_input_as_handled()


func _add_row(spec: SettingsStore.Spec) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 12)
	var name_label := Label.new()
	name_label.text = spec.label
	name_label.custom_minimum_size = Vector2(190, 0)
	name_label.theme_type_variation = &"MenuRowLabel"
	row.add_child(name_label)
	var value_label: Label = null
	var control: Control
	if spec.is_bool:
		var check := CheckButton.new()
		check.text = ""
		check.toggled.connect(_on_toggled.bind(spec))
		control = check
	else:
		var slider := HSlider.new()
		slider.min_value = spec.minimum
		slider.max_value = spec.maximum
		slider.step = spec.step
		slider.custom_minimum_size = Vector2(220, 24)
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		slider.value_changed.connect(_on_slider_changed.bind(spec))
		control = slider
	row.add_child(control)
	if not spec.is_bool:
		value_label = Label.new()
		value_label.custom_minimum_size = Vector2(80, 0)
		value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		value_label.theme_type_variation = &"MenuValue"
		row.add_child(value_label)
	# Q: How does the player see which row has the focus?
	# A: Buttons draw the theme's "focus" box. A slider marks its focus only
	#    by its brighter filled part, so the row's name label also switches
	#    to the type variation MenuRowLabelFocused while the slider holds
	#    the focus: a variation can change at run time like any property.
	control.focus_entered.connect(func() -> void: name_label.theme_type_variation = &"MenuRowLabelFocused")
	control.focus_exited.connect(func() -> void: name_label.theme_type_variation = &"MenuRowLabel")
	_rows.add_child(row)
	rows["%s/%s" % [spec.section, spec.key]] = {"control": control, "value_label": value_label, "name_label": name_label, "spec": spec}
	focus_controls.append(control)


func _setup_plots() -> void:
	var stick := settings.stick_response()
	if stick != null:
		_stick_plot.response = stick.shape
	_stick_plot.caption = "walk stick: |raw| -> speed"
	_stick_plot.live_input = func() -> float:
		return Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back", 0.0).length()
	var trigger := settings.trigger_response
	if trigger != null:
		_trigger_plot.response = trigger.apply
	_trigger_plot.caption = "triggers: raw -> shift"
	_trigger_plot.live_input = func() -> float:
		return maxf(Input.get_action_raw_strength(&"shift_weight_left"), Input.get_action_raw_strength(&"shift_weight_right"))


func _redraw_plots() -> void:
	var stick := settings.stick_response()
	if stick != null:
		_stick_plot.deadzones = Vector2(stick.inner_deadzone, stick.outer_deadzone)
	var trigger := settings.trigger_response
	if trigger != null:
		_trigger_plot.deadzones = Vector2(trigger.inner_deadzone, trigger.outer_deadzone)
	_stick_plot.queue_redraw()
	_trigger_plot.queue_redraw()


func _on_slider_changed(new_value: float, spec: SettingsStore.Spec) -> void:
	settings.set_value(spec.section, spec.key, new_value)
	var row: Dictionary = rows["%s/%s" % [spec.section, spec.key]]
	(row["value_label"] as Label).text = spec.format % settings.value(spec.section, spec.key)
	_redraw_plots()


func _on_toggled(pressed: bool, spec: SettingsStore.Spec) -> void:
	settings.set_value(spec.section, spec.key, pressed)


func _on_reset_pressed() -> void:
	settings.reset()
	refresh()


func _on_back_pressed() -> void:
	go_back()


## Saves the values and asks PauseMenu for its main page (Back, Escape,
## gamepad B).
func go_back() -> void:
	settings.save()
	back_requested.emit()
