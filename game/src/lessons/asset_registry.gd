extends "res://src/lessons/mix_and_space.gd"
## Root script of scenes/lessons/30_asset_registry.tscn.
##
## Extends src/lessons/mix_and_space.gd (Lesson 29), so every key of
## the Lesson 29 scene still works. The scene is the Lesson 29 scene with:
##   Assets          an AssetRegistry (src/assets/asset_registry.gd) with
##                   data/assets/asset_manifest.tres and three bindings;
##                   placed after every node it binds to, so their _ready()
##                   has run when it applies the bindings
##   Voice           a SwappableVoiceLine (src/mix/swappable_voice_line.gd)
##                   in place of the VoiceLine, so a new sample reaches its
##                   players
##   HUD/AssetLabel  below MixLabel, shown with LightLabel (F7)
## This script adds:
##   keypad +           reload every asset now
##   Shift+keypad +     pause or resume polling

@onready var _assets: AssetRegistry = $Assets
@onready var _asset_label: Label = $HUD/AssetLabel


func _unhandled_input(event: InputEvent) -> void:
	super(event)
	if _assets == null:
		return
	if event.is_action_pressed("reload_assets"):
		var key := event as InputEventKey
		if key != null and key.shift_pressed:
			_assets.hot_reload = not _assets.hot_reload
		else:
			_assets.reload_all()


func _update_hud() -> void:
	super()
	if _asset_label == null or _assets == null:
		return
	_asset_label.visible = _light_label.visible
	if not _asset_label.visible:
		return
	# Below MixLabel, as each lesson's label sits below the last one.
	_asset_label.position.y = _mix_label.position.y + _mix_label.size.y + 8.0
	var lines := ("assets (Lesson 30) [KP+] reload all [Shift+KP+] pause: " + _assets.describe()).split("\n")
	for i in range(1, lines.size()):
		lines[i] = "  " + lines[i]
	# As MixLabel (Lesson 29): with Lesson 24's view on, the first line only.
	_asset_label.text = lines[0] if _water_label.visible else "\n".join(lines)
	_asset_label.size.y = 0.0
