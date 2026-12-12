# Lesson 30. Asset registry and hot reload

Lesson scene: `game/scenes/lessons/30_asset_registry.tscn`. Open it and press **Cmd+R** (Run Current Scene; F6 on Windows and Linux). **Cmd+B** (Run Project; F5 on Windows and Linux) runs the newest lesson's scene instead (`run/main_scene`). The scenes of Lessons 00–29 are unchanged.

## 1. Orientation

Decision 0004 separated code from assets: scripts export Resource properties, scenes assign `.tres` files from `game/data/`, and those refer to exported files in `game/assets/`. Changing an asset still meant stopping the game, saving, and starting it again. This lesson makes the running game follow the files: a saved `.tres` or a reimported texture appears within half a second, and a file dropped into a folder outside the project replaces an asset while it lies there. It asks five questions:

1. Which file does the game read when a scene names `res://assets/textures/tex_water_ripple_normal.png`, and what holds the loaded object? (the import pipeline, `.godot/imported/`, the resource cache; P1)
2. How does a program learn that a file changed, without an operating-system file-event API, and when is a change finished? (modification time, size and hash; polling; a debounce; P2–P4)
3. How is a new version of a file put into an object that nodes already hold? (`ResourceLoader`'s cache modes; reload in place against a new object; P5, P6)
4. What does loading cost the frame, and what does a thread change? (blocking against threaded loading; P7)
5. What can an exported build reload, and how does a name stand for an asset that can be swapped? (`.pck` files, `user://`, logical names, bindings; P8–P10)

The method: `AssetManifest` (`data/assets/asset_manifest.tres`) maps seven logical names to Resources the scene already uses. `AssetRegistry`, the node `Assets` in the scene, polls the files behind those names four times per second with a `FileWatcher`, which compares each file's modification time, size and (for files up to 64 KiB) MD5, and reports a change once it has stayed the same for 0.2 s. A changed project file is reloaded with `ResourceLoader.load(path, "", CACHE_MODE_REPLACE)`: the cached object, the one every node holds, receives the file's values. A file in `user://asset_overrides/` whose name matches a manifest name is loaded by a run-time loader (Godot imports nothing in `user://`) into a new object, and `AssetBinding`s write that object into the nodes that hold the old one. `SwappableVoiceLine` hands a new sample to the players that Lesson 29's `VoiceLine` filled once. The HUD reports what is watched, what was reloaded, and what is missing, rejected or waiting for the editor.

Goal served (`plan.md`): "a robust editing interface that separates code and assets and lets me swap out assets as I create them."

Files:

| File | Role |
|---|---|
| `game/src/assets/file_watcher.gd` | `FileWatcher` (RefCounted): signatures ("mtime:size[:md5]"), `watch()`, `poll(now)` with a debounce, driven by a clock the caller passes. |
| `game/src/assets/asset_files.gd` | `AssetFiles` (static): `import_target()` (the `.import` file's result path), `list_overrides()`, `load_override()` (run-time loaders), `compatible()`. |
| `game/src/assets/asset_manifest.gd`, `game/data/assets/asset_manifest.tres` | `AssetManifest` (Resource): `entries`, a `Dictionary[StringName, Resource]`; `path_of()`, `problems()`. The `.tres` lists `score_mapping`, `terrain_field`, `terrain_material`, `tex_water_ripple_normal`, `vo_murmur_01`, `voice_line`, `water_material`. |
| `game/src/assets/asset_binding.gd` | `AssetBinding` (Resource): a name and a NodePath with property names (`../Voice:sample:stream`); `apply()` writes through `Object.set_indexed()`. |
| `game/src/assets/asset_registry.gd` | `AssetRegistry` (Node): resolves names, polls, reloads in place, applies overrides and bindings, reports; signals `asset_reloaded`, `asset_replaced`. |
| `game/src/mix/swappable_voice_line.gd` | `SwappableVoiceLine` (extends `VoiceLine`): refills its players when `sample.stream` is a different object. |
| `game/src/lessons/asset_registry.gd` | Scene root. Extends `mix_and_space.gd` (Lesson 29); binds keypad +, writes `HUD/AssetLabel`. |
| `game/scenes/lessons/30_asset_registry.tscn` | The Lesson 29 scene with `Assets`, `Voice` as a `SwappableVoiceLine`, and `HUD/AssetLabel`. |
| `game/project.godot` | `run/main_scene`; the input action `reload_assets`. |
| `tools/hot_reload.sh`, `tools/godot/hot_reload.gd` | The lesson's measurements: cache modes, time resolution, signature costs (`modes`); threaded loading (`threaded`); poll cost (`poll`); latency in a window on a copy of the project (`latency`). |
| `tools/asset_overrides.sh` | Puts files into the override folder, lists and removes them. |
| `game/tests/test_30_asset_registry.gd`, `test_30_registry_scene.gd` | Tests (section 3.11). |
| `docs/decisions/0030-asset-registry-and-hot-reload.md` | Why a scene node, a manifest of Resources, polling, reload in place, overrides through bindings. |

Controls, in the running game:

| Key | Action |
|---|---|
| Keypad + | Reload every name now (`reload_assets`) |
| Shift+keypad + | Pause or resume polling |

Every key of the Lesson 29 scene still works. No standard gamepad button is free. The registry polls without any key; a keyboard without a keypad loses only the forced reload.

The HUD label `AssetLabel` sits below Lesson 29's `MixLabel` and is shown with `LightLabel` (F7 swaps the labels with the other lessons' labels). The first line: the number of names, the number of files watched, the poll interval, "(paused)" while polling is off, and the names with an active override. The second: "no reload yet" with the number of polls and the last poll's duration, or the last reload (name, kind "in place", "replaced" or "failed", its load time, its time on the registry's clock) with the counts. The third: missing names, then, when present, stray override files, rejected overrides, sources awaiting import, unresolved bindings. While Lesson 24's `WaterLabel` is shown (Space), `AssetLabel` keeps its first line only; Lesson 29's root cuts `WaterLabel` in that view, so the left column ends above `LightLabel` in the 1280 × 720 window.

Where the files live: the project's files under `game/`; the override folder at `user://asset_overrides/`, on macOS `~/Library/Application Support/Godot/app_userdata/WalkingExp/asset_overrides/` (`tools/asset_overrides.sh path` prints and creates it).

Reading:

- Godot documentation, manual pages "Resources", "Import process", "Data paths", "File system", "Background loading", "Exporting packs, patches, and mods".
- Godot documentation, class reference `ResourceLoader` (`CacheMode`), `Resource` (`changed`), `FileAccess` (`get_modified_time()`, `get_md5()`), `ConfigFile`, `Image` (`load_from_file()`), `AudioStreamWAV` and `AudioStreamOggVorbis` (`load_from_file()`), `PCKPacker`, `OS` (`has_feature()`), `NodePath` (`get_as_property_path()`), `Object` (`set_indexed()`, `get_indexed()`), `EditorFileSystem`.
- Robert Nystrom, *Game Programming Patterns*: chapters "Observer", "Singleton", "Service Locator", "Dirty Flag".

Full entries: `docs/references.md`, section "Software architecture". This lesson has no surface geometry; there is no DDG reading.

No earlier exercise is solved here. Among earlier scripts and tests, `test_29_mix_scene.gd` alone changed in behavior: it hands its `run/main_scene` check to `test_30_registry_scene.gd`, and Lesson 29's section 3.10 says so. Earlier texts changed where this lesson made them stale: the lists of free keys in decisions 0024–0029, in Lesson 18 E2 and in `docs/architecture.md` no longer list keypad +, and the sentences of Lessons 19 (section 1) and 22 (section 1) that describe E2's list name the keys E2 names now.

Earlier questions that point here: decision 0004's last consequence, Lesson 28 R5 (a composer edits `score_mapping.tres` while playing) and Lesson 29 R1 (sounds replaced with recordings). Reread them before section 3.

## 2. Predict

Work these on paper before reading the code. The scene's values: poll interval T = 0.25 s, debounce D = 0.2 s, MD5 for files up to 65 536 bytes. Measured costs on this machine (`tools/hot_reload.sh modes`): `FileAccess.get_modified_time()` 5–12 µs; `FileAccess.get_md5()` 36–55 µs on a 1244-byte `.tres`. Timings in this lesson are ranges over runs in two or three sessions; a later run can fall outside them by a few tens of percent.

- **P1. Where an asset comes from.** The water's material names `res://assets/textures/tex_water_ripple_normal.png`. (a) Open `game/assets/textures/tex_water_ripple_normal.png.import`. Which file does the game open when it loads the texture? What would an exported build contain: the PNG, the other file, or both? (b) The PNG is overwritten while the game runs. Name the two steps, and who performs each, before new pixels can reach the screen. (c) A script calls `load()` on the same path twice. What does the second call return, and in how much time, compared with the first? (d) A `.tres` has no `.import` file. What is the difference between saving it and re-exporting the PNG, for the running game?
- **P2. Seeing a change.** `get_modified_time()` returns whole seconds (Unix time). (a) A file is rewritten 20 times at equal intervals over 0.28 s, starting at a random moment. How many distinct modification times can a reader see, and with what probability two? (b) An editor saves a `.tres` twice within one second, changing one digit. Does "mtime:size" tell the two versions apart? (c) The MD5 of 1244 bytes takes 43 µs. If its cost were proportional to the bytes, how long would the MD5 of a 598 kB PNG take? What do you expect instead, and what does that say about the 43 µs?
- **P3. When a change is finished.** `FileWatcher.poll(now)` runs every T. A changed signature is first seen at some poll; it is reported at the first later poll at which the signature has not moved and at least D has passed since it last moved. (a) A file is written in one piece at a moment uniform between two polls. When is the change first seen, and when reported? Give the range and the mean of the latency from the write to the report. What adds to it in the running game? (b) Repeat with D = 0.3 s and with D = 0. (c) An exporter writes a 600 kB file in pieces over 0.4 s with no pause longer than 50 ms. When is it reported? What if the exporter pauses for 0.6 s in the middle?
- **P4. The cost of a poll.** The scene watches nine files: five `.tres` files (198 to 1244 bytes) and four large ones (two import results of 76 kB and 202 kB, the two sources of 113 kB and 202 kB). (a) From the costs above, estimate one poll. (b) What fraction of a 16.7 ms frame does it take on the frame on which it runs? What fraction of each second? (c) At what number of `.tres` files would one poll take a full millisecond?
- **P5. Cache modes.** A `Terrain` holds a material M, loaded from `p`. `p` is rewritten with a new albedo. M refers to a noise texture N in another file, which was rewritten too, and to a gradient G stored inside `p` (a sub-resource). For `ResourceLoader.load(p, "", mode)` with each mode `CACHE_MODE_REUSE`, `IGNORE`, `REPLACE`, `REPLACE_DEEP`, `IGNORE_DEEP`: (a) is the returned object M? (b) what albedo does the `Terrain` show? (c) what do G and N hold? (d) what does the cache hold for `p` afterward? (e) The new file no longer contains a line for one property (the editor omits values equal to the default). What value does M hold for it after `REPLACE`?
- **P6. Copies.** `StreamSurface._ready()` assigns `water_material = material.duplicate()`. `VoiceLine._ready()` sets each of its five players' `stream` to `sample.stream`. (a) `stream_water_material.tres` is reloaded in place with a new `absorption`. Does the water change? (b) The ripple PNG is reimported and reloaded in place. Does the water change? (`Resource.duplicate()` without arguments copies the resource's own properties and shares every Resource it refers to, internal or external; `duplicate(true)` copies the internal sub-resources.) (c) An override makes `vo_murmur_01` a new `AudioStreamWAV`. List every holder of the old object in the scene. Which of them must be told, and what happens if the voice is played before they are?
- **P7. Loading on a thread.** Blocking `load()` of the Lesson 29 scene takes about 0.5 s headless. `ResourceLoader.load_threaded_request(path)` starts the same load on a worker thread; the main thread asks `load_threaded_get_status(path, progress)` once per frame and takes the result with `load_threaded_get(path)`. (a) Is the total time shorter or longer than 0.5 s? (b) How long is the longest frame, against 0.5 s? (c) Does the progress value grow in proportion to time? (d) For a 1.2 kB `.tres` that loads in 3 ms, is a threaded load worth it?
- **P8. An exported build.** An export packs `res://` into a `.pck` file. (a) What does `FileAccess.get_modified_time()` return for a packed file? What does `FileAccess.open(path, FileAccess.WRITE)` return? (b) Where can a player of the exported game put a replacement file, and which loaders can read it there? (c) How should the registry tell an exported build from a run in the editor?
- **P9. Names in a folder.** The override folder holds `vo_murmur_01.wav`, `vo_murmur_01.ogg`, `terrain_material.png`, `readme.txt` and `unknown_thing.tres`. Read `AssetFiles.OVERRIDE_EXTENSIONS` and `compatible()` and predict, for each file, whether it is applied, ignored, rejected or reported, and what each manifest name resolves to.
- **P10. A path through properties.** The binding `../Stream:water_material:shader_parameter/ripple_normal` is relative to `Assets`. (a) Which node, and which chain of properties? (b) `NodePath.get_concatenated_names()` and `get_concatenated_subnames()` split it: what does each return? (c) `AssetBinding.property_path()` passes `NodePath(":water_material:shader_parameter/ripple_normal")` to `Object.set_indexed()`. How many names and subnames do this path and `NodePath("water_material:shader_parameter/ripple_normal")` have? Read `NodePath.get_as_property_path()` and predict whether `set_indexed()` on the `StreamSurface` writes the same property with both.

## 3. Read

### 3.1 Where a Resource comes from: `.import` files, `.godot/imported/`, the cache

Two kinds of files reach the game. A text resource (`.tres`, `.tscn`, `.gdshader`) is parsed when it is loaded. A source asset (`.png`, `.wav`) is never read by the game: the editor's importer converts it once, writes the result into `game/.godot/imported/`, and writes a `.import` file beside the source. Read `tex_water_ripple_normal.png.import`: section `[remap]` names the importer, the resource type (`CompressedTexture2D`), a `uid`, and `path`, the result (`res://.godot/imported/tex_water_ripple_normal.png-<hash>.ctex`, 76 044 bytes against the PNG's 112 533). Section `[deps]` names the source; `[params]` holds the Import dock's settings. Beside the result lies an `.md5` file: the editor compares the source's hash with it to decide whether a reimport is needed. `vo_murmur_01.wav.import` names a `.sample` (202 111 bytes). When a scene asks for the PNG's path, `ResourceLoader` follows the remap and opens the `.ctex`. An export packs the results and the `.import` files, not the sources.

The editor reimports a source when its FileSystem dock scans: at startup, when its window regains focus, or on `EditorFileSystem.scan()`. `godot --headless --path game --import` reimports from the command line; it took 5.3–6.1 s, most of it starting and stopping the editor.

`ResourceLoader` keeps one object per path in a cache. A second `load()` of a path returns the cached object, in 2–6 µs on this machine, the same object as the first (`tools/hot_reload.sh threaded`, "second load"). Every node that was assigned the file in a scene holds this one object. `preload()` resolves the path when the script is compiled and goes through the same cache. Read `AssetFiles.import_target()` (`asset_files.gd`): it reads the `.import` file with `ConfigFile` and returns `[remap] path`; read its Q/A on keys that start with `path.`.

### 3.2 Loading on a thread

No script of the game loads on a thread; `tools/godot/hot_reload.gd` (mode `threaded`) measures the difference. Read `_threaded()`: five warm-up frames of 16 ms, then either one `load()` or `load_threaded_request(path, "", use_sub_threads)` followed by a loop that sleeps 16 ms per frame, records the longest frame's excess over 16 ms, and polls `load_threaded_get_status()` with a progress array. `tools/hot_reload.sh threaded` runs each mode three times in fresh processes, because the cache would make a second load in one process free. P7 compares the numbers. The registry does not load on a thread: a reload in place writes properties of objects the renderer and the scene are using, which belongs on the main thread, and its loads take 0.1–0.3 ms (section 3.4).

### 3.3 Seeing a change: `file_watcher.gd`

Read the header of `file_watcher.gd`: the signature, the table of a write at 0.1 s, and the two Q/As (why the MD5, why polling). `signature()` returns "" for a missing file, otherwise "mtime:size", plus ":md5" when the size is at most `hash_limit_bytes`. Three dictionaries hold the state per path: `_committed` (the signature reported last), `_seen` (the signature found by the last poll) and `_moving_since` (when a pending change last moved). `watch(path)` takes the present signature as both; with `report_existing` it stores "" instead, so that a file found in the override folder is reported once it settles, as if it had been written.

`poll(now)` visits every path once. A signature different from `_seen` restarts the wait. An unchanged signature with a pending wait at least `debounce_seconds` old ends the wait; if the signature differs from `_committed`, the path is reported and committed. Read the Q/A on a change that settles on the last reported signature. The function takes `now` as an argument: the registry passes the system clock, the tests pass numbers, and no test sleeps.

### 3.4 Reloading in place: `ResourceLoader`'s cache modes

`ResourceLoader.load(path, type_hint, cache_mode)` has five cache modes. `tools/hot_reload.sh modes` loads a `HeightField` and a `StandardMaterial3D` with a sub-resource and an external `FastNoiseLite`, holds them, rewrites their files, and loads again in each mode. Measured (the sub-resource columns of the `IGNORE` row come from a scratch probe on the same files):

| Mode | Object returned | The held object | Sub-resources | External resources | The cache afterward |
|---|---|---|---|---|---|
| `CACHE_MODE_REUSE` (the default of `load()`) | the held object | old values | old | old | the held object |
| `CACHE_MODE_IGNORE` | a new object, same `resource_path` | old values | the new object's are new objects; the held ones keep old values | the new object shares the held objects, old values | still the held object |
| `CACHE_MODE_REPLACE` | the held object | the file's values, set through each property's setter (`changed` as often as the setters emit it) | same objects, new values | same objects, old values | the held object |
| `CACHE_MODE_REPLACE_DEEP` | the held object | the file's values | same objects, new values | same objects, new values | the held object |
| `CACHE_MODE_IGNORE_DEEP` | a new object | old values | the new object's are new objects; the held ones keep old values | the new object's are new objects with the file's values; the held ones keep old values | still the held object |

`REPLACE` is the registry's mode. It returns the object every node holds and writes the file's properties into it through their setters, so nodes see the change without being told. Two consequences follow. A property absent from the file keeps its value in memory: the probe set `ripple_amplitude` to 9.0 in memory, rewrote the file without that line, and read 9.0 after the reload, not the default 1.4. Each property in the file goes through its setter, and `changed` fires as often as the setters emit it. Every setter of `HeightField` calls `emit_changed()`, so `valley_height_field.tres` (14 properties) emits `changed` 14 times on one reload, and a subscriber that rebuilds on `changed` must coalesce (`Terrain._queue_rebuild()` since Lesson 01 rebuilds once, deferred; Nystrom's "Dirty Flag"). `painted_terrain_material.tres`, a `ShaderMaterial` with 22 `shader_parameter/` lines, emits `changed` once. Reload times: the painted material 298–324 µs, the small `HeightField` 113–117 µs, `valley_height_field.tres` 178–191 µs.

For an imported asset the registry reloads the source's path; the loader follows the remap to the new `.ctex` or `.sample`. In the windowed `latency` run the held `CompressedTexture2D` stayed the same object, with the same RID, and showed the new pixels; the held `AudioStreamWAV` received new data (201 728 bytes became 48 000 in the probe). Headless, the dummy renderer keeps the old pixels: tests check object identity, never pixels.

### 3.5 Names for assets: `asset_manifest.gd`, `asset_manifest.tres`

Read the header of `asset_manifest.gd`. `entries` is a typed dictionary from `StringName` to `Resource`, exported, so the Inspector edits it: add a key, drag a file onto its value. Open `data/assets/asset_manifest.tres` in a text editor: each value is an `ext_resource`, a dependency the editor knows. Moving a file in the FileSystem dock rewrites the reference, and an export packs every listed file. A table of path strings would be neither. `path_of()` returns "" for a resource without a file of its own: a sub-resource's path contains `::`, and there is no file to watch. `problems()` lists empty entries and such sub-resources.

The names: files in `game/assets/` keep their file names without extension (`tex_water_ripple_normal`, `vo_murmur_01`), the naming of decision 0004, so that a file of that name in the override folder replaces them (section 3.6). Data resources carry descriptive names. The seven entries were chosen so that each kind of change can be tried: a material the terrain shows (`terrain_material`), a field the terrain meshes (`terrain_field`), a material that is copied (`water_material`, P6), a texture inside that copy (`tex_water_ripple_normal`), a sound and its `VoiceSample` (`vo_murmur_01`, `voice_line`), and the score's mapping, which `ScoreMapper` reads every tick (`score_mapping`; Lesson 28 R5).

### 3.6 Files the editor never imports: `asset_files.gd`

Godot imports nothing in `user://`: no `.import` file, no `.ctex`. Read the header of `asset_files.gd` and `list_overrides()`: every file whose extension lies in `OVERRIDE_EXTENSIONS` stands for the name of its file without extension; when two files share a name, the extension earlier in the list wins. `load_override()` reads each kind with a run-time loader: `.tres` and `.res` with `ResourceLoader` (read the Q/A on `CACHE_MODE_REPLACE` for an override), images with `Image.load_from_file()` into an `ImageTexture` (read the Q/A on mipmaps), `.wav` with `AudioStreamWAV.load_from_file()`, `.ogg` with `AudioStreamOggVorbis.load_from_file()`. Each returns a new object. The run-time path skips the import settings: no VRAM compression, no normal-map flag, no loop points from the Import dock. `compatible()` decides whether a candidate may stand in for the manifest's object: a texture for a texture, a sound for a sound, otherwise the same class and the same script.

### 3.7 The registry: `asset_registry.gd`

Read the header: the files it relates, the two paths for a change, "same object" (`asset_reloaded`) and "new object" (`asset_replaced`), and the step that follows both. The exports set the folder, the interval, the debounce and the deep mode. The report variables (`missing`, `stray_overrides`, `rejected`, `awaiting_import`, `unresolved_bindings`) feed the HUD's third line. Five private dictionaries hold the state: `_current` (name → the object in effect, for names with an override), `_overrides` (name → the override file in effect), and three that map a file to a name: `_override_files` (every override file that names an entry), `_reload_files` (files whose change means "reload this name") and `_source_files` (sources of imported assets).

`_ready()` reads `OS.has_feature("template")` (section 3.10), applies the overrides already in the folder without waiting, builds the watch list and writes the bindings. `_process()` polls when the system clock passes `_next_poll`; read its Q/A on the clock. `_rebuild_watch_list()` and `_collect_project_files()` choose the files: for a text resource the file itself; for an imported asset the import result (reloaded when the editor has reimported) and the source (a change there alone means "awaiting import"); nothing in `res://` in an exported build. Read the Q/A on why paths are not all unwatched and watched again.

`poll(now)` first lists the override folder (`scan_overrides()`), then asks the watcher. A settled override file goes to `_set_override()`, a reload file to `reload()`, a source to `awaiting_import`; read the Q/A on the second loop. `scan_overrides()` reports stray files, drops overrides whose file went away (or lost to a file of higher rank), and watches new files with `report_existing`; read its Q/A on partial files. `reload(name)` loads with `REPLACE` or `REPLACE_DEEP`; read its Q/A. A null result counts as "failed" and keeps the old object. A different object (the cache held none) replaces the manifest's entry and counts as "replaced". The same object counts as "in place". `_set_override()` loads the file, checks `compatible()`, and on failure records the reason, warns, and falls back to the manifest's object; read the Q/A. `_drop_override()` returns a name to the manifest's object. While the override was in effect, the project file was not watched, so an edit saved in that time (or a reimport) has not reached the object; `_drop_override()` loads the file once more in the registry's cache mode before the bindings write the object back. Read its Q/A. `_announce()` counts, writes the bindings for a new object, writes the bindings of every name with an override again, and then emits the signals: subscribers connect to the registry's signals (Nystrom's "Observer") and find the holders already written. Read its first two Q/As. A load into an object that a holder already has (a reload in place, or the load in `_drop_override()`) resets every property the file names, including a property that the binding of another name wrote: removing an override of `voice_line` loads `data/audio/vo_murmur_01.tres` into the `VoiceSample` the `Voice` holds and sets its `stream` back to the project's `.wav`, while the `vo_murmur_01` override is still in effect. `describe()` writes the three HUD lines.

The registry is a node of one scene, not an autoload (decision 0030). An autoload would run in every lesson scene and in every `tools/check.sh` run. Nystrom's "Singleton" and "Service Locator" chapters weigh the same choice: here the scene is the locator, and a node that needs a name asks `Assets.resolve()`.

### 3.8 New objects and stale copies: `asset_binding.gd`, `swappable_voice_line.gd`

A reload in place reaches every holder of the object. A new object reaches no one by itself. Read the header of `asset_binding.gd` and its Q/A. `target` is a NodePath in the notation of an AnimationPlayer track: the part before the first colon names a node relative to the registry, and the rest names properties, walked by `Object.set_indexed()` into sub-resources. `apply()` checks each step before it writes; read the Q/A on why. The scene has three bindings: `terrain_material` into `../Terrain:material`, `vo_murmur_01` into `../Voice:sample:stream`, `tex_water_ripple_normal` into `../Stream:water_material:shader_parameter/ripple_normal`. The third writes into `StreamSurface`'s copy of the material, the copy that P6 says a reload of `water_material` does not reach. The second writes into the `VoiceSample` object, which the cache shares with every holder of `data/audio/vo_murmur_01.tres`; the change stays in memory and is never saved. A reload of `voice_line` in place sets that `stream` back to the file's `.wav`, and so does the removal of a `voice_line` override; in both cases `_announce()` writes the `vo_murmur_01` override again (section 3.7).

Lesson 29's `VoiceLine` copies `sample.stream` into five players in `_ready()`. Read the header of `swappable_voice_line.gd`: `play()` compares each player's stream with `sample.stream` by identity, and stops and refills the ones that differ before calling `super()`. Read its Q/A. The Lesson 30 scene's `Voice` is a `SwappableVoiceLine` with the exports of Lesson 29's node; the Lesson 29 scene keeps `VoiceLine`.

Copies the registry does not reach: `StreamSurface`'s material (its parameters; the shared ripple texture changes), Lesson 17's `ShadingSwitch` lit copies (F5 and F6 put a copy of the terrain material on the `Terrain`), and the gallery's columns. Data computed once from an asset does not follow it either: after a `terrain_field` reload, the `Terrain` re-meshes, but the stream, the flow and the plants of Lessons 24–26 stay where they were computed (O7).

### 3.9 The editor's side: `EditorFileSystem`

The game process has no access to the editor. The editor has its own notice of changes: `EditorInterface.get_resource_filesystem()` returns the `EditorFileSystem`, whose signals report a scan and its reimports. A scratch editor plugin on a copy of the project called `scan()` after writing a 64 × 64 PNG and a `.tres`, and measured: `resources_reimporting` after 60–67 ms, `filesystem_changed` with `resources_reimported` after 71–78 ms, `filesystem_changed` with `sources_changed(false)` after 81–88 ms. Lesson 31 writes editor plugins; a plugin can call `scan()` on a timer, which makes the editor reimport without regaining focus, the step that keeps a PNG "awaiting import" in O6.

### 3.10 Exported builds: `.pck` files and `user://`

An exported game reads `res://` from a `.pck`. A scratch probe packed two files with `PCKPacker`, mounted the pack with `ProjectSettings.load_resource_pack()`, and read them: `get_modified_time()` returned 0, `get_size()` returned −1, `get_md5()` returned the hash, `FileAccess.open(..., WRITE)` failed with error 7 (`ERR_FILE_NOT_FOUND`), and `CACHE_MODE_REPLACE` returned the held object. `user://` stayed writable. In an exported build nothing in `res://` changes, so the registry watches the override folder alone: `exported_build` is `OS.has_feature("template")`, which is false in every run of the editor binary (headless runs and tests included) and true in export templates. Overrides are the swap path that survives export, which is why they exist. The manual page "Exporting packs, patches, and mods" describes the other path: a `.pck` loaded at start whose files replace those of the main pack.

### 3.11 The root, the scene, the tests, the tools

`src/lessons/asset_registry.gd` extends Lesson 29's root. `_unhandled_input()` reads Shift from the event, as Lesson 29's Shift+F11. `_update_hud()` places `AssetLabel` below `MixLabel` and indents the second and third lines. The scene is the Lesson 29 scene with the root renamed `AssetRegistryLesson` and its script replaced, `Voice`'s script replaced by `swappable_voice_line.gd`, the node `Assets` placed after every node it binds to (their `_ready()` runs first), and `HUD/AssetLabel`.

`test_30_asset_registry.gd` writes files under `user://lesson30_test/` and removes them; its clock is a number. `FileWatcher`: an untouched file never reported; a rewrite reported once, one poll after it settles; two writes 0.1 s apart give one report; a rewrite in the same second with the same size found by the MD5; a file back on its reported bytes not reported; a deleted file reported; `report_existing`; `unwatch`. `AssetFiles`: the `.wav`'s import target in `.godot/imported/`, none for a `.tres`, the override listing and its preference, `compatible()`. `AssetManifest`: sorted names, `path_of()`, `problems()`, the seven entries of the scene's manifest. `AssetRegistry`: resolution and a missing name reported once; a rewritten `.tres` reloaded in place (same object, new values, `asset_reloaded` once, never `asset_replaced`, the `HeightField`'s `changed` once per property in the file); an override `.tres` that shadows its entry and is written by its binding; the project file edited while the override is in effect (not watched, not reloaded); the override's removal restoring the original with the file's new values, `asset_reloaded` once; a `.png` for a material rejected; a stray file; a `.wav` override through the run-time loader.

`test_30_registry_scene.gd` runs the scene with the override folder moved to `user://lesson30_scene_test/`, polling off until the key checks (the test passes its own clock to `poll(now)`), and `Osc` on a local port: the manifest's objects are those the nodes hold; three bindings resolved; nine files watched; an override `.wav` applied one poll after it settles, written into `Voice.sample.stream`, handed to the five players by F11 once; a reload of `voice_line` that does not undo it, nor an override of `voice_line` that comes and goes (one replacement at its removal); the `.wav`'s removal restoring the project's sample; keypad + reloading seven names in place; Shift+keypad + pausing and resuming; the HUD's place, also with Lesson 24's view on; the input map; no registry in the Lesson 29 scene. (It checked `run/main_scene` until Lesson 31 moved that check to `test_31_editor_scene.gd`.)

`tools/hot_reload.sh modes|threaded|poll|latency|all` prints RESULT lines. `latency` copies `game/` to `$TMPDIR`, renames the copy's project (so its `user://` differs from the game's), opens a window, and rewrites the copy's files: the terrain material twelve times, an override `.wav` six times, the ripple PNG once with an external `--import`. It removes the copy and the user data folder Godot made for the copy's project name. Every mode starts with a headless `--import` of `game/` (5–6 s). `tools/asset_overrides.sh` copies a file into the override folder under a temporary name and renames it, so the registry never sees a partial file.

## 4. Run and observe

Open `scenes/lessons/30_asset_registry.tscn` and press Cmd+R. The player drops onto the stream's south bank, as in Lessons 25–29. Press F7 until `LightLabel`, `MixLabel` and `AssetLabel` show. Run the commands below from the repository root, in a terminal beside the game window.

- **O1. The HUD.** Read `AssetLabel`. How many files are watched for seven names, and why nine? Read the poll's duration and compare with P4. Press Shift+keypad + and watch the poll count stop; press it again.
- **O2. A saved material.** Open `game/data/terrain/painted_terrain_material.tres` in a text editor outside Godot. Change `shader_parameter/grass_color` to `Color(0.6, 0.2, 0.2, 1)` and save. Count how long the ground takes to change and read the second line ("in place", the load time). Compare with P3(a). Change it back and save.
- **O3. A material that is copied.** In `game/data/water/stream_water_material.tres`, set `shader_parameter/water_color` to `Color(0.6, 0.1, 0.1, 1)` and save. Read `AssetLabel`. Look at the water. Explain with P6(a). Restore the line.
- **O4. A sound from outside the project.** Take any 16-bit PCM `.wav` (an export from an audio editor). Press F11 to hear Lesson 29's line. Run `tools/asset_overrides.sh put <your.wav> vo_murmur_01`, watch the first line of `AssetLabel`, and press F11. Then `tools/asset_overrides.sh remove vo_murmur_01` and press F11 again. Which holders changed at which moment (P6(c))? With SuperCollider running and "auto" choosing it, which sample plays, and why?
- **O5. A texture from outside, and a wrong one.** Run `tools/asset_overrides.sh put game/assets/textures/tex_dome_test_normal.png tex_water_ripple_normal` and look at the stream's surface. Then run `tools/asset_overrides.sh put game/assets/textures/tex_dome_test_normal.png terrain_material`. Read the third line. Remove both (`tools/asset_overrides.sh clear`). Compare with P9.
- **O6. A reimport.** Keep the editor open and the game in front. Run `python3 tools/bake_normal_map.py --pattern fbm --size 256 --height 0.09 --scale 0.5 --octaves 4 --gain 0.55 --period 4 --output game/assets/textures/tex_water_ripple_normal.png` (three times the height of the original). Read `AssetLabel` within a second. Then click the editor's window, return to the game, and look at the water. Restore the original with the command in `game/assets/README.md` (`--height 0.03`) and click the editor again. What did each step of P1(b) wait for?
- **O7. A field the terrain meshes.** In `game/data/terrain/valley_height_field.tres`, set `mound_height = 16.0` and save. Watch the ground near the spawn, the stream and the plants. Read the second line. What moved and what stayed? Restore `12.0`.
- **O8. The measurements.** Run `tools/hot_reload.sh modes` and compare with P2 and P5. Run `tools/hot_reload.sh threaded` (about 27 s, the import included) and compare with P7. Run `tools/hot_reload.sh latency` (a window opens for about a minute) and compare its terrain lines with P3(a).

## 5. Tweak

Restore each change after the observation. Exports of `Assets` can be changed in the Remote tab while the game runs; script changes need a restart.

- **T1. A slower poll.** Set `Assets` → **Poll Seconds** to 1.0 in the Remote tab. Repeat O2. Predict the range of the latency first.
- **T2. No debounce.** Set **Debounce Seconds** to 0 and repeat O2. Does the latency change? Read `poll()` in `file_watcher.gd` and explain.
- **T3. Deep reloads.** `painted_terrain_material.tres` refers to `data/terrain/ground_noise.tres`, which is not in the manifest. Change the noise's `seed` in a text editor and save: what does `AssetLabel` show? Press keypad +. Then turn **Deep Reload** on, press keypad + again, and compare with P5(c).
- **T4. No hashes.** In `file_watcher.gd`, set `hash_limit_bytes` to 0 and run `game/tests/test_30_asset_registry.gd`. Which checks fail, and why do the failures vary from run to run?
- **T5. Without the holder's help.** In the scene, set `Voice`'s script back to `res://src/mix/voice_line.gd` and repeat O4. Then restore the script and delete the second entry of `Assets` → **Bindings**, and repeat O4. What does the HUD say in each case, and what plays?
- **T6. A line removed.** While the game runs, set `shader_parameter/grass_color` in `painted_terrain_material.tres` to `Color(0.6, 0.2, 0.2, 1)` (O2's red) and save; the ground turns red. Then delete the line and save. What color does the ground keep? Restart the scene and look again. Restore the original line. Compare with P5(e).

## 6. Exercises

- **E1 ★ A reload history.** Connect to `asset_reloaded` and `asset_replaced` in a new root script that extends `asset_registry.gd`, keep the last eight events (name, kind, load time, time since the change was first seen), and show them in a new label. Use it to measure the latency of O2 ten times.
- **E2 ★ Dependencies.** T3 showed that a change to `ground_noise.tres` reaches nothing. Extend the registry (in a subclass) to watch the files that `ResourceLoader.get_dependencies()` lists for each manifest entry, and to reload the entry with `CACHE_MODE_REPLACE_DEEP` when one of them settles. Which entries of the manifest have dependencies, and how many files does the watch list hold then?
- **E3 ★★ The sample in SuperCollider.** O4 swaps Godot's sample, while `~mix.sampleFiles` in `29_mix.scd` keeps the old buffer. On `asset_reloaded` for `vo_murmur_01`, send a new message (for example `/mix/sample index path`, with `ProjectSettings.globalize_path()` of the file) and write an `OSCdef` in a new `.scd` file that reads the file into the voice's buffer (`Buffer.read`, or `allocRead` on the existing buffer). What happens to a line that plays while the buffer is replaced? Record the address in decision 0003's list.
- **E4 ★★ Overrides on a thread.** `AssetFiles.load_override()` decodes a PNG on the main thread. Write a 2048 × 2048 PNG into the override folder and measure the frame in which it is applied (Godot's profiler, or `Performance.TIME_PROCESS`). Then decode the `Image` on a `WorkerThreadPool` task and create the `ImageTexture` on the main thread. Measure again. Which part must stay on the main thread, and why?
- **E5 ★★ A broken file.** Save `painted_terrain_material.tres` with a syntax error (delete a closing parenthesis) while the game runs. What does `CACHE_MODE_REPLACE` return, what does the held material contain afterward, and what does the HUD say? Make the registry report the parser's message and keep the last good values, and write a test for it on a file in `user://`.
- **E6 ★★ An asset browser.** Add a panel (a `Control` toggled by a free key, for example keypad *) that lists every name with its file, its kind (text, imported, override), its last reload and its report, and reloads a name when it is clicked. Which of the registry's variables does it need that are private now?
- **E7 ★★ Shaders.** Add `shaders/water/stream_water.gdshader` to the manifest as a `Shader` resource and edit the shader in a text editor while the game runs. Does `CACHE_MODE_REPLACE` recompile the shader of the materials that use it, including `StreamSurface`'s copy? Measure the time from the save to the changed pixels with the method of `tools/hot_reload.sh latency`, and compare with a material edit.
- **E8 ★★★ Events instead of polling.** Replace the polling with file events: run an external watcher process with `OS.execute_with_pipe()` (on macOS `fswatch`, on Linux `inotifywait`, both third-party programs) and read its output in `_process()`, or write a GDExtension on the operating system's API (FSEvents, inotify, `ReadDirectoryChangesW`). Keep `FileWatcher`'s debounce. Measure the latency of O2 and compare with P3(a). What does polling still do that events do not (a file in a `.pck`, a network folder, a test with a fake clock)?
- **E9 ★★★ Rebuild what was derived.** O7 leaves the stream, the flow and the plants in the old terrain's places. On a `terrain_field` reload, recompute them: list which nodes of Lessons 24–26 derive data from the field in `_ready()`, give each a `rebuild()`, and measure what a full rebuild costs. Which of them could update a region instead of the whole valley?

## 7. Reflect

- **R1.** Lesson 31 writes editor plugins. Which of this lesson's parts belong in the editor instead of the game: the manifest's editing, the problems list, a forced `EditorFileSystem.scan()`, the import of override files? What could a plugin do with `resources_reimported` that the game cannot?
- **R2.** A reload in place reaches every holder, and a new object reaches only the holders that bindings name. The scene has three bindings, written by hand. How would you find every holder of a Resource in a running scene, and what would that search cost?
- **R3.** `CACHE_MODE_REPLACE` keeps properties that the file no longer sets. In which situations does that make hot reload show a state that a fresh start would never show? How would you detect it?
- **R4.** Lesson 32 builds dialogue boxes from dialogue Resources. A writer edits a line of text while the game shows it. Should the box change its text at once, at the next line, or never? What does the dialogue Resource need for each answer, and which signal of this lesson would the box connect?
- **R5.** Lesson 33 adds a settings screen for the analog response curves (Lesson 02's `StickResponse`, Lesson 14's `TriggerResponse`). Settings are a player's overrides of project assets, saved in `user://`. Compare the override folder of this lesson with a settings file: which of the two should hold a player's curve, and why?
- **R6.** An override replaces a whole asset. A team often wants to replace a few properties of a `.tres` (a color, a gain). Design an override format for that, and say what it would need from `CACHE_MODE_REPLACE`'s rule about absent properties.

## 8. Answers

<details><summary>P1</summary>

(a) `res://.godot/imported/tex_water_ripple_normal.png-8ca329ae62df7c1d6b729f5cd366f8fe.ctex`, named by `[remap] path`. The export contains the `.ctex` and the `.import` file, not the PNG.

(b) The editor reimports the PNG into a new `.ctex` (the importer, when the FileSystem dock scans: on focus, at start, on `scan()`, or `--import` from the command line); then the game loads the `.ctex` again into the texture it holds (the registry, `CACHE_MODE_REPLACE`). Measured (O6, `latency`): "awaiting import" shown 492–501 ms after the write; the reload came 2507–2824 ms after the write, when the external `--import` had written the result; the importer process itself ended 5644–6002 ms after the write.

(c) The cached object, the same one, in 2–6 µs. The first load of a 598 kB PNG took 8.6–13.4 ms; of `painted_terrain_material.tres`, 2.8–3.6 ms.

(d) A `.tres` is parsed by the game itself; saving it is enough. A PNG needs the import first.
</details>

<details><summary>P2</summary>

(a) One or two: two when the 0.28 s span contains a second boundary, with probability 0.28 for a start uniform in the second. Measured: one or two distinct values over 20 rewrites in 282–296 ms, in different runs.

(b) No: same second, same size. The MD5 differs.

(c) Proportional: 598 / 1.244 × 43 µs = 21 ms. Measured: 977–1110 µs. With the two points, the hash costs about (1068 − 43) / (598 − 1.2) = 1.7 µs per kB, so the 43 µs of the small file are about 41 µs of opening and reading and 2 µs of hashing. A 3-byte file, the first opened in the process, took 51–70 µs.
</details>

<details><summary>P3</summary>

(a) First seen at the next poll, u after the write with u uniform in (0, T]. Reported at the following poll, since T ≥ D: latency u + T, in (0.25, 0.5] s, mean 0.375 s. In the game, the poll runs on the first frame at or after its time, which adds up to one frame per poll, and the change reaches the screen on the next frame. Measured (`latency`, twelve writes per run: three runs in one session, one run in each of two later sessions): write to reload 268–287 ms (shortest), 352–400 ms (median), 435–506 ms (longest; 506 ms is 2T plus part of a frame). Write to changed pixels: 285–301 ms (shortest), 366–429 ms (median), in the first session 443–446 ms (longest), 8–14 ms after the reload, with frames of 7.5–14.6 ms. In each later session one write of twelve took 1999 ms and 5511 ms to changed pixels, 84 and 218 frames after a reload that had come in time; the cause of those delays (window focus, frame pacing, the pixel readback) was not measured. The override `.wav` reached `Voice.sample.stream` in 302–340 / 350–400 / 400–505 ms (shortest / median / longest, six writes per run); its longest value includes the load of the file.

(b) D = 0.3: the wait needs ⌈0.3 / 0.25⌉ = 2 polls after the first sight: (0.5, 0.75] s. D = 0: one poll after the first sight, as with D = 0.2, because the watcher also needs a poll at which the signature has not moved: (0.25, 0.5] s (T2). In general (⌈D/T⌉T, ⌈D/T⌉T + T] for D > 0.

(c) Each poll during the write sees a new size and restarts the wait. The report comes at the second poll after the last byte: 0.25–0.5 s after the end. With a pause of 0.6 s, two polls fall inside the pause and see the same signature: the half-written file is reported and loaded (a failed or partial load), and the end of the write is reported once it settles. `tools/asset_overrides.sh` copies under a temporary name and renames for this reason.
</details>

<details><summary>P4</summary>

(a) `signature()` reads the modification time of every file (5–12 µs, about 8) and hashes the five `.tres` files (about 43 µs each): 5 × (8 + 43) + 4 × 8 ≈ 290 µs. Measured (`poll`, three runs): median 235–247 µs, 95th percentile 250–253 µs, largest 342–443 µs; per file, 34–38 µs for a hashed `.tres` and 11–14 µs for a large file. The estimate exceeds the measurement by about a fifth: inside a poll, a hashed file costs less than the separate calls of `modes` add up to. The cause was not measured.

(b) 0.24 / 16.7 = 1.4 % of the frame on which it runs, once every 15 frames at 60 Hz; 4 × 0.24 ms = 1 ms per second, 0.1 %.

(c) From the measured per-file costs: (1000 − 4 × 13) / 36 ≈ 26 `.tres` files besides the four large ones. A project of several hundred watched files needs a budget per poll (visit part of the list each time) or file events (E8).
</details>

<details><summary>P5</summary>

Measured (`modes`), with the probe's `HeightField` and material:

- `REUSE`: (a) M; (b) the old albedo; (c) G and N the same objects with old values; (d) M.
- `IGNORE`: (a) a new object with the new albedo and the same `resource_path`; (b) the old albedo, since the `Terrain` holds M; (c) M's G and N unchanged; the new object has a new G with the file's values and shares the held N (seed 1, the old value); (d) M.
- `REPLACE`: (a) M; (b) the new albedo; (c) G the same object with new values (the probe's gradient offset 0.5), N the same object with its old values (seed 1 against 7 in the file); (d) M.
- `REPLACE_DEEP`: (a) M; (b) the new albedo; (c) G the same object with new values, N the same object with the file's values (seed 7); (d) M.
- `IGNORE_DEEP`: (a) a new object with the new albedo; (b) the old albedo; (c) M's G and N unchanged (the held N kept seed 7); the new object has a new G and a new N with the file's values (seed 13); (d) M, and the held N for N's path.

The probe ran the modes in sequence on the same files (`modes`, and a scratch probe that ran `IGNORE` first); each line describes the load of that mode after a rewrite.

(e) The value in memory: no line, no setter call. The probe's `ripple_amplitude` stayed 9.0 against the default 1.4.
</details>

<details><summary>P6</summary>

(a) No. The water draws with the copy made in `_ready()`, whose parameters were copied once. The registry reports "in place" (O3).

(b) Yes. `ripple_normal` is an external resource; the copy shares the `CompressedTexture2D`, which is refreshed in place.

(c) `VoiceSample.stream` (the `VoiceSample` held by `Voice.sample` and cached for `data/audio/vo_murmur_01.tres`), the manifest's entry, and the five `AudioStreamPlayer`s of `Voice`. The registry keeps the override in `_current`; the binding writes `Voice.sample.stream`; the players receive it at the next `play()` (`SwappableVoiceLine`). A plain `VoiceLine` would keep playing the old stream (T5). SuperCollider's buffer is not reached (E3).
</details>

<details><summary>P7</summary>

Measured headless, three fresh processes per mode, in three sessions; the frame counts and overruns vary between sessions more than within one. Lesson 29 scene: blocking 485–495 ms in one frame. Threaded: 556–572 ms over 23–29 frames, the longest frame about 11–20 ms over its 16 ms; progress values 0, 0.417, 0.489, (0.929 in some runs), 1.0. With sub-threads: 504–519 ms over 21–25 frames, longest about 12–19 ms over; progress 0.286 for most of the frames (18 of 21 in the first session), then 0.857, 1.0. In a window (one session): blocking 671–675 ms; threaded 762–763 ms over 42 frames, longest 3.5 ms over.

(a) Longer: 556–572 against 485–495 ms headless. The result is taken at the first frame after the worker finishes, and the worker shares the machine with the frame loop; how the difference divides between the two was not measured. (b) About 11–20 ms over the frame instead of 0.5 s. Which work of the load remains on the main thread was not measured. (c) No: progress counts finished sub-resources, not time. (d) No: `painted_terrain_material.tres` took 2.8–3.6 ms blocking and 81–102 ms threaded over 4–5 frames; the 598 kB PNG 8.6–13.4 ms blocking, 20–24 ms threaded within one frame, 4–8 ms over it.
</details>

<details><summary>P8</summary>

(a) 0 and an error. Measured on a pack made with `PCKPacker`: modification time 0, size −1, MD5 available, opening for writing failed with error 7 (`ERR_FILE_NOT_FOUND`).

(b) `user://` (the game's user data folder). Godot imports nothing there; `Image.load_from_file()`, `AudioStreamWAV.load_from_file()`, `AudioStreamOggVorbis.load_from_file()` and `ResourceLoader` for `.tres` and `.res` read it.

(c) `OS.has_feature("template")`: true in export templates, false in the editor binary, headless and test runs included.
</details>

<details><summary>P9</summary>

`vo_murmur_01.wav` applied (`wav` precedes `ogg` in `OVERRIDE_EXTENSIONS`); `vo_murmur_01.ogg` ignored while the `.wav` lies there. `terrain_material.png` rejected: an `ImageTexture` may not replace a `ShaderMaterial`; the HUD shows "rejected: terrain_material (ImageTexture for ShaderMaterial)" and the name resolves to the project's material (O5). `readme.txt` ignored (extension not listed). `unknown_thing.tres` reported as stray. `vo_murmur_01` resolves to the new `AudioStreamWAV`; every other name to the manifest's object.
</details>

<details><summary>P10</summary>

(a) The node `../Stream` (the `StreamSurface`), its property `water_material` (the copy), and that material's `shader_parameter/ripple_normal`.

(b) `get_concatenated_names()`: "../Stream". `get_concatenated_subnames()`: "water_material:shader_parameter/ripple_normal".

(c) Without the colon: one name ("water_material") and one subname ("shader_parameter/ripple_normal"). With it: no names and two subnames. `set_indexed()` and `get_indexed()` convert their argument with `get_as_property_path()`, which turns names into leading subnames, so the path without the colon becomes `:water_material:shader_parameter/ripple_normal` and both write the same texture (measured on a node with a `water_material` property and on a `MeshInstance3D`'s `material_override`). The colon writes the path in the converted form, and `apply()` builds its intermediate steps from the subnames alone.
</details>

<details><summary>O1</summary>

"7 names, watching 9 files every 0.25 s; overrides: none". Five names are text resources (one file each); two are imported (`tex_water_ripple_normal`, `vo_murmur_01`), each watched at its import result and its source. Three windowed renders showed "no reload yet; 17 polls, last 393 us" or 19 polls, last 361 and 363 us, above the headless median of 235–247 µs; the cause of the difference was not measured.
</details>

<details><summary>O2</summary>

The ground turns red about 0.3–0.5 s after the save (`latency`: 285–446 ms from the write to changed pixels, except one write in each of two later runs, which took 2.0 and 5.5 s, P3(a)); the second line reads "last: terrain_material (in place, 0.30 ms) ..." (the load time varies, 0.30–0.32 ms headless). The registry sees saved files alone.
</details>

<details><summary>O3</summary>

"last: water_material (in place, ...)", and the water keeps its color: the reload refreshed the manifest's material, which no node draws with. The `StreamSurface` draws with its copy.
</details>

<details><summary>O4</summary>

The first line shows "overrides: vo_murmur_01" about 0.3–0.5 s after the `put`. At that moment `Voice.sample.stream` holds the new stream (the binding); the players receive it at the next F11 (`SwappableVoiceLine.play()`). After `remove`, the first line returns to "none" and the next F11 plays Lesson 29's line. With SuperCollider ready, "auto" sends `/mix/voice 0` and sclang plays its own buffer of the project's `.wav`: the override does not reach SuperCollider (E3).
</details>

<details><summary>O5</summary>

The ripples on the stream turn into a grid of domes: the `ImageTexture` was written into the copy's `ripple_normal` by the third binding. The second file is rejected: "rejected: terrain_material (ImageTexture for ShaderMaterial)", and the ground is unchanged. After `clear`, the binding writes the project's ripple texture back.
</details>

<details><summary>O6</summary>

Within about half a second: "source changed, awaiting import: tex_water_ripple_normal". The water is unchanged while the game is in front: the editor reimports when its window regains focus. After the click, the editor writes the new `.ctex`, the registry reloads it in place (same object, kind "in place"), and the ripples steepen. Step one waited for the editor's focus; step two for the next settled poll.
</details>

<details><summary>O7</summary>

The mound is a Gaussian of σ = 22 m at the origin: the ground rises by 4 m at its center and by 0.65 m at the valley's axis distance ((16 − 12) · e^(−42² / (2 · 22²)) = 4 · 0.16 = 0.65 m), where the valley's own floor function takes over on the axis. The `Terrain` and its collision rebuild once on the coalesced `changed` (78.9–79.4 ms, a visible hitch). The water surface, the flow and the plants keep the heights computed in `_ready()`: plants on the raised ground stand buried in it, and where the banks rose the ground covers the water's edges (E9). The second line reports `terrain_field` "in place".
</details>

<details><summary>O8</summary>

See the answers to P2, P5, P7 and P3. `modes` also prints the reload times: the small `HeightField` 113–117 µs, `painted_terrain_material.tres` 298–324 µs with `changed` emitted once, `valley_height_field.tres` 178–191 µs with `changed` emitted 14 times.
</details>

<details><summary>T1</summary>

Seen at the next poll, reported one poll later: (1, 2] s.
</details>

<details><summary>T2</summary>

No change: (0.25, 0.5] s. The report needs a poll at which the signature has not moved since the last poll; with D ≤ T, the first such poll is the one after the first sight, whatever D is (P3(b)). The debounce matters when it exceeds the interval, or when polls come faster than writes settle.
</details>

<details><summary>T3</summary>

Without the deep mode nothing happens: `ground_noise.tres` is not watched. Keypad + reloads `terrain_material` with `REPLACE`: the material is refreshed, its external `NoiseTexture2D` keeps its old values (P5(c)). With **Deep Reload**, keypad + uses `REPLACE_DEEP` and sets the noise's file values into the held objects (P5(c)). `NoiseTexture2D` regenerates its image when its noise emits `changed`, so the ground's breakup pattern is expected to change; the probe measured the objects and the seed, not the screen.
</details>

<details><summary>T4</summary>

Eight checks failed in each measured run (six runs in two sessions). The test writes versions of equal length within one second ("second" and "fourth", "fifth!" and "sixth!", field heights 1.0 and 5.0, override reds 0.90 and 0.50); without the MD5 these rewrites leave the signature unchanged, and the reports and reloads the test expects do not come. "third" is one byte shorter, but the change settles on "fourth", which has the size of the reported "second". Whether a rewrite crosses a second boundary depends on when the test runs, so the number of failures varies.
</details>

<details><summary>T5</summary>

With `VoiceLine`: the HUD shows the override, `Voice.sample.stream` holds it, and F11 plays Lesson 29's line, because the players hold the stream they copied in `_ready()`. Without the binding: the HUD shows the override (the registry resolves the name to it) and F11 plays Lesson 29's line, because no holder received the new object.
</details>

<details><summary>T6</summary>

The red stays: the reload sets only the properties in the file. After a restart the material loads without the line and the shader's default `grass_color` appears, `vec3(0.33, 0.40, 0.20)` in `terrain_painted.gdshader`, which equals the original line's value; that is why the first step sets a different color. The probe measured the kept value in memory (`ripple_amplitude` 9.0, P5(e)); the colors on screen were not recorded.
</details>
