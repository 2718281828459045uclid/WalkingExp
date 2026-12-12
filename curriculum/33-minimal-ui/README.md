# Lesson 33. Minimal UI

Lesson scene: `game/scenes/lessons/33_minimal_ui.tscn`. Open it and press **Cmd+R** (Run Current Scene; F6 on Windows and Linux). **Cmd+B** (Run Project; F5 on Windows and Linux) runs the same scene: it is the newest lesson's scene (`run/main_scene`) and the last one of the course. The scenes of Lessons 00–32 are unchanged.

## 1. Orientation

The world is finished: terrain, a body that walks, climbs and crawls, rocks, light, sky, water, plants, wind, a score, a mix, a registry of assets, an editor plugin, a conversation. Its interface is a column of debug labels. This lesson adds the three parts of an interface that a player expects of any game, and keeps them small:

1. One look for every piece of text and every box: a `Theme`. How does a label find its font and its background? (theme lookup, type variations, overrides; P1, P2)
2. A pause menu. What does "paused" mean for an engine that runs physics, scripts, audio and shaders, and for a second program, SuperCollider, that runs beside it? (`SceneTree.paused`, `process_mode`; P3) Which keys open it, when every key already has a job? (event order, focus; P4)
3. A settings screen for the analog response curves of Lessons 02 and 14, the look, the audio levels of Lesson 29, and the text speed of Lesson 32. How does one number describe a curve? (P5, P6) Where are the values kept between runs, and what happens when the file is missing or broken? (P7) How do levels reach SuperCollider, and what does it do with a pause? (P8)

The method. `UiThemeBuilder` builds the game's `Theme` in code; `tools/ui_theme.sh` saves it as `game/data/ui/walkingexp_theme.tres`, and the scenes assign the file. `PauseMenu` sits in a `CanvasLayer` with `process_mode` ALWAYS at the end of the scene: it reads Escape and gamepad Back before any other node, pauses the tree, frees the mouse, and tells SuperCollider. Its settings page is built from a list: `GameSettings` defines 14 settings in code, applies each change at once to copies of the response resources, and stores the values in a `ConfigFile` at `user://settings.cfg`. A `ResponsePlot` draws the stick and trigger curves with `_draw()` while the sliders move. `audio/supercollider/33_menu.scd` receives `/mix/level` and `/game/pause` on the Lesson 29 mix.

The scene is the integrated world of the course: the Lesson 32 scene with nodes added and none rewritten, with every lesson's keys still in place except the two that now open the menu (section 3.8).

Goal served (`plan.md`): "sensitive analog control, even more sensitive than the triggers in Death Stranding", through response curves the player can tune, and "a robust editing interface that separates code and assets": the theme is one asset, the settings one file, and a new setting is one line of code.

Files:

| File | Role |
|---|---|
| `game/src/ui/ui_theme_builder.gd` | `UiThemeBuilder` (static `build()`): fonts, styleboxes, colors, 13 type variations, the custom type `ResponsePlot`. |
| `tools/ui_theme.sh`, `tools/godot/ui_theme.gd` | Build the theme and save it with `ResourceSaver`. |
| `game/data/ui/walkingexp_theme.tres` | The saved theme (written by the tool, never by hand). |
| `game/src/ui/pause_menu.gd`, `game/scenes/ui/pause_menu.tscn` | `PauseMenu` (Control): the main page (Resume, Settings, Quit), the settings page, pause and mouse, `/game/pause`. |
| `game/src/ui/settings_store.gd` | `SettingsStore`: the list of settings (`Spec`), the values, clamping, `ConfigFile` save and load. |
| `game/src/ui/game_settings.gd` | `GameSettings` (Node): defines the 14 settings, applies each value to the scene's objects, sends `/mix/level`. |
| `game/src/ui/trigger_curve.gd` | `TriggerCurve` (static): the trigger curve's shape as one number, the start slope. |
| `game/src/ui/settings_menu.gd` | `SettingsMenu` (PanelContainer): one row per setting, Reset, Back, the plots. |
| `game/src/ui/response_plot.gd` | `ResponsePlot` (Control): a response curve, its deadzones and the live input, drawn in `_draw()`. |
| `game/src/ui/focus_chain.gd` | `FocusChain` (static): focus neighbors through a list, with wrap-around. |
| `game/src/player/settings_player.gd`, `game/scenes/settings_player.tscn` | `SettingsPlayer` (a `CrawlingPlayer`): look sensitivity and inversion. |
| `game/scenes/ui/themed_dialogue_box.tscn` | Lesson 32's dialogue box with its styles moved into the theme. |
| `game/src/lessons/minimal_ui.gd` | Scene root. Extends Lesson 32's root; copies the response resources, starts the settings, writes `HUD/MenuLabel`. |
| `game/scenes/lessons/33_minimal_ui.tscn` | The Lesson 32 scene with the theme on every HUD label, the themed box, `Settings`, `HUD/MenuLabel` and `PauseLayer`. |
| `game/project.godot` | `run/main_scene`; the action `toggle_pause_menu`; gamepad B added to `ui_cancel`. |
| `audio/supercollider/33_menu.scd` | `\menuLevel` and the responders for `/mix/level` and `/game/pause` on the Lesson 29 mix. |
| `tools/menu_nrt.sh`, `tools/sc/menu_nrt.scd` | Offline render of the level stage and a strip; prints the pause fade, the mute, a level step. |
| `game/tests/test_33_settings.gd`, `test_33_menu_scene.gd` | Tests (section 3.9). |
| `docs/decisions/0033-minimal-ui.md` | Why a built theme, a menu that reads Escape first, settings on copies, a `ConfigFile`, a lowered mix during the pause. |

Controls: Escape or gamepad Back (Select) opens the pause menu and frees the mouse. In the menu: Up and Down (arrow keys, D-pad, Tab and Shift+Tab) move the focus; Enter, Space or gamepad A press a button; on the settings page Left and Right (arrow keys, D-pad) change the focused slider by one step, move between Reset and Back, and do nothing on a check button, where Enter, Space or A toggles it; Escape or gamepad B goes back one page (settings → main → game), and the settings are saved on the way. Resume closes the menu and captures the mouse again. Every key of the Lesson 32 scene still works while the menu is closed, with two changes in this scene: Escape no longer only releases the mouse (it opens the menu, which releases it), and gamepad Back no longer cycles the terrain's debug view (Tab still does).

Reading:

- Godot documentation, manual pages "GUI skinning and themes" (tutorials/ui/gui_skinning), "Using the theme editor" (tutorials/ui/gui_using_theme_editor), "Theme type variations" (tutorials/ui/gui_theme_type_variations), "Pausing games and process mode" (tutorials/scripting/pausing_games), "Keyboard/Controller Navigation and Focus" (tutorials/ui/gui_navigation), "Custom drawing in 2D" (tutorials/2d/custom_drawing_in_2d), "Data paths" (tutorials/io/data_paths: `user://`), "Saving games" (tutorials/io/saving_games).
- Godot documentation, class reference `Theme` (`set_type_variation()`, `get_theme_item_list()`), `Control` (`theme`, `theme_type_variation`, `get_theme_stylebox()`, `add_theme_*_override()`, `focus_neighbor_*`, `focus_next`, `focus_previous`, `_draw()`, `queue_redraw()`), `StyleBoxFlat`, `SystemFont`, `FontVariation`, `SceneTree` (`paused`), `Node` (`process_mode`), `ConfigFile`, `Range` and `HSlider` (`step`, `set_value_no_signal()`), `CheckButton`, `ScrollContainer` (`follow_focus`), `Curve` (tangents), `CanvasItem` (`draw_polyline()`, `draw_dashed_line()`), `Input` (`mouse_mode`).
- Gerald Farin, *Curves and Surfaces for CAGD*, 5th ed., Morgan Kaufmann, 2002, section "Cubic Hermite Interpolation" (chapter "Polynomial Interpolation"): the cubic Hermite basis used in section 3.4.
- Game Accessibility Guidelines, https://gameaccessibilityguidelines.com — "Allow controls to be remapped", "Allow interfaces to be resized", "Provide separate volume controls"; a checklist against which this lesson's settings are small (Reflect R3).

Full entries: `docs/references.md`, sections "Software architecture" and "Input shaping and filters". This lesson has no surface geometry; there is no DDG reading.

No earlier exercise is solved here. No earlier script changed. Among earlier tests, `test_32_dialogue_scene.gd` alone changed: it hands its `run/main_scene` check to `test_33_menu_scene.gd`, and Lesson 32's section 3.9 says so. `project.godot` gained one action, `toggle_pause_menu` (Escape and gamepad Back), and one event, gamepad B on `ui_cancel`; both were written through `ProjectSettings`, every event with device −1.

Earlier questions that point here: Lesson 30 R5 (the override folder against a settings file for a player's curve), Lesson 31 R3 (a curve drawn by an Inspector plugin against one drawn in the game), Lesson 32 R1 (what carries over from the dialogue box to a pause menu) and R5 (which reading settings belong on a settings screen). Sections 3.2, 3.4 and 3.5 return to them. Reread Lesson 02 section 3 on `StickResponse.shape()`, Lesson 14 section 3.1 on `TriggerResponse.apply()` and its `Curve`, Lesson 29 on the mix's strips and groups, and Lesson 32 sections 3.5 and 3.6 on the box, anchors and input order before section 3.

## 2. Predict

Work these on paper before reading the code. Values used below: the stick response `data/input/walk_stick_response.tres` (inner deadzone 0.12, outer 0.95, exponent 1.6); the trigger response `data/input/trigger_response.tres` (inner 0.05, outer 0.95) with `trigger_curve.tres` (points (0, 0) and (1, 1), right tangent of the first 0.5, left tangent of the second 1.5); the theme as listed in section 3.1; a 1280 × 720 window.

- **P1. Where a label finds its theme.** A `Control` looks for a `theme` on itself, then on its parent if the parent is a `Control`, and so on up to a `Window`; items the chain lacks come from Godot's default theme. The scene: `MinimalUiLesson` (Node3D) → `HUD` (CanvasLayer) → `StreamLabel` (Label); `PauseLayer` (CanvasLayer) → `PauseMenu` (Control, `theme` set) → `SettingsPage` (PanelContainer) → … → `Rows` (VBoxContainer). (a) If the theme were assigned only to the root `Window` (`get_tree().root.theme`), would `StreamLabel` get it? (b) `SettingsMenu` creates a `Label` in code and adds it to `Rows` after the scene has loaded. Does it get the theme? (c) A plain `Node` is inserted between `PauseMenu` and `SettingsPage`. What happens to the settings page's look?
- **P2. Variations and overrides.** The theme sets: for `Label`, `font_color`; for `HudLabel` (base `Label`), the `normal` stylebox, `font_outline_color`, `outline_size` 4; for `HudLabelSmall` (base `HudLabel`), `font_size` 14; the theme's default font size is 16. (a) `DialogueLabel` has `theme_type_variation` `HudLabelSmall`. Which `font_size`, which `normal` stylebox, which `font_color` does it get, and from which type? (b) A label with variation `HudLabel` and an override `theme_override_font_sizes/font_size = 20`. Which size wins? (c) Lesson 32's labels each carried three overrides (a box, an outline color, an outline size), and one also a font size. Why does a theme make a later restyling cheaper, and what does it cost the first time?
- **P3. What stops.** `SceneTree.paused = true` skips `_process()`, `_physics_process()` and the input callbacks of every node whose `process_mode` resolves to PAUSABLE; the default is INHERIT, and the root is PAUSABLE. For each, say whether it keeps running while the menu is open: (a) the player's body and the physics servers; (b) the day cycle (Lesson 19, advanced in `_process()`); (c) the OSC reporters of Lessons 05–29 that send from their ticks; (d) an `AudioStreamPlayer` in the middle of a sample; (e) the water's flow phases, computed from `TIME` in `stream_water.gdshader`; (f) the menu's buttons, inside `PauseLayer` with `process_mode` ALWAYS; (g) SuperCollider's score, which runs its own clock in another process.
- **P4. Who reads Escape.** In the project, Escape belongs to `release_mouse` (Lesson 00, read by the player) and to Godot's `ui_cancel`; gamepad Back belongs to `cycle_debug_view` (Lesson 01, read by the lesson root). This lesson adds `toggle_pause_menu` (Escape, Back). `_unhandled_input()` runs in reverse depth-first order (Lesson 32 P6). (a) Where must `PauseLayer` sit for the menu to see Escape before the player? (b) If the menu did not mark the event handled, what would happen to the mouse and to the debug view when it opens? (c) While the menu is open the tree is paused. Does the player still read Escape? (d) On the settings page, 14 rows plus Reset and Back are linked as a list with wrap-around. From the first slider, how many presses of Down return to it? What does Up do from the first slider? (e) A focused slider takes Left and Right to change its value. Suppose `link()` set only the top, bottom, next and previous neighbors. What would Right do on the check button "Invert horizontal", and what would a second Right do?
- **P5. A curve from one number.** A `Curve` with two points (0, 0), (1, 1) is, in y, the cubic Hermite polynomial with end slopes k0 and k1: c(t) = (t³ − 2t² + t) k0 + (−2t³ + 3t²) + (t³ − t²) k1. (a) Show that the t³ coefficient is k0 + k1 − 2. (b) Choose k1 so that it vanishes and write c(t) and c′(t). (c) For which k0 is c′(t) ≥ 0 on [0, 1]? (d) Lesson 14's curve has k0 = 0.5, k1 = 1.5. Is it of this form? Compute c(0.5) for k0 = 0, 0.5, 1, 1.2, 2.
- **P6. Through the response.** `StickResponse.shape(m)` returns 0 for m ≤ inner, else t^exponent with t = clamp((m − inner) / (outer − inner), 0, 1). `TriggerResponse.apply(r)` returns 0 for r ≤ inner, else c(t) with t from the same rescaling. (a) The stick at m = 0.5 with the defaults: what is the speed fraction? (b) The settings change the exponent to 2.4 and the inner deadzone to 0.2. Same m? (c) The trigger at r = 0.5 with the defaults, and with start slope 1.2? (d) The inner-deadzone slider has step 0.01 and range [0, 0.5]. One press of Right from 0.12: which value, and which objects change?
- **P7. The file.** The settings file is a `ConfigFile`: `[section]` headers and `key=value` lines whose values are Godot literals. The store keeps `[meta] version=1`, clamps numbers into each range, and refuses a value of the wrong type. Predict what `load()` returns and which values result for: (a) no file; (b) `[stick] exponent=9.0` (range 0.25–4) with the version line; (c) `exponent="fast"` and `[look] invert_x=1`; (d) `exponent=2` (an int); (e) the same file without `[meta]`; (f) `[stick` (a broken header); (g) an unknown key `wobble=3`. Which of these should the HUD report, and how?
- **P8. Levels and the pause fade.** The audio sliders hold offsets in dB from −40 to +6; −40 means muted. Godot's buses are set to base + offset (Lesson 29's layout gives `Reverb_open_field` a base of −14.65 dB); the `Reverb_` buses carry only the voice's wet copies, so their offset is voice + reverb. SuperCollider sets a family strip's fader to the family's gain plus the offset (music: −9.8 dB). The pause lowers the SuperCollider master through `Lag.kr(targetDb, 0.25)`: a one-pole lag on the dB value that reaches the target to within 1/1000 of the step after 0.25 s (for the 12 dB pause step: within 0.012 dB). (a) Reverb at −5: the bus volume? And with the voice at −12 as well? (b) Music at −12: the strip's fader? (c) The pause step is −12 dB. After how long is the master within 0.5 dB of −12? (d) The master slider at −40 sends −120 dB. After how long is the level at −60 dB? Is a lag on dB a good fade for a mute?

## 3. Read

### 3.1 The theme: `ui_theme_builder.gd`, `walkingexp_theme.tres`, `tools/ui_theme.sh`

A `Theme` is a table of values keyed by (item name, type name) in five kinds: colors, constants, fonts, font sizes, styleboxes (and icons, unused here). `get_stylebox("normal", "Button")` is a button's background; `get_color("font_color", "Label")` a label's text color. Read the header of `ui_theme_builder.gd` and its two Q/A blocks: where a control finds its theme, and why the theme is built in code.

`build()` creates the fonts (`_fonts()`: a `SystemFont` that names faces in order of preference, a `FontVariation` for titles, a fixed-width `SystemFont` for numbers), sets the default font and size 16, declares the 13 type variations of `VARIATIONS` with their base types, and fills the items in six helpers. Read `_labels()`: the HUD box and outline that every lesson label carried as overrides since Lesson 03 are now three items of the variation `HudLabel`. Read `_buttons()` and its Q/A on the focus box, which draws a frame without a fill over the button's state. Read `_sliders()`: a slider is three boxes, and the track's content margins set its thickness. `_plot()` sets items of a type that is no Godot class, `ResponsePlot`; any control can read them with `get_theme_color(name, "ResponsePlot")`.

`tools/ui_theme.sh` runs `tools/godot/ui_theme.gd`, which calls `build()` and saves the result with `ResourceSaver.save()`. The saved file has 21 types, 61 items, 288 lines (measured). Repeated runs write the same file byte for byte (measured: two runs over the file and one after deleting it). The sub-resource ids come from a generator that starts in the same state in each Godot process, and each run makes the same draws. A change to the builder that adds or reorders a sub-resource can renumber the ids after it, so the diff of such a change holds more lines than the change; the test compares items, not text. `build()` takes 5.5 ms and loading the `.tres` 3.4 ms in a headless run (measured), so either could run at start; the file exists so that scenes assign it like any other asset (decision 0004) and so that the editor's theme editor can open it.

Theme lookup. A `Control` walks up while the parent is a `Control` (or the `Window` at the top) and takes the first `theme` it meets. A `CanvasLayer` is neither, so the walk stops there. Measured: a theme on the root `Window` reached a label that is a child of the root and did not reach one under a `CanvasLayer`; a plain `Node` between two controls also stopped the walk. In the lesson scenes every label sits under a `CanvasLayer` (`HUD`, `DialogueLayer`, `PauseLayer`), so the theme is assigned to each top control: the 15 HUD labels, the dialogue box, the pause menu. Within the menu one assignment reaches every descendant, also the rows built later in code.

The font change has a measurable effect: Godot's default font has a line height of 23 px at size 16, the theme's `SystemFont` 20 px (17 px at 14). A three-line HUD label is 78 px tall instead of 87, and `WindLabel` is 1045 px wide instead of 1121 (measured in both scenes at 1280 × 720).

### 3.2 The pause menu: `pause_menu.gd`, `pause_menu.tscn`

Read the header of `pause_menu.gd`: what a pause stops and the input rules. `pause_menu.tscn` holds a full-screen `Control` with the theme, a `Panel` that dims the game (`MenuDim`, ignores the mouse), the main page (a centered `PanelContainer`, 360 × 220 px in a 1280 × 720 window, measured) and the settings page (anchors 0.05 to 0.95, 1152 × 648 px). The scene places it in `PauseLayer`, a `CanvasLayer` with layer 3 (above the HUD and the dialogue box at 2) and `process_mode` ALWAYS, the last node of the scene.

`open()` sets `get_tree().paused`, stores the mouse mode and the focused control, makes the mouse visible, shows the main page with Resume focused, and sends `/game/pause 1`. `close()` saves the settings, hides the pages, unpauses, restores the mouse mode and the focus (read its two Q/A blocks), and sends `/game/pause 0`. `_exit_tree()` unpauses a tree whose menu was open: the pause belongs to the `SceneTree`, not to the scene.

What stops, measured in a windowed run with the menu open: the player's position, the day cycle's hour and the number of OSC messages sent stayed the same over 20 frames; an `AudioStreamPlayer` reported `stream_paused` true and its playback position stood at 1.245 s over 30 frames; a pausable `Button` did not react to `ui_accept`, one under `process_mode` ALWAYS did. Shader `TIME` did not stop: a probe shader that shows `fract(TIME · 0.25)` advanced by 0.121, that is 0.48 s of `TIME`, in 0.50 s of pause. The water (`stream_water.gdshader`) and the hollow's fog (`hollow_fog.gdshader`) read `TIME`, so they keep moving behind the menu; the plants sway from phases that `WindDriver` advances in `_process()`, so they stand.

`_unhandled_input()`: with the menu closed, `toggle_pause_menu` opens it; with the menu open, `toggle_pause_menu` or `ui_cancel` goes back one page. Both cases mark the event handled; read the two Q/A blocks, which say which mark matters. Opening pauses the tree inside the handler, and Godot skips paused nodes for the rest of the event's trip: without the first mark, Back still left the debug view alone (measured). Closing runs the tree again inside the handler: without the second mark, the Back that closed the menu also cycled the debug view (0 → 1), and the Escape that closed it released the mouse that `close()` had just captured (measured in a windowed run on a copy of the project). `_on_resume_pressed()` marks the release of Enter that pressed Resume; no reader acts on that release today (measured: no flow step without the mark).

The mouse. `close()` restores the mode from before rather than always capturing: a run that freed the mouse on purpose keeps it free. Measured in a windowed run: captured (2) → visible (0) with the menu open → captured (2) after Resume. Headless runs report visible whatever is set; the test checks `requested_mouse_mode`.

Lesson 32 R1 asked what carries over from the dialogue box to a pause menu. Carried over: a `CanvasLayer` above the HUD (layer 3, over the box's 2), anchors and containers (the main page centered, the settings page at anchors 0.05 to 0.95), focus neighbors (now set by `FocusChain`, with wrap-around), and the handled mark on the keys the menu reads. Not needed: the hold on polled input (`MovementHold`), since the pause skips the player's `_physics_process()` and nothing but the plot polls the stick. New: the pause itself, and `process_mode` ALWAYS on `PauseLayer`, so that the menu runs while the rest of the tree stands (Tweak T3).

### 3.3 Settings as data: `settings_store.gd`

`SettingsStore` knows nothing of the game. A `Spec` holds a section, a key, a label, a default, a range and step (or `is_bool`), and a format for the value label. `define()` and `define_bool()` add one; `value()` and `set_value()` read and write; `set_value()` clamps through `Spec.accept()`, refuses a wrong type, and emits `changed(section, key, value)` only when the value differs. Read the Q/A in `accept()` on why the store clamps and does not snap to the step: snapping is not exact in binary floats (0.5 + `snappedf(0.07, 0.01)` gave 0.57000000000000006, measured), and a value read from a `.tres` would no longer equal the file.

`save()` writes `to_config()`: `[meta] version=1` and one section per settings section. `load()` starts from the defaults (`reset()`), then: a missing file gives status MISSING and `ERR_FILE_NOT_FOUND`; a parse error or a file without `[meta] version=1` gives CORRUPT; otherwise every key present is passed to `set_value()`, and refused keys are listed in `rejected`. Read the Q/A on the version check: a file of random bytes parsed as a `ConfigFile` with no sections (measured).

The file the scene writes, with the defaults, as Godot writes it: a blank line after each header and between sections (308 bytes, measured):

```
[meta]

version=1

[stick]

inner_deadzone=0.12
outer_deadzone=0.95
exponent=1.6

[trigger]

inner_deadzone=0.05
outer_deadzone=0.95
start_slope=0.5

[look]

sensitivity=1.0
invert_x=false
invert_y=false

[audio]

master_db=0.0
voice_db=0.0
reverb_db=0.0
music_db=0.0

[dialogue]

characters_per_second=30.0
```

`user://` is the project's user folder: on macOS `~/Library/Application Support/Godot/app_userdata/WalkingExp/` (measured with `OS.get_user_data_dir()`).

### 3.4 Applying settings: `game_settings.gd`, `trigger_curve.gd`, `settings_player.gd`

Read the header of `game_settings.gd`: the five sections and what each changes. `start(responses, trigger)` stores the objects to edit, captures every bus volume, defines the settings (`_define()`), connects the store's `changed` signal to `_apply()`, loads the file, applies every value, and registers `/mix/ready` on Lesson 28's receiver. The defaults are the values the objects hold at that moment, so the `.tres` files of Lessons 02, 14 and 32 stay the one place where tuned values live.

`_apply()` per section:

- `stick`: the keys are the property names; each value goes to the radial response and to the axial response of Lesson 14's key 8. One setting serves both shapes.
- `trigger`: the deadzones as properties; `start_slope` through `TriggerCurve.set_start_slope()`, after creating a `Curve` if the response had none (read the Q/A).
- `look`: three properties of `SettingsPlayer`, when the player has them.
- `audio`: `_apply_audio()` sets Godot's buses to base + offset and mutes at −40, and sends `/mix/level` for master, voice and music. The `Reverb_` buses carry only `VoiceLine`'s wet copies, so they take voice + reverb and are muted when either slider is at −40 (read the Q/A): the voice slider then lowers the voice's reverb on both routes, as the voice fader before the send does in `\mixStrip`.
- `dialogue`: the box's `characters_per_second`.

`trigger_curve.gd`. Read the header's derivation: a two-point `Curve` is a cubic Hermite polynomial in y; with k1 = 2 − k0 the cubic term vanishes and c(t) = k0 t + (1 − k0) t², which never decreases for k0 in [0, 2]. `is_parabola()` checks the two points and that the end tangent equals 2 − k0: two points with other tangents are a cubic (read its Q/A). `start_slope()` reads k0 back (1 for no curve, NaN for a curve of another form, such as three points or two points with tangents 0.5 and 0.5); `set_start_slope()` rebuilds the curve with two points and the two tangents. Lesson 14's file is of this form with k0 = 0.5. `Curve.sample()` agreed with the formula to 1.14 · 10⁻⁷ for k0 = 0, 0.25, …, 2 (measured; the curve stores 32-bit floats).

`settings_player.gd`. Read its Q/A: the factor and the signs act in `_rotate_camera()`, through which the mouse and the right stick both pass, and not in `stick_look_speed`, which Lesson 32's `MovementHold` sets to 0 during choices and writes back afterward.

Lesson 30 R5 asked whether a player's curve belongs in the override folder or in a settings file. The override folder replaces a whole asset by a file of the same name; the settings file holds a few numbers that are applied on top of the project's assets. A curve described by its start slope is such a number, and the project's `trigger_curve.tres` stays the default that Reset returns to.

Copies. `minimal_ui.gd` duplicates the radial, axial and trigger responses and the trigger's curve before it calls `start()`. Read its two Q/A blocks: a `.tres` is loaded once and shared by every scene that names it, so a slider writing into the shared object would change Lessons 02–32 for the rest of the session; and `duplicate(true)` kept the external `trigger_curve.tres` as the same object (measured).

### 3.5 The settings page: `settings_menu.gd`, `response_plot.gd`

Read the header and the Q/A on building rows in code. `build()` makes, for each section, a heading (`MenuSection`) and for each setting a row: a name label (`MenuRowLabel`, 190 px), an `HSlider` with the spec's range and step or a `CheckButton`, and a value label (`MenuValue`, the fixed-width font). Read the Q/A in `_add_row()` on marking the focused row: a slider shows focus only by its brighter filled part, so the row's label switches to the variation `MenuRowLabelFocused` while the slider holds the focus. `refresh()` writes the store's values into the controls with `set_value_no_signal()`, so the refresh does not call back into the store. Reset calls `settings.reset()` and refreshes; Back saves and emits `back_requested`.

Measured in a 1280 × 720 window: the rows need 537 px and the scroll area is 509 px tall, so the page scrolls by 28 px; with `follow_focus` on the `ScrollContainer`, focusing the last row scrolled it by 28 px. `follow_focus` scrolls only as far as the focused control needs: after a wrap from Back to the first slider the first heading stayed 23 px above the view, so `build()` scrolls to the top when the first control takes the focus (read the Q/A; measured after the change: 0). The two plots are 340 × 250 px.

`_input()` swallows the left stick's motion events while the page is visible. Read its Q/A: the left stick is part of `ui_up` / `ui_down`, so it would move the focus while the player pushes it to watch the plot; marking the event handled keeps it from the GUI, and `Input.get_vector()`, which the plot polls, still sees it.

`response_plot.gd`. Read the header's mapping from the unit square to pixels, (u, v) → (left + u · width, bottom − v · height), with y flipped so that v = 1 is at the top. `samples()` evaluates the response at `segments` + 1 points; `_draw()` draws the background, a quarter grid, the deadzone bands, the dashed diagonal y = x, the curve as a polyline, the caption and the live dot with a readout. `_draw()` runs only after `queue_redraw()` or a resize; `_process()` asks for a redraw when the live input moves by more than 0.002, and polls only while the plot is visible in the tree (read the Q/A: the plot's own `visible` stays true while the menu is hidden, and `PauseLayer` processes always). The colors come from the theme type `ResponsePlot`. The stick plot shows `shape()` of the radial copy; the trigger plot `apply()` of the trigger copy, so the plot shows the values the player is using.

Lesson 31 R3 compared a curve drawn by an Inspector plugin with one drawn in the game. `ResponsePlot` takes a `Callable` and two numbers and knows no game class, so an `EditorInspectorPlugin` could add it with `add_custom_control()` under a `StickResponse` in the Inspector; the editor would draw the same plot from the same code (Exercise E1's range slider could serve both too). Lesson 32 R5 asked which reading settings belong here: the text speed is one row (`dialogue/characters_per_second`); auto-advance and a visual cue in place of the blips are left to the exercises' pattern.

### 3.6 Focus for keyboard and gamepad: `focus_chain.gd`

Read the header. Godot moves the focus on `ui_up` / `ui_down` / `ui_left` / `ui_right` by `focus_neighbor_top` / `_bottom` / `_left` / `_right` when set, and otherwise by searching for the nearest control in that direction; Tab and Shift+Tab use `focus_next` / `focus_previous`. `link()` sets the top and bottom neighbors and `focus_next` / `focus_previous` along a list, the last leading back to the first, points the left and right neighbors of each control at the control itself, and gives each control `FOCUS_ALL`. Read the two Q/A blocks. The search found nothing below a slider without neighbors (measured), and it cannot wrap. Left and Right: a focused slider takes them before the focus moves (also at the ends of its range, measured), but on a `CheckButton` nothing takes them, and an unset neighbor starts the search; the self-neighbors keep the focus in place. `SettingsMenu` then links Reset and Back to each other, since they sit side by side. `walk()` follows the neighbors without sending events, for tests.

Every page starts with a focused control: Resume when the menu opens, Settings when the player comes back from the settings page (`show_main()`), the first slider when the settings page opens. The default `ui_*` actions already cover the arrow keys, the D-pad and the left stick (measured); this lesson adds gamepad B to `ui_cancel`, whose default is Escape alone.

### 3.7 Sound: `33_menu.scd`

Read the header: the two messages, how the file sits on the Lesson 29 mix, and the pause rule.

```
/mix/level   name level   s f   master, voice or music; dB offset, -120 for muted
/game/pause  paused       i     1 menu open (tree paused), 0 closed
```

Block 1 defines `\menuLevel`: `ReplaceOut` of the master bus with itself times a gain, the lagged sum of the master level and, while paused, `pausedDb` (−12). Read its two Q/A blocks: a one-pole lag on dB moves most of a step at the start and the rest over the remaining time, and takes the same time for a drop and a rise of the same size; a fade with the same dB per second throughout is a straight ramp in dB. Block 2 starts the stage at the head of the master group, before `\mixMaster` reads the bus (read the Q/A), and defines the two responders: `/mix/level master` sets the stage, a family name sets that strip's `gainDb` to the family's gain plus the offset, so 0 dB gives back Lesson 29's fader. Block 3 reports, block 4 frees the stage and restores the faders.

The pause rule: the mix is lowered by 12 dB, not stopped. The settings page changes levels while the game is paused, and a silent mix would leave nothing to listen to. Godot's own players are silent during the pause (section 3.2), and the score keeps its clock.

`GameSettings` sends the three levels when the settings load, on each change, and again on each `/mix/ready` that SuperCollider sends once per second (Lesson 29), so a mix started after the game gets them. `MusicIn` is pausable: a `/mix/ready` that arrives during the pause is read after it. Changes made during the pause go out at once, from the menu.

`tools/menu_nrt.sh` renders block 1 and a Lesson 29 strip offline with a constant input of 1, so a sample's level in dB is the gain, and prints (measured, about 2 s per run):

```
PAUSE pausedDb -12.0 dB, fadeTime 0.25 s: -11.988 dB at 0.25 s after the pause; within 0.5 dB of -12.0 dB after 0.115 s
RETURN within 0.5 dB of 0 dB after 0.115 s; -0.012 dB at 0.25 s after the resume
MUTE -60 dB after 0.025 s; -119.88 dB at 0.25 s after the mute
LEVEL within 0.5 dB of -6 dB after 0.197 s
STRIP music fader -9.8 dB: -9.8 dB before, -21.8 dB after the offset -12 (at 1.9 s and 2.5 s)
```

### 3.8 The root and the scene: `minimal_ui.gd`, `33_minimal_ui.tscn`, `themed_dialogue_box.tscn`

`minimal_ui.gd` extends Lesson 32's root and adds no key. `_ready()` calls `super()`, makes the copies (section 3.4), starts `Settings`, hands it to the menu, and updates the HUD. Read the Q/A on why the settings start here and not in `GameSettings._ready()`: children are ready before their parent, and the copies, the bus layout (Lesson 29) and the camera's start direction (Lesson 17 turns it with `_rotate_camera()`) are all set in the root's `_ready()` chain. `_update_hud()` rewrites two phrases of the Lesson 01 line (Back and Escape now open the menu) and writes two lines into `HUD/MenuLabel`: the keys and `describe()`, where the values came from ("settings: defaults (no file yet)", "settings: loaded from file", "settings: loaded, 2 value(s) refused", "settings: defaults (File unrecognized)").

The scene is the Lesson 32 scene with: the root renamed `MinimalUiLesson` and its script replaced; `Player` an instance of `scenes/settings_player.tscn`; the 14 HUD labels without their `theme_override_*` lines, each with the theme and the variation `HudLabel` (`DialogueLabel` `HudLabelSmall`); `DialogueLayer/DialogueBox` an instance of `themed_dialogue_box.tscn`; `Settings` before `HUD`; `HUD/MenuLabel` at the bottom right (1000 to 1264 px, 655 to 704 px, measured; `LightLabel` ends at 972 px); `PauseLayer` as the last node.

`themed_dialogue_box.tscn` is `dialogue_box.tscn` with its panel stylebox and color and size overrides removed, the theme on its root, and the variations `DialoguePanel`, `DialogueSpeaker`, `DialogueHint`. Lesson 32's scene keeps its own box.

Keys. `toggle_pause_menu` holds physical Escape and gamepad Back. No standard gamepad button was free: every one carries a lesson action. Back was chosen because `cycle_debug_view` also has Tab; Escape because `release_mouse` is the menu's own first act. The menu, last in the tree, reads both before the player and the root; the pause keeps them from the pausable readers when the menu opens, and the handled mark when it closes, so in this scene neither old action fires. In Lessons 00–32 nothing reads `toggle_pause_menu`, and the old actions work as before.

### 3.9 The tests and the tools

`test_33_settings.gd` runs without the lesson scene: the store (clamping, refusal, signals only on change, the round trip through a file, a missing file, a parse error, random bytes, a wrong version, a file with good and bad values); `TriggerCurve` (the formula against `Curve.sample()`, largest difference 1.14 · 10⁻⁷; `start_slope()` of other curves: three points, and two points whose tangents do not add up to 2); `FocusChain` (wrap, no wrap, left and right neighbors on the control itself); `GameSettings` on hand-made responses with `Osc` on a local socket (defaults from the objects, stick and trigger values applied, a curve created for a curveless response, the Master bus volume and mute, `/mix/level` messages, three messages again on `/mix/ready`, save, reset, `load_file()`, `describe()`). Its files are `user://lesson33_settings_test*.cfg`, removed at the end. It takes about 0.4 s.

`test_33_menu_scene.gd` runs the scene with `Settings.settings_path` set to `user://lesson33_scene_test.cfg` (removed at the end) and `Osc` on a local socket: wiring; the theme file against `build()` item by item; the theme on the menu, the box and the 15 HUD labels, which have no overrides left; the copies; each section applied to its objects, also during a `MovementHold`; Escape opening the menu, the tree paused, `/game/pause 1` then 0, the menu processing while the player, the day cycle and the reporters stand; gamepad Back opening and closing it without cycling the debug view; the focus given back after the menu closes; Enter on Resume closing it without a flow step; the settings page (14 rows, 16 focusable controls, the chain visiting each once and wrapping by neighbors and by `ui_down` / `ui_up` events, Right moving a slider by one step into the player's response, Left and Right keeping the focus on both check buttons and moving it only between Reset and Back, the left stick swallowed while the plot reads 0.90, the plot's 97 points on the response, Reset, Escape saving the file, the hidden plot not polling the stick after the menu closes); the input map of Lessons 15–32 and Lesson 33's bindings; `run/main_scene`; no menu in the Lesson 32 scene. It takes about 9 s.

`tools/ui_theme.sh` writes the theme (run it after every change to `ui_theme_builder.gd`). `tools/menu_nrt.sh [folder]` renders and measures the level stage (section 3.7).

## 4. Run and observe

Press Cmd+R. The player drops onto the stream's south bank, as in Lessons 25–32. Press F7 until `LightLabel` and `MenuLabel` (bottom right) show.

- **O1. The look.** Compare the HUD with Lesson 32's (open `32_dialogue_boxes.tscn` and press Cmd+R): the font, the label heights, the box corners. Walk to the cairn and compare the dialogue box. Which changes come from the theme, and which from the font alone (section 3.1)?
- **O2. Pause.** Walk, then press Escape. Watch the body, the plants, the clock on `LightLabel`, the water, the fog in the hollow (walk there first). Read `MenuLabel` before and after. Press Escape again and move the mouse (P3).
- **O3. What keeps moving.** With the menu open, look at the water for ten seconds. Then open `stream_water.gdshader` and find where `TIME` enters. Why does a pause not stop it, and what would (Exercise E3)?
- **O4. Keys with two jobs.** Press gamepad Back with the menu closed and look at the terrain's view; press Tab. In Lesson 32's scene press Back again (P4).
- **O5. The settings page.** Open Settings. Move the focus with Down through every row and past Back; watch where it goes. On the stick exponent, press Right ten times and watch the plot. Close the menu and walk with the stick at half tilt; compare the speed before and after (P6).
- **O6. The live dot.** On the settings page push the left stick a little at a time and watch the dot climb the curve; does the focus move? Squeeze a trigger and watch the second plot. Raise the stick's inner deadzone and push the stick inside the new band.
- **O7. The file.** Change two settings, close the menu, quit. Open `user://settings.cfg` (path in section 3.3) in a text editor. Start again and read `MenuLabel`. Then break the file (delete the `]` of a header), start again, and read it. Restore the file or delete it.
- **O8. Levels in the mix.** Boot the SuperCollider server yourself (`s.boot` in the IDE; the tools here never do), start the sources and the mix as in Lesson 29's O8, then run `33_menu.scd` blocks 1–2. Start the game. Open the menu and listen to the drop; move the music slider to −12 and the master slider to −40 and back; run block 3. Run `tools/menu_nrt.sh` and compare with P8 and with what you heard.

## 5. Tweak

Restore each change after the observation; after a change to `ui_theme_builder.gd`, run `tools/ui_theme.sh` again, and again after restoring it.

- **T1. The theme editor.** Open `game/data/ui/walkingexp_theme.tres` in the Inspector; the theme editor opens at the bottom. Change `HudLabel`'s `normal` stylebox color and the `Button` `focus` border width, run the scene, and compare. Then run `tools/godot/ui_theme.gd` through `tools/ui_theme.sh`: what happens to your edit, and which test fails if you keep it?
- **T2. One override.** In `33_minimal_ui.tscn`, give `StreamLabel` `theme_override_font_sizes/font_size = 24`. Which items still come from the theme? Remove the theme from `PlantLabel` and look at it (P1, P2).
- **T3. A pausable menu.** Set `PauseLayer`'s `process_mode` to Inherit. Press Escape, then press Down, Enter on Resume, and Escape. What happens, and why (P3)? Close the game window to end the run, and restore the setting.
- **T4. A silent pause.** In `33_menu.scd` block 1, set `pausedDb` to −120 and run blocks 1–2 again. Open the menu and move the music slider. What can you judge by ear now? Then set `fadeTime` to 2 and open the menu.
- **T5. No handled mark.** In `pause_menu.gd`, `_unhandled_input()`, comment out the first `set_input_as_handled()` (after `open()`). Open the menu with Back and with Escape: does anything else happen? Restore it and comment out the second one (after `back()`). Open and close the menu with Back and watch the terrain's view; open and close it with Escape and move the mouse. Explain the difference between the two marks.
- **T6. Snapping in the store.** In `SettingsStore.Spec.accept()`, return `clampf(minimum + snappedf(float(value) - minimum, step), minimum, maximum)` for floats. Run `test_33_settings.gd` and `test_33_menu_scene.gd`. Do they pass? Then set the trigger's outer deadzone to 0.57 through `GameSettings.set_value()` in a small script and print the stored value with `"%.17f"`. Why do the tests not notice, and which test would?

## 6. Exercises

- **E1 ★★ A deadzone setting with two thumbs.** The stick's inner and outer deadzones are two sliders whose ranges meet at 0.5. Replace them by one row with a range slider (two grabbers on one track, a `Control` you draw yourself), keeping inner ≤ outer for any value. Link it into the focus chain: how do Left and Right choose the grabber?
- **E2 ★ Remapping one action.** Add a row "Pause key" whose button waits for the next key or gamepad button and assigns it to `toggle_pause_menu` with `InputMap.action_erase_events()` and `action_add_event()`. Save the event in the `[input]` section of `settings.cfg` (a `ConfigFile` stores `InputEvent`s as Godot literals). What should happen when the new key already belongs to a lesson action?
- **E3 ★★ A pausable clock for shaders.** Give the water and the fog a global shader parameter `game_time` that a pausable node advances in `_process()`, and use it in place of `TIME`. Measure, as in section 3.2, that it stands during the pause. What happens at Godot's 3600 s wrap of `TIME` (the Q/A in `stream_water.gdshader`), and does `game_time` need the same care?
- **E4 ★★ An S-curve for the trigger.** Extend `TriggerCurve` to curves with three points, (0, 0), (0.5, m), (1, 1), and derive tangents that keep c′(t) ≥ 0 for every m in a range you find. Add a second slider for m and plot the result. Which values of m make fine control near rest and near full pull at once?
- **E5 ★★ A font file.** The theme uses system fonts, which differ between machines. Add a free font file (check its license; note it in `game/assets/README.md`), make it the theme's text font through a `FontFile` export of the builder (code holds no asset path, decision 0004), and measure the HUD label heights again as in section 3.1. Which labels in the left column now overlap, if any?
- **E6 ★★ Settings per player profile.** Store several profiles in `settings.cfg` (sections `[profile.NAME.stick]` and so on), pick one on the main page, and migrate a version 1 file to version 2 on load instead of ignoring it. Extend the tests with a version 1 file.
- **E7 ★★ A level meter.** Add a meter beside each audio slider: Godot's buses through `AudioServer.get_bus_peak_volume_left_db()`; SuperCollider's families through a reply message (`SendPeakRMS` in 33_menu.scd to Godot's port 9000). While paused, which meters move?
- **E8 ★★★ Text size and contrast.** Add a "Text size" setting (0.75 to 1.5) that scales every font size of the theme at run time, and a "High contrast" toggle that swaps the palette. Build both from `UiThemeBuilder` with parameters rather than by editing the theme in place. Measure which HUD labels leave the window at 1.5 and propose a layout that holds (Reflect R3).

## 7. Reflect

- **R1.** The theme reaches every label through one file, yet each HUD label names that file. Lesson 30's asset registry could hand the theme to the scene as a named asset and reload it in place. What would a theme reload need to redraw, and which controls would miss it?
- **R2.** The settings are applied to copies owned by the scene. A game with several scenes (a menu scene, the world) would need the same values everywhere. Compare three owners: an autoload `GameSettings`, a resource saved in `user://` and loaded by each scene, and the present scene node. Which one fits decision 0005's argument for the OSC sender, and which fits Lesson 30's argument against a global registry?
- **R3.** The accessibility guidelines in the reading list ask for remappable controls, resizable text, separate volume controls, and subtitles. Which of these does the game have after this lesson, which does Lesson 32's box need, and which would change the layout of the HUD?
- **R4.** The pause lowers SuperCollider by 12 dB and stops Godot's players. A player who pauses during a conversation's voiced line hears it stop and the music go on. Should the voice line (Lesson 29, on the SuperCollider route) pause with Godot, and which message would carry that?
- **R5.** The course built a world from functions (terrain, SDFs, flows), resources (curves, graphs, themes) and messages (OSC). Pick one module from Lessons 01–32 and describe how a settings row for one of its parameters would be added: the `define()` line, the `_apply()` branch, the object the value reaches, and what the test would check.

## 8. Answers

<details><summary>P1</summary>

(a) No. The walk goes from `StreamLabel` to its parent `HUD`, a `CanvasLayer`, which is neither a `Control` nor a `Window`, and stops; the label gets Godot's default theme. Measured: a theme on the root `Window` reached a label that is a child of the root and did not reach one under a `CanvasLayer`. This is why each HUD label carries the theme.

(b) Yes. The lookup happens when the control draws or when code asks for an item, not when the scene loads. The new label's parents are `Rows`, `Scroll`, `Left`, `Columns`, `SettingsPage`, `PauseMenu`, all controls, and `PauseMenu` has the theme. The windowed screenshots show the theme's sliders, fonts and colors on the rows built in code.

(c) The walk from `SettingsPage` stops at the plain `Node`; the settings page and all its rows fall back to Godot's default theme (gray buttons, the default font) while the main page keeps the theme. Measured with a `Control` → `Node` → `Label` chain: the label did not get the theme.
</details>

<details><summary>P2</summary>

(a) `font_size` 14 from `HudLabelSmall`; the `normal` stylebox from `HudLabel` (the variation `HudLabelSmall` does not set it, so the lookup goes to its base); `font_color` from `Label` (neither variation sets it). The test checks 14 px for `DialogueLabel`, 16 px for `Label`, and the `HudLabel` box on every HUD label.

(b) 20: an override on the node beats every theme, measured.

(c) A restyling changes one item in one place, and every label that uses the variation follows; with overrides it was one edit per label per scene (14 labels in the Lesson 32 scene alone). The first cost: every label needs the variation name and the theme (P1), the overrides must be removed (an override would hide the theme's value), and a font change moves the layout (section 3.1: 87 → 78 px for a three-line label).
</details>

<details><summary>P3</summary>

(a) Stops. The player's `_physics_process()` is skipped; the test measures the same position over 20 frames.

(b) Stops: the hour stayed at 17.5 over 20 frames (test).

(c) Stop: no OSC message was sent in 20 paused frames (test). The menu itself sends `/game/pause` from a call, not from a tick.

(d) Stops: `stream_paused` became true and the playback position stood at 1.245 s over 30 frames (windowed measurement); it resumed after Resume.

(e) Keeps moving. `TIME` is the renderer's clock and ignores the pause: a probe advanced 0.48 s of `TIME` in 0.50 s of pause (section 3.2).

(f) Run: `process_mode` ALWAYS on `PauseLayer` is inherited by the menu and every button. The test moves the focus with Down while paused.

(g) Runs: SuperCollider has its own clock and does not know of Godot's pause until `/game/pause 1` arrives. This lesson lowers it by 12 dB (section 3.7).
</details>

<details><summary>P4</summary>

(a) After every node that reads Escape or Back, in tree order: the last node of the scene is asked first. `PauseLayer` is the last node.

(b) When it opens: nothing more. `open()` pauses the tree inside the handler, and Godot skips paused nodes for the rest of the event's trip (measured: without the mark, Back left the debug view alone). When it closes, the mark matters: `close()` runs the tree again inside the handler, and without the mark the Back that closed the menu cycled the debug view (0 → 1) and the Escape that closed it released the mouse again (measured, section 3.2). The test checks that the debug view is unchanged after Back opens and closes the menu.

(c) No: the player is pausable. Only the menu reads input during the pause.

(d) 16 presses: 14 rows, Reset, Back, and the 16th returns to the first slider. Up from the first slider goes to Back. The test does both with real `ui_down` and `ui_up` events.

(e) A `CheckButton` does not use `ui_left` / `ui_right`, so the viewport moves the focus, and with no neighbor set it searches for the nearest focusable control to the right. Measured with the neighbors unset: Right on "Invert horizontal" went to the sensitivity slider of the row above, and Right on "Invert vertical" to the master slider of the row below; a second Right then moved that slider (sensitivity 1.00 → 1.05). Left found nothing and kept the focus. `link()` therefore points the left and right neighbors of every control at the control itself: on a check button Left and Right now do nothing, and Enter, Space or A toggle it. A slider is not affected, since it takes the keys before the viewport reads the neighbors. The test presses Left and Right on both check buttons and checks the focus and the sensitivity.
</details>

<details><summary>P5</summary>

(a) Collect t³: k0 · 1 + (−2) + k1 · 1 = k0 + k1 − 2.

(b) k1 = 2 − k0. Then the t² terms: −2 k0 + 3 − (2 − k0) = 1 − k0, and the t term k0, so c(t) = k0 t + (1 − k0) t², c′(t) = k0 + 2(1 − k0) t.

(c) c′ is linear in t, so it is enough to check the ends: c′(0) = k0 ≥ 0 and c′(1) = 2 − k0 ≥ 0, so 0 ≤ k0 ≤ 2.

(d) Yes: 1.5 = 2 − 0.5. c(0.5) = 0.5 k0 + 0.25 (1 − k0) = 0.25 + 0.25 k0: 0.25, 0.375, 0.5, 0.55, 0.75 for k0 = 0, 0.5, 1, 1.2, 2. Measured through `TriggerResponse.apply()` at r = 0.5 (where t = 0.5): 0.2500, 0.3750, 0.5000, 0.5500, 0.7500.
</details>

<details><summary>P6</summary>

(a) t = (0.5 − 0.12) / 0.83 = 0.4578; 0.4578^1.6 = 0.2865 (measured: 0.2865). Half tilt gives 29 % of the walk speed.

(b) t = 0.3 / 0.75 = 0.4; 0.4^2.4 = 0.1109 (measured). The same tilt now gives 11 %: more room for slow walking, less for the middle.

(c) t = 0.45 / 0.9 = 0.5: c(0.5) = 0.375 with k0 = 0.5 (measured 0.3750), 0.55 with k0 = 1.2 (measured 0.5500).

(d) 0.13. The store's value, the radial copy's and the axial copy's `inner_deadzone` change; the `.tres` file and the shared cached resource do not. The test presses Right and checks the player's response; it also checks that `walk_stick_response.tres` keeps exponent 1.6 after the scene changed the copy.
</details>

<details><summary>P7</summary>

Measured with a store holding `stick/exponent` (default 1.6) and `look/invert_x`:

(a) `ERR_FILE_NOT_FOUND` (7), status MISSING, defaults.

(b) OK, status LOADED, exponent 4.0 (clamped), nothing refused.

(c) OK, status LOADED, both refused (`stick/exponent`, `look/invert_x`), both at their defaults: a string is not a number, and 1 is an int, not a bool.

(d) OK, exponent 2.0: an int is accepted as a number.

(e) `ERR_FILE_UNRECOGNIZED` (15), status CORRUPT, defaults.

(f) `ERR_PARSE_ERROR` (43), status CORRUPT, defaults. Godot prints an `ERROR:` line for the parse error; the tests silence it with `Engine.print_error_messages`.

(g) OK, exponent 2.0; the unknown key is ignored and not listed.

The HUD reports the status through `describe()`: "loaded from file", "loaded, 2 value(s) refused" for (c), "defaults (File unrecognized)" for (e), "defaults (Parse error)" for (f), "defaults (no file yet)" for (a). A broken file is not overwritten until the next save, so the player can still open it and see what went wrong.
</details>

<details><summary>P8</summary>

(a) −14.65 − 5 = −19.65 dB; with the voice at −12, −14.65 − 12 − 5 = −31.65 dB (the test checks base − 5 and base − 17). In SuperCollider the voice fader sits before the reverb send (`\mixStrip`), so the voice slider lowers the voice's reverb there too; on the Godot route the `Reverb_` buses send to Master and not through the Voice bus, so `GameSettings` adds the voice offset to them. A voice at −40 mutes the Voice bus and every `Reverb_` bus.

(b) −9.8 − 12 = −21.8 dB (measured by `tools/menu_nrt.sh`: −21.8 dB after the offset).

(c) The lag's remaining step decays as e^(−t ln 1000 / 0.25). From a step of 12 dB to 0.5 dB: t = 0.25 · ln 24 / ln 1000 = 0.115 s (measured: 0.115 s). The return takes the same time, since the lag runs on dB. A lag on the amplitude would take 0.142 s for the drop and 0.094 s for the return (computed from the same decay).

(d) From 0 to −120, the level is at −60 when half the step remains: t = 0.25 · ln 2 / ln 1000 = 0.025 s (measured: 0.025 s). The lag on dB makes the first 60 dB of a mute fast and the rest slow, which is close to an abrupt cut: a dB lag suits steps of a few dB (the pause, the sliders), and a mute would sound smoother with a lag on the amplitude (T4 lets you hear `fadeTime` 2).
</details>

<details><summary>O1–O8</summary>

O1. The font (line height 23 → 20 px) shortens every label and narrows the long ones; the rounded corners and the warmer box color come from the `HudLabel` stylebox. The dialogue box keeps its layout; its panel, speaker color and hint size come from the theme.

O2. The body, the plants and the clock stand; the water and the fog keep moving (`TIME`). The mouse is visible with the menu open and captured again after it closes. `MenuLabel` reads "settings: defaults (no file yet)" until the first save, then "settings: loaded from file" on the next start.

O3. `stream_water.gdshader` computes its two flow phases from `fract(TIME / flow_period)`. `TIME` belongs to the renderer and does not know of the tree's pause; a clock that a pausable node advances would stop (E3).

O4. In this scene Back opens the menu and does not change the view; Tab still cycles it. In Lesson 32's scene Back cycles the view as before.

O5. The focus moves down the rows, the headings are skipped (they are labels), it goes to Reset and Back, then to the first slider. Each Right on the exponent adds 0.05; ten presses take it from 1.60 to 2.10, and the curve sags further below the diagonal: half tilt gives less speed (P6).

O6. The dot follows the stick and the focus stays (the stick is swallowed for the GUI and polled for the plot). Inside the inner deadzone the dot stays on the flat part at 0.

O7. The file has the six sections of section 3.3 with your two values changed. After a restart `MenuLabel` reads "loaded from file"; after the broken header, "defaults (Parse error)", and the game runs on defaults.

O8. The mix drops by 12 dB within about a tenth of a second when the menu opens and returns when it closes; the music slider changes only the music; the master slider at −40 silences SuperCollider and Godot's Master together.
</details>

<details><summary>T1–T6</summary>

T1. The theme editor changes the `.tres`. Running `tools/ui_theme.sh` overwrites it from the builder and your edit is gone. If you keep the edit, `test_33_menu_scene.gd` fails its check that the file equals `build()` and names the differing items.

T2. With the override, the size is 24 and the box, outline and color still come from the theme. Without the theme `PlantLabel` falls back to Godot's default theme: no box, no outline, the default font.

T3. The menu opens: its handler runs before the tree is paused. Then Down still moves the focus from Resume to Settings (the viewport moves the focus itself), but Enter on Resume does not press it and Escape is not read: the menu stays open and the tree paused (measured on a copy of the project). Process mode decides whether the menu's own code runs during the pause.

T4. With −120 the pause silences the mix and no level change can be heard while paused. With `fadeTime` 2 the drop reaches within 0.5 dB of −12 after 2 · ln 24 / ln 1000 = 0.92 s (measured with `menu_nrt.scd` on a copy of `33_menu.scd`: 0.92 s).

T5. Without the first mark nothing changes: the debug view stays (measured), because the pause set in `open()` keeps the rest of the event from every pausable node. Without the second mark, the Back that closes the menu cycles the debug view (0 → 1) and the Escape that closes it leaves the mouse visible (measured in a windowed run: mouse mode 0 instead of 2). The first mark acts after a pause, the second after an unpause.

T6. Both tests pass (measured). Every default of the scene snaps to itself: 0.12, 0.95, 1.6, 0.05 and 0.5 came back equal (measured), so no default changes and no check sees a difference. 0.57 with minimum 0.5 and step 0.01 is stored as 0.57000000000000006 (measured). A test that sets a value off the binary grid, such as 0.57, and compares it with the value read back would notice; that is why the store does not snap.
</details>
