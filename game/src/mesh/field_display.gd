class_name FieldDisplay
extends RefCounted
## Meshes that draw vector fields and paths: arrows as instances of one
## small mesh (MultiMesh), paths as ribbons and as line lists (Lesson 24,
## section 3.9).
##
## How the files relate:
##   SurfaceFlow   asks for the meshes after each computation and puts them
##                 in its internal MeshInstance3D and MultiMeshInstance3D
##                 children
##   Colormap      (Lesson 22) colors by speed
##
## Q: Why a MultiMesh for the arrows?
## A: Four thousand arrows as separate MeshInstance3D nodes would be four
##    thousand nodes and draw calls. A MultiMesh holds one mesh and one
##    transform (and color) per instance, and the renderer draws all of them
##    in one call. Each transform places, turns and scales the same arrow.

## A flat arrow along +x in the xz plane, length 1, normal +y. Drawn from
## both sides (the materials disable culling).
static func arrow_mesh() -> ArrayMesh:
	var shaft := 0.06
	var head := 0.2
	var neck := 0.62
	var p := PackedVector3Array([
		Vector3(0.0, 0.0, -shaft), Vector3(neck, 0.0, -shaft), Vector3(neck, 0.0, shaft),
		Vector3(0.0, 0.0, -shaft), Vector3(neck, 0.0, shaft), Vector3(0.0, 0.0, shaft),
		Vector3(neck, 0.0, -head), Vector3(1.0, 0.0, 0.0), Vector3(neck, 0.0, head),
	])
	var normals := PackedVector3Array()
	normals.resize(p.size())
	normals.fill(Vector3.UP)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = p
	arrays[Mesh.ARRAY_NORMAL] = normals
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## One arrow per entry: at points[k], along directions[k], lying in the
## plane of normals[k], lengths[k] long.
##
## Q: How does one transform turn the +x arrow into the wanted one?
## A: Its basis columns are where the arrow's x, y and z axes go: x along
##    the direction, y along the normal, z = x × y across. Scaling all three
##    by the length scales the arrow without changing its shape.
static func arrows(points: PackedVector3Array, directions: PackedVector3Array, normals: PackedVector3Array,
		lengths: PackedFloat64Array, colors: PackedColorArray) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = arrow_mesh()
	mm.instance_count = points.size()
	for k in points.size():
		var n := normals[k].normalized()
		var d := directions[k] - n * n.dot(directions[k])
		if d.length() < 1e-9:
			mm.set_instance_transform(k, Transform3D(Basis().scaled(Vector3.ZERO), points[k]))
			mm.set_instance_color(k, colors[k])
			continue
		d = d.normalized()
		var side := d.cross(n)
		var basis := Basis(d, n, side) * lengths[k]
		mm.set_instance_transform(k, Transform3D(basis, points[k]))
		mm.set_instance_color(k, colors[k])
	return mm


## Flat ribbons along polylines, width wide, raised lift along the normals.
## lines and normals: Arrays of PackedVector3Array.
static func ribbons(lines: Array, normals: Array, width: float, lift: float) -> ArrayMesh:
	var p := PackedVector3Array()
	var nn := PackedVector3Array()
	for k in lines.size():
		var line: PackedVector3Array = lines[k]
		var up: PackedVector3Array = normals[k]
		if line.size() < 2:
			continue
		for i in line.size() - 1:
			var a := line[i]
			var b := line[i + 1]
			if a.distance_to(b) < 1e-6:
				continue
			var t := (b - a).normalized()
			var na := up[i].normalized()
			var nb := up[i + 1].normalized()
			var sa := t.cross(na).normalized() * width * 0.5
			var sb := t.cross(nb).normalized() * width * 0.5
			var a0 := a + na * lift - sa
			var a1 := a + na * lift + sa
			var b0 := b + nb * lift - sb
			var b1 := b + nb * lift + sb
			p.append_array([a0, b0, b1, a0, b1, a1])
			nn.append_array([na, nb, nb, na, nb, na])
	var mesh := ArrayMesh.new()
	if p.is_empty():
		return mesh
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = p
	arrays[Mesh.ARRAY_NORMAL] = nn
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Polylines as a line list (two vertices per segment), one color per
## line, raised lift along the normals.
static func polylines(lines: Array, normals: Array, colors: PackedColorArray, lift: float) -> ArrayMesh:
	var p := PackedVector3Array()
	var c := PackedColorArray()
	for k in lines.size():
		var line: PackedVector3Array = lines[k]
		var up: PackedVector3Array = normals[k]
		for i in line.size() - 1:
			p.append(line[i] + up[i] * lift)
			p.append(line[i + 1] + up[i + 1] * lift)
			c.append(colors[k])
			c.append(colors[k])
	var mesh := ArrayMesh.new()
	if p.is_empty():
		return mesh
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = p
	arrays[Mesh.ARRAY_COLOR] = c
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, arrays)
	return mesh


## Octahedra at the points, sizes[k] across.
static func markers(points: PackedVector3Array, sizes: PackedFloat64Array, colors: PackedColorArray) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var octahedron := SphereMesh.new()
	octahedron.radial_segments = 4
	octahedron.rings = 2
	octahedron.radius = 0.5
	octahedron.height = 1.0
	mm.mesh = octahedron
	mm.instance_count = points.size()
	for k in points.size():
		mm.set_instance_transform(k, Transform3D(Basis() * sizes[k], points[k]))
		mm.set_instance_color(k, colors[k])
	return mm


## Unshaded, both sides, colored by the instance or vertex color (or the
## given color).
static func material(color: Color, per_instance: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = color
	m.vertex_color_use_as_albedo = per_instance
	return m
