class_name HalfedgeInspector
extends Node3D
## Debug view of Lesson 21: the vertex under the crosshair, its star,
## closure and link drawn on the rock, and the topology of the mesh it
## belongs to.
##
## How the files relate:
##   targets            nodes that hold their mesh in an internal
##                      MeshInstance3D and their collider in an internal
##                      StaticBody3D: Terrain (Lesson 01), SdfMesher and its
##                      subclasses (Lessons 08, 09, 15)
##   HalfedgeMesh       built once per target mesh, on the first pick, and
##                      kept until the target's mesh changes (a rebuild
##                      makes a new ArrayMesh)
##   this node          casts a ray from the camera through the aim
##                      point (the crosshair) each physics tick, finds the nearest vertex
##                      of the triangle mesh hit, draws with an
##                      ImmediateMesh in an internal child
##   lesson root        src/lessons/halfedge_mesh.gd: keys - and =, writes
##                      describe() into HUD/MeshLabel
##
## Colors: star faces orange, link cyan, the vertex white; in the
## topology view also boundary loops yellow, cut edges and split vertices
## red.

enum View {OFF, STAR, TOPOLOGY}
const VIEW_NAMES: Array[String] = ["off", "star, closure, link", "star + boundary loops and cuts"]

## Excluded from the ray, so that the third-person camera looks past it.
@export var player: CollisionObject3D
## The nodes whose meshes can be picked.
@export var targets: Array[Node3D] = []
@export var start_view: View = View.OFF
## The point of the screen the pick ray passes through, as a fraction of
## the viewport (0.5, 0.5 = center).
##
## Q: Why not always the center?
## A: The third-person camera of Lesson 00 looks at the player's head:
##    its spring arm turns about a pivot inside the head, so the center
##    ray always passes through the head. The rock behind would be picked
##    (the player is excluded from the ray) but hidden by the body. A
##    point above the center shows the picked vertex.
@export var aim := Vector2(0.5, 0.5)
## Length of the pick ray, meters.
@export var reach: float = 40.0
## MeshWeld tolerance in meters; 0 skips the weld.
@export var weld_tolerance: float = 1e-5
## Fraction of each star triangle, from its outer edge inward, painted in
## the link color.
@export_range(0.05, 0.5, 0.01) var link_band: float = 0.22
## Distance in meters the drawing floats above the surface, along the
## face normal, so that it does not fight with the rock for depth.
@export var lift: float = 0.004
@export var star_color := Color(1.0, 0.55, 0.1, 0.55)
@export var link_color := Color(0.15, 0.9, 1.0, 1.0)
@export var vertex_color := Color(1.0, 1.0, 1.0, 1.0)
@export var boundary_color := Color(1.0, 0.9, 0.1, 1.0)
@export var cut_color := Color(1.0, 0.15, 0.15, 1.0)

var view: View = View.OFF
## While pinned, the selection stays where it is and the ray is not cast.
var pinned := false
## The selected target, its mesh instance and halfedge mesh; null or -1
## when the crosshair is on nothing inspectable.
var target: Node3D
var mesh_instance: MeshInstance3D
var mesh: HalfedgeMesh
var vertex := -1
## Time of the last halfedge build (of whichever mesh was built last), and
## of the last pick (ray + search).
var build_milliseconds := 0.0
var pick_microseconds := 0.0

## One cache entry per MeshInstance3D.
class Entry:
	extends RefCounted
	var source: Mesh
	var halfedges: HalfedgeMesh
	## Vertex buckets for the nearest-vertex search: cell -> vertices.
	var buckets := {}
	var cell := 1.0

var _cache := {}
var _draw_mesh: ImmediateMesh
var _draw_instance: MeshInstance3D
var _xray: StandardMaterial3D
var _ray := PhysicsRayQueryParameters3D.new()
var _drawn_key := ""


func _ready() -> void:
	view = start_view
	_draw_mesh = ImmediateMesh.new()
	_draw_instance = MeshInstance3D.new()
	_draw_instance.name = "HalfedgeDraw"
	_draw_instance.mesh = _draw_mesh
	_draw_instance.top_level = true
	_draw_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_draw_instance.material_override = material
	add_child(_draw_instance, false, Node.INTERNAL_MODE_FRONT)
	# Q: Why a second material without the depth test?
	# A: Cut edges lie where the rock itself hides them (on the pile,
	#    inside the split boulder's cleft, between its walls). Drawn
	#    without the depth test, they show through the rock like an x-ray.
	_xray = material.duplicate() as StandardMaterial3D
	_xray.no_depth_test = true
	_xray.render_priority = 1
	if player != null:
		_ray.exclude = [player.get_rid()]


func cycle_view() -> void:
	view = ((view + 1) % View.size()) as View
	_redraw()


func toggle_pin() -> void:
	pinned = not pinned


func _physics_process(_delta: float) -> void:
	if view == View.OFF or pinned:
		return
	var started := Time.get_ticks_usec()
	pick()
	pick_microseconds = Time.get_ticks_usec() - started
	_redraw()


## Casts the ray through the aim point and updates target, mesh and
## vertex. Returns whether a vertex was found.
func pick() -> bool:
	target = null
	mesh_instance = null
	mesh = null
	vertex = -1
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return false
	var screen_point := get_viewport().get_visible_rect().size * aim
	_ray.from = camera.project_ray_origin(screen_point)
	_ray.to = _ray.from + camera.project_ray_normal(screen_point) * reach
	var hit := get_world_3d().direct_space_state.intersect_ray(_ray)
	if hit.is_empty():
		return false
	var found := _target_of(hit.collider as Node)
	if found == null:
		return false
	var instance := mesh_instance_of(found)
	if instance == null:
		return false
	var entry := _entry_for(instance)
	if entry == null:
		return false
	target = found
	mesh_instance = instance
	mesh = entry.halfedges
	var local: Vector3 = instance.global_transform.affine_inverse() * (hit.position as Vector3)
	vertex = _nearest_vertex(entry, local)
	return vertex >= 0


## The halfedge mesh of a target node, built on first use and cached.
## Null if the node holds no mesh.
func mesh_for(node: Node3D) -> HalfedgeMesh:
	var instance := mesh_instance_of(node)
	if instance == null:
		return null
	var entry := _entry_for(instance)
	return null if entry == null else entry.halfedges


## The first internal MeshInstance3D child with an ArrayMesh.
static func mesh_instance_of(node: Node) -> MeshInstance3D:
	for child in node.get_children(true):
		if child is MeshInstance3D and (child as MeshInstance3D).mesh is ArrayMesh:
			return child as MeshInstance3D
	return null


## Q: Which target does a collider belong to?
## A: The collider is an internal StaticBody3D somewhere below the
##    target. Walk up the parents until a target appears.
func _target_of(node: Node) -> Node3D:
	while node != null:
		if node is Node3D and targets.has(node):
			return node as Node3D
		node = node.get_parent()
	return null


## Q: When is the cached halfedge mesh stale?
## A: When the MeshInstance3D shows a different Mesh object than the one
##    it was built from. SdfMesher and Terrain make a new ArrayMesh at
##    every rebuild, so comparing the objects is enough.
func _entry_for(instance: MeshInstance3D) -> Entry:
	var entry: Entry = _cache.get(instance)
	if entry != null and entry.source == instance.mesh:
		return entry
	if instance.mesh == null or instance.mesh.get_surface_count() == 0:
		return null
	entry = Entry.new()
	entry.source = instance.mesh
	entry.halfedges = HalfedgeMesh.from_mesh(instance.mesh, 0, weld_tolerance)
	build_milliseconds = entry.halfedges.build_milliseconds
	_fill_buckets(entry)
	_cache[instance] = entry
	return entry


## Q: Why buckets, and why a cell of twice the mean edge length?
## A: The hit point lies on a triangle, so the nearest vertex is less than
##    one edge away from it. With cells at least that large, the nearest
##    vertex sits in the hit's cell or one of its 26 neighbors. Checking
##    those few dozen vertices replaces a search through all of them.
func _fill_buckets(entry: Entry) -> void:
	var m := entry.halfedges
	var total := 0.0
	for e in m.edge_count():
		var ends := m.edge_vertices(e)
		total += m.positions[ends.x].distance_to(m.positions[ends.y])
	entry.cell = maxf(2.0 * total / maxi(m.edge_count(), 1), 1e-3)
	for v in m.vertex_count():
		var key := Vector3i((m.positions[v] / entry.cell).floor())
		# Q: Why read, append and store back, instead of appending to
		#    entry.buckets[key] in place?
		# A: The key may be missing. get() then returns a new empty array
		#    that is not in the Dictionary, and the store adds it. For a
		#    key already present the store changes nothing: bucket and the
		#    Dictionary share one array.
		var bucket: PackedInt32Array = entry.buckets.get(key, PackedInt32Array())
		bucket.append(v)
		entry.buckets[key] = bucket


func _nearest_vertex(entry: Entry, p: Vector3) -> int:
	var key := Vector3i((p / entry.cell).floor())
	var best := -1
	var best_distance := INF
	for dz in range(-1, 2):
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				var bucket: PackedInt32Array = entry.buckets.get(key + Vector3i(dx, dy, dz), PackedInt32Array())
				for v in bucket:
					# Q: Why skip vertices without a halfedge?
					# A: An isolated vertex has no star to draw.
					if entry.halfedges.vertex_halfedge[v] < 0:
						continue
					var d := p.distance_squared_to(entry.halfedges.positions[v])
					if d < best_distance:
						best_distance = d
						best = v
	return best


# --- Drawing ---

## Q: Why does the key hold the halfedge mesh and not the mesh instance?
## A: A rebuild (J on the pile) keeps the MeshInstance3D and gives it a
##    new mesh. The picked vertex index can stay the same while the
##    vertex itself has moved, so only a new HalfedgeMesh says "redraw".
func _redraw() -> void:
	var mesh_id := 0 if mesh == null else mesh.get_instance_id()
	var key := "%d %d %d" % [view, mesh_id, vertex]
	if key == _drawn_key:
		return
	_drawn_key = key
	_draw_mesh.clear_surfaces()
	if view == View.OFF or mesh == null or vertex < 0:
		return
	_draw_instance.global_transform = mesh_instance.global_transform
	_draw_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	_draw_star(vertex)
	_draw_mesh.surface_end()
	if view == View.TOPOLOGY and not (mesh.boundary_loops.is_empty() and mesh.non_manifold_vertices.is_empty()):
		_draw_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _xray)
		_draw_topology()
		_draw_mesh.surface_end()


## The star's faces in the star color, a band along each link edge in the
## link color, a diamond at the vertex.
##
## Q: Why paint the link as a band inside each face?
## A: Lines in Godot are one pixel wide at every distance. A band of the
##    face itself, next to the link edge, stays visible from a few meters
##    and sits on the surface. Read the colors as sets: orange = St(v)
##    (open: no outer edges), cyan = Lk(v), orange + cyan = Cl(St(v)).
func _draw_star(v: int) -> void:
	var m := mesh
	for h in m.outgoing_halfedges(v):
		var f := m.face[h]
		if f < 0:
			continue
		var a := m.positions[v]
		var b := m.positions[m.tip(h)]
		var c := m.positions[m.tip(m.next[h])]
		var up := _face_lift(a, b, c)
		_triangle(a + up, b + up, c + up, star_color)
		var b_in := b.lerp(a, link_band) + up * 1.5
		var c_in := c.lerp(a, link_band) + up * 1.5
		_triangle(b + up * 1.5, c + up * 1.5, c_in, link_color)
		_triangle(b + up * 1.5, c_in, b_in, link_color)
	var size := 0.2 * _mean_edge_at(v)
	var normal := _vertex_lift(v).normalized()
	_diamond(m.positions[v] + normal * lift * 2.0, size, vertex_color)


## Boundary loops and cut edges of the whole mesh, as bands inside the
## face next to each boundary edge; split vertices as diamonds. Drawn
## through the rock (no depth test).
func _draw_topology() -> void:
	var m := mesh
	var cut := {}
	for pair in m.non_manifold_edges + m.inconsistent_edges:
		cut[pair] = true
	for loop in m.boundary_loops:
		for b in loop:
			var h := m.twin[b]
			var a := m.positions[m.origin[h]]
			var c := m.positions[m.tip(h)]
			var opposite := m.positions[m.tip(m.next[h])]
			var up := _face_lift(a, c, opposite) * 2.0
			var key := Vector2i(mini(m.input_vertex[m.origin[h]], m.input_vertex[m.tip(h)]), maxi(m.input_vertex[m.origin[h]], m.input_vertex[m.tip(h)]))
			var color := cut_color if cut.has(key) else boundary_color
			_triangle(a + up, c + up, c.lerp(opposite, link_band) + up, color)
			_triangle(a + up, c.lerp(opposite, link_band) + up, a.lerp(opposite, link_band) + up, color)
	for v in m.vertex_count():
		if m.input_vertex[v] != v or m.non_manifold_vertices.has(v):
			_diamond(m.positions[v] + _vertex_lift(v).normalized() * lift * 2.0, 0.25 * _mean_edge_at(v), cut_color)


func _triangle(a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	for p in [a, b, c]:
		_draw_mesh.surface_set_color(color)
		_draw_mesh.surface_add_vertex(p)


## An octahedron of half-size s: six points, eight triangles.
func _diamond(center: Vector3, s: float, color: Color) -> void:
	var axes: Array[Vector3] = [Vector3.RIGHT * s, Vector3.UP * s, Vector3.BACK * s]
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				_triangle(center + axes[0] * sx, center + axes[1] * sy, center + axes[2] * sz, color)


## Q: Which way is "outward" for a triangle a, b, c?
## A: Godot's front faces run clockwise as seen from the front. The right
##    hand rule gives (b - a) x (c - a) pointing to the side from which
##    a, b, c look counterclockwise: the back. The outward normal is the
##    opposite, (c - a) x (b - a).
func _face_lift(a: Vector3, b: Vector3, c: Vector3) -> Vector3:
	return (c - a).cross(b - a).normalized() * lift


func _vertex_lift(v: int) -> Vector3:
	var sum := Vector3.ZERO
	for h in mesh.outgoing_halfedges(v):
		if mesh.face[h] >= 0:
			sum += _face_lift(mesh.positions[v], mesh.positions[mesh.tip(h)], mesh.positions[mesh.tip(mesh.next[h])])
	return sum if sum != Vector3.ZERO else Vector3.UP


func _mean_edge_at(v: int) -> float:
	var total := 0.0
	var neighbors := mesh.vertex_neighbors(v)
	for n in neighbors:
		total += mesh.positions[v].distance_to(mesh.positions[n])
	return total / maxi(neighbors.size(), 1)


# --- HUD ---

## The lines of HUD/MeshLabel.
func describe() -> String:
	var lines := PackedStringArray()
	lines.append("halfedge view: %s   [-]   pin: %s   [=]" % [VIEW_NAMES[view], "on" if pinned else "off"])
	if mesh == null:
		var names := PackedStringArray()
		for t in targets:
			if t != null:
				names.append(t.name)
		lines.append("crosshair on no inspectable mesh (%s)" % ", ".join(names))
		return "\n".join(lines)
	var m := mesh
	# Q: Why m.build_milliseconds and not this node's build_milliseconds?
	# A: This node's value belongs to the last mesh built, which need not
	#    be the mesh under the crosshair. Each HalfedgeMesh keeps its own.
	lines.append("%s: V %d  E %d  F %d  χ %d   %d component(s)   built in %.0f ms, %.2f MB" % [target.name, m.vertex_count(), m.edge_count(), m.face_count(), m.euler_characteristic(), m.component_count(), m.build_milliseconds, m.memory_bytes() / 1.0e6])
	var shown := mini(m.component_count(), 3)
	for c in shown:
		var k := m.components[c]
		var mark := "  <" if vertex >= 0 and m.vertex_component[vertex] == c else ""
		lines.append("  component %d: V %d  E %d  F %d  b %d  χ %d  genus %d%s" % [c, k.vertices, k.edges, k.faces, k.boundary_loops, k.euler_characteristic, k.genus, mark])
	if m.component_count() > shown:
		lines.append("  ... %d more" % (m.component_count() - shown))
	lines.append("input χ %d   cut: %d non-manifold edges, %d inconsistent, %d split vertices; %d degenerate faces dropped" % [m.input_euler_characteristic, m.non_manifold_edges.size(), m.inconsistent_edges.size(), m.non_manifold_vertices.size(), m.degenerate_faces.size()])
	if vertex >= 0:
		var l := m.link(vertex)
		var shape := "loop" if l.edges.size() == l.vertices.size() else "path"
		var s := m.star(vertex)
		lines.append("vertex %d: valence %d, %s, link a %s of %d edges   pick %.2f ms" % [vertex, m.valence(vertex), "boundary" if m.is_boundary_vertex(vertex) else "interior", shape, l.edges.size(), pick_microseconds / 1000.0])
		lines.append("St: %d v %d e %d f   Lk: %d v %d e   Cl(St): %d v %d e %d f" % [s.vertices.size(), s.edges.size(), s.faces.size(), l.vertices.size(), l.edges.size(), 1 + l.vertices.size(), s.edges.size() + l.edges.size(), s.faces.size()])
	return "\n".join(lines)
