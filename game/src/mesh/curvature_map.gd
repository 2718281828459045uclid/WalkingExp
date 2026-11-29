class_name CurvatureMap
extends Node3D
## Lesson 22: the rock meshes colored by their discrete curvature, and the
## value under the crosshair next to Lesson 09's implicit curvature.
##
## How the files relate:
##   targets            CurvatureMesher nodes (Rocks/Boulders, ClimbFace):
##                      their internal MeshInstance3D shows the rock, their
##                      mean_curvatures / gaussian_curvatures hold Lesson 09's
##                      implicit H and K per mesh vertex
##   inspector          the Lesson 21 HalfedgeInspector: mesh_for() hands out
##                      the cached HalfedgeMesh of a target; pick() finds the
##                      vertex under the crosshair
##   DiscreteCurvature  angle defect, cotan formula, vertex areas, K, H, k1, k2
##   Colormap           diverging map for signed values, sequential map for
##                      the magnitude of the difference
##   this node          one overlay MeshInstance3D per target (internal child,
##                      top level): the target's triangles with ARRAY_COLOR;
##                      while the map is on, the overlay is shown and the
##                      target's own mesh instance is hidden
##   lesson root        src/lessons/discrete_curvature.gd: keys ` and F12,
##                      HUD/CurvatureLabel, HUD/CurvatureBar
##
## Vertex v of the HalfedgeMesh is vertex v of the target's ArrayMesh
## (Lesson 21, section 3.8; no weld), so values are written into the
## overlay's color array without a remap. Split copies on the pile (v at or
## beyond the ArrayMesh's vertex count, 33 of them) have no overlay vertex:
## 16 lie on the cut boundary and have no value; 17 are interior copies at
## the crease, whose values enter the color ranges but are not drawn.

enum Quantity {OFF, GAUSSIAN, MEAN, MAX_PRINCIPAL, MIN_PRINCIPAL}
const QUANTITY_NAMES: Array[String] = ["off", "K (Gaussian)", "H (mean)", "k1 (larger principal)", "k2 (smaller principal)"]
const QUANTITY_SYMBOLS: Array[String] = ["", "K", "H", "k1", "k2"]
const QUANTITY_UNITS: Array[String] = ["", "1/m²", "1/m", "1/m", "1/m"]

enum Source {DISCRETE, IMPLICIT, DIFFERENCE}
const SOURCE_NAMES: Array[String] = ["discrete (mesh)", "implicit (Lesson 09)", "|discrete − implicit|"]

@export var inspector: HalfedgeInspector
## The nodes to color. Each must hold its mesh in an internal
## MeshInstance3D (HalfedgeInspector.mesh_instance_of()); implicit values
## exist only for CurvatureMesher nodes.
@export var targets: Array[Node3D] = []
@export var start_quantity: Quantity = Quantity.OFF
## Which vertex area K and H divide by. Changing it at run time recomputes.
@export var area_rule: DiscreteCurvature.AreaRule = DiscreteCurvature.AreaRule.MIXED:
	set(value):
		area_rule = value
		_stale = true
## The quantile of |value| that sets the end of the color range.
@export_range(0.5, 1.0, 0.01) var range_quantile: float = 0.95:
	set(value):
		range_quantile = value
		_stale = true
## One color range for all targets (true) or one per target (false).
@export var shared_range := false:
	set(value):
		shared_range = value
		_stale = true
## Lit overlay (true) or plain colors (false).
@export var shaded := false
## Color of vertices without a value: boundary vertices (the pile's cuts),
## vertices without area.
@export var no_value_color := Color(0.12, 0.12, 0.12)

var quantity: Quantity = Quantity.OFF
var source: Source = Source.DISCRETE
var compute_milliseconds := 0.0

## One entry per target.
class Entry:
	extends RefCounted
	var target: Node3D
	var instance: MeshInstance3D
	var source_mesh: Mesh
	var halfedges: HalfedgeMesh
	var curvature: DiscreteCurvature
	var overlay: MeshInstance3D
	## The ArrayMesh's vertex count: vertices below it can be colored.
	var mesh_vertices := 0
	## Half-width of the color range per quantity (index = Quantity), from
	## the discrete values, and the upper end of the difference range.
	var limits := PackedFloat64Array([0.0, 0.0, 0.0, 0.0, 0.0])
	var difference_limits := PackedFloat64Array([0.0, 0.0, 0.0, 0.0, 0.0])

var _entries: Array[Entry] = []
var _stale := true
var _overlays_shown := false
var _drawn_key := ""
var _material: StandardMaterial3D


func _ready() -> void:
	quantity = start_quantity
	_material = StandardMaterial3D.new()
	_material.vertex_color_use_as_albedo = true
	# Q: Why tell the material that the vertex colors are sRGB?
	# A: Colormap returns sRGB colors, the values a display shows. The
	#    renderer computes in linear light, so it must decode them first;
	#    otherwise the map's neutral gray and its dark ends come out
	#    lighter than designed.
	_material.vertex_color_is_srgb = true
	_material.roughness = 0.9


func cycle_quantity() -> void:
	quantity = ((quantity + 1) % Quantity.size()) as Quantity


func cycle_source() -> void:
	source = ((source + 1) % Source.size()) as Source


func _process(_delta: float) -> void:
	if quantity == Quantity.OFF:
		if _overlays_shown:
			_show_overlays(false)
		return
	_refresh()
	var key := "%d %d %s" % [quantity, source, shaded]
	if key != _drawn_key:
		_drawn_key = key
		for entry in _entries:
			_color(entry)
	_show_overlays(true)


## Q: Why pick here when the inspector picks by itself?
## A: The inspector casts its ray only while its own view (key -) is on.
##    With the view off and the curvature map on, this node asks it to
##    pick, so the HUD can report the vertex under the crosshair.
func _physics_process(_delta: float) -> void:
	if quantity == Quantity.OFF or inspector == null:
		return
	if inspector.view == HalfedgeInspector.View.OFF and not inspector.pinned:
		inspector.pick()


## Recomputes the entries whose target shows a new mesh (a rebuild), or all
## of them after a change of area_rule, range_quantile or shared_range.
func _refresh() -> void:
	var changed := _stale
	if _entries.size() != targets.size():
		_entries.clear()
		for t in targets:
			var entry := Entry.new()
			entry.target = t
			_entries.append(entry)
		changed = true
	for entry in _entries:
		var instance := HalfedgeInspector.mesh_instance_of(entry.target) if entry.target != null else null
		if instance == null:
			continue
		if _stale or entry.instance != instance or entry.source_mesh != instance.mesh:
			_compute(entry, instance)
			changed = true
	_stale = false
	if changed:
		_find_limits()
		_drawn_key = ""


func _compute(entry: Entry, instance: MeshInstance3D) -> void:
	var started := Time.get_ticks_usec()
	if entry.instance != null and entry.instance != instance:
		entry.instance.visible = true
	entry.instance = instance
	entry.source_mesh = instance.mesh
	entry.mesh_vertices = instance.mesh.surface_get_array_len(0)
	entry.halfedges = inspector.mesh_for(entry.target) if inspector != null else HalfedgeMesh.from_mesh(instance.mesh, 0, 0.0)
	entry.curvature = DiscreteCurvature.compute(entry.halfedges, area_rule)
	if entry.overlay == null:
		entry.overlay = MeshInstance3D.new()
		entry.overlay.name = "Curvature%s" % entry.target.name
		entry.overlay.top_level = true
		entry.overlay.visible = false
		add_child(entry.overlay, false, Node.INTERNAL_MODE_FRONT)
	compute_milliseconds = (Time.get_ticks_usec() - started) / 1000.0


## Q: Why a range per target by default?
## A: The 95 % quantiles differ most for H: ±7.30 /m on the climbing face
##    (knobs, rounded edges) against ±3.97 /m on the boulders. In one shared
##    range (±6.36 /m) the boulders' H map fades toward the neutral middle.
##    For K the ranges are close (±34.3 against ±26.8 /m², shared ±32.1),
##    since the boulders' irregular vertices already set a wide range. A
##    range per rock shows each rock's own pattern; shared_range = true
##    makes one color mean one curvature on every rock (README T4).
func _find_limits() -> void:
	for q in range(1, Quantity.size()):
		var all_values := PackedFloat64Array()
		var all_differences := PackedFloat64Array()
		for entry in _entries:
			if entry.curvature == null:
				continue
			var values := PackedFloat64Array()
			var differences := PackedFloat64Array()
			for v in entry.halfedges.vertex_count():
				var d := discrete_value(entry, q, v)
				values.append(d)
				differences.append(absf(d - implicit_value(entry, q, v)))
			entry.limits[q] = Colormap.robust_limit(values, range_quantile)
			entry.difference_limits[q] = Colormap.percentile(differences, range_quantile)
			all_values.append_array(values)
			all_differences.append_array(differences)
		if not shared_range:
			continue
		var limit := Colormap.robust_limit(all_values, range_quantile)
		var top := Colormap.percentile(all_differences, range_quantile)
		for entry in _entries:
			entry.limits[q] = limit
			entry.difference_limits[q] = top


## Builds the overlay mesh of one entry with the colors of the current
## quantity and source.
func _color(entry: Entry) -> void:
	if entry.curvature == null:
		return
	var original := entry.source_mesh.surface_get_arrays(0)
	var colors := PackedColorArray()
	colors.resize(entry.mesh_vertices)
	for v in entry.mesh_vertices:
		colors[v] = color_of(entry, value(entry, quantity, source, v))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = original[Mesh.ARRAY_VERTEX]
	arrays[Mesh.ARRAY_NORMAL] = original[Mesh.ARRAY_NORMAL]
	arrays[Mesh.ARRAY_INDEX] = original[Mesh.ARRAY_INDEX]
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL if shaded else BaseMaterial3D.SHADING_MODE_UNSHADED
	entry.overlay.mesh = mesh
	entry.overlay.material_override = _material


## The color of a value of the current quantity and source.
##
## Q: Why divide by the limit before looking up the color?
## A: The colormaps take t in [-1, 1] (diverging) or [0, 1] (sequential).
##    Dividing by the limit puts the quantile at the end of the map; larger
##    values are clamped to the end colors.
func color_of(entry: Entry, x: float) -> Color:
	if not is_finite(x):
		return no_value_color
	if source == Source.DIFFERENCE:
		var top := entry.difference_limits[quantity]
		return Colormap.sequential(x / top if top > 0.0 else 0.0)
	var limit := entry.limits[quantity]
	return Colormap.diverging(x / limit if limit > 0.0 else 0.0)


## Q: Why ask whether the target is visible in the tree?
## A: The overlay is a top-level child of this node, not of the rock. When
##    Lesson 08's R key hides the Boulders node (slices only), the overlay
##    must follow it.
func _show_overlays(on: bool) -> void:
	_overlays_shown = on
	for entry in _entries:
		if entry.overlay == null or entry.instance == null:
			continue
		entry.overlay.visible = on and entry.target.is_visible_in_tree()
		entry.instance.visible = not on
		if on:
			entry.overlay.global_transform = entry.instance.global_transform


# --- Values ---

func value(entry: Entry, q: int, from: Source, v: int) -> float:
	var d := discrete_value(entry, q, v)
	if from == Source.DISCRETE:
		return d
	var i := implicit_value(entry, q, v)
	return i if from == Source.IMPLICIT else absf(d - i)


func discrete_value(entry: Entry, q: int, v: int) -> float:
	var c := entry.curvature
	match q:
		Quantity.GAUSSIAN:
			return c.gaussian[v]
		Quantity.MEAN:
			return c.mean[v]
		Quantity.MAX_PRINCIPAL:
			return c.k1[v]
		Quantity.MIN_PRINCIPAL:
			return c.k2[v]
	return NAN


## Lesson 09's value at the same vertex, or NAN for a target that is not a
## CurvatureMesher.
func implicit_value(entry: Entry, q: int, v: int) -> float:
	var mesher := entry.target as CurvatureMesher
	if mesher == null:
		return NAN
	var i := entry.halfedges.input_vertex[v]
	if i >= mesher.mean_curvatures.size():
		return NAN
	var h := float(mesher.mean_curvatures[i])
	var k := float(mesher.gaussian_curvatures[i])
	match q:
		Quantity.GAUSSIAN:
			return k
		Quantity.MEAN:
			return h
		Quantity.MAX_PRINCIPAL:
			return DiscreteCurvature.principal_curvatures(h, k)[0]
		Quantity.MIN_PRINCIPAL:
			return DiscreteCurvature.principal_curvatures(h, k)[1]
	return NAN


## The entry of a target, or null before the first computation.
func entry_for(node: Node3D) -> Entry:
	for entry in _entries:
		if entry.target == node and entry.curvature != null:
			return entry
	return null


func curvature_for(node: Node3D) -> DiscreteCurvature:
	var entry := entry_for(node)
	return null if entry == null else entry.curvature


## The overlay MeshInstance3D of a target, or null.
func overlay_for(node: Node3D) -> MeshInstance3D:
	var entry := entry_for(node)
	return null if entry == null else entry.overlay


## A 256 x 1 image of the current colormap, left end to right end.
func legend_image() -> Image:
	var image := Image.create(256, 1, false, Image.FORMAT_RGB8)
	for i in 256:
		var t := i / 255.0
		image.set_pixel(i, 0, Colormap.sequential(t) if source == Source.DIFFERENCE else Colormap.diverging(2.0 * t - 1.0))
	return image


# --- HUD ---

func describe() -> String:
	var lines := PackedStringArray()
	lines.append("curvature: %s  [`]   source: %s  [F12]" % [QUANTITY_NAMES[quantity], SOURCE_NAMES[source]])
	if quantity == Quantity.OFF:
		return "\n".join(lines)
	var unit := QUANTITY_UNITS[quantity]
	var ranges := PackedStringArray()
	for e in _entries:
		if e.curvature == null:
			continue
		if source == Source.DIFFERENCE:
			ranges.append("0 to %s %s" % [_number(e.difference_limits[quantity]), e.target.name])
		else:
			ranges.append("±%s %s" % [_number(e.limits[quantity]), e.target.name])
	lines.append("color %s %s" % [", ".join(ranges), unit])
	lines.append("  (%d %% quantile of |%s|%s); dark gray: no value" % [roundi(range_quantile * 100.0), "difference" if source == Source.DIFFERENCE else QUANTITY_SYMBOLS[quantity], ", shared" if shared_range else ""])
	var entry := entry_for(inspector.target) if inspector != null and inspector.target != null else null
	if entry == null or inspector.vertex < 0:
		lines.append("crosshair on no colored rock")
	else:
		var v := inspector.vertex
		var c := entry.curvature
		var m := entry.halfedges
		lines.append("%s vertex %d: valence %d, %s, defect %.4f rad" % [entry.target.name, v, m.valence(v), "boundary" if m.is_boundary_vertex(v) else "interior", c.angle_defects[v]])
		lines.append("  area %.2f cm² (%s)" % [c.vertex_areas[v] * 1.0e4, DiscreteCurvature.AREA_NAMES[c.area_rule]])
		lines.append("        discrete    implicit")
		for q in range(1, Quantity.size()):
			var mark := "  <" if q == quantity else ""
			lines.append("  %-3s %9s   %9s  %s%s" % [QUANTITY_SYMBOLS[q], _number(discrete_value(entry, q, v)), _number(implicit_value(entry, q, v)), QUANTITY_UNITS[q], mark])
	for e in _entries:
		if e.curvature == null:
			continue
		var c := e.curvature
		lines.append("%s: Σ defect %.6f = 2πχ (χ %d) %s %s" % [e.target.name, c.total_angle_defect, e.halfedges.euler_characteristic(), "+" if c.gauss_bonnet_error() >= 0.0 else "−", _scientific(absf(c.gauss_bonnet_error()))])
		lines.append("  obtuse faces %d %%, negative cotan weights %d %%" % [roundi(100.0 * c.obtuse_faces / maxi(e.halfedges.face_count(), 1)), roundi(100.0 * c.negative_weights / maxi(e.halfedges.edge_count(), 1))])
	return "\n".join(lines)


## A number with three significant digits, or "-" for no value.
static func _number(x: float) -> String:
	if not is_finite(x):
		return "-"
	if x == 0.0:
		return "0"
	var digits := clampi(2 - floori(log(absf(x)) / log(10.0)), 0, 6)
	return String.num(x, digits)


## x as "m.me±k" (GDScript's % operator has no %e).
static func _scientific(x: float) -> String:
	if x == 0.0 or not is_finite(x):
		return str(x)
	var exponent := floori(log(absf(x)) / log(10.0))
	return "%.1fe%d" % [x / pow(10.0, exponent), exponent]
