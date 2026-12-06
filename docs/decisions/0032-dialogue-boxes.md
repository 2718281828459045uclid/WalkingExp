# 0032. Dialogue as a graph of Resources walked by a runner node; signals from the runner to the views, calls back; the built-in ui_accept with the UI actions marked handled while the box is open; a hold on the polled stick during choices

Status: accepted, 2026-12-05 (Lesson 32). Follows decisions 0004 (asset pipeline: code holds no asset paths), 0005 (the OSC sender autoload) and 0029 (mix and space).

## Context

`plan.md` asks for an editing interface that separates code and assets. Lesson 32 adds text for the player: conversations with branches, shown in a box, started from the world. Measured facts (Godot 4.6.2, macOS; headless and windowed SceneTree runs):

- Godot's built-in `ui_accept` holds Enter, keypad Enter and Space, and no gamepad button; `ui_select` holds Space and gamepad Y; `ui_cancel` holds Escape (Lesson 33 adds gamepad B in this project). `ui_up` / `ui_down` / `ui_left` / `ui_right` hold the arrow keys, the D-pad and the left stick.
- Every one of these keys already carries a lesson action: Enter `step_flow` (23), keypad Enter `play_voice_line` (29), Space `cycle_flow_view` (24), gamepad A `cycle_slice_view` (07), gamepad Y `cycle_normal_method` (01), D-pad up `toggle_crouch` (14), D-pad left and right `cycle_paint_view` and `toggle_contours` (03), the arrows `look_*` (00), the left stick `move_*` (02), Escape `release_mouse` (00). Every lesson root, and the player, reads its keys in `_unhandled_input()`.
- `_unhandled_input()` runs in reverse depth-first order: in a tree Root → Child1 → Grandchild, Root → Child2 the order was Child2, Grandchild, Child1, Root.
- A focused `Button` presses on the release of `ui_accept` and does not mark the event handled: the Enter that pressed it reached `_unhandled_input()`. A release alone does not press a button. `ui_down` on the last of several buttons does not move the focus unless focus neighbors are set.
- `Player._read_stick()` and the camera look poll `Input.get_vector()` every physics tick; a handled event does not change the polled state. Setting `walk_speed` to 0 to stop the body produced NaN bone rotations (`BodyPlayer` divides by it).
- `Input.get_vector()` divides a vector longer than 1 by its length in 32-bit floats; with the stick pushed past the rim, 32 of 3600 directions gave length 1 + 2⁻²³ = 1.0000001192. A `StickResponse` with inner deadzone 1.0 passes such a vector at full length (the player walked at 2.9 m/s).
- `RichTextLabel.get_total_character_count()` counts drawn characters without BBCode tags and is available right after `text` is set, inside or outside the tree. Setting `text` keeps the old `visible_characters`.
- Six frames of 1/60 s sum to 0.09999999999999999 in 64-bit floats; floor(sum · 30) is 2 where 3 characters are due.
- With Lesson 31 handing this lesson a scene whose lesson labels fill the left column of a 720 px window, a new label has no room there.

## Decision

1. **Data.** A conversation is a `DialogueGraph` Resource: `DialogueLine`s keyed by `StringName` ids in a typed dictionary, a start id. Lines name their successor (`next`) or offer `DialogueChoice`s; `DialogueCondition`s on lines and choices test one boolean flag each. Lines, choices and conditions are sub-resources of one `.tres` per conversation under `game/data/dialogue/`; a line refers to a Lesson 29 `VoiceSample` for a recorded voice. `problems()` lists defects as sentences; the tests require it to be empty for every graph in the folder.
2. **Runner.** `DialogueRunner` (a Node) walks a graph and holds the flags. It emits signals (`dialogue_started`, `line_started`, `choice_made`, `line_finished`, `dialogue_ended`, `flag_changed`) and is driven by calls (`start()`, `advance()`, `choose(i)`, `stop()`). It holds no reference to a view. A line whose condition fails is skipped, at most as many steps as the graph has lines.
3. **View.** `DialogueBox` (a `Control` scene under `game/scenes/ui/`) shows a line, reveals it by `visible_characters` against `get_total_character_count()`, with the count a function of elapsed time (`Typewriter`, with a 10⁻⁹ rounding guard), and makes one `Button` per available choice with wrapping focus neighbors. It sits in a `CanvasLayer` (layer 2) that is the last node of the scene.
4. **Input.** The box uses the built-in `ui_accept`, `ui_up`, `ui_down`; the project adds gamepad A to `ui_accept` through `ProjectSettings`. No new action. While open, the box handles `ui_accept` presses without echo and marks every event of `ui_accept`, `ui_select` and the four `ui_*` directions handled, so the lesson roots never see them; gamepad Y and D-pad left and right do nothing during a conversation. It leaves `ui_cancel` alone, so Escape still releases the mouse.
5. **Polled input.** While choices are shown (the root's `hold_rule`, default `DURING_CHOICES`), `MovementHold` swaps the player's `stick_response` for a `HeldStickResponse`, a `StickResponse` subclass whose `apply()` returns zero for every raw vector without comparing its length to a deadzone, and sets `stick_look_speed` to 0, then restores both. No earlier script changes.
6. **Trigger.** `DialogueTrigger` (`@tool` Area3D on no layer, mask 1) fires one conversation per entry, re-arms at an entry at least `cooldown_seconds` after the last exit, refuses while the runner is busy (staying armed), and can be limited to one conversation with `once_flag`. The test of the cooldown happens at the entry; the trigger has no per-frame work.
7. **Sound.** `DialogueSound` plays a line's `VoiceSample` through the scene's `VoiceLine` (Lesson 29's route) and, for lines without one, a blip per two revealed non-space characters (at most one per frame, none for a skipped reveal): `/dialogue/blip f` to `audio/supercollider/32_dialogue.scd`, which plays it on the voice family's bus of the mix, or an internal `AudioStreamPlayer` on the `Voice` bus.
8. **Glue.** The lesson root makes the connections in code: `Climb.state_changed` sets the flag `climbed_face`; the runner's and box's signals drive the hold. `HUD/DialogueLabel` sits at the top right, three short lines.

## Consequences

- A writer edits conversations without touching code; a graph that would strand the player is reported by `problems()` and by the tests. Ids keep references stable when lines are inserted.
- The runner runs without a box (tests walk graphs headless); a second view (a history log, a world-space bubble) connects to the same signals.
- Enter, Space, keypad Enter, A and the D-pad do nothing but dialogue while the box is open (measured with and without the handled mark); gamepad Y does nothing. Keys outside the UI actions stay live, Escape among them.
- The hold depends on the player's exported properties (`stick_response`, `stick_look_speed`); a later player class without them is not held. Lesson 14's `toggle_axial_deadzone` key during a hold replaces the held response.
- The reveal takes total / rate seconds at any frame rate. Above 120 characters per second at 60 fps (more than 2 characters per frame) a frame can make two blips due and one is dropped; for the sample's first line the first drop at a whole-number rate comes at 123 (27 of 28), and 150 gives 24.
- On the SuperCollider route the blips key the duck: 28 blips of the sample's first line through the voice strip (−11.1 dB) peak at −18.28 dBFS and duck the music by −0.79 dB on average, −1.89 dB at most (`tools/dialogue_nrt.sh`).
- The flags are lost when the scene closes; saving them is left to a later decision.
