extends SceneTree
## Lesson 32: the dialogue classes without the lesson scene.
##   1. Runner: a linear graph (signal order, the end), a line with
##      choices (advance refused, choose by index among the available
##      choices, flags), conditions (a skipped line, a filtered choice), a
##      chain of skipped lines that loops (the guard ends it), start()
##      refusals, stop().
##   2. Graph checks: problems() on a broken graph, reachable().
##   3. The sample conversation data/dialogue/cairn_conversation.tres:
##      loads, validates, and walks two ways (without and with the flag
##      climbed_face); every graph in data/dialogue/ validates.
##   4. Typewriter: visible_count() as a function of elapsed time, the
##      rounding guard, the line's duration at 60, 144 and 20 frames per
##      second.
##   5. DialogueBox (scenes/ui/dialogue_box.tscn) driven by hand: a line
##      with BBCode reveals by the label's count, not the string's;
##      accept() skips; choice buttons, wrapping focus, a press chooses.
##   6. DialogueTrigger: the timeline of entries and exits (one conversation
##      per entry, cooldown), a busy runner, once_flag.
##   7. DialogueSound: the generated blip, the pitch ratios, the number of
##      blips for one line, none for a skipped reveal or a voiced line.
##   8. MovementHold: hold, held values, release.
## Run: Godot --headless --path game -s res://tests/test_32_dialogue_logic.gd

const BOX_SCENE := "res://scenes/ui/dialogue_box.tscn"
const SAMPLE := "res://data/dialogue/cairn_conversation.tres"

## Stands in for the Player in the MovementHold check: the two properties
## the hold touches.
class FakePlayer:
	var stick_response := StickResponse.new()
	var stick_look_speed := 2.5

var _failures := 0
var _events: Array = []


func _initialize() -> void:
	_check_linear()
	_check_choices()
	_check_conditions()
	_check_problems()
	_check_sample()
	_check_typewriter()
	await _check_box()
	await _check_trigger()
	await _check_sound()
	_check_hold()
	print("test_32_dialogue_logic: %s" % ("ok" if _failures == 0 else "%d failure(s)" % _failures))
	quit(0 if _failures == 0 else 1)


# A line with text, a next id and optional choices.
func _line(text: String, next: StringName = &"", choices: Array[DialogueChoice] = []) -> DialogueLine:
	var line := DialogueLine.new()
	line.speaker = "Test"
	line.text = text
	line.next = next
	line.choices = choices
	return line


func _choice(text: String, next: StringName, flag: StringName = &"") -> DialogueChoice:
	var choice := DialogueChoice.new()
	choice.text = text
	choice.next = next
	choice.sets_flag = flag
	return choice


func _condition(flag: StringName, expected: bool) -> DialogueCondition:
	var condition := DialogueCondition.new()
	condition.flag = flag
	condition.expected = expected
	return condition


func _graph(start: StringName, lines: Dictionary) -> DialogueGraph:
	var graph := DialogueGraph.new()
	graph.title = "test"
	graph.start = start
	for id in lines:
		graph.lines[id] = lines[id]
	return graph


# A runner whose signals are recorded in _events.
func _recorded_runner() -> DialogueRunner:
	var runner := DialogueRunner.new()
	_events.clear()
	runner.dialogue_started.connect(func(_g: DialogueGraph) -> void: _events.append("started"))
	runner.line_started.connect(func(id: StringName, _l: DialogueLine) -> void: _events.append("start " + id))
	runner.line_finished.connect(func(id: StringName) -> void: _events.append("finish " + id))
	runner.choice_made.connect(func(id: StringName, i: int, _c: DialogueChoice) -> void: _events.append("choice %s %d" % [id, i]))
	runner.dialogue_ended.connect(func(_g: DialogueGraph, last: StringName) -> void: _events.append("end " + last))
	runner.flag_changed.connect(func(flag: StringName, value: bool) -> void: _events.append("flag %s %s" % [flag, value]))
	return runner


func _check_linear() -> void:
	var graph := _graph(&"a", {&"a": _line("one", &"b"), &"b": _line("two", &"c"), &"c": _line("three")})
	var runner := _recorded_runner()
	_expect(runner.start(graph) and runner.current_id == &"a" and runner.is_running(), "linear: start() shows the start line 'a'")
	_expect(not runner.start(graph), "start() while a conversation runs: refused")
	var advanced := runner.advance() and runner.advance()
	_expect(advanced and runner.current_id == &"c", "advance() twice: at 'c'")
	_expect(runner.advance() and not runner.is_running(), "advance() at a line without next: the end")
	var order := ["started", "start a", "finish a", "start b", "finish b", "start c", "finish c", "end c"]
	_expect(_events == order, "signal order: %s" % ", ".join(_events))
	_expect(not runner.advance() and runner.history == [&"a", &"b", &"c"] and runner.lines_shown == 3, "after the end advance() is refused; history a, b, c")
	_expect(not runner.start(graph, &"nowhere") and not runner.is_running(), "start() at an id that is not a line: refused (a warning is printed)")
	runner.start(graph, &"b")
	runner.stop()
	_expect(_events.slice(-3) == ["start b", "finish b", "end b"] and not runner.is_running(), "start(graph, 'b') then stop(): finish b, end b")
	runner.free()


func _check_choices() -> void:
	var ask := _line("which?", &"", [_choice("x", &"x"), _choice("y", &"y", &"took_y")] as Array[DialogueChoice])
	var graph := _graph(&"ask", {&"ask": ask, &"x": _line("went x"), &"y": _line("went y")})
	var runner := _recorded_runner()
	runner.start(graph)
	_expect(not runner.advance() and runner.current_id == &"ask", "choices: advance() at a line with choices is refused")
	_expect(not runner.choose(2) and not runner.choose(-1), "choose() outside 0..1: refused")
	_expect(runner.choose(1) and runner.current_id == &"y" and runner.flag_value(&"took_y"), "choose(1): line 'y', flag took_y set")
	var order := ["started", "start ask", "choice ask 1", "flag took_y true", "finish ask", "start y"]
	_expect(_events == order, "signal order: %s" % ", ".join(_events))
	runner.free()


func _check_conditions() -> void:
	var gated := _line("only after the climb", &"end")
	gated.condition = _condition(&"climbed", true)
	var not_yet := _choice("first time", &"end")
	not_yet.condition = _condition(&"climbed", false)
	var again := _choice("again", &"end")
	again.condition = _condition(&"climbed", true)
	var ask := _line("?", &"", [not_yet, _choice("always", &"end"), again] as Array[DialogueChoice])
	var graph := _graph(&"open", {&"open": _line("hello", &"gated"), &"gated": gated, &"end_choice": ask, &"end": _line("bye")})
	gated.next = &"end_choice"
	var runner := _recorded_runner()
	runner.start(graph)
	runner.advance()
	_expect(runner.current_id == &"end_choice" and runner.skipped == [&"gated"], "condition false: 'gated' skipped, the runner shows its next")
	var texts := runner.available_choices().map(func(c: DialogueChoice) -> String: return c.text)
	_expect(texts == ["first time", "always"], "choices filtered by condition: %s" % ", ".join(texts))
	runner.stop()
	runner.set_flag(&"climbed")
	runner.start(graph)
	runner.advance()
	_expect(runner.current_id == &"gated" and runner.skipped.is_empty(), "condition true: 'gated' shown")
	runner.advance()
	texts = runner.available_choices().map(func(c: DialogueChoice) -> String: return c.text)
	_expect(texts == ["always", "again"], "with the flag: %s" % ", ".join(texts))
	_expect(runner.choose(1) and runner.current_id == &"end", "choose(1) picks the second available choice ('again'), not the second in the list")
	runner.stop()

	# Two skipped lines that lead to each other: the guard ends the walk.
	var p := _line("p", &"q")
	p.condition = _condition(&"never", true)
	var q := _line("q", &"p")
	q.condition = _condition(&"never", true)
	var loop := _graph(&"p", {&"p": p, &"q": q})
	_events.clear()
	var started := runner.start(loop)
	_expect(started and not runner.is_running() and _events == ["started", "end "] and runner.skipped == [&"p", &"q"], "a loop of skipped lines: the conversation ends after 2 steps, no line shown")
	runner.free()


func _check_problems() -> void:
	var empty_choice := _line("?", &"", [_choice("", &"nowhere")] as Array[DialogueChoice])
	var graph := _graph(&"a", {&"a": _line("a", &"missing"), &"b": _line("   "), &"c": empty_choice})
	var found := graph.problems()
	var expected := [
		"line 'a': next 'missing' is not a line",
		"line 'b' has no text",
		"line 'c': choice 0 has no text",
		"line 'c': choice 0 leads to 'nowhere', which is not a line",
		"line 'b' cannot be reached from 'a'",
		"line 'c' cannot be reached from 'a'",
	]
	_expect(Array(found) == expected, "problems() of a broken graph (%d): %s" % [found.size(), "; ".join(found)])
	_expect(_graph(&"zz", {&"a": _line("a")}).problems()[0] == "start 'zz' is not a line", "problems(): a start that is not a line")
	var fine := _graph(&"a", {&"a": _line("a", &"b"), &"b": _line("b")})
	_expect(fine.problems().is_empty() and fine.reachable() == [&"a", &"b"], "a valid graph: no problems, a and b reachable")


func _check_sample() -> void:
	var graph := load(SAMPLE) as DialogueGraph
	_expect(graph != null and graph.start == &"look" and graph.lines.size() == 7, "sample: a DialogueGraph of 7 lines starting at 'look'")
	if graph == null:
		return
	_expect(graph.problems().is_empty(), "sample: problems() is empty")
	var files := Array(DirAccess.get_files_at("res://data/dialogue")).filter(func(f: String) -> bool: return f.ends_with(".tres"))
	var invalid := PackedStringArray()
	for file in files:
		var each := load("res://data/dialogue/" + file) as DialogueGraph
		if each == null or not each.problems().is_empty():
			invalid.append(file)
	_expect(files.size() >= 1 and invalid.is_empty(), "every graph in data/dialogue/ (%d) loads with no problems%s" % [files.size(), "" if invalid.is_empty() else ": " + ", ".join(invalid)])
	_expect(graph.reachable().size() == 7, "sample: all 7 lines reachable from 'look'")
	var murmur := graph.line(&"murmur")
	_expect(murmur.voice != null and murmur.voice.resource_path == "res://data/audio/vo_murmur_01.tres" and graph.line(&"stay").voice == murmur.voice, "sample: 'murmur' and 'stay' carry the VoiceSample vo_murmur_01.tres")

	var runner := DialogueRunner.new()
	runner.start(graph)
	runner.advance()
	runner.advance()
	var texts := runner.available_choices().map(func(c: DialogueChoice) -> String: return c.text)
	_expect(runner.current_id == &"ask" and runner.skipped == [&"been_up"] and texts.size() == 3 and texts.has("South, to the climbing face."), "without climbed_face: look, murmur, ask (been_up skipped); 3 choices")
	runner.choose(1)
	runner.advance()
	_expect(runner.history == [&"look", &"murmur", &"ask", &"face"] and not runner.is_running(), "choice 1 (south): face, then the end")
	runner.set_flag(&"climbed_face")
	runner.start(graph)
	runner.advance()
	runner.advance()
	runner.advance()
	texts = runner.available_choices().map(func(c: DialogueChoice) -> String: return c.text)
	_expect(runner.current_id == &"ask" and runner.history.has(&"been_up") and texts.has("Back to the face, to climb it again.") and not texts.has("South, to the climbing face."), "with climbed_face: been_up shown; the 'again' choice replaces 'south'")
	runner.choose(0)
	_expect(runner.current_id == &"upstream" and runner.flag_value(&"chose_upstream"), "choice 0 (upstream): flag chose_upstream set")
	runner.free()


func _check_typewriter() -> void:
	_expect(Typewriter.visible_count(0.0, 30.0, 68) == 0 and Typewriter.visible_count(0.5, 30.0, 68) == 15 and Typewriter.visible_count(10.0, 30.0, 68) == 68, "visible_count at 30 cps, 68 characters: 0 s 0, 0.5 s 15, 10 s 68")
	_expect(Typewriter.visible_count(0.2, 0.0, 68) == 68 and Typewriter.visible_count(1.0, 30.0, 0) == 0, "rate 0: everything at once; total 0: nothing")
	var six := 0.0
	for i in 6:
		six += 1.0 / 60.0
	_expect(six < 0.1 and int(floor(six * 30.0)) == 2 and Typewriter.visible_count(six, 30.0, 68) == 3, "six frames of 1/60 s (%.17f s): floor gives 2, the guard 3" % six)
	_expect(is_equal_approx(Typewriter.duration(68, 30.0), 68.0 / 30.0), "duration(68, 30) = %.4f s" % Typewriter.duration(68, 30.0))
	var report := PackedStringArray()
	var ok := true
	for fps in [60.0, 144.0, 20.0]:
		var elapsed := 0.0
		var frames := 0
		while Typewriter.visible_count(elapsed, 30.0, 68) < 68:
			elapsed += 1.0 / fps
			frames += 1
		ok = ok and elapsed >= 68.0 / 30.0 - 1e-9 and elapsed < 68.0 / 30.0 + 1.0 / fps
		report.append("%d fps %d frames %.4f s" % [fps, frames, elapsed])
	_expect(ok, "68 characters at 30 cps end within one frame of 2.2667 s: %s" % ", ".join(report))


func _check_box() -> void:
	var graph := load(SAMPLE) as DialogueGraph
	var runner := DialogueRunner.new()
	root.add_child(runner)
	var box := (load(BOX_SCENE) as PackedScene).instantiate() as DialogueBox
	box.runner = runner
	root.add_child(box)
	# Q: Why wait a frame?
	# A: In _initialize() the root window is not yet in the tree; nodes
	#    added to it get _ready() when the main loop starts.
	await process_frame
	# The test steps the reveal itself.
	box.set_process(false)
	var reveals: Array = []
	var finished: Array = []
	box.characters_revealed.connect(func(from: int, to: int, skipped: bool) -> void: reveals.append([from, to, skipped]))
	box.reveal_finished.connect(func(id: StringName) -> void: finished.append(id))
	_expect(not box.visible and not box.is_open(), "box: hidden before a line")

	runner.set_flag(&"climbed_face")
	runner.start(graph, &"been_up")
	var source := graph.line(&"been_up").text
	_expect(box.is_open() and box.total_characters == 74 and source.length() == 97, "been_up: the string has %d characters, the label counts %d (tags removed)" % [source.length(), box.total_characters])
	_expect(box.text_label().visible_characters == 0 and box.parsed_text().length() == 74, "reveal starts at 0; parsed_text() has 74 characters")
	for i in 30:
		box._process(1.0 / 60.0)
	_expect(box.visible_count == 15 and box.text_label().visible_characters == 15 and box.revealing, "after 30 frames of 1/60 s at 30 cps: 15 visible")
	var frames := 30
	while box.revealing and frames < 1000:
		box._process(1.0 / 60.0)
		frames += 1
	var summed := 0
	for r in reveals:
		summed += r[1] - r[0]
	_expect(frames == 148 and finished == [&"been_up"] and box.text_label().visible_characters == -1, "the reveal ends after %d frames (74 / 30 s = 2.47 s), reveal_finished once, visible_characters -1" % frames)
	_expect(summed == 74 and reveals.size() == 74, "characters_revealed: %d signals, %d characters in all" % [reveals.size(), summed])
	_expect(box.accept() and runner.current_id == &"ask", "accept() after the reveal advances to 'ask'")
	box._process(0.1)
	reveals.clear()
	_expect(box.accept() and not box.revealing and reveals.size() == 1 and reveals[0] == [3, 20, true], "accept() during the reveal shows the rest: one signal 3 -> 20, skipped")
	var buttons := box.choice_buttons()
	_expect(buttons.size() == 3 and buttons[0].has_focus(), "'ask' with climbed_face: 3 buttons, the first focused")
	_expect(buttons[2].get_node(buttons[2].focus_neighbor_bottom) == buttons[0] and buttons[0].get_node(buttons[0].focus_neighbor_top) == buttons[2], "focus wraps: below the last is the first, above the first is the last")
	_expect(not box.accept() and runner.current_id == &"ask", "accept() with buttons on screen does nothing (the focused button takes the key)")
	buttons[1].pressed.emit()
	_expect(runner.current_id == &"face" and box.choice_buttons().is_empty() and box.line_id == &"face", "pressing button 1 chooses 'Back to the face': line 'face', buttons cleared")
	runner.stop()
	_expect(not box.visible and not box.is_open(), "dialogue_ended closes the box")
	box.queue_free()
	runner.queue_free()
	await process_frame


func _check_trigger() -> void:
	var graph := _graph(&"a", {&"a": _line("hi")})
	var runner := DialogueRunner.new()
	root.add_child(runner)
	var trigger := DialogueTrigger.new()
	trigger.graph = graph
	trigger.runner = runner
	trigger.cooldown_seconds = 3.0
	root.add_child(trigger)
	await process_frame
	var box := trigger.get_child(0, true) as CollisionShape3D
	_expect(trigger.collision_layer == 0 and trigger.collision_mask == 1 and box != null and (box.shape as BoxShape3D).size == Vector3(5, 3, 5) and trigger.get_child_count() == 0, "trigger: layer none, mask 1, an internal 5 x 3 x 5 m box")

	_expect(trigger.notice_entered(0.0) and runner.is_running(), "t = 0 enter: fires")
	runner.stop()
	trigger.notice_exited(1.0)
	_expect(not trigger.notice_entered(2.0) and not runner.is_running(), "t = 1 exit, t = 2 enter (1 s outside): no conversation")
	trigger.notice_exited(2.5)
	_expect(not trigger.notice_entered(4.5), "t = 2.5 exit, t = 4.5 enter (2 s outside): no conversation")
	trigger.notice_exited(5.0)
	_expect(trigger.notice_entered(8.0) and trigger.fired_count == 2 and trigger.entries == 4, "t = 5 exit, t = 8 enter (3 s outside): fires; 2 of 4 entries")
	_expect(not trigger.notice_entered(8.5) and trigger.fired_count == 2, "a second enter without an exit: no conversation")
	runner.stop()

	# A busy runner refuses; the trigger stays armed for the next entry.
	trigger.notice_exited(9.0)
	var other := _graph(&"o", {&"o": _line("other")})
	runner.start(other)
	_expect(not trigger.notice_entered(20.0) and trigger.armed and trigger.refused_count == 1, "runner busy at the entry: refused, still armed")
	runner.stop()
	trigger.notice_exited(20.5)
	_expect(trigger.notice_entered(20.6), "next entry with the runner free: fires (the refused entry left it armed)")

	# once_flag: set when the trigger's own conversation ends.
	trigger.once_flag = &"heard"
	runner.advance()
	_expect(runner.flag_value(&"heard"), "once_flag: set when the conversation of this trigger ends")
	trigger.notice_exited(21.0)
	_expect(not trigger.notice_entered(30.0) and trigger.refused_count == 2, "once_flag set: the trigger no longer fires")
	_expect(DialogueTrigger.rearms(false, 4.0, 1.0, 3.0) and not DialogueTrigger.rearms(false, 3.9, 1.0, 3.0) and not DialogueTrigger.rearms(true, 100.0, 1.0, 3.0), "rearms(): outside for at least the cooldown")
	trigger.queue_free()
	runner.queue_free()
	await process_frame


func _check_sound() -> void:
	var blip := DialogueSound.make_blip(440.0, 0.06, 44100)
	var peak := 0
	for n in blip.data.size() / 2:
		peak = maxi(peak, absi(blip.data.decode_s16(n * 2)))
	_expect(blip.data.size() == 2646 * 2 and blip.mix_rate == 44100 and not blip.stereo, "make_blip(440, 0.06, 44100): 2646 frames, mono, 16-bit")
	_expect(peak == 16384, "blip peak %d of 32767 (0.5, -6 dBFS)" % peak)
	var ratios_ok := true
	for code in 5:
		ratios_ok = ratios_ok and is_equal_approx(DialogueSound.blip_ratio(code), pow(2.0, DialogueSound.SCALE_STEPS[code] / 12.0))
	_expect(ratios_ok and is_equal_approx(DialogueSound.blip_ratio(70), 1.0) and absf(DialogueSound.blip_ratio(4) - 1.6818) < 1e-4, "blip_ratio: code mod 5 picks a pentatonic step; step 9 is ratio 1.6818")

	var graph := load(SAMPLE) as DialogueGraph
	var runner := DialogueRunner.new()
	root.add_child(runner)
	var box := (load(BOX_SCENE) as PackedScene).instantiate() as DialogueBox
	box.runner = runner
	root.add_child(box)
	box.set_process(false)
	var sound := DialogueSound.new()
	sound.runner = runner
	sound.box = box
	root.add_child(sound)
	_expect(sound.get_child_count(true) == 1 and sound.get_child_count() == 0, "DialogueSound: its BlipPlayer is an internal child")

	runner.start(graph)
	var frames := 0
	while box.revealing and frames < 1000:
		box._process(1.0 / 60.0)
		frames += 1
		# Q: Why a real frame per step?
		# A: The audio server releases a stopped playback in a later frame;
		#    28 blips without a frame between them are reported as leaked.
		await process_frame
	_expect(sound.blips_godot == 28 and sound.blips_supercollider == 0, "'look' (68 characters, 57 not spaces) at 60 fps, one blip per 2: %d blips by Godot" % sound.blips_godot)
	box.accept()
	_expect(runner.current_id == &"murmur", "next line 'murmur' (voiced)")
	while box.revealing and frames < 2000:
		box._process(1.0 / 60.0)
		frames += 1
	_expect(sound.blips_godot == 28, "a line with a voice: no blips")
	runner.stop()
	runner.start(graph)
	box._process(0.1)
	var before := sound.blips_godot
	box.accept()
	_expect(sound.blips_godot == before and before == 29, "a skipped reveal: no blips for the rest (1 blip in the first 0.1 s)")
	runner.stop()
	# The last blips end before their player is freed (60 ms each).
	await create_timer(0.2).timeout
	sound.queue_free()
	box.queue_free()
	runner.queue_free()
	for i in 5:
		await process_frame


func _check_hold() -> void:
	var player := FakePlayer.new()
	var original := player.stick_response
	var hold := MovementHold.new()
	hold.hold(player)
	_expect(hold.is_held() and player.stick_look_speed == 0.0 and player.stick_response == hold.held_response, "hold(): stick_look_speed 0, the held StickResponse")
	var zero := true
	for raw in [Vector2(1, 0), Vector2(0, -1), Vector2(0.7071, 0.7071), Vector2(0.3, 0.1)]:
		zero = zero and player.stick_response.apply(raw) == Vector2.ZERO
	_expect(zero, "the held StickResponse maps raw vectors up to length 1 to zero")
	# Q: Why a vector longer than 1?
	# A: Input.get_vector() divides a long vector by its length in 32-bit
	#    floats; for some directions the result has length 1 + 2^-23, one
	#    32-bit step above 1. 1.0000001 rounds to that same float.
	var rim := Vector2(1.0000001, 0.0)
	_expect(rim.length() > 1.0 and player.stick_response.apply(rim) == Vector2.ZERO, "the held StickResponse maps a rim vector of length %.10f (1 + 2^-23) to zero" % rim.length())
	hold.hold(player)
	hold.release()
	_expect(not hold.is_held() and player.stick_response == original and player.stick_look_speed == 2.5, "release() after a second hold(): the original values are back")


func _expect(condition: bool, message: String) -> void:
	if condition:
		print("  ok    " + message)
	else:
		print("  FAIL  " + message)
		_failures += 1
