class_name RockHandles
extends RefCounted
## Lesson 31: which handles an SdfShape tree offers, where they sit, and
## which parameter value a dragged handle stands for.
##
## How the files relate:
##   SdfShape trees (src/sdf/, data/rocks/*.tres)   read, never written here
##   handle_math.gd        the ray constructions
##   addons/walkingexp_tools/rock_gizmo_plugin.gd   calls handles() to draw
##                         and value_from_ray() while a handle is dragged;
##                         it writes the value through EditorUndoRedoManager
##   game/tests/test_31_handle_math.gd   round trips: parameter → handle
##                         position → ray → parameter
##
## A rock is a tree of Resources (Lesson 07, decision 0008). Its leaves are
## the primitives with parameters a hand can grab: centers, radii, half
## extents. Its inner nodes either combine children (union, smooth union,
## intersection, subtraction, displacement), which leaves the children's
## coordinates alone, or move them (SdfTransform), which changes the frame
## in which a child's parameters are measured. collect() walks the tree
## and records, for each leaf, the transform from the leaf's own frame to
## the root's shape space: the product of the SdfTransforms on the way
## down. That product is all the gizmo needs to put a leaf's handle on the
## screen and to bring the mouse ray back into the leaf's frame.

## What a handle changes. One primitive offers several handles.
enum Kind {
	CENTER,     ## the primitive's center (a capsule: endpoint a)
	END_B,      ## a capsule's endpoint b
	EXTENT,     ## one component of radii (ellipsoid) or half_extents (box)
	RADIUS,     ## radius (sphere, capsule), major_radius (torus)
	MINOR,      ## a torus's minor_radius
}

## The smallest size a handle can set, in the leaf's units. A radius of 0
## would make a primitive vanish and an ellipsoid's estimate divide by 0.
const MIN_SIZE := 0.02


## One leaf found in the tree, with the frame its parameters live in.
class Primitive:
	extends RefCounted
	## The leaf Resource (SdfSphere, SdfEllipsoid, SdfBox, SdfCapsule, SdfTorus).
	var shape: SdfShape
	## Leaf frame → root shape space (the SdfTransforms above the leaf).
	var frame: Transform3D
	## How many tree levels lie above the leaf.
	var depth: int
	## Where the leaf was found: "shapes[1]/shape/base", for messages.
	var path: String


## One draggable handle: which primitive, which parameter, which axis.
class Handle:
	extends RefCounted
	var primitive: Primitive
	var kind: Kind
	## 0, 1, 2 for x, y, z (EXTENT only; 0 otherwise).
	var axis: int


## Every leaf of the tree with its frame, depth first, children in order.
## A Resource reached twice (tor_boulder.tres in boulder_pile.tres) appears
## twice, with two frames and one shared object.
static func collect(root: SdfShape) -> Array[Primitive]:
	var found: Array[Primitive] = []
	_walk(root, Transform3D.IDENTITY, 0, "", found)
	return found


static func _walk(shape: SdfShape, frame: Transform3D, depth: int, path: String, found: Array[Primitive]) -> void:
	if shape == null:
		return
	# Q: Is this node a leaf with handles?
	if is_primitive(shape):
		var primitive := Primitive.new()
		primitive.shape = shape
		primitive.frame = frame
		primitive.depth = depth
		primitive.path = path if path != "" else "(root)"
		found.append(primitive)
		return
	# Q: Does this node move its child?
	# A: Only SdfTransform. Its child answers for p at the point
	#    inverse * p, so the child's frame is frame * forward. The forward
	#    transform is rebuilt here from the exported values, the same
	#    expression as SdfTransform._update_transform().
	if shape is SdfTransform:
		var t := shape as SdfTransform
		_walk(t.shape, frame * transform_of(t), depth + 1, _join(path, "shape"), found)
		return
	# Every other operator keeps its children's coordinates. SdfRepeat draws
	# the handles of its first copy only (the copy at the origin).
	for property in ["shape", "base", "cutter"]:
		if property in shape:
			_walk(shape.get(property), frame, depth + 1, _join(path, property), found)
	if "shapes" in shape:
		var children: Array = shape.get("shapes")
		for i in children.size():
			_walk(children[i], frame, depth + 1, _join(path, "shapes[%d]" % i), found)


static func _join(path: String, step: String) -> String:
	return step if path == "" else path + "/" + step


## The forward transform of an SdfTransform: child space → parent space.
static func transform_of(t: SdfTransform) -> Transform3D:
	var basis := Basis.from_euler(t.rotation_degrees * (PI / 180.0)).scaled(Vector3.ONE * t.scale)
	return Transform3D(basis, t.translation)


static func is_primitive(shape: SdfShape) -> bool:
	return shape is SdfSphere or shape is SdfEllipsoid or shape is SdfBox or shape is SdfCapsule or shape is SdfTorus


## The handles of every primitive in the tree, in a fixed order. A gizmo
## numbers them 0, 1, 2, ... in this order; the same tree always gives the
## same numbers, which is how a handle id found at mouse-down still names
## the same parameter while it is dragged.
static func handles(root: SdfShape) -> Array[Handle]:
	var list: Array[Handle] = []
	for primitive in collect(root):
		for spec in specs_of(primitive.shape):
			var handle := Handle.new()
			handle.primitive = primitive
			handle.kind = spec.x as Kind
			handle.axis = spec.y
			list.append(handle)
	return list


## (kind, axis) pairs a primitive offers.
static func specs_of(shape: SdfShape) -> Array[Vector2i]:
	if shape is SdfEllipsoid or shape is SdfBox:
		return [Vector2i(Kind.CENTER, 0), Vector2i(Kind.EXTENT, 0), Vector2i(Kind.EXTENT, 1), Vector2i(Kind.EXTENT, 2)]
	if shape is SdfSphere:
		return [Vector2i(Kind.CENTER, 0), Vector2i(Kind.RADIUS, 0)]
	if shape is SdfCapsule:
		return [Vector2i(Kind.CENTER, 0), Vector2i(Kind.END_B, 0), Vector2i(Kind.RADIUS, 0)]
	if shape is SdfTorus:
		return [Vector2i(Kind.CENTER, 0), Vector2i(Kind.RADIUS, 0), Vector2i(Kind.MINOR, 0)]
	return []


## The exported property a handle writes.
static func property_of(shape: SdfShape, kind: Kind) -> StringName:
	match kind:
		Kind.CENTER:
			return &"a" if shape is SdfCapsule else &"center"
		Kind.END_B:
			return &"b"
		Kind.EXTENT:
			return &"radii" if shape is SdfEllipsoid else &"half_extents"
		Kind.RADIUS:
			return &"major_radius" if shape is SdfTorus else &"radius"
		Kind.MINOR:
			return &"minor_radius"
	return &""


## The direction in the leaf's frame along which a size handle moves.
##
## Q: Why does an ellipsoid's axis turn and a box's not?
## A: SdfEllipsoid has its own rotation_degrees (applied about its center);
##    its radii lie along the turned axes. SdfBox is axis-aligned; a turned
##    box sits inside an SdfTransform, whose rotation is part of the frame.
static func axis_direction(shape: SdfShape, axis: int) -> Vector3:
	var basis := Basis.IDENTITY
	if shape is SdfEllipsoid:
		basis = Basis.from_euler((shape as SdfEllipsoid).rotation_degrees * (PI / 180.0))
	return basis[axis]


## The point a size handle starts from (the center, or a capsule's
## midpoint) and the direction it moves along, both in the leaf's frame.
static func size_line(shape: SdfShape, kind: Kind, axis: int) -> Array:
	if shape is SdfCapsule:
		var capsule := shape as SdfCapsule
		var middle := (capsule.a + capsule.b) * 0.5
		return [middle, perpendicular(capsule.b - capsule.a)]
	if shape is SdfTorus and kind == Kind.MINOR:
		var torus := shape as SdfTorus
		return [torus.center + Vector3(torus.major_radius, 0, 0), Vector3(1, 0, 0)]
	return [shape.get(&"center"), axis_direction(shape, axis)]


## A unit vector perpendicular to v (any one; the capsule's radius handle
## needs a direction away from its segment).
static func perpendicular(v: Vector3) -> Vector3:
	var helper := Vector3.UP if absf(v.normalized().y) < 0.9 else Vector3.RIGHT
	var p := v.cross(helper)
	return p.normalized() if p.length_squared() > 0.0 else Vector3.RIGHT


## Where a handle is drawn, in the leaf's frame.
static func handle_point(shape: SdfShape, kind: Kind, axis: int) -> Vector3:
	match kind:
		Kind.CENTER:
			return shape.get(property_of(shape, kind))
		Kind.END_B:
			return (shape as SdfCapsule).b
	var line := size_line(shape, kind, axis)
	return line[0] + line[1] * size_of(shape, kind, axis)


## The current size a size handle shows (one float).
static func size_of(shape: SdfShape, kind: Kind, axis: int) -> float:
	var value: Variant = shape.get(property_of(shape, kind))
	if kind == Kind.EXTENT:
		return (value as Vector3)[axis]
	return value


## The value of the handle's property that the ray (in the leaf's frame)
## asks for, or null when the ray gives no answer (parallel to the axis,
## missing the plane). `plane_normal` is the view direction in the leaf's
## frame; position handles move in the plane through their current point
## perpendicular to it, which keeps them under the cursor.
static func value_from_ray(shape: SdfShape, kind: Kind, axis: int, ray_origin: Vector3, ray_direction: Vector3, plane_normal: Vector3) -> Variant:
	if kind == Kind.CENTER or kind == Kind.END_B:
		var current := handle_point(shape, kind, axis)
		var hit := HandleMath.ray_plane(ray_origin, ray_direction, current, plane_normal)
		return HandleMath.snap(hit) if HandleMath.is_point(hit) else null
	var line := size_line(shape, kind, axis)
	var s := HandleMath.closest_on_line(ray_origin, ray_direction, line[0], line[1])
	if is_nan(s):
		return null
	return with_size(shape, kind, axis, s)


## The property value with one size replaced. Sizes are magnitudes: a
## handle dragged through the center to the other side gives the same
## radius as its mirror image.
static func with_size(shape: SdfShape, kind: Kind, axis: int, s: float) -> Variant:
	var size: float = HandleMath.snap(maxf(absf(s), MIN_SIZE))
	if kind == Kind.EXTENT:
		var value: Vector3 = shape.get(property_of(shape, kind))
		value[axis] = size
		return value
	return size


## A short name for the handle, shown by the editor while it is dragged.
static func handle_name(handle: Handle) -> String:
	var axis_name: String = ["x", "y", "z"][handle.axis]
	var property := String(property_of(handle.primitive.shape, handle.kind))
	if handle.kind == Kind.EXTENT:
		property += "." + axis_name
	return "%s %s" % [handle.primitive.shape.get_script().get_global_name(), property]


## Line segments of the primitive's outline in its own frame, with
## `shape`'s current values: ellipses in the three principal planes for
## spheres and ellipsoids, the twelve edges for boxes, two rings and four
## lines for capsules, three rings for tori.
static func outline(shape: SdfShape) -> PackedVector3Array:
	var lines := PackedVector3Array()
	if shape is SdfSphere:
		var sphere := shape as SdfSphere
		var r := sphere.radius
		lines.append_array(HandleMath.ellipse_segments(sphere.center, Vector3.RIGHT, Vector3.UP, r, r))
		lines.append_array(HandleMath.ellipse_segments(sphere.center, Vector3.RIGHT, Vector3.BACK, r, r))
		lines.append_array(HandleMath.ellipse_segments(sphere.center, Vector3.UP, Vector3.BACK, r, r))
	elif shape is SdfEllipsoid:
		var ellipsoid := shape as SdfEllipsoid
		var b := Basis.from_euler(ellipsoid.rotation_degrees * (PI / 180.0))
		var r := ellipsoid.radii
		lines.append_array(HandleMath.ellipse_segments(ellipsoid.center, b.x, b.y, r.x, r.y))
		lines.append_array(HandleMath.ellipse_segments(ellipsoid.center, b.x, b.z, r.x, r.z))
		lines.append_array(HandleMath.ellipse_segments(ellipsoid.center, b.y, b.z, r.y, r.z))
	elif shape is SdfBox:
		var box := shape as SdfBox
		var aabb := AABB(box.center - box.half_extents, box.half_extents * 2.0)
		for i in 12:
			var edge := _box_edge(aabb, i)
			lines.append(edge[0])
			lines.append(edge[1])
	elif shape is SdfCapsule:
		var capsule := shape as SdfCapsule
		var along := capsule.b - capsule.a
		var u := perpendicular(along)
		var v := along.normalized().cross(u) if along.length_squared() > 0.0 else Vector3.BACK
		for end in [capsule.a, capsule.b]:
			lines.append_array(HandleMath.ellipse_segments(end, u, v, capsule.radius, capsule.radius))
		for side in [u, -u, v, -v]:
			lines.append(capsule.a + side * capsule.radius)
			lines.append(capsule.b + side * capsule.radius)
	elif shape is SdfTorus:
		var torus := shape as SdfTorus
		for r in [torus.major_radius - torus.minor_radius, torus.major_radius, torus.major_radius + torus.minor_radius]:
			lines.append_array(HandleMath.ellipse_segments(torus.center, Vector3.RIGHT, Vector3.BACK, r, r, 48))
	return lines


## Edge i (0-11) of a box as [from, to]: four along x, four along y, four
## along z.
static func _box_edge(aabb: AABB, i: int) -> Array:
	var lo := aabb.position
	var hi := aabb.end
	var axis := i / 4
	var corner := i % 4
	var a := Vector3(lo)
	# The two bits of `corner` choose lo or hi on the two other axes.
	var other_1 := (axis + 1) % 3
	var other_2 := (axis + 2) % 3
	a[other_1] = hi[other_1] if corner & 1 else lo[other_1]
	a[other_2] = hi[other_2] if corner & 2 else lo[other_2]
	var b := Vector3(a)
	a[axis] = lo[axis]
	b[axis] = hi[axis]
	return [a, b]
