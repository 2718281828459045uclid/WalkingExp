@tool
extends EditorNode3DGizmoPlugin
## Lesson 31: handles that edit a Terrain's HeightField from the 3D view.
##
## How the files relate:
##   walkingexp_tools.gd   the EditorPlugin; creates this object, calls
##                         setup() and registers it
##   Terrain (src/terrain/terrain.gd)   the node that gets this gizmo; @tool
##                         since Lesson 01, so it re-meshes in the editor
##                         when its field emits `changed`
##   TerrainHandles (src/authoring/terrain_handles.gd)   handle positions,
##                         guide lines and the value a ray asks for
##   the HeightField (data/terrain/*.tres)   written on every mouse motion;
##                         the step is recorded in EditorUndoRedoManager at
##                         mouse-up
##
## Q: Why write the field during the drag here, when the rock gizmo waits
##    for mouse-up?
## A: The ground itself is the preview. A Terrain rebuild in the editor
##    takes tens of milliseconds (README O5), so the view keeps up with the
##    hand at a lower frame rate. _queue_rebuild() (Lesson 01) folds the
##    writes of one frame into one rebuild. At mouse-up the value is
##    already in the field; the undo action records it with commit_action
##    (false), which registers the step without writing again.

const GUIDES := "terrain_guides"
const HANDLES := "terrain_handles"

var _undo_redo: EditorUndoRedoManager


func setup(undo_redo: EditorUndoRedoManager) -> void:
	_undo_redo = undo_redo
	create_material(GUIDES, Color(0.4, 0.85, 1.0, 0.7), false, true)
	create_handle_material(HANDLES)


func _get_gizmo_name() -> String:
	return "WalkingExp terrain field"


func _has_gizmo(node: Node3D) -> bool:
	return accepts(node)


## Which nodes get this gizmo. Static for the tests, as in the rock gizmo.
static func accepts(node: Node3D) -> bool:
	return node is Terrain


func _redraw(gizmo: EditorNode3DGizmo) -> void:
	gizmo.clear()
	var terrain := gizmo.get_node_3d() as Terrain
	if terrain == null or terrain.field == null:
		return
	var field := terrain.field
	gizmo.add_lines(TerrainHandles.guide_lines(field, terrain.size_meters), get_material(GUIDES, gizmo))
	var points := PackedVector3Array()
	var ids := PackedInt32Array()
	for id in TerrainHandles.ids_of(field):
		points.append(TerrainHandles.point(field, id))
		ids.append(id)
	gizmo.add_handles(points, get_material(HANDLES, gizmo), ids)


func _get_handle_name(_gizmo: EditorNode3DGizmo, handle_id: int, _secondary: bool) -> String:
	return TerrainHandles.NAMES[handle_id]


func _get_handle_value(gizmo: EditorNode3DGizmo, handle_id: int, _secondary: bool) -> Variant:
	var terrain := gizmo.get_node_3d() as Terrain
	return terrain.field.get(TerrainHandles.PROPERTIES[handle_id])


func _set_handle(gizmo: EditorNode3DGizmo, handle_id: int, _secondary: bool, camera: Camera3D, screen_pos: Vector2) -> void:
	var terrain := gizmo.get_node_3d() as Terrain
	var value: Variant = drag_value(terrain, handle_id, camera, screen_pos)
	if value == null:
		return
	terrain.field.set(TerrainHandles.PROPERTIES[handle_id], value)
	terrain.update_gizmos()


func _commit_handle(gizmo: EditorNode3DGizmo, handle_id: int, _secondary: bool, restore: Variant, cancel: bool) -> void:
	var terrain := gizmo.get_node_3d() as Terrain
	var field := terrain.field
	var property := TerrainHandles.PROPERTIES[handle_id]
	# Q: Why does a cancel write here, when the rock gizmo's cancel writes
	#    nothing?
	# A: _set_handle() has already written every motion into the field. A
	#    cancel must put the value from mouse-down (restore) back; the
	#    Terrain rebuilds once more.
	if cancel:
		field.set(property, restore)
		terrain.update_gizmos()
		return
	# Q: Why compare with restore before recording?
	# A: A click without motion leaves the value as it was. An action whose
	#    "do" and "undo" hold the same value would add an undo step that
	#    changes nothing.
	if _undo_redo == null or field.get(property) == restore:
		return
	_undo_redo.create_action("Drag terrain %s" % TerrainHandles.NAMES[handle_id], UndoRedo.MERGE_DISABLE, terrain)
	_undo_redo.add_do_property(field, property, field.get(property))
	_undo_redo.add_undo_property(field, property, restore)
	_undo_redo.add_do_method(terrain, &"update_gizmos")
	_undo_redo.add_undo_method(terrain, &"update_gizmos")
	_undo_redo.commit_action(false)


## The value a drag to screen_pos asks for, or null. Static for the tests,
## as in the rock gizmo.
static func drag_value(terrain: Terrain, handle_id: int, camera: Camera3D, screen_pos: Vector2) -> Variant:
	var to_local := terrain.global_transform.affine_inverse()
	var ray := HandleMath.ray_in_frame(to_local, camera.project_ray_origin(screen_pos), camera.project_ray_normal(screen_pos))
	return TerrainHandles.value_from_ray(terrain.field, handle_id as TerrainHandles.Id, ray[0], ray[1])
