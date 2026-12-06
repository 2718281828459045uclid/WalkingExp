class_name DialogueGraph
extends Resource
## One conversation as data (Lesson 32): lines by id, and a start id.
##
## How the files relate:
##   data/dialogue/*.tres   a DialogueGraph each, with its DialogueLines,
##                    DialogueChoices and DialogueConditions saved inside the
##                    file as sub-resources
##   DialogueTrigger  hands a graph to the runner when the player walks in
##   DialogueRunner   walks the graph: start, next, choices, conditions
##   test_32_dialogue_logic.gd   loads every graph in data/dialogue/ and
##                    requires problems() to be empty
##
## The graph is directed: each line points to its successors through `next`
## and through the `next` of its choices. An empty id means "end". Ids are
## names chosen by the writer (StringName); the keys of `lines` are the ids,
## so two lines cannot share one.
##
##   start ──▶ look ──▶ murmur ──▶ been_up? ──▶ ask ──┬─▶ upstream ──▶ (end)
##                                 (skipped when    ├─▶ face ──────▶ (end)
##                                  the flag fails) └─▶ stay ──────▶ (end)
##
## (the sample graph, data/dialogue/cairn_conversation.tres)

## A label for the HUD and the tests.
@export var title := ""
## Id of the first line.
@export var start: StringName = &""
## The lines, by id.
@export var lines: Dictionary[StringName, DialogueLine] = {}


func has_line(id: StringName) -> bool:
	return lines.has(id)


## The line with this id, or null.
func line(id: StringName) -> DialogueLine:
	return lines.get(id, null)


## The ids in alphabetical order.
func ids() -> Array[StringName]:
	var out: Array[StringName] = []
	out.assign(lines.keys())
	out.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	return out


## The ids a line can lead to: its next, then the next of each choice, in
## order, without empty ids and without repeats. Conditions are ignored:
## this is the shape of the graph, not one walk through it.
func targets_of(id: StringName) -> Array[StringName]:
	var out: Array[StringName] = []
	var source := line(id)
	if source == null:
		return out
	var candidates: Array[StringName] = [source.next]
	for choice in source.choices:
		if choice != null:
			candidates.append(choice.next)
	for target in candidates:
		if target != &"" and not out.has(target):
			out.append(target)
	return out


## The ids that can be reached from `start`, in breadth-first order.
func reachable() -> Array[StringName]:
	var order: Array[StringName] = []
	if not has_line(start):
		return order
	# Q: Why a queue, and why the `seen` test before the push?
	# A: Breadth first: each line is visited once, nearest first. A graph may
	#    loop back (a line that returns to an earlier question); the test
	#    keeps a loop from being walked forever.
	var queue: Array[StringName] = [start]
	var seen := {start: true}
	while not queue.is_empty():
		var id: StringName = queue.pop_front()
		order.append(id)
		for target in targets_of(id):
			if has_line(target) and not seen.has(target):
				seen[target] = true
				queue.append(target)
	return order


## What is wrong with the graph, one sentence per problem. Empty: valid.
## Checked: the start exists; every next of a line or a choice names a line;
## every line can be reached from the start; no line or choice is empty.
func problems() -> PackedStringArray:
	var out := PackedStringArray()
	if start == &"":
		out.append("no start id")
	elif not has_line(start):
		out.append("start '%s' is not a line" % start)
	for id in ids():
		var source := line(id)
		if id == &"":
			out.append("a line has an empty id")
		if source == null:
			out.append("line '%s' is empty" % id)
			continue
		if source.text.strip_edges() == "":
			out.append("line '%s' has no text" % id)
		if source.next != &"" and not has_line(source.next):
			out.append("line '%s': next '%s' is not a line" % [id, source.next])
		for i in source.choices.size():
			var choice := source.choices[i]
			if choice == null:
				out.append("line '%s': choice %d is empty" % [id, i])
				continue
			if choice.text.strip_edges() == "":
				out.append("line '%s': choice %d has no text" % [id, i])
			if choice.next != &"" and not has_line(choice.next):
				out.append("line '%s': choice %d leads to '%s', which is not a line" % [id, i, choice.next])
	var reached := reachable()
	if has_line(start):
		for id in ids():
			if not reached.has(id):
				out.append("line '%s' cannot be reached from '%s'" % [id, start])
	return out
