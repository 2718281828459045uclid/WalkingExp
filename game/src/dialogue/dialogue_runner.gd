class_name DialogueRunner
extends Node
## Walks a DialogueGraph line by line and announces each step with a signal
## (Lesson 32). It knows nothing of Controls, sounds or the player.
##
## How the files relate (README section 3.4):
##
##   DialogueTrigger ──start(graph)──▶ DialogueRunner ──line_started──▶ DialogueBox
##   (Area3D, world)                   (this node)    ──line_started──▶ DialogueSound
##                                         ▲          ──dialogue_ended─▶ box, sound, root
##   DialogueBox ──advance() / choose(i)───┘
##   lesson root ──set_flag(&"climbed_face")   (from ClimbController.state_changed)
##
## Signals point from data to the parts that show it; calls point back from
## the parts that take the player's input. The runner never calls the box:
## a scene without a box (a test, a cutscene) runs the same graph.
##
## Order of signals for one conversation:
##   dialogue_started(graph)
##   line_started(id, line)                      for each line shown
##   choice_made(id, index, choice)              at a line with choices
##   line_finished(id)                           when the player leaves it
##   ...
##   dialogue_ended(graph, last_id)              after the last line_finished

signal dialogue_started(graph: DialogueGraph)
signal line_started(id: StringName, line: DialogueLine)
signal line_finished(id: StringName)
signal choice_made(id: StringName, index: int, choice: DialogueChoice)
signal dialogue_ended(graph: DialogueGraph, last_id: StringName)
signal flag_changed(flag: StringName, value: bool)

## The conversation being run; null between conversations.
var graph: DialogueGraph
var current_id: StringName = &""
var current_line: DialogueLine
## Game-state flags, read by DialogueCondition. A missing flag reads false.
var flags: Dictionary[StringName, bool] = {}
## Ids shown in the current (or last) conversation, in order.
var history: Array[StringName] = []
## Ids passed over because their condition failed.
var skipped: Array[StringName] = []
var conversations_started := 0
var lines_shown := 0


func is_running() -> bool:
	return graph != null and current_line != null


## Starts `new_graph` at `from` (empty: its start id). Returns false, and
## changes nothing, while another conversation runs or when the id is not a
## line of the graph.
func start(new_graph: DialogueGraph, from: StringName = &"") -> bool:
	if new_graph == null or is_running():
		return false
	var first := from if from != &"" else new_graph.start
	if not new_graph.has_line(first):
		push_warning("DialogueRunner: '%s' is not a line of '%s'" % [first, new_graph.title])
		return false
	graph = new_graph
	history.clear()
	skipped.clear()
	conversations_started += 1
	dialogue_started.emit(graph)
	_enter(first)
	return true


## Leaves a line without choices for its next. Returns false when no
## conversation runs or when the line offers choices (choose() leaves it).
func advance() -> bool:
	if not is_running():
		return false
	if not current_line.available_choices(flags).is_empty():
		return false
	var id := current_id
	var next := current_line.next
	line_finished.emit(id)
	_enter(next)
	return true


## Picks the available choice at `index` (0 = the first button).
func choose(index: int) -> bool:
	if not is_running():
		return false
	var choices := current_line.available_choices(flags)
	if index < 0 or index >= choices.size():
		return false
	var id := current_id
	var choice := choices[index]
	choice_made.emit(id, index, choice)
	if choice.sets_flag != &"":
		set_flag(choice.sets_flag, true)
	line_finished.emit(id)
	_enter(choice.next)
	return true


## The current line's choices whose condition passes.
func available_choices() -> Array[DialogueChoice]:
	if not is_running():
		return []
	return current_line.available_choices(flags)


## Ends the conversation now (a scene change, a test). The current line
## gets its line_finished.
func stop() -> void:
	if not is_running():
		return
	line_finished.emit(current_id)
	_end()


func set_flag(flag: StringName, value: bool = true) -> void:
	if flag == &"":
		return
	var changed := flag_value(flag) != value
	flags[flag] = value
	if changed:
		flag_changed.emit(flag, value)


func flag_value(flag: StringName) -> bool:
	return flags.get(flag, false)


func describe() -> String:
	var names := PackedStringArray()
	for flag in flags:
		if flags[flag]:
			names.append(String(flag))
	var state := "line '%s' of '%s'" % [current_id, graph.title] if is_running() else "idle"
	return "%s; %d conversation(s), %d line(s) shown; flags: %s" % [
		state, conversations_started, lines_shown, ", ".join(names) if not names.is_empty() else "none"]


# Shows the line `id`, or the first line after it whose condition passes.
func _enter(id: StringName) -> void:
	# Q: Why a loop, and why a guard?
	# A: A line whose condition fails is skipped: the runner moves on to its
	#    next, which may be skipped as well. A chain of skipped lines that
	#    loops back on itself would never show a line. A skipped line sets
	#    no flag, so the conditions do not change during the walk. After N
	#    skips (N lines in the graph) either an id has repeated, and the walk
	#    from there repeats, or each of the N lines has failed once. In both
	#    cases no line can be shown, and the conversation ends. The next
	#    candidate would be a repeat: N + 1 visits to N lines (pigeonhole).
	var guard := graph.lines.size()
	while id != &"" and guard > 0:
		var candidate := graph.line(id)
		if candidate == null:
			push_warning("DialogueRunner: '%s' is not a line of '%s'" % [id, graph.title])
			break
		if candidate.is_shown(flags):
			current_id = id
			current_line = candidate
			history.append(id)
			lines_shown += 1
			if candidate.sets_flag != &"":
				set_flag(candidate.sets_flag, true)
			line_started.emit(id, candidate)
			return
		skipped.append(id)
		id = candidate.next
		guard -= 1
	_end()


func _end() -> void:
	var ended := graph
	var last: StringName = history[-1] if not history.is_empty() else &""
	graph = null
	current_line = null
	current_id = &""
	dialogue_ended.emit(ended, last)
