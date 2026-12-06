@tool
class_name DialogueTrigger
extends Area3D
## A box in the world that starts a conversation when the player walks in
## (Lesson 32). One conversation per entry: after one has started, the
## trigger fires again only after the player has left it and stayed
## outside for cooldown_seconds.
##
## How the files relate:
##   graph (DialogueGraph, data/dialogue/*.tres)   the conversation
##   runner (DialogueRunner)   start(graph, start_id) on entry
##   player   the body that counts; other bodies (terrain, rocks) are
##            ignored, although the area's mask sees them too
##
## Physics (README section 3.7): the area is on no layer (nothing detects
## it; the player's rays and the camera's spring arm pass through) and
## masks layer 1, the player's. Its internal CollisionShape3D is a box of
## half_extents, made in _ready() (in the editor too, so the box is drawn;
## the editor does not save it: internal child, Lesson 01).
##
## The rule as a timeline (README P7):
##
##   inside      ____████████████__________███_____________█████_____
##   armed       ████____________________________________██████______
##   fires           ▲ (entry while armed)        cooldown ▲
##                                 exit ├─── < cooldown ──┤
##                                      the short visit does not re-arm
##
## Q: Why test the cooldown at the next entry, not in _physics_process?
## A: Re-arming matters only at an entry. The test "outside since at least
##    cooldown_seconds" needs the time of the last exit and the time of the
##    entry, both known when body_entered arrives. No per-frame work.

signal fired(graph: DialogueGraph)

## Physics layer of the player's body (bit 0 = layer 1).
const PLAYER_LAYER := 1

@export var graph: DialogueGraph
@export var runner: DialogueRunner
@export var player: Node3D
## First line. Empty: the graph's start.
@export var start_id: StringName = &""
## Half the size of the box, local meters.
@export var half_extents := Vector3(2.5, 1.5, 2.5):
	set(value):
		half_extents = value.max(Vector3(0.05, 0.05, 0.05))
		_apply()
## Seconds the player must stay outside before the trigger re-arms.
@export var cooldown_seconds := 3.0
## When set, the trigger fires only while this flag is false and sets it
## when its conversation ends: a conversation heard once. Empty: repeatable.
@export var once_flag: StringName = &""

var inside := false
var armed := true
## Seconds (engine clock) of the last exit.
var exited_at := -INF
var entries := 0
var fired_count := 0
## Entries while armed that did not start a conversation (runner busy,
## once_flag set).
var refused_count := 0
var _shape: CollisionShape3D
var _ours := false


func _ready() -> void:
	collision_layer = 0
	collision_mask = PLAYER_LAYER
	monitoring = true
	monitorable = false
	_apply()
	if Engine.is_editor_hint():
		return
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)
	if runner != null:
		runner.dialogue_ended.connect(_on_dialogue_ended)


## Whether a trigger that has fired is armed again at time `now`.
static func rearms(is_inside: bool, now: float, last_exit: float, cooldown: float) -> bool:
	return not is_inside and now - last_exit >= cooldown


## The player entered at time `now` (seconds). Returns whether a
## conversation started. Called by body_entered, and by the tests with
## their own times.
func notice_entered(now: float) -> bool:
	# Re-arming is decided before `inside` changes: "outside since the last
	# exit for at least the cooldown".
	if not armed and rearms(inside, now, exited_at, cooldown_seconds):
		armed = true
	inside = true
	entries += 1
	if not armed:
		return false
	if runner == null or graph == null or runner.is_running():
		refused_count += 1
		return false
	if once_flag != &"" and runner.flag_value(once_flag):
		refused_count += 1
		return false
	if not runner.start(graph, start_id):
		refused_count += 1
		return false
	armed = false
	_ours = true
	fired_count += 1
	fired.emit(graph)
	return true


## The player left at time `now`.
func notice_exited(now: float) -> void:
	inside = false
	exited_at = now


func describe() -> String:
	var state := "inside" if inside else "outside"
	var ready := "armed" if armed else "waits for exit + %.1f s" % cooldown_seconds
	return "%s: %s, %s, fired %d of %d entries" % [name, state, ready, fired_count, entries]


static func _now() -> float:
	return Time.get_ticks_usec() * 1e-6


func _on_body_entered(body: Node3D) -> void:
	if _counts(body):
		notice_entered(_now())


func _on_body_exited(body: Node3D) -> void:
	if _counts(body):
		notice_exited(_now())


func _counts(body: Node3D) -> bool:
	if player != null:
		return body == player
	return body is CharacterBody3D


func _on_dialogue_ended(ended: DialogueGraph, _last_id: StringName) -> void:
	if _ours and ended == graph:
		_ours = false
		if once_flag != &"" and runner != null:
			runner.set_flag(once_flag, true)


func _apply() -> void:
	if not is_inside_tree():
		return
	if _shape == null:
		_shape = CollisionShape3D.new()
		_shape.name = "TriggerShape"
		_shape.shape = BoxShape3D.new()
		add_child(_shape, false, Node.INTERNAL_MODE_FRONT)
	(_shape.shape as BoxShape3D).size = half_extents * 2.0
