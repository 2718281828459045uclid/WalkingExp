extends "res://src/lessons/dialogue_boxes.gd"
## Root script of scenes/lessons/33_minimal_ui.tscn, the last lesson scene.
##
## Extends src/lessons/dialogue_boxes.gd (Lesson 32), so every key of
## the Lesson 32 scene still works, with two exceptions: Escape and
## gamepad Back open the pause menu. Escape through the menu still frees
## the mouse (the job of release_mouse); Back no longer cycles the
## terrain's debug view, and Tab still cycles it. The scene is the
## Lesson 32 scene with:
##   Player              scenes/settings_player.tscn (SettingsPlayer: look
##                       sensitivity and inversion)
##   HUD labels          the theme data/ui/walkingexp_theme.tres and the
##                       type variation HudLabel in place of their
##                       per-label overrides
##   DialogueLayer/      scenes/ui/themed_dialogue_box.tscn: Lesson 32's
##     DialogueBox       box with its styles moved into the theme
##   Settings            GameSettings (src/ui/game_settings.gd)
##   HUD/MenuLabel       bottom right, right of LightLabel; shown with
##                       LightLabel (F7)
##   PauseLayer          CanvasLayer 3, process_mode ALWAYS, the last node,
##                       holding scenes/ui/pause_menu.tscn
##
## This script hands GameSettings copies of the Lesson 14 response
## resources and starts it. It adds no key of its own: the menu reads
## toggle_pause_menu (Escape, gamepad Back) itself.

@onready var _settings: GameSettings = $Settings
@onready var _pause_menu: PauseMenu = $PauseLayer/PauseMenu
@onready var _menu_label: Label = $HUD/MenuLabel


func _ready() -> void:
	super()
	if _settings == null:
		return
	# Q: Why copies of the responses?
	# A: walk_stick_response.tres, walk_stick_axial.tres and
	#    trigger_response.tres are loaded once and shared by every scene
	#    that names them. A slider that wrote into the shared objects
	#    would change Lessons 02-32 for the rest of the session, and tests
	#    that load several scenes would see the edit. The copies belong to
	#    this scene; the files and the cache keep their values.
	# Q: Why duplicate the curve by hand?
	# A: duplicate(true) copies sub-resources stored inside the file, but
	#    trigger_curve.tres is a file of its own: the copy kept the same
	#    Curve object (measured). start_slope rewrites that curve.
	var radial := _player.stick_response.duplicate() as StickResponse
	var axial := axial_stick_response.duplicate() as StickResponse
	_player.stick_response = radial
	_radial_stick_response = radial
	axial_stick_response = axial
	var trigger := _stance.trigger_response.duplicate() as TriggerResponse
	if trigger.curve != null:
		trigger.curve = trigger.curve.duplicate() as Curve
	_stance.trigger_response = trigger
	# Q: Why start the settings after super() and not in GameSettings'
	#    own _ready()?
	# A: Children are ready before their parent. The copies above, the bus
	#    layout (Lesson 29) and the camera's start direction (Lesson 17
	#    turns it with _rotate_camera(), which the look settings scale)
	#    are all set in the _ready() chain of this root. Starting here
	#    applies the saved values to the finished scene, and the start
	#    view stays the one of Lessons 17-32.
	_settings.start([radial, axial] as Array[StickResponse], trigger)
	_pause_menu.settings = _settings
	_update_hud()


func _update_hud() -> void:
	super()
	# The Lesson 01 line names Select and "Esc releases mouse"; in this
	# scene both keys open the menu.
	if _hud_label != null:
		_hud_label.text = _hud_label.text.replace("[Tab / Select]", "[Tab]").replace("Esc releases mouse", "Esc / Select: pause menu")
	if _menu_label == null or _settings == null:
		return
	_menu_label.visible = _light_label.visible
	if not _menu_label.visible:
		return
	var lines := PackedStringArray()
	lines.append("menu (Lesson 33): [Esc / Select]")
	lines.append(_settings.describe())
	_menu_label.text = "\n".join(lines)
