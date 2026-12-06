class_name AssetRegistry
extends Node
## Resolves logical asset names, watches the files behind them, reloads
## what changes while the game runs, and lets files in user:// shadow the
## project's assets (Lesson 30, decision 0030).
##
## How the files relate:
##   data/assets/asset_manifest.tres   AssetManifest: name -> Resource
##   AssetFiles (src/assets/asset_files.gd)   import targets, override files
##   FileWatcher (src/assets/file_watcher.gd)   which files changed
##   AssetBinding (src/assets/asset_binding.gd)   holders to update when the
##                   object behind a name changes
##   src/lessons/asset_registry.gd   the Lesson 30 root: HUD line, key
##
## The registry adds a layer over decision 0004. Scenes still assign
## Resources to exported properties; the registry finds those same objects
## through the manifest and refreshes them in place. Remove the node and
## the scene runs as in Lesson 29.
##
## Two paths for a change (README sections 3.4 and 3.8):
##   same object   a file in the project changed: ResourceLoader.load(path,
##                 "", CACHE_MODE_REPLACE) refreshes the cached object in
##                 place; every holder sees the new contents.
##                 Signal asset_reloaded.
##   new object    an override appeared, changed or went away: the object
##                 behind the name is a different one; the bindings write it
##                 into their holders. Signal asset_replaced. When an
##                 override goes away, the manifest's object is first loaded
##                 again from its file, which was not watched meanwhile.
## After either path, _announce() writes the bindings of every name with an
## override again, then emits the signals.
##
## What an exported build can reload: res:// is packed into the .pck, its
## files report modification time 0 and cannot be written (measured with
## PCKPacker), so only the override folder in user:// is watched there.

## Emitted once per settled change, after an in-place reload.
signal asset_reloaded(asset_name: StringName, resource: Resource)
## Emitted when the object behind a name becomes a different object.
signal asset_replaced(asset_name: StringName, resource: Resource)

## The table of names.
@export var manifest: AssetManifest
## Holders to update when the object behind a name changes.
@export var bindings: Array[AssetBinding] = []
## Files here shadow manifest entries of the same name (file name without
## extension). Godot does not import user://; AssetFiles loads the files.
@export var override_folder := "user://asset_overrides"
## Poll the files while the game runs.
@export var hot_reload := true
## Seconds between polls.
@export_range(0.05, 5.0) var poll_seconds := 0.25
## Seconds a changed file must stay unchanged before it is reloaded.
@export_range(0.0, 5.0) var debounce_seconds := 0.2
## CACHE_MODE_REPLACE_DEEP instead of CACHE_MODE_REPLACE: also refresh the
## external resources a reloaded file refers to.
@export var deep_reload := false
## Watch files in res:// (off by itself in an exported build).
@export var watch_project_files := true

var watcher := FileWatcher.new()
## Names asked for that the manifest does not have.
var missing: Array[StringName] = []
## Override files whose name the manifest does not have.
var stray_overrides := PackedStringArray()
## Name -> reason, for overrides that failed to load or have the wrong type.
var rejected: Dictionary[StringName, String] = {}
## Names whose imported source changed while the import result did not:
## the editor has not reimported yet.
var awaiting_import: Array[StringName] = []
## Bindings whose target could not be written at the last apply.
var unresolved_bindings: Array[AssetBinding] = []
var exported_build := false
var reload_count := 0
var replace_count := 0
var failed_count := 0
var last_name: StringName = &""
## "in place", "replaced" or "failed".
var last_kind := ""
var last_load_microseconds := 0
## The registry clock (seconds) at the last reload.
var last_time := 0.0

# Current object per name: the override's object or the manifest's.
var _current: Dictionary[StringName, Resource] = {}
# Name -> override file path, for overrides in effect.
var _overrides: Dictionary[StringName, String] = {}
# Every file of the override folder that names a manifest entry, waiting
# or in effect: path -> name.
var _override_files: Dictionary[String, StringName] = {}
# Watched file -> name, for files whose change means "reload this name".
var _reload_files: Dictionary[String, StringName] = {}
# Watched source file -> name, for imported sources.
var _source_files: Dictionary[String, StringName] = {}
var _clock := 0.0
var _next_poll := 0.0


func _ready() -> void:
	exported_build = OS.has_feature("template")
	watcher.debounce_seconds = debounce_seconds
	_clock = Time.get_ticks_msec() / 1000.0
	scan_overrides(_clock, true)
	_rebuild_watch_list()
	apply_bindings()


func _process(_delta: float) -> void:
	if not hot_reload:
		return
	# Q: Why the system clock and not the frame delta?
	# A: Files change in real time. Engine.time_scale, a paused tree or a
	#    hitch must not change how long the registry waits. Tests that
	#    drive the clock set hot_reload = false and pass their own numbers
	#    to poll(now).
	_clock = Time.get_ticks_msec() / 1000.0
	if _clock >= _next_poll:
		_next_poll = _clock + poll_seconds
		poll(_clock)


## Logical names in the manifest, alphabetical.
func names() -> Array[StringName]:
	return manifest.names() if manifest != null else ([] as Array[StringName])


func has_asset(asset_name: StringName) -> bool:
	return manifest != null and manifest.has_name(asset_name)


## The object behind a name: the override's if one is active, otherwise the
## manifest's. An unknown name returns null and is reported once.
func resolve(asset_name: StringName) -> Resource:
	if not has_asset(asset_name):
		if not missing.has(asset_name):
			missing.append(asset_name)
			push_warning("AssetRegistry: no asset named '%s' in the manifest" % asset_name)
		return null
	if _current.has(asset_name):
		return _current[asset_name]
	return manifest.resource_of(asset_name)


func override_path(asset_name: StringName) -> String:
	return _overrides.get(asset_name, "")


## Names with an active override, alphabetical.
func overrides() -> Array[StringName]:
	var out: Array[StringName] = []
	out.assign(_overrides.keys())
	out.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	return out


## The file a name's changes come from: the override file, the import
## result of an imported asset, or the text resource itself.
func reload_path(asset_name: StringName) -> String:
	if _overrides.has(asset_name):
		return _overrides[asset_name]
	if manifest == null:
		return ""
	var path := manifest.path_of(asset_name)
	var target := AssetFiles.import_target(path)
	return target if target != "" else path


func watched_files() -> PackedStringArray:
	return watcher.paths()


## One poll: the override folder, then the watched files. Returns the number
## of names reloaded or replaced.
func poll(now: float) -> int:
	_clock = now
	var handled := scan_overrides(now)
	watcher.debounce_seconds = debounce_seconds
	var reloaded: Array[StringName] = []
	for path in watcher.poll(now):
		if _override_files.has(path):
			_set_override(_override_files[path], path)
			handled += 1
		elif _reload_files.has(path):
			reload(_reload_files[path])
			reloaded.append(_reload_files[path])
			handled += 1
		elif _source_files.has(path):
			var asset_name := _source_files[path]
			if not awaiting_import.has(asset_name):
				awaiting_import.append(asset_name)
	# Q: Why remove these names again after the loop?
	# A: When the source and the import result settle in the same poll, the
	#    loop may see the source last. The result was reloaded: nothing is
	#    waiting.
	for asset_name in reloaded:
		awaiting_import.erase(asset_name)
	return handled


## Lists the override folder. New files are watched and applied once they
## settle; files that went away restore the manifest's object at once.
## With `immediate`, existing files are applied without waiting (startup).
## Returns the number of names whose override went away.
func scan_overrides(now: float, immediate := false) -> int:
	var found := AssetFiles.list_overrides(override_folder)
	var removed := 0
	stray_overrides = PackedStringArray()
	for asset_name: StringName in found:
		if not has_asset(asset_name):
			stray_overrides.append(str(found[asset_name]).get_file())
	# Files that went away, or lost to a file of the same name that ranks
	# higher (AssetFiles.OVERRIDE_EXTENSIONS).
	for path: String in _override_files.keys():
		var asset_name := _override_files[path]
		if found.get(asset_name, "") == path:
			continue
		watcher.unwatch(path)
		_override_files.erase(path)
		rejected.erase(asset_name)
		if _overrides.get(asset_name, "") == path:
			_drop_override(asset_name)
			removed += 1
	for asset_name: StringName in found:
		var path: String = found[asset_name]
		if not has_asset(asset_name) or _override_files.has(path):
			continue
		_override_files[path] = asset_name
		if immediate:
			watcher.watch(path)
			_set_override(asset_name, path)
		else:
			# Q: Why not load a new file at once?
			# A: A file being copied or exported appears before its last
			#    byte is written. Watching it as "changed" makes the
			#    registry wait until its size and time stop moving.
			watcher.watch(path, true)
	return removed


## Reloads one name from its file now. Returns the object behind the name.
func reload(asset_name: StringName) -> Resource:
	if not has_asset(asset_name):
		return resolve(asset_name)
	if _overrides.has(asset_name):
		_set_override(asset_name, _overrides[asset_name])
		return resolve(asset_name)
	var path := manifest.path_of(asset_name)
	if path == "":
		return resolve(asset_name)
	var before := resolve(asset_name)
	var start := Time.get_ticks_usec()
	# Q: What does CACHE_MODE_REPLACE do to the object the scene holds?
	# A: The loader finds the cached object for this path and writes the
	#    file's properties into it. The same object comes back, and every
	#    node that holds it sees the new values (measured in README 3.4).
	#    Properties absent from the file keep their values in memory.
	var loaded := ResourceLoader.load(path, "", _cache_mode())
	var elapsed := Time.get_ticks_usec() - start
	awaiting_import.erase(asset_name)
	if loaded == null:
		failed_count += 1
		_record(asset_name, "failed", elapsed)
		return before
	var replaced := loaded != before
	if replaced:
		manifest.entries[asset_name] = loaded
	_announce(asset_name, loaded, replaced, elapsed)
	return loaded


## Reloads every name now (the reload_assets key).
func reload_all() -> int:
	scan_overrides(_clock, true)
	var count := 0
	for asset_name in names():
		reload(asset_name)
		count += 1
	return count


## Writes each binding's current object into its holder. With a name, only
## that name's bindings. Returns the number of bindings written.
func apply_bindings(asset_name: StringName = &"") -> int:
	var written := 0
	if asset_name == &"":
		unresolved_bindings.clear()
	for binding in bindings:
		if binding == null or (asset_name != &"" and binding.asset != asset_name):
			continue
		var value := resolve(binding.asset)
		if value == null:
			continue
		unresolved_bindings.erase(binding)
		if binding.current(self) == value:
			continue
		if binding.apply(self, value):
			written += 1
		else:
			unresolved_bindings.append(binding)
	return written


## Three HUD lines.
func describe() -> String:
	var lines := PackedStringArray()
	var source := "user:// only (exported build)" if exported_build else "%d files" % watcher.paths().size()
	var over := ", ".join(overrides().map(func(n: StringName) -> String: return String(n))) if not _overrides.is_empty() else "none"
	lines.append("%d names, watching %s every %.2f s%s; overrides: %s" % [names().size(), source, poll_seconds, "" if hot_reload else " (paused)", over])
	if last_name == &"":
		lines.append("no reload yet; %d polls, last %d us" % [watcher.polls, watcher.last_poll_microseconds])
	else:
		lines.append("last: %s (%s, %.2f ms) at %.1f s; %d in place, %d replaced, %d failed; poll %d us" % [last_name, last_kind, last_load_microseconds / 1000.0, last_time, reload_count, replace_count, failed_count, watcher.last_poll_microseconds])
	var notes := PackedStringArray()
	notes.append("missing: %s" % (", ".join(missing.map(func(n: StringName) -> String: return String(n))) if not missing.is_empty() else "none"))
	if not stray_overrides.is_empty():
		notes.append("stray: %s" % ", ".join(stray_overrides))
	if not rejected.is_empty():
		notes.append("rejected: %s" % ", ".join(rejected.keys().map(func(n: StringName) -> String: return "%s (%s)" % [n, rejected[n]])))
	if not awaiting_import.is_empty():
		notes.append("source changed, awaiting import: %s" % ", ".join(awaiting_import.map(func(n: StringName) -> String: return String(n))))
	if not unresolved_bindings.is_empty():
		notes.append("%d binding(s) unresolved" % unresolved_bindings.size())
	lines.append("; ".join(notes))
	return "\n".join(lines)


func _set_override(asset_name: StringName, path: String) -> void:
	var start := Time.get_ticks_usec()
	var candidate := AssetFiles.load_override(path)
	var elapsed := Time.get_ticks_usec() - start
	var original := manifest.resource_of(asset_name)
	if not watcher.is_watching(path):
		watcher.watch(path)
	if candidate == null or not AssetFiles.compatible(original, candidate):
		rejected[asset_name] = "cannot load" if candidate == null else "%s for %s" % [candidate.get_class(), original.get_class()]
		failed_count += 1
		_record(asset_name, "failed", elapsed)
		push_warning("AssetRegistry: override %s rejected: %s" % [path, rejected[asset_name]])
		# Q: What does the name resolve to after a rejection?
		# A: The manifest's object. The file stays watched, so a corrected
		#    file is applied when it settles.
		if _overrides.has(asset_name):
			_drop_override(asset_name)
		return
	rejected.erase(asset_name)
	_overrides[asset_name] = path
	var replaced: bool = _current.get(asset_name, null) != candidate
	_current[asset_name] = candidate
	_rebuild_watch_list()
	_announce(asset_name, candidate, replaced, elapsed)


# The name goes back to the manifest's object, loaded again from its file.
func _drop_override(asset_name: StringName) -> void:
	_overrides.erase(asset_name)
	_current.erase(asset_name)
	_rebuild_watch_list()
	var restored := manifest.resource_of(asset_name)
	var path := manifest.path_of(asset_name)
	var start := Time.get_ticks_usec()
	# Q: Why load the project file before the bindings write the object back?
	# A: While the override was in effect, the project file was not watched
	#    (_collect_project_files() skips the name). A save in that time, or a
	#    reimport by the editor, never reached the manifest's object, and
	#    _rebuild_watch_list() has just taken the file's present signature
	#    as the reported one, so the watcher will not report it later. One
	#    load in the registry's cache mode puts the file's contents into the
	#    object. A failed load keeps the object as it was. The load also
	#    resets what another override's binding wrote into the object
	#    (removing a voice_line override reloads the VoiceSample whose
	#    stream the vo_murmur_01 override replaced); _announce() writes those
	#    bindings again.
	if path != "":
		var loaded := ResourceLoader.load(path, "", _cache_mode())
		if loaded != null and loaded != restored:
			manifest.entries[asset_name] = loaded
			restored = loaded
	_announce(asset_name, restored, true, Time.get_ticks_usec() - start)


# Tells holders about a change: bindings and asset_replaced for a new
# object, asset_reloaded for the same object with new contents. The
# holders are written before either signal, so subscribers see them
# updated.
func _announce(asset_name: StringName, resource: Resource, replaced: bool, elapsed: int) -> void:
	if replaced:
		replace_count += 1
		_record(asset_name, "replaced", elapsed)
		apply_bindings(asset_name)
	else:
		reload_count += 1
		_record(asset_name, "in place", elapsed)
	# Q: Why write the bindings of the overridden names after every change?
	# A: A binding may write into a property of another name's resource:
	#    ../Voice:sample:stream sets the stream of the VoiceSample that
	#    voice_line names. Each load of voice_line's file into that object
	#    (a reload in place, or the load in _drop_override() when a
	#    voice_line override goes away) sets `stream` back to the file's
	#    value, and the vo_murmur_01 override must be written again.
	#    apply_bindings() skips a holder that already holds the value, so
	#    an unaffected binding costs one read.
	# Q: Why only the names with an override?
	# A: Their holders must show the override. Holders of other names may
	#    hold a copy on purpose (Lesson 17's ShadingSwitch puts a lit copy
	#    of the terrain material on the Terrain).
	for overridden: StringName in _overrides.keys():
		apply_bindings(overridden)
	if replaced:
		asset_replaced.emit(asset_name, resource)
	# Q: Why emit asset_reloaded for a replacement as well?
	# A: A subscriber that only wants "this asset is different now" (a HUD,
	#    a terrain that re-meshes) connects one signal. asset_replaced is
	#    for subscribers that keep the object itself.
	asset_reloaded.emit(asset_name, resource)


func _cache_mode() -> ResourceLoader.CacheMode:
	return ResourceLoader.CACHE_MODE_REPLACE_DEEP if deep_reload else ResourceLoader.CACHE_MODE_REPLACE


func _record(asset_name: StringName, kind: String, elapsed: int) -> void:
	last_name = asset_name
	last_kind = kind
	last_load_microseconds = elapsed
	last_time = _clock


# Watches the files that can change each name: the override file, or the
# text resource, or the import result (and the source, to report a missing
# reimport). Override files stay watched by scan_overrides().
func _rebuild_watch_list() -> void:
	var old_paths: Array = _reload_files.keys() + _source_files.keys()
	_reload_files.clear()
	_source_files.clear()
	if manifest != null and not exported_build and watch_project_files:
		_collect_project_files()
	# Q: Why not unwatch every old path and watch the new list from scratch?
	# A: watch() takes the file's present signature as the reported one. A
	#    project file with a change still settling would lose that change.
	#    Only paths that left the list are dropped.
	for path: String in old_paths:
		if not _reload_files.has(path) and not _source_files.has(path) and not _override_files.has(path):
			watcher.unwatch(path)
	for path in _reload_files.keys() + _source_files.keys():
		if not watcher.is_watching(path):
			watcher.watch(path)


# Fills _reload_files and _source_files from the manifest.
func _collect_project_files() -> void:
	for asset_name in names():
		if _overrides.has(asset_name):
			continue
		var path := manifest.path_of(asset_name)
		if path == "":
			continue
		var target := AssetFiles.import_target(path)
		if target != "":
			_reload_files[target] = asset_name
			_source_files[path] = asset_name
		else:
			_reload_files[path] = asset_name
