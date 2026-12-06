@tool
extends EditorPlugin
## Lesson 31: the entry point of the WalkingExp editor tools.
##
## How the files relate:
##   plugin.cfg            names this script; the editor loads it when the
##                         plugin is listed in the project setting
##                         editor_plugins/enabled (Project → Project
##                         Settings → Plugins writes that list)
##   rock_gizmo_plugin.gd       handles on SdfMesher primitives
##   terrain_gizmo_plugin.gd    handles on a Terrain's HeightField
##   resource_inspector_plugin.gd   previews and buttons in the Inspector
##   asset_dock.gd              the asset dock
##   src/authoring/*.gd         the math and models these use; plain
##                              classes that the tests call headless
## This script creates the four parts in _enter_tree() and removes them in
## _exit_tree(). Nothing in the game refers to the addons/ folder: the
## running game and every lesson scene behave the same with the plugin on
## or off (decision 0031).
##
## Q: Why preload the parts instead of giving them class_name?
## A: A class_name puts a script into the global class list of every run,
##    the exported game included. These scripts extend editor classes
##    (EditorNode3DGizmoPlugin, EditorInspectorPlugin) that an exported
##    game does not have. Preloaded by path from this script, they load
##    only when the editor loads the plugin.

const RockGizmoPlugin := preload("res://addons/walkingexp_tools/rock_gizmo_plugin.gd")
const TerrainGizmoPlugin := preload("res://addons/walkingexp_tools/terrain_gizmo_plugin.gd")
const ResourceInspectorPlugin := preload("res://addons/walkingexp_tools/resource_inspector_plugin.gd")
const AssetDock := preload("res://addons/walkingexp_tools/asset_dock.gd")

## The command-line argument (after "--") that makes the plugin print a
## report once the edited scene is open; tools/editor_check.sh passes it.
const CHECK_ARGUMENT := "--walkingexp-editor-check"

var rock_gizmos: RockGizmoPlugin
var terrain_gizmos: TerrainGizmoPlugin
var inspector: ResourceInspectorPlugin
var dock: AssetDock


func _enter_tree() -> void:
	rock_gizmos = RockGizmoPlugin.new()
	rock_gizmos.setup(get_undo_redo())
	add_node_3d_gizmo_plugin(rock_gizmos)
	terrain_gizmos = TerrainGizmoPlugin.new()
	terrain_gizmos.setup(get_undo_redo())
	add_node_3d_gizmo_plugin(terrain_gizmos)
	inspector = ResourceInspectorPlugin.new()
	add_inspector_plugin(inspector)
	dock = AssetDock.new()
	add_control_to_dock(DOCK_SLOT_RIGHT_UL, dock)
	scene_changed.connect(_on_scene_changed)
	scene_saved.connect(_on_scene_saved)
	if OS.get_cmdline_user_args().has(CHECK_ARGUMENT):
		_report.call_deferred()


# Q: Why remove every part in _exit_tree()?
# A: The editor calls _exit_tree() when the plugin is switched off in
#    Project Settings, and before it reloads the plugin's scripts. A gizmo
#    plugin or dock left registered would point at a script that no longer
#    exists.
func _exit_tree() -> void:
	scene_saved.disconnect(_on_scene_saved)
	scene_changed.disconnect(_on_scene_changed)
	remove_control_from_docks(dock)
	dock.queue_free()
	remove_inspector_plugin(inspector)
	remove_node_3d_gizmo_plugin(terrain_gizmos)
	remove_node_3d_gizmo_plugin(rock_gizmos)


func _on_scene_changed(_root: Node) -> void:
	dock.refresh_rows()


# Q: Why refresh after a save when the dock's timer refreshes every second?
# A: Saving a scene also writes the external Resources it edited
#    (cairn.tres, valley_height_field.tres). The refresh right after the
#    save shows "written" without waiting for the timer.
func _on_scene_saved(_path: String) -> void:
	dock.refresh_rows()


## Prints one line per part once a scene is open, for tools/editor_check.sh:
## how many nodes of the edited scene carry each gizmo, and the dock's rows.
func _report() -> void:
	var tree := get_tree()
	var waited := 0
	while EditorInterface.get_edited_scene_root() == null and waited < 600:
		await tree.process_frame
		waited += 1
	var scene := EditorInterface.get_edited_scene_root()
	if scene == null:
		push_error("walkingexp_tools: no edited scene after %d frames" % waited)
		return
	var rocks := 0
	var terrains := 0
	for node in _nodes_of(scene):
		if node is Node3D and RockGizmoPlugin.accepts(node):
			rocks += 1
		if node is Node3D and TerrainGizmoPlugin.accepts(node):
			terrains += 1
	dock.refresh_rows()
	print("walkingexp_tools: scene %s at editor frame %d; rock gizmos on %d nodes, terrain gizmos on %d nodes; dock rows:\n%s" % [
		scene.scene_file_path, Engine.get_process_frames(), rocks, terrains, dock.rows_text()])


func _nodes_of(node: Node) -> Array[Node]:
	var out: Array[Node] = [node]
	for child in node.get_children():
		out.append_array(_nodes_of(child))
	return out
