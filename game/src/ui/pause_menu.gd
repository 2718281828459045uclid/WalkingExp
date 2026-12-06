class_name PauseMenu
extends Control
## The pause menu: stops the game, frees the mouse, offers Resume,
## Settings and Quit (Lesson 33, README section 3.2).
##
## How the files relate:
##   scenes/ui/pause_menu.tscn   this Control and its two pages: MainPage
##                               (three buttons) and SettingsPage
##                               (SettingsMenu, settings_menu.gd)
##   PauseLayer (CanvasLayer 3,  the last node of the lesson scene, so
##     process_mode ALWAYS)      its _unhandled_input() runs first, and
##                               the menu keeps running while the tree is
##                               paused
##   GameSettings                handed to the settings page; saved when
##                               the menu closes
##   /root/Osc                   /game/pause i (1 paused, 0 running) to
##                               audio/supercollider/33_menu.scd
##
## What a pause stops. SceneTree.paused = true skips _process(),
## _physics_process() and the input callbacks of every node whose
## process_mode resolves to PAUSABLE (the default, inherited from the
## root), and turns the physics servers off. So the player, the reporters
## that send OSC from their ticks, the day cycle, the wind, the dialogue
## box and the AudioStreamPlayers stop. Nodes with PROCESS_MODE_ALWAYS
## (this menu, through its CanvasLayer) or WHEN_PAUSED keep running.
## Shader TIME does not stop: the water and the hollow's fog keep moving
## (README O3).
##
## Input. The action toggle_pause_menu holds Escape and gamepad Back.
## Escape is also release_mouse (Lesson 00) and ui_cancel; Back is also
## cycle_debug_view (Lesson 01). This menu reads them first: opening
## pauses the tree, which keeps the key from the pausable readers, and
## closing marks it handled. So in this scene Escape opens the menu (which
## frees the mouse) and Back no longer cycles the terrain's debug view
## (Tab still does).
## While the menu is open, ui_cancel (Escape, gamepad B) and
## toggle_pause_menu go back one page: settings -> main -> closed.

signal opened
signal closed

const PAUSE_ADDRESS := "/game/pause"

enum Page {CLOSED, MAIN, SETTINGS}

## The settings shown on the settings page.
@export var settings: GameSettings

var page := Page.CLOSED
var sender: OscSender
## The mouse mode before the menu opened; restored when it closes.
var mouse_mode_before := Input.MOUSE_MODE_CAPTURED
## The last mouse mode this menu asked for (headless runs report VISIBLE
## whatever is asked).
var requested_mouse_mode := Input.MOUSE_MODE_VISIBLE
## The control that held the focus before the menu opened (a choice
## button of Lesson 32's box, for example); it gets the focus back.
var focus_before: Control
var opens := 0
var pause_messages := 0

@onready var _main: Control = %MainPage
@onready var _settings_page: SettingsMenu = %SettingsPage
@onready var _resume: Button = %Resume
@onready var _settings_button: Button = %Settings
@onready var _quit: Button = %Quit


func _ready() -> void:
	if sender == null:
		sender = get_node_or_null("/root/Osc") as OscSender
	hide()
	_main.hide()
	_settings_page.hide()
	_resume.pressed.connect(_on_resume_pressed)
	_settings_button.pressed.connect(_on_settings_pressed)
	_quit.pressed.connect(_on_quit_pressed)
	_settings_page.back_requested.connect(show_main)
	FocusChain.link([_resume, _settings_button, _quit] as Array[Control])


func _exit_tree() -> void:
	# Q: Why unpause here?
	# A: The tree's pause belongs to the SceneTree, not to this scene. A
	#    scene freed while its menu is open (a test, a scene change) would
	#    leave the next scene paused.
	if is_open() and is_inside_tree():
		get_tree().paused = false


func is_open() -> bool:
	return page != Page.CLOSED


func buttons() -> Array[Button]:
	return [_resume, _settings_button, _quit]


func settings_page() -> SettingsMenu:
	return _settings_page


## Pauses the tree, frees the mouse, shows the main page.
func open() -> void:
	if is_open():
		return
	get_tree().paused = true
	mouse_mode_before = Input.mouse_mode
	focus_before = get_viewport().gui_get_focus_owner()
	_set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	show()
	opens += 1
	_send_pause(1)
	show_main()
	opened.emit()


## Saves the settings, hides the menu, runs the tree, captures the mouse.
func close() -> void:
	if not is_open():
		return
	if settings != null and settings.started:
		settings.save()
	page = Page.CLOSED
	_settings_page.hide()
	_main.hide()
	hide()
	get_tree().paused = false
	# Q: Why restore the earlier mode rather than always capture?
	# A: The game captures the mouse at the start (Lesson 00) and the menu
	#    opens from there, so this captures it again. A run that had freed
	#    the mouse on purpose (tools/godot/capture.gd frees it for
	#    screenshots) keeps it free.
	_set_mouse_mode(mouse_mode_before)
	# Q: Why give the focus back?
	# A: The menu's buttons took it, and hiding them left no control
	#    focused. Lesson 32's choice buttons move by focus neighbors, so
	#    after a pause during a choice ui_up and ui_down would find no
	#    focused button to start from.
	if is_instance_valid(focus_before) and focus_before.is_visible_in_tree():
		focus_before.grab_focus()
	focus_before = null
	_send_pause(0)
	closed.emit()


func show_main() -> void:
	var from_settings := page == Page.SETTINGS
	page = Page.MAIN
	_settings_page.hide()
	_main.show()
	# Q: Which button takes the focus?
	# A: Resume when the menu opens; Settings when the player comes back
	#    from the settings page, so that the focus returns where it was.
	(_settings_button if from_settings else _resume).grab_focus()


func show_settings() -> void:
	if settings == null or not settings.started:
		return
	page = Page.SETTINGS
	_main.hide()
	_settings_page.settings = settings
	_settings_page.open()


## One page back: settings -> main -> closed.
func back() -> void:
	match page:
		Page.SETTINGS:
			_settings_page.go_back()
		Page.MAIN:
			close()


func _unhandled_input(event: InputEvent) -> void:
	if not is_open():
		if event.is_action_pressed(&"toggle_pause_menu"):
			open()
			# Q: Does this mark matter when the tree is paused already?
			# A: Not for pausable nodes: Godot skips them for the rest of
			#    the event's trip once open() has paused the tree (measured:
			#    without the mark, Back still left the debug view alone).
			#    It keeps the key from nodes that run while paused.
			get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed(&"toggle_pause_menu") or event.is_action_pressed(&"ui_cancel"):
		back()
		# Q: And this one?
		# A: It matters. back() can close the menu, and close() runs the
		#    tree again inside this call; the rest of the trip would reach
		#    the player and the lesson root. Measured without it: Back
		#    that closed the menu also cycled the debug view, and Escape
		#    released the mouse that close() had just captured.
		get_viewport().set_input_as_handled()


func _on_resume_pressed() -> void:
	close()
	# Q: Why mark the event handled when a button closes the menu?
	# A: A focused Button presses on the release of ui_accept and does not
	#    mark the event handled (Lesson 32, measured). The tree runs again
	#    inside close(), so the release travels on to the lesson roots,
	#    now unpaused. Today no reader acts on a release of Enter, Space
	#    or A (measured: no flow step without this line); the mark keeps
	#    the release from a reader added later.
	get_viewport().set_input_as_handled()


func _on_settings_pressed() -> void:
	show_settings()


func _on_quit_pressed() -> void:
	if settings != null and settings.started:
		settings.save()
	get_tree().quit()


func _set_mouse_mode(mode: Input.MouseMode) -> void:
	requested_mouse_mode = mode
	Input.mouse_mode = mode


func _send_pause(value: int) -> void:
	if sender == null:
		return
	sender.send(PAUSE_ADDRESS, [value])
	pause_messages += 1
