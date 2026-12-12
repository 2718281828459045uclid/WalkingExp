extends "res://src/lessons/editor_plugins.gd"
## Root script of scenes/lessons/32_dialogue_boxes.tscn.
##
## Extends src/lessons/editor_plugins.gd (Lesson 31), so every key of
## the Lesson 31 scene still works. The scene is the Lesson 31 scene with:
##   Cairn/Talk          a DialogueTrigger (src/dialogue/dialogue_trigger.gd)
##                       around the cairn: walking in starts
##                       data/dialogue/cairn_conversation.tres
##   Dialogue            a DialogueRunner: walks the graph, holds the flags
##   DialogueSound       the voice line or blips through Lesson 29's Voice
##   HUD/DialogueLabel   at the top right, shown with LightLabel (F7); the
##                       left column of labels has no room left in 720 px
##   DialogueLayer       a CanvasLayer above the HUD (layer 2) holding
##                       scenes/ui/dialogue_box.tscn
##
## This script is the glue between the game and the dialogue, made of
## signal connections (README section 3.9):
##   Climb.state_changed ──▶ runner.set_flag(&"climbed_face") when a climb
##                           starts (the sample graph has a line and a
##                           choice that read the flag)
##   box.choices_shown / choices_hidden, runner.dialogue_started /
##   dialogue_ended ──▶ MovementHold on the player, by hold_rule
## It adds no key: the box reads Godot's ui_accept (Enter, keypad Enter,
## Space; gamepad A added in project.godot).

## When the player's movement and stick look are held at 0.
enum HoldRule {
	NEVER,               ## Walk and look during the whole conversation.
	DURING_CHOICES,      ## Hold while choice buttons are on screen.
	WHOLE_CONVERSATION,  ## Hold from the first line to the end.
}

const CLIMB_FLAG := &"climbed_face"

@export var hold_rule: HoldRule = HoldRule.DURING_CHOICES

var movement_hold := MovementHold.new()

@onready var _runner: DialogueRunner = $Dialogue
@onready var _box: DialogueBox = $DialogueLayer/DialogueBox
@onready var _dialogue_sound: DialogueSound = $DialogueSound
@onready var _talk: DialogueTrigger = $Cairn/Talk
@onready var _dialogue_label: Label = $HUD/DialogueLabel


func _ready() -> void:
	super()
	if _runner == null or _box == null:
		return
	# Q: Why connect in code rather than in the editor's Node dock?
	# A: Both work; the editor saves its connections as [connection] lines in
	#    the .tscn. Here the connections are the lesson's subject, and code
	#    puts them on one page next to the rule they serve. Tweak T5 makes
	#    one in the editor.
	if _climb != null:
		_climb.state_changed.connect(_on_climb_state_changed)
	_runner.dialogue_started.connect(_on_dialogue_started)
	_runner.dialogue_ended.connect(_on_dialogue_ended)
	_box.choices_shown.connect(_on_choices_shown)
	_box.choices_hidden.connect(_on_choices_hidden)


func _exit_tree() -> void:
	movement_hold.release()


func _update_hud() -> void:
	super()
	if _dialogue_label == null or _runner == null:
		return
	_dialogue_label.visible = _light_label.visible
	if not _dialogue_label.visible:
		return
	# Q: Why short lines?
	# A: The label shares its rows (16 to 96 px) with the top of the left
	#    column. Those labels grow with their text and do not shrink; in the
	#    Lesson 32 scene the widest of them there is PlantLabel, which ends
	#    at 963 px (measured). The offsets put this label from 980 to
	#    1264 px in a 1280 px window, 284 px; a longer line grows it to the
	#    left. Its longest lines measure 256 px at font size 14 (on 'been_up'
	#    with the hold on), so they fit.
	var state := "'%s'" % _runner.current_id if _runner.is_running() else "idle"
	var lines := PackedStringArray()
	lines.append("dialogue (Lesson 32): %s" % state)
	if _talk != null:
		var ready := "armed" if _talk.armed else "cooldown"
		lines.append("Talk: %s, %s, fired %d/%d" % ["inside" if _talk.inside else "outside", ready, _talk.fired_count, _talk.entries])
	var reveal := "reveal %d/%d" % [_box.visible_count, _box.total_characters] if _box.is_open() else "box closed"
	if movement_hold.is_held():
		reveal += ", held"
	if _dialogue_sound != null:
		reveal += "; blips %d, voices %d" % [_dialogue_sound.blips_supercollider + _dialogue_sound.blips_godot, _dialogue_sound.voices_played]
	lines.append(reveal)
	_dialogue_label.text = "\n".join(lines)


func _on_climb_state_changed(state: int) -> void:
	if state == ClimbController.State.CLIMBING:
		_runner.set_flag(CLIMB_FLAG, true)


func _on_dialogue_started(_graph: DialogueGraph) -> void:
	if hold_rule == HoldRule.WHOLE_CONVERSATION:
		movement_hold.hold(_player)


func _on_dialogue_ended(_graph: DialogueGraph, _last_id: StringName) -> void:
	movement_hold.release()


func _on_choices_shown(_count: int) -> void:
	if hold_rule == HoldRule.DURING_CHOICES:
		movement_hold.hold(_player)


func _on_choices_hidden() -> void:
	if hold_rule == HoldRule.DURING_CHOICES:
		movement_hold.release()
