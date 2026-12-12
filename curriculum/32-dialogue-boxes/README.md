# Lesson 32. Dialogue boxes

Lesson scene: `game/scenes/lessons/32_dialogue_boxes.tscn`. Open it and press **Cmd+R** (Run Current Scene; F6 on Windows and Linux). **Cmd+B** (Run Project; F5 on Windows and Linux) runs the newest lesson's scene instead (`run/main_scene`). The scenes of Lessons 00–31 are unchanged.

## 1. Orientation

Until now the game has spoken through the HUD: labels that report numbers. This lesson adds text written for the player. A conversation is stored as data, a `.tres` file of lines, choices and conditions; a node walks it; a text box at the bottom of the screen shows each line, reveals it a few characters at a time, and offers the choices as buttons; a box in the world starts the conversation when the player walks in. The lesson asks six questions:

1. How does a `Control` find its place and size on a screen whose size is not known in advance? (anchors, offsets, containers, minimum sizes; P1, P2)
2. What is a character, for a reveal that counts characters in text with markup? (BBCode, `visible_characters`, time against frames; P3)
3. How is a branching conversation stored, checked and walked? (a directed graph of Resources, conditions on flags; P4)
4. Who tells whom what happened? (signals from data to view, calls from view to data; P5)
5. One key, two meanings: how does the box take Enter, Space and the gamepad from the game while it is open, and give them back afterward? (event propagation, polling, focus; P6)
6. When does a box in the world fire, and how often? (enter, exit, a cooldown; P7) And what does the dialogue sound like in Lesson 29's mix? (P8)

The method. `DialogueGraph` holds `DialogueLine`s by id; each line names its successor or offers `DialogueChoice`s; `DialogueCondition`s on lines and choices read boolean flags. `DialogueRunner` walks a graph and emits a signal at each step. `DialogueBox` (a scene under `game/scenes/ui/`) listens to the runner, shows the line, and calls `advance()` or `choose(i)` when the player presses a key. `DialogueTrigger`, an `Area3D` around the Lesson 31 cairn, starts the sample conversation. `DialogueSound` plays a line's recorded voice through Lesson 29's `VoiceLine`, or typewriter blips while a line without a voice is revealed; on the SuperCollider route the blips pass the voice strip and key the duck.

Goal served (`plan.md`): "a robust editing interface that separates code and assets and lets me swap out assets as I create them." The conversation is an asset: a writer edits `cairn_conversation.tres` in the Inspector or in a text editor, and no script holds a word of it.

Files:

| File | Role |
|---|---|
| `game/src/dialogue/dialogue_condition.gd` | `DialogueCondition` (Resource): one flag and the value it must have. |
| `game/src/dialogue/dialogue_choice.gd` | `DialogueChoice` (Resource): button text, the id it leads to, an optional condition and flag. |
| `game/src/dialogue/dialogue_line.gd` | `DialogueLine` (Resource): speaker, BBCode text, optional `VoiceSample`, next id, choices, condition, flag. |
| `game/src/dialogue/dialogue_graph.gd` | `DialogueGraph` (Resource): lines by id, the start id; `reachable()`, `problems()`. |
| `game/src/dialogue/dialogue_runner.gd` | `DialogueRunner` (Node): walks a graph, holds the flags, emits six signals. |
| `game/src/dialogue/typewriter.gd` | `Typewriter` (static): visible characters as a function of elapsed time. |
| `game/src/dialogue/dialogue_box.gd` | `DialogueBox` (Control): speaker, text, reveal, choice buttons, input while open. |
| `game/scenes/ui/dialogue_box.tscn` | The box's nodes, anchors, containers and panel style. |
| `game/src/dialogue/dialogue_trigger.gd` | `DialogueTrigger` (`@tool` Area3D): one conversation per entry, a cooldown, an optional once-only flag. |
| `game/src/dialogue/dialogue_sound.gd` | `DialogueSound` (Node): the voice line or blips, through Lesson 29's voice path. |
| `game/src/dialogue/movement_hold.gd` | `MovementHold`: holds the player's stick and stick look while the box needs the stick. |
| `game/data/dialogue/cairn_conversation.tres` | The sample conversation: seven lines, four choices, three conditions. |
| `game/src/lessons/dialogue_boxes.gd` | Scene root. Extends Lesson 31's root; connects the climb, the runner and the box; writes `HUD/DialogueLabel`. |
| `game/scenes/lessons/32_dialogue_boxes.tscn` | The Lesson 31 scene plus `Cairn/Talk`, `Dialogue`, `DialogueSound`, `HUD/DialogueLabel` and `DialogueLayer`. |
| `game/project.godot` | `run/main_scene`; gamepad A added to the built-in action `ui_accept`. |
| `audio/supercollider/32_dialogue.scd` | `\dialogueBlip` and the responder for `/dialogue/blip` on the voice bus of the Lesson 29 mix. |
| `tools/dialogue_nrt.sh`, `tools/sc/dialogue_nrt.scd` | Offline render of one line's blips through the voice strip and the duck; prints the levels. |
| `game/tests/test_32_dialogue_logic.gd`, `test_32_dialogue_scene.gd` | Tests (section 3.9). |
| `docs/decisions/0032-dialogue-boxes.md` | Why a graph of Resources, signals one way and calls the other, the built-in `ui_accept`, a hold on polling. |

Controls: walk into the cairn's box (6 m west of the start, on the stream's south bank) to start the conversation. While the box is open: Enter, keypad Enter, Space or gamepad A shows the whole line during the reveal and goes to the next line after it; Up and Down (arrow keys, D-pad, left stick) move between choices; Enter or A picks the focused choice. No new action: the box uses Godot's built-in `ui_accept` and `ui_up` / `ui_down`. Every key of the Lesson 31 scene still works while the box is closed; while it is open, the keys of the UI actions it holds do nothing else (section 3.6), and Escape still releases the mouse.

Reading:

- Godot documentation, manual pages "Size and anchors" (tutorials/ui/size_and_anchors), "Using Containers" (tutorials/ui/gui_containers), "BBCode in RichTextLabel" (tutorials/ui/bbcode_in_richtextlabel), "Keyboard/Controller Navigation and Focus" (tutorials/ui/gui_navigation), "Using InputEvent" (tutorials/inputs/inputevent), "Using signals" (getting_started/step_by_step/signals), "Canvas layers" (tutorials/2d/canvas_layers).
- Godot documentation, class reference `Control` (anchors, offsets, `grow_vertical`, `custom_minimum_size`, `size_flags_vertical`, `focus_neighbor_top` / `_bottom`, `grab_focus()`), `PanelContainer`, `VBoxContainer`, `RichTextLabel` (`visible_characters`, `get_total_character_count()`, `get_parsed_text()`, `fit_content`), `BaseButton` (`action_mode`), `Viewport` (`set_input_as_handled()`, `push_input()`, `gui_get_focus_owner()`), `Area3D` (`body_entered`, `body_exited`), `CanvasLayer`, `StyleBoxFlat`, `AudioStreamWAV`, `AudioStreamPlayer` (`pitch_scale`, `max_polyphony`).
- Robert Nystrom, *Game Programming Patterns*, chapters "Observer" (the runner's signals) and "State" (a conversation as a walk through states).
- For comparison of formats, not required: inkle's ink (https://www.inklestudios.com/ink/) and Yarn Spinner (https://yarnspinner.dev), two scripting languages for branching dialogue that compile text into a graph much like `DialogueGraph`.

Full entries: `docs/references.md`, section "Software architecture". This lesson has no surface geometry; there is no DDG reading.

No earlier exercise is solved here. No earlier script changed. Among earlier tests, `test_31_editor_scene.gd` alone changed: it hands its `run/main_scene` check to `test_32_dialogue_scene.gd`, and Lesson 31's section 3.9 says so. `project.godot` gained one event, gamepad A on `ui_accept`; Godot's default `ui_accept` has no gamepad button (measured: Enter, keypad Enter, Space).

Earlier questions that point here: Lesson 29 R6 (what a dialogue line should hold, and which mix classes it calls), Lesson 30 R4 (a line edited while the game shows it), Lesson 31 R2 (an Inspector or a dock for dialogue Resources). Section 3.1 and R2 below return to them. Reread Lesson 29 sections on `VoiceLine` and the duck, Lesson 02's `StickResponse`, and Lesson 30's section on `REPLACE` reloads before section 3.

## 2. Predict

Work these on paper before reading the code. Values used below: the box as saved in `game/scenes/ui/dialogue_box.tscn` (panel anchors 0.15 / 1 / 0.85 / 1, offsets top −200 and bottom −24, content margins 20 / 14 / 20 / 12, row separation 8, choice separation 4, text minimum height 48 px); the reveal rate 30 characters per second; the sample conversation as listed in `game/data/README.md`. Pixel sizes were measured in a windowed run at the default theme font; another font changes the line heights.

- **P1. Anchors and offsets.** A `Control`'s left edge is at `anchor_left · W + offset_left` of its parent's width W, and likewise for the other edges. (a) Find the panel's rectangle (x, y, width, height) in a 1280 × 720 window and in a 1920 × 1080 window. (b) Which of the four numbers keep their value between the two windows, and which scale? (c) The contents need 240 px of height and the offsets give 176. `grow_vertical` is "begin" (0). Which edge moves, and where is the panel's top in the 1280 × 720 window? What would "end" (1) do?
- **P2. Containers.** A `VBoxContainer` stacks its visible children at their minimum heights plus the separation between each pair; a `PanelContainer` adds its style's content margins. Measured minimum heights: speaker label 23 px, hint label 18 px, the text at its custom minimum 48 px (one line of text is 23 px), a choice button 31 px. (a) With no choices, the `Choices` container is empty and still visible: what minimum height does the panel ask for? Is it more or less than the offsets give? (b) With one, two, three choices? From how many choices on does the panel grow? (c) A text of three lines: how tall is the text, and what changes?
- **P3. The reveal.** The box sets `RichTextLabel.visible_characters` to floor(t · 30) with t the time since the line opened. (a) The line `look` has 68 characters: when is all of it shown? How many frames is that at 60, 144 and 20 frames per second, and how many characters appear per frame in each case? (b) The line `been_up` is the string `From up on the [color=#c8a060]climbing face[/color], the water looked like a crack in the ground.` Count its characters as a string and as text. If the reveal counted the string, how long would it run, and what would the player see while the box "revealed" `[color=#c8a060]`? (c) Six frames of 1/60 s are added up in 64-bit floats. Is the sum 0.1? What does floor(sum · 30) give, and how many characters should be visible?
- **P4. Walking the graph.** Draw `cairn_conversation.tres` as a directed graph from the table in `game/data/README.md`. (a) Without the flag `climbed_face`: which lines are shown, and which choices does `ask` offer? (b) With it? (c) A line whose condition fails is skipped: the runner moves on to its `next`. A skipped line sets no flag. Two lines p → q → p, both with a condition that fails: what must the runner do, and after how many steps can it know? Does it need to see an id twice?
- **P5. Signal order.** The runner emits `dialogue_started(graph)`, `line_started(id, line)`, `choice_made(id, index, choice)`, `line_finished(id)`, `dialogue_ended(graph, last_id)`, `flag_changed(flag, value)`. Write the sequence for the walk look → murmur → been_up → ask, choice 2 (the third available), → stay → end. Where does `flag_changed` fall for a choice that sets a flag, before or after `line_finished`? Why does the runner never call the box?
- **P6. One key, two meanings.** Built-in actions (measured): `ui_accept` is Enter, keypad Enter, Space (and in this project gamepad A); `ui_up` / `ui_down` / `ui_left` / `ui_right` are the arrow keys, the D-pad and the left stick. `ui_select` is Space and gamepad Y; `ui_cancel` is Escape (in this project, from Lesson 33, also gamepad B). In the project, Enter is also `step_flow` (Lesson 23), keypad Enter `play_voice_line` (29), Space `cycle_flow_view` (24), A `cycle_slice_view` (07), Y `cycle_normal_method` (01), the arrow keys `look_*` (00), the left stick `move_*` (02), D-pad up `toggle_crouch` (14), D-pad left and right `cycle_paint_view` and `toggle_contours` (03), Escape `release_mouse` (00). (a) Every lesson root reads its keys in `_unhandled_input()`. Godot calls `_unhandled_input()` on the nodes of the tree in reverse depth-first order (measured in a tree Root → Child1 → Grandchild, Root → Child2: Child2, Grandchild, Child1, Root). Where must the box sit for its `_unhandled_input()` to run before the lesson root's? (b) A focused `Button` presses itself when `ui_accept` is released. Does it mark the event as handled? (c) `Player._read_stick()` calls `Input.get_vector()` every physics tick. Does `set_input_as_handled()` stop the stick from walking the player? What must be done instead?
- **P7. A trigger in the world.** Rule: an entry fires when the trigger is armed and the runner is free; firing disarms it; it re-arms at an entry that comes at least `cooldown_seconds` (3 s) after the last exit. Enter at t = 0, exit at 1, enter at 2, exit at 2.5, enter at 4.5, exit at 5, enter at 8. Which entries start a conversation? What happens when the player stands still inside after the conversation ends? Why is the cooldown tested at the entry and not every frame?
- **P8. Blips in the mix.** `\dialogueBlip` computes amp · (sin x + 0.25 sin 2x) / 1.25 with x = 2π · freq · t and amp 0.5, under an envelope that rises in 2 ms and decays over 60 ms; the SuperCollider route plays it on the voice bus, whose fader is −11.1 dB; the duck's threshold is −26 dBFS, slope above 0.4, attack 10 ms, release 350 ms (Lesson 29). (a) Find the maximum of sin x + 0.25 sin 2x (set the derivative to zero; cos 2x = 2 cos² x − 1 turns it into a quadratic in cos x). What is the blip's peak in dBFS before the fader, and the key's peak after it? (b) If the key held that level, what gain would the duck apply to the music, (level / threshold)^(0.4 − 1)? (c) A blip lasts 60 ms and the peak follower needs time to rise; `look` makes 28 blips in 2.27 s (one per 2 non-space characters), one every 81 ms on average. Will the duck be deeper or shallower than (b), and than Lesson 29's duck under the voice line (about 3 dB on average)?

## 3. Read

### 3.1 The data: `dialogue_condition.gd`, `dialogue_choice.gd`, `dialogue_line.gd`, `dialogue_graph.gd`

Four Resource classes, no logic beyond small tests on their own fields. A `DialogueCondition` names one flag and the value it must have; a flag never written reads false, and an empty flag always passes. A `DialogueChoice` has button text, the id it leads to, a condition and a flag it sets when picked. A `DialogueLine` has a speaker, BBCode text, a `VoiceSample` (Lesson 29) or none, a next id, choices, a condition and a flag it sets when shown. `is_shown()` and `available_choices()` apply the conditions. A `DialogueGraph` holds the lines in a `Dictionary[StringName, DialogueLine]` keyed by id, a start id and a title.

Read the header of `dialogue_line.gd` on what follows a line: choices win over `next`, `next` is the fallback when every choice's condition fails, and an empty `next` ends the conversation. Ids are names a writer chooses (`look`, `ask`), not indices: inserting a line does not renumber the others, and the keys of the dictionary make two lines with one id impossible.

Open `game/data/dialogue/cairn_conversation.tres` in a text editor. Every line, choice and condition is a sub-resource inside the one file, with an id that names its owner (`Line_look`; `Choice_ask_0`, the first choice of `ask`; `Condition_been_up`, the condition of `been_up`). The lines `murmur` and `stay` refer to `res://data/audio/vo_murmur_01.tres`, the `VoiceSample` that F11 plays (Lesson 29). That answers Lesson 29 R6 one way: a line holds a reference to a sample and no loudness or zone of its own; loudness is the voice family's fader and the zone is where the listener stands, both owned by the mix.

Lesson 30 R4 asked when an edited line should change on screen. The box copies the line's text into its label when the line opens (`open_line()`), so a `REPLACE` reload of the graph while a line is shown changes nothing until the next line opens. The sample graph is not in Lesson 30's manifest; exercise E7 adds it.

### 3.2 Checking a graph: `reachable()`, `problems()`

`targets_of(id)` lists the ids a line can lead to: its `next` and the `next` of every choice, conditions ignored, because the question is the shape of the graph and not one walk. `reachable()` walks it breadth first from `start`; read the Q/A on why each id is marked seen before it is queued (a graph may loop back to an earlier question). `problems()` returns one sentence per defect: no start, a start that is not a line, an empty line, a line without text, a `next` or a choice that names no line, a choice without text, a line that cannot be reached. `test_32_dialogue_logic.gd` builds a graph with six defects and compares the list word for word, and requires the list to be empty for every `.tres` in `data/dialogue/`.

A check of this kind is the data's test. It runs without the scene, so a writer can run it after an edit (exercise E6 makes a tool of it).

### 3.3 The reveal rule: `typewriter.gd`

`visible_count(elapsed, rate, total)` returns min(total, floor(elapsed · rate + ε)). Read the header: the count is a function of elapsed time, not of frames. At 30 characters per second a frame rate of 60 reveals one character every second frame, 144 frames per second one in about five, and a frame of 0.1 s three at once; the line ends after total / rate seconds at any frame rate (P3(a)). The test steps the 68 characters of `look` at three rates: 136 frames at 60 fps (2.2667 s), 327 at 144 fps (2.2708 s), 46 at 20 fps (2.3000 s). Each ends within one frame of 68 / 30 = 2.2667 s.

`EPSILON` is the answer to P3(c). Six additions of 1/60 give 0.09999999999999999 in 64-bit floats; times 30 that is 2.9999999999999996, and floor gives 2 where 3 characters are due. The guard of 10⁻⁹ characters moves the count to 3 and is far below one character at any rate a person reads.

### 3.4 The walker: `dialogue_runner.gd`

Read the diagram at the top: signals point from the runner to the parts that show its state (box, sound, lesson root); calls point back from the parts that take the player's input (`advance()`, `choose(i)`). The runner holds no reference to a `Control`, so a test, a cutscene or a second box runs the same graph with no change (Nystrom's "Observer"). The order of signals is listed in the header (P5).

`start(graph, from)` refuses while another conversation runs and for an id that is not a line (with a warning). `advance()` refuses at a line that has available choices: only `choose(i)` leaves it, and `i` indexes the available choices, not the list in the file. `choose()` emits `choice_made`, sets the choice's flag (which emits `flag_changed`), emits `line_finished`, and enters the next line. `stop()` ends the conversation at once and still emits the current line's `line_finished`.

`_enter(id)` is the one place that moves. Read its Q/A: a line whose condition fails is added to `skipped` and the runner tries its `next`; a chain of skipped lines that loops would never end, so the loop runs at most as many steps as the graph has lines, N. A skipped line sets no flag, so the conditions do not change during the walk. After N skips either an id has repeated, and the walk from there repeats, or each of the N lines has failed its condition once; in both cases no line can be shown, and the conversation ends (P4(c)). The next candidate would be a repeat: N + 1 visits to N lines (pigeonhole). The flags live in the runner as `Dictionary[StringName, bool]`; the lesson root writes `climbed_face`, lines and choices write their own.

### 3.5 The box: `dialogue_box.gd`, `dialogue_box.tscn`

Open `scenes/ui/dialogue_box.tscn` in the editor and select each node. `DialogueBox` is a full-screen `Control` (anchors 0, 0, 1, 1) that ignores the mouse (`mouse_filter` 2), so it never blocks a click on the game. `Panel` is a `PanelContainer` anchored to the bottom edge between 15 % and 85 % of the width, 24 px above the bottom, 176 px tall by its offsets, with `grow_vertical` "begin": when its contents need more height, its top moves up and its bottom stays (P1(c)). Inside, `Rows` stacks `Speaker`, `Text`, `Choices` and `Hint`. `Text` is a `RichTextLabel` with BBCode on, `fit_content` on (its minimum height follows its text) and a custom minimum of 48 px; `Choices` is empty until a line offers choices.

Measured in a windowed run: at 1280 × 720 the panel is at (192, 520), 896 × 176 px; at 1920 × 1080 at (288, 880), 1344 × 176 px. With the three choices of `ask` it is 240 px tall at both sizes, its top at 456 and 816. The buttons are 31 px tall, 35 px apart (31 + the separation of 4). The panel asks for 139 px with no choices: 14 + 23 + 8 + 48 + 8 + 0 + 8 + 18 + 12, three separations because the empty `Choices` container is visible. That is less than the 176 px of the offsets, so the offsets decide. With three choices the contents ask for 139 + 3 · 31 + 2 · 4 = 240 px (P2).

In `dialogue_box.gd`, `open_line()` copies speaker and text, resets `visible_characters` to 0 (read the Q/A: setting `text` keeps the old count, measured 5 stays 5), and takes the total from `get_total_character_count()`, the number of characters the label draws, tags excluded (P3(b)). `_process()` adds the frame's time and asks `Typewriter` for the count. `characters_revealed(from, to, skipped)` reports each change. `_finish_reveal()` sets `visible_characters` to −1 (every character, also one added by a later edit) and then shows the hint or the choices. `accept()` is the one entry for `ui_accept`: during the reveal it shows the rest (`skipped` true); after it, it advances a line without choices; with buttons on screen it does nothing, because the focused button takes the key.

`_show_choices()` makes one `Button` per available choice and connects `pressed` to `_on_choice_pressed(i)`, which calls `runner.choose(i)`. Read the Q/A on focus neighbors: without them, `ui_down` on the last button stays put (measured); with them the focus wraps. `_clear_choices()` frees the buttons with `queue_free()`: it runs inside the pressed button's own signal (the choice enters the next line, which clears the choices), and freeing the emitter during its signal is an error.

`DialogueBox` lives in `DialogueLayer`, a `CanvasLayer` on layer 2, above the `HUD` (layer 1): the box draws over the lesson labels, and the panel's background (alpha 0.9) dims the labels behind it. F7 swaps these labels for the other lessons' labels (Lesson 30).

### 3.6 Input while the box is open

Read the header's Input paragraph and `_unhandled_input()`. While the box is open, every event that belongs to one of `HELD_ACTIONS` (`ui_accept`, `ui_select`, `ui_up`, `ui_down`, `ui_left`, `ui_right`) is marked handled with `get_viewport().set_input_as_handled()`, after a press of `ui_accept` without echo has called `accept()`. Godot stops a handled event before the next `_unhandled_input()` reader. The box's node, `DialogueLayer`, is the last child of the scene root, so in the reverse depth-first order (P6(a)) the box is asked before the player and before the root, whose script and its chain of base scripts read every lesson key.

The held list is wider than the keys the box uses. Space is `ui_select` as well as `ui_accept`; the built-in `ui_select` also holds gamepad Y, which is `cycle_normal_method` (Lesson 01), so Y does nothing while the box is open. D-pad left and right are `ui_left` / `ui_right` and also `cycle_paint_view` and `toggle_contours` (Lesson 03); they are held as well. The box does not read or hold `ui_cancel` (Escape; from Lesson 33 also gamepad B): Escape is also the player's `release_mouse` (Lesson 00), and it releases the mouse during a conversation as before.

Two measured facts shape this code. A focused `Button` presses on the release of `ui_accept` (its `button_down` fires on the press), and it does not mark the event handled: in a test harness the Enter that pressed a button still reached `_unhandled_input()`. Without the box's handler, Enter would pick a choice and also take a flow step (Lesson 23). A release alone does not press a button, which is why the Enter that finishes a reveal and creates the buttons does not also pick the first one on its release.

Marking an event handled does not reach the polled devices. `Player._read_stick()` and the camera's look read `Input.get_vector()` every physics tick, and the polled state is the device's, handled or not. The left stick is `ui_up` / `ui_down` and also `move_forward` / `move_back`; the arrow keys are `ui_up` / `ui_down` and also `look_up` / `look_down`. `MovementHold` (read its three Q/As) answers P6(c): while choices are on screen, the lesson root swaps the player's `stick_response` for a `HeldStickResponse`, a subclass whose `apply()` returns zero for every raw vector, and sets `stick_look_speed` to 0. It writes back the saved values when the choices go. Setting `walk_speed` to 0 was tried first: `BodyPlayer` divides by it (Lesson 11), and the bones received NaN rotations.

A first version used a plain `StickResponse` with inner and outer deadzone 1.0, on the reasoning that a raw stick has length at most 1. `Input.get_vector()` breaks that bound by one rounding step. Pushed past the rim, the axes give a vector longer than 1, and `get_vector()` divides it by its length; the division runs in 32-bit floats (`Vector2`), and for some directions the quotient has length 1.0000001192 = 1 + 2⁻²³, the next 32-bit float above 1 (measured: 32 of 3600 directions in steps of 0.1°, among them 4.6°, 8.7°, 15.5°, 40.6°). `apply()` tests `magnitude <= inner_deadzone`, which is false for 1.0000001192 against 1.0; `shape()` then clamps `inverse_lerp(1, 1, m)` = +∞ to 1, and the raw vector passes at full length. In the scene, the player walked at 2.9 m/s with the choices on screen. The subclass makes no comparison, so no length passes. `test_32_dialogue_logic.gd` feeds it the vector (1.0000001, 0), and `test_32_dialogue_scene.gd` pushes the stick past the rim at 4.6°.

The rule of when to hold is the root's `hold_rule`: `NEVER`, `DURING_CHOICES` (the default: the player may walk away from a line of text but not while choosing), `WHOLE_CONVERSATION`.

### 3.7 The trigger: `dialogue_trigger.gd`

`DialogueTrigger` is an `Area3D` on no physics layer that masks layer 1, the player's. On no layer, nothing detects it: the player's ground rays and the camera's spring arm pass through. It counts only the body named in `player`; any other body on layer 1 that the box overlaps is reported by `body_entered` and ignored (`_counts()`). Its `CollisionShape3D` is a box of `half_extents`, made in `_ready()` as an internal child. The script is `@tool`, so the box is drawn in the editor too; the editor does not save internal children (Lesson 01).

Read the timeline in the header and `notice_entered()`. Re-arming is decided at an entry: armed again if the player has been outside for at least `cooldown_seconds` since the last exit (`rearms()`, static so a test can call it). An armed entry fires only if the runner is free and the optional `once_flag` is not set; otherwise it counts as refused and the trigger stays armed. `body_entered` and `body_exited` call `notice_entered(now)` and `notice_exited(now)` with the engine clock; the tests pass their own times.

In the scene, `Talk` is a child of `Cairn` at (0, 1.2, 0), a 5 × 3 × 5 m box around the stack. Its center is at (16, 1.35, −34) in the world; the player starts 6.02 m from it, outside. Placed inside by a test, the player starts the conversation 3 physics frames later.

### 3.8 Sound: `dialogue_sound.gd`, `32_dialogue.scd`

Read the header's diagram. On `line_started`, a line with a `voice` plays through `voice_line` (the scene's `Voice`, Lesson 29), which routes it to SuperCollider while `/mix/ready` arrives and to Godot's players otherwise. `play_voice()` puts the line's sample into `voice_line.sample`, plays, and puts the old sample back, so F11 still plays Lesson 29's line; read the Q/A on why only `SwappableVoiceLine` (Lesson 30) hands the new stream to its players.

A line without a voice gets blips. `_on_characters_revealed()` reads the box's parsed text once per line (at `from` 0), counts the characters shown in each call that are not spaces, and plays one blip per `blip_every` (2) of them, at most one per call, none for a skipped reveal; read its three Q/As. The pitch is a step of the major pentatonic scale chosen by the character's code modulo 5 (`blip_ratio()`), so a line always has the same melody. The 57 non-space characters of `look` give 28 blips.

On the Godot route, `make_blip()` builds the blip once as 16-bit PCM: 2646 frames at 44.1 kHz, a sine and a quarter-amplitude octave, a 2 ms attack, an exponential decay with time constant 12 ms, peak 0.5 (16384 of 32767). An internal `AudioStreamPlayer` on the `Voice` bus plays it with `pitch_scale` set to the step's ratio. On the SuperCollider route the node sends `/dialogue/blip f` (frequency in Hz) to the `Osc` autoload's destination. `audio/supercollider/32_dialogue.scd` block 1 defines `\dialogueBlip`; block 2 adds it to the voice family (`~mix.familyOf`) and plays each message in the mix's source group on the voice bus. The blip then passes the voice strip (−11.1 dB), writes the duck's key, and is sent to the zone reverbs like the voice line.

`tools/dialogue_nrt.sh` renders `look`'s 28 blips, on the schedule the game produces at 60 frames per second, through `\mixStrip` and `\mixDuckProbe` of `29_mix.scd`, and prints:

```
BLIP raw peak -7.18 dBFS; after the voice fader (-11.1 dB) -18.28 dBFS, 7.72 dB above the duck threshold (-26 dBFS)
DUCK 28 blips over 2.267 s (68 characters at 30.0 per second, one blip per 2 counted): mean gain -0.79 dB, deepest -1.89 dB; within 0.5 dB of 0 58.0 ms after the last blip
```

The SuperCollider blip peaks lower than amp 0.5 (−7.18 against −6.02 dBFS): the octave and the fundamental do not reach their peaks at the same instant, the sum peaks at 1.1009 (P8(a)), and it is divided by 1.25. The Godot blip is normalized to 0.5 by construction.

### 3.9 The root, the scene, the tests, the tools

`src/lessons/dialogue_boxes.gd` extends Lesson 31's root and adds no key. Its `_ready()` connects five signals: `Climb.state_changed` sets `climbed_face` when a climb starts; `dialogue_started`, `dialogue_ended`, `choices_shown` and `choices_hidden` drive `MovementHold` by `hold_rule`. Read the Q/A on why the connections are made in code and not in the editor's Node dock (T5 makes one there). `_exit_tree()` releases the hold. `_update_hud()` writes three short lines into `HUD/DialogueLabel`, at the top right (read the Q/A): the left column of lesson labels fills the height of a 720 px window, and its labels grow with their text. In the label's rows (16 to 96 px) the widest of them is `PlantLabel`, which ends at 963 px; the label spans 980 to 1264 px (284 px; its longest lines measure 256 px) and ends above `WindLabel`, whose top is at 102 px (measured in a 1280 × 720 window). With Lesson 24's view on (Space), `WaterLabel` takes `PlantLabel`'s place there and ends at 932 px with the springs' paths; a Shift+Space path with a longer `last:` line moves that edge to the right. Lesson 21's `MeshLabel` and Lesson 22's `CurvatureLabel` (keys - and `) occupy the same corner; while either is on, `DialogueLabel`'s text is drawn over theirs (Known limits, Lessons 24 and 32, in `docs/architecture.md`).

The scene is the Lesson 31 scene with the root renamed `DialogueBoxesLesson` and its script replaced, `Talk` added under `Cairn`, `Dialogue` and `DialogueSound` added before `HUD`, `HUD/DialogueLabel`, and `DialogueLayer` with an instance of `dialogue_box.tscn` as the last node.

`test_32_dialogue_logic.gd` runs without the lesson scene: a linear graph (the signal order, the end), choices (refused `advance()`, indices among the available choices, a flag), conditions (a skipped line, filtered choices, index 1 picking the second available choice), a loop of skipped lines ended after 2 steps, `problems()` on a broken graph, the sample graph's two walks, `Typewriter` with the rounding case and the three frame rates, the box driven by hand (the line `been_up`: 97 characters as a string, 74 as text; 15 visible after 30 frames of 1/60 s; the reveal ends after 148 frames with 74 `characters_revealed` signals and one `reveal_finished`; a skip from 3 to 20; buttons, wrapping focus, a press), the trigger's timeline (fires at t = 0 and t = 8, not at 2 or 4.5; a busy runner refused without disarming; `once_flag`), `make_blip()` and `blip_ratio()`, 28 blips for `look`, none for a voiced line or a skipped rest, and `MovementHold` (zero for raw vectors up to length 1 and for the rim vector (1.0000001, 0)).

`test_32_dialogue_scene.gd` runs the scene with `Osc` on a local socket: wiring; the flag from `Climb.state_changed`; the trigger through physics (3 physics frames; no second start while the player stays inside); Enter and Space reaching the box and not Lessons 23 and 24; the stick pushed to 0.9 for 30 physics frames with the choices on screen (raw 0.90, shaped 0, ground speed 0 m/s), then past the rim at 4.6° (raw length 1.000000119, shaped 0, ground speed 0 m/s); the D-pad moving and wrapping the focus without toggling the stance; gamepad A picking the focused choice without cycling the slice view; the stick restored; the signal order of the whole walk; the cooldown through physics (cooldown set to 0.25 s: a visit outside of 4 physics frames does not re-arm, one of 0.4 s does); `/dialogue/blip` messages on the SuperCollider route (one float, a pentatonic step above 440 Hz, as many as counted) and `/mix/voice 0` for `murmur`; blips in the `BlipPlayer` on the Godot route; the HUD label (its left edge right of every left-column label in its rows); the input map of Lessons 15–30 and `ui_accept` with gamepad A; no dialogue in the Lesson 31 scene (the `run/main_scene` check moved to `test_33_menu_scene.gd`, Lesson 33); `DialogueSound.blip_volume_db` equal to the voice fader of `ir_manifest.json` in every lesson scene from 32 on (a copy of the fader, as Lesson 29's T6 answer describes). It sends key and button events with `root.push_input()`, which delivers them at once (GUI first, then `_unhandled_input()`), and the stick with `Input.parse_input_event()`, which updates the polled state.

`tools/dialogue_nrt.sh [folder] [characters per second] [blip every]` renders and measures the blips (section 3.8); one run takes about 3 s.

## 4. Run and observe

Press Cmd+R. The player drops onto the stream's south bank, as in Lessons 25–31. Press F7 until `LightLabel` and `DialogueLabel` (top right) show.

- **O1. The trigger.** Read `DialogueLabel`'s second line. Walk west toward the cairn and watch the line change from "outside, armed" at the moment the conversation starts. How far from the stones are you? Compare with `half_extents` in the Inspector (P7).
- **O2. The reveal.** Watch the first line appear. Count seconds against P3(a). Press Enter during the reveal of the next line without a voice and watch `DialogueLabel`'s third line ("reveal n / total").
- **O3. Keys that belong to two actions.** While a line is shown, press Space and keypad Enter, and look at the stream's flow view (Lesson 24) and listen for F11's line (Lesson 29). After the conversation ends, press Space again and watch the flow view.
- **O4. Choices.** At "Which way from here?" push the left stick or the arrow keys up and down. Does the body walk? Does the camera turn? Press the D-pad down past the last choice. Pick one with A or Enter, then push the stick again.
- **O5. A flag from the game.** Leave the box (walk out and wait 3 s), climb the climbing face (key 0 at the face, Lesson 15), come back, and walk in again. Which line is new, and which choice changed (P4)? Read `DialogueLabel`'s first line during the conversation.
- **O6. The cooldown.** After a conversation, step just outside the box and back in within a second. Then wait outside for longer than 3 s and step in. Stand still inside after a conversation ends.
- **O7. Blips in the mix.** Boot the SuperCollider server yourself (`s.boot` in the IDE; the tools here never do), start the sources and the mix as in Lesson 29's O8 (blocks 1–2 of 05, 06, 25 and 27, blocks 1–4 of 28, blocks 1–4 of `29_mix.scd`), then run `32_dialogue.scd` blocks 1–2, start the game and talk to the cairn. Listen to the music under a line without a voice, then under `murmur`. Run `tools/dialogue_nrt.sh` and compare its numbers with P8 and with what you heard.
- **O8. Another window size.** Resize the game window, taller and wider, then narrow. Watch the panel's edges and the text's line breaks against P1.

## 5. Tweak

Restore each change after the observation.

- **T1. The rate.** In the Inspector of `DialogueLayer/DialogueBox`, set `characters_per_second` to 8, then to 120, then to 0. Watch a line and count blips by ear (Godot route). With `blip_every` 2 and at most one blip per frame, derive the rate above which a frame at 60 frames per second can make two blips due (how many counted characters must one frame reveal?). Does every rate above that bound drop a blip for `look`?
- **T2. Growing down.** In `dialogue_box.tscn`, set `Panel`'s `grow_vertical` to "End" (1). Open the choices. Where do the buttons go? Then set it to "Both".
- **T3. The hold rule.** On the scene root, set `hold_rule` to `NEVER` and repeat O4; then to `WHOLE_CONVERSATION` and try to walk away from the first line.
- **T4. Without the handled mark.** In `dialogue_box.gd`, `_unhandled_input()`, comment out `get_viewport().set_input_as_handled()`. Repeat O3 and O4 with Enter, Space, keypad Enter, the D-pad and A, and list which lesson actions now fire with each key. Which reader comes first and why does it matter (P6(a))?
- **T5. A connection made in the editor.** Select `Dialogue` in the Scene dock, open the Node dock, and connect its `flag_changed` signal to a new method on the scene root that prints the flag. Save, run, finish a conversation with a choice that sets `chose_upstream`, and read the Output. Open the `.tscn` in a text editor and find the `[connection …]` line. Which form makes the wiring easier to read for this lesson, and which for a scene that a designer edits? Remove the connection and the method.
- **T6. One stream per step.** In `dialogue_sound.gd`, `blip()`, the Godot route sets `pitch_scale`, which shortens the blip by the same ratio (to 36 ms at step 9). Replace it with five `AudioStreamWAV`s made by `make_blip(blip_frequency * ratio, blip_seconds, BLIP_RATE)` in `_ready()`, one per step, and play the one for the step at `pitch_scale` 1. Compare the two by ear on a long line. Which is closer to the SuperCollider blip, whose length does not depend on the pitch?

## 6. Exercises

- **E1 ★ Punctuation pauses.** Make the reveal wait after `.`, `,`, `?` and `!` (for example 0.25 s after a period, 0.1 s after a comma). Keep it a function of elapsed time: derive the count from the time and the positions of the punctuation in the parsed text, and extend the tests with the frame-rate check of section 3.3.
- **E2 ★ A speaker resource.** Replace `DialogueLine.speaker` (a string) with a `DialogueSpeaker` Resource that holds the name, a name color, a blip frequency and an optional portrait texture. Show the portrait to the left of the text in the box. Keep old `.tres` files loading: what happens to a saved string property that the class no longer has?
- **E3 ★★ A history log.** Add a panel that lists the lines shown in the current conversation (speaker and parsed text), opened with a key while the box is open, scrolled to the end, closed with the same key. Which runner signal feeds it, and where in the input order must its handler sit?
- **E4 ★★ And, or, not.** `DialogueCondition` tests one flag. Add `DialogueAll` and `DialogueAny` conditions that hold an array of conditions, keep `passes(flags)` as the one interface, and extend `describe()` and `problems()` (an empty `DialogueAll`: what should it return?). Write a line in the sample graph that needs two flags.
- **E5 ★★ Words in the world.** Show the line `murmur` as a `Label3D` above the water instead of in the box (billboard on, fixed size off). Derive its world height so that its text is as tall on screen as the box's text at 3 m, and measure what happens at 1 m and 10 m. When does text belong in the world, and when in a `CanvasLayer`?
- **E6 ★★ A graph checker for writers.** Write `tools/dialogue_check.sh` (a headless SceneTree script) that loads every `.tres` under `data/dialogue/`, prints `problems()` per file, prints each graph as Graphviz `dot` text (lines as nodes, `next` and choices as edges labeled with their conditions), and exits nonzero on a problem. Render one graph with `dot` if it is installed.
- **E7 ★★ A conversation that reloads.** Copy Lesson 30's manifest, add an eighth name `cairn_conversation` to the copy, and assign the copy to the Lesson 32 scene's `Assets` (the Lesson 30 tests count seven names in the original). Let the root restart a running conversation at its current line when the registry reloads the graph in place. Decide what happens when the current line's id no longer exists. Compare with section 3.1's answer to Lesson 30 R4.
- **E8 ★★★ A text format.** Write an importer (`EditorImportPlugin`, Lesson 31's addon folder) that reads a plain-text file of lines such as `look: You: Five stones...`, `-> murmur`, `* Upstream, to the east. -> upstream [if not climbed_face]`, and produces a `DialogueGraph` resource. Report `problems()` as import errors. Compare your format with ink's or Yarn Spinner's for the sample conversation: which features of theirs would your graph need new fields for?

## 7. Reflect

- **R1.** Lesson 33 builds a settings screen for analog response curves. Which parts of this lesson carry over: a `CanvasLayer` above the HUD, anchors and containers, focus neighbors, the handled mark on UI actions, the hold on polled input? Which of them would a pause menu need that the dialogue box did not (the game's time stopping, `process_mode`)?
- **R2.** Lesson 31 R2 asked what an Inspector plugin or a dock for dialogue Resources would show. With `problems()` and `targets_of()` in hand, sketch it: a graph view, a list of problems, a "play from here" button that runs `DialogueRunner` in the editor. Which of these need the runner to be `@tool`, and which can live in plain classes as Lesson 31 did?
- **R3.** The flags live in the runner and vanish when the scene closes. What would a save file hold, and which object should own the flags: the runner, the lesson root, an autoload? Compare with decision 0005 (the OSC sender as an autoload) and with Lesson 30's argument against a global registry.
- **R4.** The music ducks under a voice and, on the SuperCollider route, by a little under blips. Should the score (Lesson 28) also know that a conversation is running: a calmer section, a held chord? Which signal would the score's reporter connect, and what would it send?
- **R5.** A player who reads at a low rate, a player who reads fast, a player who cannot hear the blips. Which settings would serve each (rate, auto-advance, a visual cue in place of the blip), and which of them belong in Lesson 33's settings screen?

## 8. Answers

<details><summary>P1</summary>

(a) Left = 0.15 W, right = 0.85 W, bottom = H − 24, top = H − 200. At 1280 × 720: x 192, width 896, top 520, height 176. At 1920 × 1080: x 288, width 1344, top 880, height 176. The windowed measurement gives these rectangles.

(b) The width and the x position scale with the window (anchors 0.15 and 0.85 are fractions); the height (176) and the distance from the bottom (24) keep their pixel values (both anchors of the vertical edges are 1, so only the offsets count).

(c) With `grow_vertical` "begin", a minimum size larger than the offsets give moves the top edge up and keeps the bottom: at 1280 × 720 the 240 px panel spans 456 to 696 (measured). With "end" the top stays at 520 and the bottom moves down past the window's edge, and the last button is cut off. With "both" each edge moves by half the excess (T2 gives the measured rectangles).
</details>

<details><summary>P2</summary>

(a) 14 + 23 + 8 + 48 + 8 + 0 + 8 + 18 + 12 = 139 px: the margins, four children, three separations (the empty container is visible and takes a separation). 139 < 176, so the offsets decide and the panel stays 176 px tall.

(b) One choice: 139 + 31 = 170 px, still inside 176. Two: 139 + 2 · 31 + 4 = 205 px. Three: 139 + 3 · 31 + 2 · 4 = 240 px. The panel grows from two choices on. Measured in a windowed run: `Rows` asks for 113, 144, 179 and 214 px for zero to three choices (plus 26 px of margins), and the panel is 176, 176, 205 and 240 px tall.

(c) Three lines of text are 69 px (measured content height) with `fit_content`, more than the custom minimum of 48: the text adds 21 px, `Rows` asks for 134 px and the panel for 160 px without choices, still inside 176. With three choices the panel is 261 px tall, its top at 435. Every line of `cairn_conversation.tres` fits in one line at 856 px of text width (measured: `get_line_count()` 1 for `been_up`, the longest).
</details>

<details><summary>P3</summary>

(a) 68 / 30 = 2.267 s. At 60 frames per second 136 frames, half a character per frame; at 144, 327 frames (2.2708 s), 0.21 characters per frame; at 20, 46 frames (2.3000 s), 1.5 characters per frame. The line ends at the first frame at or after 2.267 s (measured in `test_32_dialogue_logic.gd`).

(b) 97 characters as a string, 74 as text: `[color=#c8a060]` has 15 characters and `[/color]` 8, and none of them is drawn. Counted as a string, the reveal would take 97 / 30 = 3.23 s instead of 74 / 30 = 2.47 s, and while it passed over the tag the visible text would not change for 15 / 30 = 0.5 s. `get_total_character_count()` returns 74 and `visible_characters` counts the same characters. For `murmur`, `[i][wave amp=18 freq=3]...hhhm...[/wave][/i]` has 44 characters and 10 of text.

(c) The sum is 0.09999999999999999, not 0.1; times 30 it is 2.9999999999999996, and floor gives 2. Three characters are due. `Typewriter.EPSILON` corrects it (section 3.3).
</details>

<details><summary>P4</summary>

(a) look, murmur, ask; `been_up` is skipped. `ask` offers "Upstream, to the east.", "South, to the climbing face." and "Listen a while longer." (three of four; the "again" choice needs the flag).

(b) look, murmur, been_up, ask; `ask` offers "Upstream, to the east.", "Back to the face, to climb it again." and "Listen a while longer." The two choices that lead to `face` exclude each other.

(c) The runner must end the conversation. A skipped line sets no flag, so the conditions do not change during the walk, and a line that failed once fails again. After N skips (N = the number of lines) either an id has repeated, and from a repeated id the walk repeats forever, or each of the N lines has failed once. In both cases no line can be shown. The runner counts steps down from `graph.lines.size()`; for p → q → p it ends after 2 skips with `skipped` = [p, q], no line shown, `dialogue_ended` with an empty last id (tested). No id has repeated at that point: both lines have failed, which is enough. The third candidate would be p again, three visits to two lines (pigeonhole), so the runner need not see an id twice.
</details>

<details><summary>P5</summary>

dialogue_started, line_started look, line_finished look, line_started murmur, line_finished murmur, line_started been_up, line_finished been_up, line_started ask, choice_made ask 2, line_finished ask, line_started stay, line_finished stay, dialogue_ended stay (`test_32_dialogue_scene.gd` records this order in the scene, through the keys). A choice that sets a flag emits `flag_changed` after `choice_made` and before `line_finished` (tested with a hand-built graph: choice, flag, finish, start).

The runner never calls the box because the box is one of several listeners (the sound, the root's hold, the HUD) and some runs have none (a test). If the runner called the box, it would need a reference to it, and each new listener would change the runner.
</details>

<details><summary>P6</summary>

(a) After the lesson root's other children: the last child of the root is asked first among them, and the root itself last. `DialogueLayer` is the last node of the scene. The player, an earlier child, is asked after the box; the root, whose base scripts read `step_flow`, `cycle_flow_view`, `play_voice_line` and `cycle_slice_view`, is asked last.

(b) No. The Enter that pressed a focused button still reached `_unhandled_input()` in a harness (measured). The box marks it handled.

(c) No. Polling reads the device's state. The stick would walk the player while it moves the focus. `MovementHold` changes the player's response to the stick instead: in the scene test the stick at 0.9 for 30 physics frames left the shaped stick at 0 and the ground speed at 0 m/s, while the raw value read 0.90; pushed past the rim at 4.6°, the raw length read 1.000000119 and the shaped stick stayed 0. The held response must reject that length too (section 3.6).

The held list also covers keys the box does not use: gamepad Y (`ui_select`, also `cycle_normal_method`) and D-pad left and right (`ui_left` / `ui_right`, also `cycle_paint_view` and `toggle_contours`) do nothing while the box is open. Escape (`ui_cancel`) is not held and still releases the mouse.
</details>

<details><summary>P7</summary>

t = 0 fires (armed). t = 2: outside for 1 s, not re-armed. t = 4.5: outside since 2.5, 2 s, not re-armed. t = 8: outside since 5, 3 s ≥ 3, re-armed and fires. `test_32_dialogue_logic.gd` checks this timeline. A first version of the test used an exit at 5.2 and an entry at 8.2; 8.2 − 5.2 is 2.999999999999999 in 64-bit floats (2.99999999999999911…, two 64-bit steps below 3), below 3, and the entry did not fire. Times that come from a clock do not land on such boundaries; times typed into a test do.

Standing still inside after the end: no exit, so no re-arming; no second conversation (tested through physics, 20 physics frames inside after the end).

At an entry both times are known (the last exit and now), and nothing else needs the answer. A per-frame test would do work every frame for a result used once per entry.
</details>

<details><summary>P8</summary>

(a) With f(x) = sin x + 0.25 sin 2x, f′(x) = cos x + 0.5 cos 2x = cos² x + cos x − 0.5. Setting it to zero gives cos x = (√3 − 1) / 2 = 0.366 (the other root, −1.366, is not a cosine), sin x = 0.9306, and f = sin x · (1 + 0.5 cos x) = 1.1009. The blip's peak is 0.5 · 1.1009 / 1.25 = 0.4404, −7.12 dBFS: below amp 0.5 (−6.02 dBFS) because the two partials do not peak together and the sum is divided by 1.25. `tools/dialogue_nrt.sh` measures −7.18 dBFS for its blip at 440 Hz; the measured blip also carries the envelope, which is below 1 at the instants of the waveform's peaks. The largest product of the two is a negative peak of the waveform at 1.84 ms, near the end of the 2 ms rise, where the envelope is 0.993 (−0.06 dB): −7.12 − 0.06 = −7.18 dBFS. After the fader: −7.18 − 11.1 = −18.28 dBFS measured (−18.22 from the formula), 7.72 dB above the threshold.

(b) −0.6 · 7.72 = −4.6 dB, if the key held its peak.

(c) Shallower than both. The measured duck over `look` averages −0.79 dB, deepest −1.89 dB, and the gain is back within 0.5 dB of 0 58 ms after the last blip. Each blip decays within its 60 ms, and the follower closes 90 % of the remaining distance to the peak in 10 ms (a time constant of 10 ms / ln 10 = 4.3 ms, by the convention of Lesson 29); the blip's level falls during those milliseconds, so the follower never reaches the full level, and the gaps between blips let it fall. Lesson 29's voice line ducks about 3 dB on average. The blips mark that someone speaks without pushing the music down as a voice does.
</details>

<details><summary>O1</summary>

The conversation starts when the player's capsule (radius 0.35 m, `scenes/player.tscn`) first touches the box, not when its center enters. The center is then on the boundary of the box grown by the radius (the Minkowski sum of the box and the capsule's disk): 2.5 + 0.35 = 2.85 m from the box's center along its local x and z axes, which are the cairn's, turned 30° about y (the cairn's transform), and up to 2.5 · √2 + 0.35 = 3.89 m toward a corner, where the grown box is rounded. The second line changes to "inside, cooldown, fired 1/1". In the scene test the conversation started 3 physics frames after the body was placed inside.
</details>

<details><summary>O2</summary>

The first line takes 68 / 30 = 2.27 s. Enter during a reveal shows the rest at once; the third line jumps from "reveal n / total" to "reveal total / total" and the hint changes from "show all" to "next". Lines with a voice (`murmur`, `stay`) have no blips; their short text (10 characters) is revealed in a third of a second.
</details>

<details><summary>O3</summary>

While the box is open, Space and keypad Enter advance the conversation and do nothing else: the flow view does not change and F11's line does not play from the key (the voiced lines play their own sample through the same `Voice`). The scene test checks that Enter queues no flow step and Space leaves the flow view unchanged. With the box closed, Space cycles the flow view, as in Lesson 24.
</details>

<details><summary>O4</summary>

The body does not walk and the camera does not turn while the buttons are shown (`DialogueLabel`: "held"); the focus moves. Down past the last choice wraps to the first. After the pick the stick walks the player again. Tested: stick 0.9 for 30 physics frames, ground speed 0 m/s; D-pad down, up, up: button 2, then wrapped to button 3; A picked the focused choice; the stance and the slice view unchanged.
</details>

<details><summary>O5</summary>

`been_up` ("From up on the climbing face, the water looked like a crack in the ground.") appears after `murmur`, and "South, to the climbing face." is replaced by "Back to the face, to climb it again." The flag is set when the climb starts (`ClimbController.State.CLIMBING`), not at the top. `DialogueLabel`'s first line shows the current line's id.
</details>

<details><summary>O6</summary>

Back in within a second: no conversation. After more than 3 s outside: the conversation starts. Standing still inside: nothing. The scene test checks the same rule with a cooldown of 0.25 s: a visit outside of 4 physics frames did not re-arm, a visit of 0.4 s did.
</details>

<details><summary>O7</summary>

Expected from the measurements: under the blips the music dips by less than 2 dB and recovers between lines; under `murmur`, the voice line of Lesson 29, it dips by about 3 dB on average (Lesson 29 O5, offline). The offline render gives mean −0.79 dB and deepest −1.89 dB for the blips (P8). Which you hear depends on the music's level and the speakers; the render does not.
</details>

<details><summary>O8</summary>

The panel keeps 15 % margins left and right and its 24 px gap at the bottom; its height stays 176 px (240 px with three choices). A narrow window makes the text wrap onto more lines; `fit_content` makes the text taller. Without choices, three lines of text still fit in 176 px; with choices, every added line of text raises the panel's top by its height (P2(c): 261 px for three lines and three choices).
</details>

<details><summary>T1</summary>

The bound. With `blip_every` 2 the counter holds 0 or 1 at the start of a frame. A frame that reveals n counted characters makes floor((counter + n) / 2) blips due: two need counter + n ≥ 4, so n ≥ 3. A frame at rate r reveals floor(r / 60) or one more character; 3 is possible only when r / 60 > 2, above 120 characters per second. At 120 every frame reveals 2, and no blip is dropped.

Measured for `look` (68 characters as text, 57 of them counted; the 11 spaces are not) at 60 frames per second, the box stepped by hand: 8 characters per second, 28 blips over 510 frames (8.5 s); 30, 60, 90, 120, 121 and 122, 28 blips each; 123, 27; 124 to 126, 28; 127, 27; 128 and 129, 28; 130, 26; 131, 27; 135, 26; 140, 27; 145, 24; 149, 27; 150, 24; 180, 23; 240, 17. Between 120 and 180 a frame reveals 2 or 3 characters, and a drop needs a frame of 3 characters none of which is a space, with the counter at 1; whether that happens depends on where the spaces fall, so of the whole-number rates the first drop for `look` comes at 123 (27 of 28), and the count does not fall with every step of the rate. Just above 120 the first frame of 3 is frame ceil(60 / (r − 120)), and the line ends at frame 34, where `Typewriter.visible_count()` is clamped at the 68 characters of text; below r = 120 + 60 / 33 ≈ 121.82 no frame of 3 comes before the end. A scan in steps of 0.01 finds the first drop at 121.82: frame 33 reveals characters 65 to 67 ("ace"), with the counter at 1. At 0 the whole line appears in `open_line()` in one call with `skipped` false, and that one call plays one blip. `DialogueLabel`'s third line counts the blips.
</details>

<details><summary>T2</summary>

Measured at 1280 × 720 with three lines of text and three choices (a 261 px panel; 176 px from the offsets): "Begin" puts the panel at 435 to 696. "End" keeps the top at 520 and puts the bottom at 781, 61 px below the window, and the last button is cut. "Both" moves each edge by 42.5 px, the top to 477.5 and the bottom to 738.5. "Begin" keeps the box above the bottom edge for any number of choices up to the window's height.
</details>

<details><summary>T3</summary>

`NEVER`: the stick walks the player while it moves the focus, and the camera turns with the arrow keys. `WHOLE_CONVERSATION`: the stick does nothing from the first line to the end; the player cannot walk out of a conversation and must finish it.
</details>

<details><summary>T4</summary>

Measured on a copy of the project with the line commented out, one key at a time while `look` is revealed: Enter queues a flow step (Lesson 23), Space cycles the flow view (24), keypad Enter plays F11's line (29), A cycles the slice view (07), D-pad up toggles the stance (Lesson 14's `toggle_crouch`); the probe did not check the other D-pad actions. Each key also does its box action. With the line in place, none of these fires. The box is still asked first, so it acts before the readers; the mark is what stops the event after it.
</details>

<details><summary>T5</summary>

The editor writes a line of the form `[connection signal="flag_changed" from="Dialogue" to="." method="…"]` into the `.tscn`. The connection works the same at run time. For this lesson, code keeps the five connections and the rules they serve on one page; for a designer, the editor's connection is visible in the Node dock without reading code, and survives a script change that does not rename the method.
</details>

<details><summary>T6</summary>

With `pitch_scale` the high steps are shorter and brighter (36 ms at the ratio 1.68); with one stream per step every blip lasts 60 ms. The SuperCollider blip has the same length at every pitch (its envelope takes `dur` = 0.06 s), so the five streams are closer to it. The cost is five buffers of 2646 frames instead of one.
</details>
