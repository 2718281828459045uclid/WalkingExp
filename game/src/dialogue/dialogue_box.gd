class_name DialogueBox
extends Control
## The text box of Lesson 32: a panel at the bottom of the screen with a
## speaker label, the line's text revealed at a rate, and one button per
## choice. Scene: scenes/ui/dialogue_box.tscn.
##
## How the files relate (README section 3.5):
##   DialogueRunner ──line_started(id, line)──▶ open_line(): text, speaker,
##                  ──dialogue_ended─────────▶ close()      reveal from 0
##   this box ──advance()───▶ runner    on ui_accept after the reveal
##            ──choose(i)───▶ runner    when choice button i is pressed
##            ──characters_revealed(from, to, skipped)──▶ DialogueSound (blips)
##            ──choices_shown(count) / choices_hidden──▶ lesson root
##                                      (holds the player's movement)
##
## Node layout (scenes/ui/dialogue_box.tscn):
##   DialogueBox (Control, full screen, ignores the mouse)
##     Panel (PanelContainer)   anchored to the bottom edge, 15 %..85 % of
##                              the width; grows upward when its contents
##                              need more height than its offsets give
##       Rows (VBoxContainer)
##         Speaker (Label)
##         Text (RichTextLabel)  BBCode on, fit_content: as tall as the text
##         Choices (VBoxContainer)  buttons made per line
##         Hint (Label)          which key does what now
##
## Input (README section 3.6). The box uses Godot's built-in action
## ui_accept (Enter, keypad Enter, Space; the project adds gamepad A). Each of
## these keys also belongs to a gameplay action: Enter to step_flow
## (Lesson 23), keypad Enter to play_voice_line (29), Space to
## cycle_flow_view (24), A to cycle_slice_view (07). Every lesson root reads
## its keys in _unhandled_input(). While the box is open, its own
## _unhandled_input() handles ui_accept and marks the UI actions handled, so
## they never reach the gameplay readers. _unhandled_input() runs in
## reverse depth-first order (measured: last child first, its parent last),
## and the box sits in the last node of the scene, so it is asked before
## the player and the scene root. Closed, it lets every event pass.

## The whole line is visible, by time or by ui_accept. Once per line.
signal reveal_finished(id: StringName)
## Visible characters went from `from` to `to` (both counts, tags
## excluded). `skipped` is true when ui_accept cut the reveal short.
signal characters_revealed(from: int, to: int, skipped: bool)
signal choices_shown(count: int)
signal choices_hidden()

## UI actions the box keeps from gameplay while it is open. Each shares a
## key or button with a gameplay action (README P6).
const HELD_ACTIONS: Array[StringName] = [&"ui_accept", &"ui_select", &"ui_up", &"ui_down", &"ui_left", &"ui_right"]

@export var runner: DialogueRunner
## Reveal rate, characters per second (tags excluded). 0: whole lines.
@export var characters_per_second := 30.0

## The line on screen (empty id while closed).
var line_id: StringName = &""
var line: DialogueLine
var revealing := false
## Seconds since the line opened, the reveal's clock.
var elapsed := 0.0
## RichTextLabel.get_total_character_count() of the line.
var total_characters := 0
var visible_count := 0
## Counters for the HUD and the tests.
var accepts := 0
var held_events := 0

@onready var _panel: PanelContainer = %Panel
@onready var _speaker: Label = %Speaker
@onready var _text: RichTextLabel = %Text
@onready var _choices: VBoxContainer = %Choices
@onready var _hint: Label = %Hint
var _buttons: Array[Button] = []


func _ready() -> void:
	hide()
	if runner != null:
		runner.line_started.connect(open_line)
		runner.dialogue_ended.connect(_on_dialogue_ended)


func is_open() -> bool:
	return visible and line != null


func choice_buttons() -> Array[Button]:
	return _buttons


func panel() -> PanelContainer:
	return _panel


func text_label() -> RichTextLabel:
	return _text


## Shows a line and starts its reveal (connected to runner.line_started).
func open_line(id: StringName, new_line: DialogueLine) -> void:
	_clear_choices()
	line_id = id
	line = new_line
	_speaker.text = new_line.speaker
	_speaker.visible = new_line.speaker != ""
	_text.text = new_line.text
	# Q: Why reset visible_characters by hand?
	# A: Setting `text` keeps the old count (measured: a count of 5 stays 5
	#    after new text). The reveal starts from 0 for every line.
	_text.visible_characters = 0
	# Q: Why ask the label for the total instead of using text.length()?
	# A: text.length() counts the BBCode tags; the label counts what it
	#    draws, and visible_characters counts the same things. The label
	#    parses the BBCode when `text` is set, so the total is ready on the
	#    next line, inside or outside the tree.
	total_characters = _text.get_total_character_count()
	visible_count = 0
	elapsed = 0.0
	revealing = true
	show()
	_hint.text = "[Enter / A] show all"
	if total_characters == 0 or characters_per_second <= 0.0:
		_set_visible_count(total_characters, false)
		_finish_reveal()


## Hides the box (connected to runner.dialogue_ended).
func close() -> void:
	_clear_choices()
	line_id = &""
	line = null
	revealing = false
	hide()


## The ui_accept action: during the reveal, show the whole line; after it,
## advance a line without choices. With choices on screen the focused
## button takes the key, and this does nothing. Returns whether it acted.
func accept() -> bool:
	if not is_open():
		return false
	accepts += 1
	if revealing:
		_set_visible_count(total_characters, true)
		_finish_reveal()
		return true
	if not _buttons.is_empty():
		return false
	return runner != null and runner.advance()


## The parsed text of the line (no tags): the characters the counts refer to.
func parsed_text() -> String:
	return _text.get_parsed_text()


func _process(delta: float) -> void:
	if not revealing:
		return
	elapsed += delta
	_set_visible_count(Typewriter.visible_count(elapsed, characters_per_second, total_characters), false)
	if visible_count >= total_characters:
		_finish_reveal()


func _unhandled_input(event: InputEvent) -> void:
	if not is_open():
		return
	var held := false
	for action in HELD_ACTIONS:
		if event.is_action(action):
			held = true
			break
	if not held:
		return
	# Q: Why handle ui_accept here and not in the buttons alone?
	# A: A Button presses itself on ui_accept but does not mark the event
	#    handled (measured in Godot 4.6.2: the Enter that pressed a focused
	#    Button still reached _unhandled_input). Without this line Enter
	#    would pick a choice and also take a flow step (Lesson 23).
	# Q: Why only a press without echo?
	# A: A held key repeats; each repeat is a press with echo set. Echoes
	#    would race through the conversation.
	if event.is_action_pressed(&"ui_accept"):
		accept()
	held_events += 1
	get_viewport().set_input_as_handled()


func _set_visible_count(count: int, skipped: bool) -> void:
	if count == visible_count:
		return
	var from := visible_count
	visible_count = count
	_text.visible_characters = count
	characters_revealed.emit(from, count, skipped)


func _finish_reveal() -> void:
	revealing = false
	# -1: every character, also those added by a later edit of the text.
	_text.visible_characters = -1
	var choices := runner.available_choices() if runner != null else ([] as Array[DialogueChoice])
	if choices.is_empty():
		_hint.text = "[Enter / A] next" if line.next != &"" else "[Enter / A] close"
	else:
		_show_choices(choices)
	reveal_finished.emit(line_id)


func _show_choices(choices: Array[DialogueChoice]) -> void:
	for i in choices.size():
		var button := Button.new()
		button.text = choices[i].text
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.focus_mode = Control.FOCUS_ALL
		button.pressed.connect(_on_choice_pressed.bind(i))
		_choices.add_child(button)
		_buttons.append(button)
	# Q: Why set the first and last neighbors by hand?
	# A: Without them ui_down on the last button stays put (measured). With
	#    them the focus wraps around: down from the last goes to the first.
	var count := _buttons.size()
	for i in count:
		_buttons[i].focus_neighbor_top = _buttons[i].get_path_to(_buttons[(i - 1 + count) % count])
		_buttons[i].focus_neighbor_bottom = _buttons[i].get_path_to(_buttons[(i + 1) % count])
	_buttons[0].grab_focus()
	_hint.text = "[Up / Down] choose  [Enter / A] pick"
	choices_shown.emit(count)


func _clear_choices() -> void:
	if _buttons.is_empty():
		return
	for button in _buttons:
		# Q: Why queue_free() and not free()?
		# A: This runs inside a button's `pressed` signal (the choice leads
		#    to the next line, which clears the choices). Freeing the
		#    emitter during its own signal is an error; queue_free() frees
		#    it at the end of the frame.
		button.release_focus()
		_choices.remove_child(button)
		button.queue_free()
	_buttons.clear()
	choices_hidden.emit()


func _on_choice_pressed(index: int) -> void:
	if runner != null:
		runner.choose(index)


func _on_dialogue_ended(_graph: DialogueGraph, _last_id: StringName) -> void:
	close()
