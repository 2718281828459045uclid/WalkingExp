@tool
extends EditorInspectorPlugin
## Lesson 31: extra controls at the top of the Inspector for this project's
## terrain and rock types.
##
## How the files relate:
##   walkingexp_tools.gd   the EditorPlugin; registers this object with
##                         add_inspector_plugin()
##   HeightFieldPreview, SdfSummary (src/authoring/)   compute what is shown
##   HeightField, SdfShape, SdfMesher   the objects this plugin handles
##
## The Inspector asks every registered plugin _can_handle(object) for each
## object it shows: the selected node, and every Resource expanded inside
## it (Terrain → Field opens a sub-inspector for the HeightField). For each
## plugin that answers true it calls _parse_begin(object), where
## add_custom_control() puts a Control above the object's properties.
##   HeightField   a 96 × 96 top view and the height range, redrawn when
##                 the field emits `changed`
##   SdfShape      the tree's counts (SdfSummary.text())
##   SdfMesher     the mesh's size, its last build time and a button that
##                 re-meshes now


func _can_handle(object: Object) -> bool:
	return handles(object)


## Which objects get the controls.
##
## Q: Why does _can_handle() pass the question on to a static function?
## A: Outside the editor, EditorInspectorPlugin cannot be instantiated
##    ("can only be instantiated by editor", measured), so a test has no
##    object on which to call _can_handle(). A static function belongs to
##    the script: game/tests/test_31_editor_tools.gd loads this file and
##    calls handles() on it.
static func handles(object: Object) -> bool:
	return object is HeightField or object is SdfShape or object is SdfMesher


func _parse_begin(object: Object) -> void:
	if object is HeightField:
		var preview := FieldPreview.new()
		preview.field = object
		add_custom_control(preview)
	elif object is SdfShape:
		var label := Label.new()
		label.text = SdfSummary.text(object)
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		add_custom_control(label)
	elif object is SdfMesher:
		add_custom_control(MesherPanel.new(object))


## The HeightField's picture and numbers.
class FieldPreview:
	extends VBoxContainer

	var field: HeightField
	var _image := TextureRect.new()
	var _label := Label.new()
	var _queued := false

	func _init() -> void:
		_image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_image.custom_minimum_size = Vector2(192, 192)
		_image.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		add_child(_image)
		add_child(_label)

	func _enter_tree() -> void:
		if field != null and not field.changed.is_connected(_queue_refresh):
			field.changed.connect(_queue_refresh)
		_refresh()

	# Q: Why disconnect when the control leaves the tree?
	# A: The Inspector frees its controls whenever the selection changes.
	#    The HeightField lives on (the scene holds it); a connection left
	#    behind would call into a freed control on its next `changed`.
	func _exit_tree() -> void:
		if field != null and field.changed.is_connected(_queue_refresh):
			field.changed.disconnect(_queue_refresh)

	func _queue_refresh() -> void:
		if _queued:
			return
		_queued = true
		_refresh.call_deferred()

	func _refresh() -> void:
		_queued = false
		if field == null:
			return
		var started := Time.get_ticks_usec()
		_image.texture = ImageTexture.create_from_image(HeightFieldPreview.render(field))
		var s := HeightFieldPreview.stats(field)
		_label.text = "height %.2f … %.2f m (mean %.2f), steepest %.1f°\ntop view, +x right, +z down; %.0f ms" % [
			s["min"], s["max"], s["mean"], s["max_slope_degrees"], (Time.get_ticks_usec() - started) / 1000.0]


## The mesher's numbers and a button.
class MesherPanel:
	extends VBoxContainer

	var _mesher: SdfMesher
	var _label := Label.new()

	func _init(mesher: SdfMesher) -> void:
		_mesher = mesher
		var button := Button.new()
		button.text = "Re-mesh now"
		button.pressed.connect(_rebuild)
		add_child(_label)
		add_child(button)
		_show(-1.0)

	# Q: Why time the call here instead of reading total_milliseconds?
	# A: total_milliseconds covers SdfMesher's own steps. A CurvatureMesher
	#    (Lesson 09) or ClimbableRock (Lesson 15) adds curvature and holds
	#    after them; the wall time of rebuild() includes everything.
	func _rebuild() -> void:
		var started := Time.get_ticks_usec()
		_mesher.rebuild()
		_show((Time.get_ticks_usec() - started) / 1000.0)

	func _show(elapsed_milliseconds: float) -> void:
		var text := "%d vertices, %d triangles; SdfMesher steps %.0f ms (sampling %.0f ms)" % [
			_mesher.vertex_count(), _mesher.triangle_count(), _mesher.total_milliseconds, _mesher.sample_milliseconds]
		if elapsed_milliseconds >= 0.0:
			text += "\nre-meshed in %.0f ms" % elapsed_milliseconds
		_label.text = text
