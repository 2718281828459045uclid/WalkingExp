class_name UiThemeBuilder
extends RefCounted
## Builds the game's Theme in code (Lesson 33, README section 3.1).
##
## How the files relate:
##   UiThemeBuilder (this file)        build() returns a new Theme
##   tools/ui_theme.sh                 runs tools/godot/ui_theme.gd, which
##                                     calls build() and saves the result
##                                     with ResourceSaver as
##                                     game/data/ui/walkingexp_theme.tres
##   scenes/ui/pause_menu.tscn,        assign that .tres to the `theme`
##   scenes/ui/themed_dialogue_box.tscn,  property of their top Control
##   scenes/lessons/33_minimal_ui.tscn    (each HUD label carries it)
##   tests/test_33_menu_scene.gd       checks that the saved file and
##                                     build() agree, so a change here
##                                     needs a new run of tools/ui_theme.sh
##
## A Theme is a table of values looked up by (item name, type name):
##
##   theme.get_stylebox("normal", "Button")      a Button's background
##   theme.get_color("font_color", "Label")      a Label's text color
##   theme.get_font_size("font_size", "Label")   a Label's text size
##
## A type variation is a type name of its own with a base type. A Label
## whose theme_type_variation is "HudLabel" looks up "HudLabel" first and
## falls back to "Label" for items the variation does not set. Variations
## can stack: "HudLabelSmall" has the base "HudLabel".
##
## Q: Where does a Control find its theme?
## A: It walks up its parents while they are Controls (or the Window at
##    the top) and takes the first `theme` it meets. A CanvasLayer is
##    neither, so the walk stops at it: the HUD labels, children of the
##    HUD CanvasLayer, each need the theme themselves (measured: a theme
##    on the root Window reached a Label that is a child of the root but not
##    one under a CanvasLayer). Items the theme lacks come from the project
##    theme (none here) and then Godot's default theme.
##
## Q: Why build the theme in code and not in the editor's theme editor?
## A: Both produce the same .tres. Here every value sits on one page with
##    the reason for it, and a test can compare the saved file with the
##    code. The theme editor (open the .tres in the Inspector) shows the
##    result and is the place to try values by eye (Tweak T1).

## Type variations defined here. Each maps to its base type.
const VARIATIONS := {
	&"HudLabel": &"Label",
	&"HudLabelSmall": &"HudLabel",
	&"MenuTitle": &"Label",
	&"MenuSection": &"Label",
	&"MenuRowLabel": &"Label",
	&"MenuRowLabelFocused": &"MenuRowLabel",
	&"MenuValue": &"Label",
	&"MenuHint": &"Label",
	&"MenuPanel": &"PanelContainer",
	&"MenuDim": &"Panel",
	&"DialoguePanel": &"PanelContainer",
	&"DialogueSpeaker": &"Label",
	&"DialogueHint": &"Label",
}
## The custom type that ResponsePlot reads its colors from.
const PLOT_TYPE := &"ResponsePlot"

## The palette: dark warm grays, a sand accent (the dialogue box border of
## Lesson 32), off-white text.
const INK := Color(0.07, 0.065, 0.06)
const PANEL := Color(0.07, 0.065, 0.06, 0.97)
const RAISED := Color(0.14, 0.13, 0.115, 0.95)
const RAISED_HOVER := Color(0.2, 0.18, 0.15, 0.95)
const ACCENT := Color(0.78, 0.63, 0.38)
const TEXT := Color(0.93, 0.91, 0.87)
const TEXT_MUTED := Color(0.65, 0.63, 0.6)

const FONT_SIZE := 16
const SMALL_FONT_SIZE := 14
const HINT_FONT_SIZE := 13
const TITLE_FONT_SIZE := 26


static func build() -> Theme:
	var theme := Theme.new()
	var fonts := _fonts()
	theme.default_font = fonts["text"]
	theme.default_font_size = FONT_SIZE
	for variation in VARIATIONS:
		theme.set_type_variation(variation, VARIATIONS[variation])
	_labels(theme, fonts)
	_buttons(theme)
	_panels(theme)
	_sliders(theme)
	_text(theme, fonts)
	_plot(theme)
	return theme


## Three fonts, all resources inside the theme (no font file in assets):
##   text    a SystemFont: the first of the names that the operating system
##           has; Godot's built-in font when it has none of them
##   title   a FontVariation of `text`, emboldened by a synthetic stroke
##   numbers a SystemFont of fixed-width faces, so that a value such as
##           0.12 -> 0.95 keeps its width while its digits change
##
## Q: Why system fonts, which differ between machines?
## A: They need no font file and no license check. The cost is that the
##    menus look different on another system; an exported game
##    that must look the same everywhere ships a FontFile instead
##    (Exercise E5).
static func _fonts() -> Dictionary:
	var text := SystemFont.new()
	text.font_names = PackedStringArray(["Helvetica Neue", "Helvetica", "Arial", "Noto Sans", "DejaVu Sans", "sans-serif"])
	var title := FontVariation.new()
	title.base_font = text
	title.variation_embolden = 0.6
	title.spacing_glyph = 1
	var numbers := SystemFont.new()
	numbers.font_names = PackedStringArray(["Menlo", "Monaco", "Consolas", "DejaVu Sans Mono", "monospace"])
	return {"text": text, "title": title, "numbers": numbers}


static func _labels(theme: Theme, fonts: Dictionary) -> void:
	theme.set_color("font_color", "Label", TEXT)
	# HUD labels: the translucent box and black outline that every lesson
	# label carried as overrides since Lesson 03, now in one place.
	var hud := _box(Color(INK, 0.62), 8, 6)
	hud.set_corner_radius_all(3)
	theme.set_stylebox("normal", "HudLabel", hud)
	theme.set_color("font_outline_color", "HudLabel", Color.BLACK)
	theme.set_constant("outline_size", "HudLabel", 4)
	theme.set_font_size("font_size", "HudLabelSmall", SMALL_FONT_SIZE)

	theme.set_font("font", "MenuTitle", fonts["title"])
	theme.set_font_size("font_size", "MenuTitle", TITLE_FONT_SIZE)
	theme.set_color("font_color", "MenuTitle", ACCENT)
	theme.set_color("font_color", "MenuSection", ACCENT)
	theme.set_font_size("font_size", "MenuSection", SMALL_FONT_SIZE)
	theme.set_color("font_color", "MenuRowLabel", TEXT_MUTED)
	theme.set_color("font_color", "MenuRowLabelFocused", TEXT)
	theme.set_font("font", "MenuValue", fonts["numbers"])
	theme.set_font_size("font_size", "MenuValue", SMALL_FONT_SIZE)
	theme.set_font_size("font_size", "MenuHint", HINT_FONT_SIZE)
	theme.set_color("font_color", "MenuHint", TEXT_MUTED)

	theme.set_color("font_color", "DialogueSpeaker", Color(0.9, 0.74, 0.45))
	theme.set_font_size("font_size", "DialogueHint", HINT_FONT_SIZE)
	theme.set_color("font_color", "DialogueHint", TEXT_MUTED)


## Buttons and check buttons share one set of boxes.
##
## Q: Why does the focus box draw no background?
## A: Godot draws the "focus" box over the normal, hover or pressed box of
##    the focused control. A frame with no fill marks the focused control
##    for the keyboard and the gamepad without hiding its state below.
static func _buttons(theme: Theme) -> void:
	var normal := _box(RAISED, 14, 6)
	normal.set_border_width_all(1)
	normal.border_color = Color(ACCENT, 0.35)
	normal.set_corner_radius_all(4)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = RAISED_HOVER
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(ACCENT, 0.45)
	var disabled := normal.duplicate() as StyleBoxFlat
	disabled.bg_color = Color(RAISED, 0.5)
	var focus := StyleBoxFlat.new()
	focus.draw_center = false
	focus.set_border_width_all(2)
	focus.border_color = ACCENT
	focus.set_corner_radius_all(4)
	focus.set_expand_margin_all(2)
	for type in [&"Button", &"CheckButton"]:
		theme.set_stylebox("normal", type, normal)
		theme.set_stylebox("hover", type, hover)
		theme.set_stylebox("pressed", type, pressed)
		theme.set_stylebox("disabled", type, disabled)
		theme.set_stylebox("focus", type, focus)
		theme.set_color("font_color", type, TEXT)
		theme.set_color("font_hover_color", type, TEXT)
		theme.set_color("font_pressed_color", type, TEXT)
		theme.set_color("font_focus_color", type, TEXT)
		theme.set_color("font_disabled_color", type, TEXT_MUTED)
	theme.set_stylebox("hover_pressed", &"CheckButton", pressed)


static func _panels(theme: Theme) -> void:
	var menu := _box(PANEL, 24, 18)
	menu.set_border_width_all(2)
	menu.border_color = Color(ACCENT, 0.9)
	menu.set_corner_radius_all(6)
	theme.set_stylebox("panel", "MenuPanel", menu)
	theme.set_stylebox("panel", "MenuDim", _box(Color(0, 0, 0, 0.6), 0, 0))
	# The dialogue panel of Lesson 32 (dialogue_box.tscn), moved here.
	var dialogue := _box(Color(INK, 0.9), 20, 14)
	dialogue.content_margin_bottom = 12
	dialogue.set_border_width_all(2)
	dialogue.border_color = Color(ACCENT, 0.9)
	dialogue.set_corner_radius_all(6)
	theme.set_stylebox("panel", "DialoguePanel", dialogue)
	theme.set_stylebox("panel", "ScrollContainer", StyleBoxEmpty.new())
	var track := _box(Color(TEXT, 0.08), 0, 0)
	track.content_margin_left = 4
	track.content_margin_right = 4
	theme.set_stylebox("scroll", "VScrollBar", track)
	var grabber := _box(Color(ACCENT, 0.5), 4, 4)
	grabber.set_corner_radius_all(3)
	theme.set_stylebox("grabber", "VScrollBar", grabber)
	var grabber_lit := grabber.duplicate() as StyleBoxFlat
	grabber_lit.bg_color = ACCENT
	theme.set_stylebox("grabber_highlight", "VScrollBar", grabber_lit)
	theme.set_stylebox("grabber_pressed", "VScrollBar", grabber_lit)


## A slider is three boxes: the track ("slider"), the filled part left of
## the grabber ("grabber_area"), and that part while the slider is hovered
## or focused ("grabber_area_highlight"). The track's top and bottom
## content margins set its thickness.
static func _sliders(theme: Theme) -> void:
	var track := _box(Color(TEXT, 0.15), 0, 3)
	track.set_corner_radius_all(3)
	var filled := _box(Color(ACCENT, 0.6), 0, 3)
	filled.set_corner_radius_all(3)
	var lit := _box(ACCENT, 0, 3)
	lit.set_corner_radius_all(3)
	theme.set_stylebox("slider", "HSlider", track)
	theme.set_stylebox("grabber_area", "HSlider", filled)
	theme.set_stylebox("grabber_area_highlight", "HSlider", lit)


## The dialogue text (RichTextLabel) and its bold face.
static func _text(theme: Theme, fonts: Dictionary) -> void:
	theme.set_color("default_color", "RichTextLabel", TEXT)
	var bold := FontVariation.new()
	bold.base_font = fonts["text"]
	bold.variation_embolden = 0.8
	theme.set_font("bold_font", "RichTextLabel", bold)


## Items of a type that is not a Godot class: ResponsePlot reads them with
## get_theme_color(name, "ResponsePlot").
static func _plot(theme: Theme) -> void:
	theme.set_color("background", PLOT_TYPE, Color(0, 0, 0, 0.35))
	theme.set_color("grid", PLOT_TYPE, Color(TEXT, 0.12))
	theme.set_color("diagonal", PLOT_TYPE, Color(TEXT, 0.3))
	theme.set_color("deadzone", PLOT_TYPE, Color(0.85, 0.3, 0.2, 0.22))
	theme.set_color("curve", PLOT_TYPE, ACCENT)
	theme.set_color("marker", PLOT_TYPE, Color(0.55, 0.85, 1.0))
	theme.set_color("text", PLOT_TYPE, TEXT_MUTED)
	theme.set_font_size("font_size", PLOT_TYPE, 12)


static func _box(color: Color, margin_x: float, margin_y: float) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.content_margin_left = margin_x
	box.content_margin_right = margin_x
	box.content_margin_top = margin_y
	box.content_margin_bottom = margin_y
	return box
