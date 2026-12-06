@tool
extends EditorNode3DGizmoPlugin
## Lesson 31: handles on the primitives of a rock (an SdfMesher's shape).
##
## How the files relate:
##   walkingexp_tools.gd   the EditorPlugin; creates this object, calls
##                         setup() with the editor's EditorUndoRedoManager
##                         and registers it with add_node_3d_gizmo_plugin()
##   SdfMesher (src/sdf/sdf_mesher.gd) and its subclasses CurvatureMesher,
##                         ClimbableRock   the nodes that get this gizmo;
##                         their local space is the shape's space
##   RockHandles (src/authoring/rock_handles.gd)   the tree walk, the handle
##                         positions and the parameter a ray asks for
##   the SdfShape leaves (src/sdf/, data/rocks/*.tres)   written through
##                         EditorUndoRedoManager on mouse release
##
## The editor calls these methods; the order of one drag:
##   _redraw()            on selection and after every change: outlines
##                        and handles
##   _get_handle_value()  at mouse-down: the value to restore on undo
##   _set_handle()        on every mouse motion: the new value, kept as a
##                        preview; only the outline moves
##   _commit_handle()     at mouse-up: one undoable action writes the value;
##                        the mesher re-meshes once
##
## Q: Why preview the outline and write the Resource only at mouse-up?
## A: A write emits `changed` up the tree to the SdfMesher, which re-meshes:
##    0.6 s for the cairn and 1.9 s for the boulder pile in the headless
##    editor's CPU mesher (README O3). At one write per mouse motion the
##    editor would stall while the handle moves. The terrain gizmo writes
##    on every motion instead, because a terrain rebuild takes 48 ms
##    (README section 3.4 and T2 compare the two policies).

const OUTLINE := "rock_outline"
const PREVIEW := "rock_preview"
const HANDLES := "rock_handles"

var _undo_redo: EditorUndoRedoManager
## Pending drags: gizmo instance id -> {"id": handle id, "value": Variant}.
var _pending := {}


## Called once by the EditorPlugin. Materials need the editor's 3D view,
## which does not exist when a test creates this object, so they are made
## here and not in _init().
func setup(undo_redo: EditorUndoRedoManager) -> void:
	_undo_redo = undo_redo
	create_material(OUTLINE, Color(0.95, 0.75, 0.3, 0.55), false, true)
	create_material(PREVIEW, Color(0.3, 0.95, 1.0, 0.95), false, true)
	create_handle_material(HANDLES)


func _get_gizmo_name() -> String:
	return "WalkingExp rock primitives"


func _has_gizmo(node: Node3D) -> bool:
	return accepts(node)


## Which nodes get this gizmo: SdfMesher and its subclasses
## (CurvatureMesher).
##
## Q: Why a static function next to _has_gizmo()?
## A: Outside the editor, EditorNode3DGizmoPlugin cannot be instantiated
##    ("can only be instantiated by editor", measured). A static function
##    needs no instance, so game/tests/test_31_editor_tools.gd calls it on
##    the loaded script.
static func accepts(node: Node3D) -> bool:
	return node is SdfMesher


func _redraw(gizmo: EditorNode3DGizmo) -> void:
	gizmo.clear()
	var mesher := gizmo.get_node_3d() as SdfMesher
	if mesher == null or mesher.shape == null:
		return
	var handles := RockHandles.handles(mesher.shape)
	var pending: Dictionary = _pending.get(gizmo.get_instance_id(), {})
	var outline := PackedVector3Array()
	var preview := PackedVector3Array()
	var points := PackedVector3Array()
	var ids := PackedInt32Array()
	var drawn := {}
	for i in handles.size():
		var handle := handles[i]
		var primitive := handle.primitive
		var shape := primitive.shape
		# Q: How does a handle being dragged show its new size before the
		#    Resource is written?
		# A: A copy of the leaf receives the pending value; its outline and
		#    handle points are drawn in place of the original's. Every
		#    instance of the same leaf object is drawn this way: a leaf
		#    shared through a .tres file (tor_boulder.tres appears twice in
		#    the boulder pile) changes in every place at mouse-up.
		if not pending.is_empty() and handles[pending["id"]].primitive.shape == primitive.shape:
			shape = shape.duplicate()
			var dragged := handles[pending["id"]]
			shape.set(RockHandles.property_of(shape, dragged.kind), pending["value"])
		points.append(primitive.frame * RockHandles.handle_point(shape, handle.kind, handle.axis))
		ids.append(i)
		# Each primitive's outline once, not once per handle.
		if drawn.has(primitive):
			continue
		drawn[primitive] = true
		var lines := RockHandles.outline(shape)
		for k in lines.size():
			lines[k] = primitive.frame * lines[k]
		if shape != primitive.shape:
			preview.append_array(lines)
		else:
			outline.append_array(lines)
	if not outline.is_empty():
		gizmo.add_lines(outline, get_material(OUTLINE, gizmo))
	if not preview.is_empty():
		gizmo.add_lines(preview, get_material(PREVIEW, gizmo))
	if not points.is_empty():
		gizmo.add_handles(points, get_material(HANDLES, gizmo), ids)


func _get_handle_name(gizmo: EditorNode3DGizmo, handle_id: int, _secondary: bool) -> String:
	var handle := _handle(gizmo, handle_id)
	return RockHandles.handle_name(handle) if handle != null else ""


func _get_handle_value(gizmo: EditorNode3DGizmo, handle_id: int, _secondary: bool) -> Variant:
	var handle := _handle(gizmo, handle_id)
	if handle == null:
		return null
	return handle.primitive.shape.get(RockHandles.property_of(handle.primitive.shape, handle.kind))


func _set_handle(gizmo: EditorNode3DGizmo, handle_id: int, _secondary: bool, camera: Camera3D, screen_pos: Vector2) -> void:
	var handle := _handle(gizmo, handle_id)
	if handle == null:
		return
	var value: Variant = drag_value(gizmo.get_node_3d(), handle, camera, screen_pos)
	if value == null:
		return
	_pending[gizmo.get_instance_id()] = {"id": handle_id, "value": value}
	gizmo.get_node_3d().update_gizmos()


func _commit_handle(gizmo: EditorNode3DGizmo, handle_id: int, _secondary: bool, restore: Variant, cancel: bool) -> void:
	var pending: Dictionary = _pending.get(gizmo.get_instance_id(), {})
	_pending.erase(gizmo.get_instance_id())
	var node := gizmo.get_node_3d()
	var handle := _handle(gizmo, handle_id)
	# Q: Why can a commit arrive with nothing to write?
	# A: A click on a handle without motion calls _commit_handle() without
	#    any _set_handle(); a cancelled drag passes cancel = true. Neither
	#    may create an undo step. Nothing was written during the drag, so a
	#    cancel has nothing to restore.
	if cancel or pending.is_empty() or handle == null or _undo_redo == null:
		node.update_gizmos()
		return
	var shape := handle.primitive.shape
	var property := RockHandles.property_of(shape, handle.kind)
	# Q: Why pass the node as custom_context?
	# A: An action that touches only a Resource saved in its own .tres file
	#    goes to the editor's global history. With the node as context it
	#    goes to the edited scene's history (measured, README section 3.6):
	#    the edit stays with the scene where it was made.
	_undo_redo.create_action("Drag %s" % RockHandles.handle_name(handle), UndoRedo.MERGE_DISABLE, node)
	_undo_redo.add_do_property(shape, property, pending["value"])
	_undo_redo.add_undo_property(shape, property, restore)
	_undo_redo.add_do_method(node, &"update_gizmos")
	_undo_redo.add_undo_method(node, &"update_gizmos")
	_undo_redo.commit_action()


## The value a drag to screen_pos asks for, or null. Static, as accepts()
## is, so that a test can call it with its own camera.
##
## Q: Which frame does the ray end up in?
## A: The camera gives a world ray. node.global_transform takes shape space
##    to the world, and primitive.frame takes the leaf's frame to shape
##    space, so (global_transform * frame)⁻¹ takes the world ray into the
##    leaf's frame, where its parameters are measured.
static func drag_value(node: Node3D, handle: RockHandles.Handle, camera: Camera3D, screen_pos: Vector2) -> Variant:
	var to_leaf := (node.global_transform * handle.primitive.frame).affine_inverse()
	var ray := HandleMath.ray_in_frame(to_leaf, camera.project_ray_origin(screen_pos), camera.project_ray_normal(screen_pos))
	var view: Vector3 = to_leaf.basis * -camera.global_transform.basis.z
	return RockHandles.value_from_ray(handle.primitive.shape, handle.kind, handle.axis, ray[0], ray[1], view)


func _handle(gizmo: EditorNode3DGizmo, handle_id: int) -> RockHandles.Handle:
	var mesher := gizmo.get_node_3d() as SdfMesher
	if mesher == null or mesher.shape == null:
		return null
	var handles := RockHandles.handles(mesher.shape)
	return handles[handle_id] if handle_id >= 0 and handle_id < handles.size() else null
