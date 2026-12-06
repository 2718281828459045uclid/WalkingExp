class_name AssetDockModel
extends RefCounted
## Lesson 31: the rows of the editor's asset dock, computed without the
## editor.
##
## How the files relate:
##   AssetManifest, AssetBinding, AssetFiles (src/assets/, Lesson 30)
##                         read here, never written
##   addons/walkingexp_tools/asset_dock.gd   the dock (a Control in the
##                         editor): asks rows() for its table, calls
##                         record_writes() on every refresh and record()
##                         when EditorFileSystem reports a reimport
##   game/tests/test_31_editor_tools.gd   rows of the Lesson 30 manifest
##
## The split follows the pattern of the gizmos: everything a test can check
## lives in a class that never touches EditorInterface; the dock script
## holds only the widgets and the signal connections, which exist in the
## editor alone.
##
## The game's AssetRegistry runs in another process and the editor cannot
## read its counters. What the editor can see is the files: which ones it
## wrote or reimported, when, and which override files lie in user://. A
## row shows what the running game will pick up at its next poll.

## Kinds of event the dock records.
const WRITTEN := "written"
const REIMPORTED := "reimported"


## One row per manifest name, sorted by name, then one row per stray file
## in the override folder. Each row is a Dictionary:
##   name       the logical name
##   path       the file behind it ("" for a sub-resource)
##   kind       "text", "imported", "sub-resource", "empty" or "stray"
##   override   the override file in effect, or ""
##   state      "", "awaiting import", "no file", "override", "stray override"
##   event      the last recorded event ("written 2.0 s ago"), or ""
##   bindings   Array[String]: binding targets of this name, each marked
##              by binding_targets()
## `overrides` is AssetFiles.list_overrides(folder); `events` maps names to
## {kind, time}; `bindings` maps names to target strings already marked.
static func rows(manifest: AssetManifest, overrides: Dictionary, events: Dictionary, now: float, bindings: Dictionary = {}) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if manifest == null:
		return out
	for asset_name in manifest.names():
		var path := manifest.path_of(asset_name)
		var row := {
			"name": asset_name,
			"path": path,
			"kind": kind_of(manifest, asset_name),
			"override": str(overrides.get(asset_name, "")),
			"state": "",
			"event": describe_event(events.get(asset_name, {}), now),
			"bindings": bindings.get(asset_name, []),
		}
		if row["override"] != "":
			row["state"] = "override"
		elif row["kind"] == "imported" and awaiting_import(path):
			row["state"] = "awaiting import"
		elif row["kind"] == "empty" or row["kind"] == "sub-resource":
			row["state"] = "no file"
		out.append(row)
	var strays: Array = overrides.keys()
	strays.sort()
	for asset_name in strays:
		if manifest.has_name(asset_name):
			continue
		out.append({
			"name": asset_name, "path": "", "kind": "stray", "override": str(overrides[asset_name]),
			"state": "stray override", "event": "", "bindings": [],
		})
	return out


static func kind_of(manifest: AssetManifest, asset_name: StringName) -> String:
	if manifest.resource_of(asset_name) == null:
		return "empty"
	var path := manifest.path_of(asset_name)
	if path == "":
		return "sub-resource"
	return "imported" if AssetFiles.is_imported(path) else "text"


## True when an imported source differs from the file the editor last
## imported: the file was exported again (a PNG overwritten) and the editor
## has not reimported it.
##
## Q: How does the editor itself decide that a file needs a reimport?
## A: Next to each import result in .godot/imported/ it keeps a .md5 file
##    with source_md5, the MD5 of the source at the last import. A source
##    whose MD5 differs is reimported; one that was only touched (a new
##    modification time, the same bytes) is not. This function makes the
##    same comparison.
##
## Q: Why not compare modification times?
## A: A tool that rewrites a file with the same bytes gives the source a
##    newer time than its import result, and the editor, seeing the same
##    MD5, never reimports it. A time comparison would report "awaiting
##    import" for good (measured on vo_murmur_01.wav, README P9(c) and
##    section 3.8).
static func awaiting_import(source_path: String) -> bool:
	var target := AssetFiles.import_target(source_path)
	if target == "" or not FileAccess.file_exists(source_path):
		return false
	var record := target.get_basename() + ".md5"
	if not FileAccess.file_exists(target) or not FileAccess.file_exists(record):
		return true
	var config := ConfigFile.new()
	if config.load(record) != OK:
		return true
	return FileAccess.get_md5(source_path) != str(config.get_value("", "source_md5", ""))


## "written 2.0 s ago", or "" when nothing was recorded.
static func describe_event(event: Dictionary, now: float) -> String:
	if event.is_empty():
		return ""
	return "%s %.1f s ago" % [event["kind"], maxf(now - float(event["time"]), 0.0)]


## Records an event for every manifest name whose file, or whose import
## result, is among `paths`. Returns the names touched.
static func record(events: Dictionary, manifest: AssetManifest, paths: PackedStringArray, kind: String, now: float) -> Array[StringName]:
	var touched: Array[StringName] = []
	if manifest == null:
		return touched
	for asset_name in manifest.names():
		var path := manifest.path_of(asset_name)
		if path == "":
			continue
		var target := AssetFiles.import_target(path)
		if paths.has(path) or (target != "" and paths.has(target)):
			events[asset_name] = {"kind": kind, "time": now}
			touched.append(asset_name)
	return touched


## Records a WRITTEN event for every manifest name whose file has a
## different modification time than the one stored in `mtimes`, and stores
## the new times. The first look at a file stores its time and records
## nothing. Returns the names touched.
##
## Q: Why watch modification times instead of the editor's resource_saved
##    signal?
## A: Ctrl+S on a scene saves the external Resources that the scene's
##    edits changed (cairn.tres after a rock drag), and the editor emits
##    scene_saved for the scene but no resource_saved for those files
##    (measured, README P9(a) and section 3.8). The file's time changes
##    whoever writes it: the editor, a text editor, an exporter.
##
## Q: What does it miss?
## A: Times have whole seconds. A second write in the same second as the
##    first leaves the time unchanged.
static func record_writes(events: Dictionary, manifest: AssetManifest, mtimes: Dictionary, now: float) -> Array[StringName]:
	var touched: Array[StringName] = []
	if manifest == null:
		return touched
	for asset_name in manifest.names():
		var path := manifest.path_of(asset_name)
		if path == "" or not FileAccess.file_exists(path):
			continue
		var time := FileAccess.get_modified_time(path)
		if mtimes.has(path) and mtimes[path] != time:
			events[asset_name] = {"kind": WRITTEN, "time": now}
			touched.append(asset_name)
		mtimes[path] = time
	return touched


## Binding targets per name, each marked from the registry node `registry`
## (in the editor, a node of the edited scene):
##   "resolved"        the node exists and the property path holds a value
##   "no value here"   the node exists, the path does not resolve
##   "no node"         the node part names no node
##
## Q: Why can a binding that works in the game show "no value here" in the
##    editor?
## A: In the editor a script without @tool is a placeholder: the node keeps
##    its exported properties and runs no code. A property that _ready()
##    creates (StreamSurface.water_material, a copy made at run time) does
##    not exist until the game runs (README section 3.2).
static func binding_targets(registry: AssetRegistry) -> Dictionary:
	var out := {}
	if registry == null:
		return out
	for binding in registry.bindings:
		if binding == null or binding.target.is_empty():
			continue
		# Q: Why not call binding.node_from() and binding.property_path()?
		# A: AssetBinding is not a @tool script. In the editor its objects
		#    are placeholders: their exported values can be read, their
		#    methods cannot be called. The two lines below repeat what
		#    those methods do (asset_binding.gd).
		var node := registry.get_node_or_null(NodePath(binding.target.get_concatenated_names()))
		var property := NodePath(":" + binding.target.get_concatenated_subnames())
		var state := "no node"
		if node != null:
			state = "resolved" if node.get_indexed(property) != null else "no value here"
		var list: Array = out.get(binding.asset, [])
		list.append("%s (%s)" % [String(binding.target), state])
		out[binding.asset] = list
	return out
