@tool
extends VBoxContainer
## Lesson 31: a dock that lists Lesson 30's asset names with their files,
## overrides, bindings and the last write or reimport of each.
##
## How the files relate:
##   walkingexp_tools.gd   the EditorPlugin; creates this Control, docks it
##                         with add_control_to_dock(), calls refresh_rows()
##                         when the edited scene changes or is saved
##   AssetDockModel (src/authoring/asset_dock_model.gd)   computes the rows;
##                         everything testable lives there
##   AssetRegistry, AssetManifest, AssetFiles (src/assets/, Lesson 30)
##                         where the names, the folder and the bindings
##                         come from
##   EditorFileSystem      the editor's view of the files: its signals
##                         filesystem_changed and resources_reimported
##                         drive the refresh
##
## Where the names come from: the first AssetRegistry node in the edited
## scene (its manifest, override_folder and bindings). The scene's registry
## is a node of the scene being edited, not of a running game: its scripts
## are placeholders and none of its code runs.
##
## Q: Why does a scene without an AssetRegistry show no rows?
## A: The manifest's path would otherwise have to be written into this
##    script, and code in this project holds no asset paths (decision
##    0004). The registry node carries the manifest and the folder as
##    exported values; the dock reads them there.
##
## Q: What can the editor do here that the game's registry cannot?
## A: Make the editor reimport. Lesson 30's registry reports "awaiting
##    import" for a PNG exported while the game has focus, because the
##    editor reimports when its window regains focus. EditorFileSystem
##    .scan() starts the same scan without focus; "Scan every second" calls
##    it on a timer (Lesson 30 R1; README O7).

const COLUMNS: Array[String] = ["name", "kind", "state", "last change"]

## The scene the dock looks into for an AssetRegistry. In the editor,
## refresh_rows() sets it to the edited scene; a test sets it by hand.
var scene_root: Node
var _tree := Tree.new()
var _header := Label.new()
var _auto_scan := CheckBox.new()
var _timer := Timer.new()
var _events := {}
var _mtimes := {}
var _manifest: AssetManifest
var _folder := ""
var _registry: AssetRegistry
## Counters for game/tests/test_31_editor_tools.gd.
var refreshes := 0
var scans_started := 0


func _init() -> void:
	name = "Assets"
	custom_minimum_size = Vector2(0, 240)
	_header.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_header)
	var buttons := HBoxContainer.new()
	var refresh := Button.new()
	refresh.text = "Refresh"
	refresh.pressed.connect(refresh_rows)
	buttons.add_child(refresh)
	var scan := Button.new()
	scan.text = "Scan now"
	scan.pressed.connect(scan_now)
	buttons.add_child(scan)
	_auto_scan.text = "Scan every second"
	buttons.add_child(_auto_scan)
	add_child(buttons)
	_tree.columns = COLUMNS.size()
	_tree.column_titles_visible = true
	for i in COLUMNS.size():
		_tree.set_column_title(i, COLUMNS[i])
	_tree.hide_root = true
	_tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_tree)
	_timer.wait_time = 1.0
	_timer.timeout.connect(_on_timer)
	add_child(_timer)


func _ready() -> void:
	if not Engine.is_editor_hint():
		return
	var filesystem := EditorInterface.get_resource_filesystem()
	filesystem.filesystem_changed.connect(refresh_rows)
	filesystem.resources_reimported.connect(_on_reimported)
	_timer.start()
	refresh_rows()


func _on_reimported(paths: PackedStringArray) -> void:
	if _manifest != null:
		AssetDockModel.record(_events, _manifest, paths, AssetDockModel.REIMPORTED, _now())
	refresh_rows()


func _on_timer() -> void:
	if _auto_scan.button_pressed:
		scan_now()
	refresh_rows()


func scan_now() -> void:
	var filesystem := EditorInterface.get_resource_filesystem()
	if not filesystem.is_scanning():
		scans_started += 1
		filesystem.scan()


## Finds the registry, notes which files were written, rebuilds the table.
## Rows the user opened stay open; the selected row stays selected.
func refresh_rows() -> void:
	refreshes += 1
	_find_sources()
	AssetDockModel.record_writes(_events, _manifest, _mtimes, _now())
	var rows := AssetDockModel.rows(_manifest, AssetFiles.list_overrides(_folder), _events, _now(), AssetDockModel.binding_targets(_registry))
	if _registry == null:
		_header.text = "no AssetRegistry in the edited scene"
	else:
		_header.text = "scene registry: %s\nmanifest %s, overrides in %s" % [
			_registry.name, _manifest.resource_path if _manifest != null else "(none)", _folder]
	# Q: Why note the open rows and the selection before clearing the table?
	# A: The timer rebuilds the table every second, and a new item starts
	#    folded and unselected. Without this step a row opened to read its
	#    file, override and bindings would fold again within a second.
	var opened := _opened_names()
	var selected := _selected_key()
	_tree.clear()
	var root := _tree.create_item()
	for row in rows:
		var item := _tree.create_item(root)
		var row_name := String(row["name"])
		item.set_text(0, row_name)
		item.set_text(1, row["kind"])
		item.set_text(2, row["state"])
		item.set_text(3, row["event"])
		# Details as child rows: the file, the override, each binding.
		var details := PackedStringArray()
		if row["path"] != "":
			details.append("file " + row["path"])
		if row["override"] != "":
			details.append("override " + ProjectSettings.globalize_path(row["override"]))
		for target in row["bindings"]:
			details.append("binding " + target)
		for i in details.size():
			var child := _tree.create_item(item)
			child.set_text(0, details[i])
			if selected == [row_name, i]:
				child.select(0)
		item.collapsed = not opened.has(row_name)
		if selected == [row_name, -1]:
			item.select(0)


## The table's rows as plain text, one line per row (the editor check
## prints it).
func rows_text() -> String:
	var lines := PackedStringArray()
	var item := _tree.get_root().get_first_child() if _tree.get_root() != null else null
	while item != null:
		lines.append("%s | %s | %s | %s" % [item.get_text(0), item.get_text(1), item.get_text(2), item.get_text(3)])
		item = item.get_next()
	return "\n".join(lines)


## Names of the top-level rows that are open (not collapsed).
func _opened_names() -> Dictionary:
	var out := {}
	var item := _tree.get_root().get_first_child() if _tree.get_root() != null else null
	while item != null:
		if not item.collapsed:
			out[item.get_text(0)] = true
		item = item.get_next()
	return out


## The selected row as [row name, detail index], with index −1 for the row
## itself; [] when nothing is selected.
func _selected_key() -> Array:
	var item := _tree.get_selected()
	if item == null:
		return []
	var parent := item.get_parent()
	if parent == null or parent == _tree.get_root():
		return [item.get_text(0), -1]
	return [parent.get_text(0), item.get_index()]


func _find_sources() -> void:
	if Engine.is_editor_hint():
		scene_root = EditorInterface.get_edited_scene_root()
	_registry = _first_registry(scene_root) if scene_root != null else null
	_manifest = _registry.manifest if _registry != null else null
	_folder = _registry.override_folder if _registry != null else ""


func _first_registry(node: Node) -> AssetRegistry:
	if node is AssetRegistry:
		return node
	for child in node.get_children():
		var found := _first_registry(child)
		if found != null:
			return found
	return null


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0
