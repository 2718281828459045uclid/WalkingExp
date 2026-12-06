class_name PlantMesher
extends RefCounted
## Lesson 26: mesh arrays for plants (tubes along a PlantSkeleton's
## segments, cards for its leaves, and grass blades), with the vertex data
## that Lesson 27's wind needs.
##
## How the files relate:
##   PlantSkeleton   input (from PlantTurtle or SpaceColonization)
##   LSystemPlant, ColonizedPlant, GrassClump   call these functions
##   PlantField      makes an ArrayMesh from the arrays (main thread) and
##                   draws it with MultiMeshInstance3D
##   shaders/plants/plant.gdshader   reads every channel listed below
##
## The vertex encoding (all in the plant's own coordinates, root at the
## origin, +y up, meters):
##   VERTEX    position
##   NORMAL    outward from the tube's axis; a leaf's or blade's face normal
##   COLOR     rgb: albedo of the vertex (bark, leaf, blade); the
##             MultiMesh instance color multiplies it (measured, Lesson 26
##             O7). a: 1 on thin cards (leaves, blades) that let light
##             through, 0 on bark.
##   UV        tubes: (angle around / 2π, meters along the path from the
##             root); leaves and blades: (across 0..1, along 0..1)
##   UV2.x     root weight: distance from the root along the plant to this
##             point, divided by the plant's longest such distance. 0 at
##             the ground, 1 at the farthest tip. A whole-plant bend scales
##             with it.
##   UV2.y     branch weight: distance from the base of this vertex's
##             branch, divided by that branch's length. 0 where the branch
##             leaves its parent, 1 at its tip. A leaf is a branch of its
##             own (0 at the stalk, 1 at the tip); so is a grass blade.
##   CUSTOM0   (pivot.x, pivot.y, pivot.z, order): the base point of this
##             vertex's branch, and its branch order (0 for an axis that
##             starts at the ground; a leaf has its twig's order + 1).
##             Stored as RGBA float (ARRAY_CUSTOM_RGBA_FLOAT), as Lesson 09
##             stores curvature.
## A vertex can then be swung about its own branch's pivot, by an amount
## that grows along the branch, on top of the swing of its parent branches.

## The ARRAY_FORMAT flags that store CUSTOM0 as four 32-bit floats.
const CUSTOM0_FORMAT := Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT


## Growing arrays; to_arrays() packs them for ArrayMesh.
class Builder:
	var positions := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()
	var custom := PackedFloat32Array()
	var indices := PackedInt32Array()

	func add(p: Vector3, n: Vector3, c: Color, uv: Vector2, uv2: Vector2, pivot: Vector3, order: float) -> int:
		positions.append(p)
		normals.append(n)
		colors.append(c)
		uvs.append(uv)
		uv2s.append(uv2)
		custom.append_array([pivot.x, pivot.y, pivot.z, order])
		return positions.size() - 1

	func triangle(a: int, b: int, c: int) -> void:
		indices.append_array([a, b, c])

	func vertex_count() -> int:
		return positions.size()

	func to_arrays() -> Array:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = positions
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_TEX_UV2] = uv2s
		arrays[Mesh.ARRAY_CUSTOM0] = custom
		arrays[Mesh.ARRAY_INDEX] = indices
		return arrays


## Tubes and leaf cards of a skeleton.
##   sides        vertices around each tube ring (3 or more)
##   leaf_stride  keep every leaf_stride-th leaf, larger by √stride so the
##                leaf area stays about the same (the far level of detail)
##   leaf_width   width of a leaf over its length
static func skeleton_arrays(skeleton: PlantSkeleton, sides: int, bark: Color, leaf: Color,
		leaf_width: float = 0.35, leaf_stride: int = 1, builder: Builder = null) -> Builder:
	var b := builder if builder != null else Builder.new()
	var longest := maxf(skeleton.longest_path(), 1e-6)
	var branch_end := skeleton.branch_ends()
	for k in skeleton.segment_count():
		var a := skeleton.starts[k]
		var e := skeleton.ends[k]
		var axis := e - a
		if axis.length() < 1e-6:
			continue
		var h := axis.normalized()
		# Q: How is a ring of vertices placed around the segment?
		# A: Two unit vectors s and t perpendicular to h and to each other
		#    span the ring's plane; vertex i sits at a + r (cos φ s + sin φ t),
		#    φ = 2π i / sides, and its normal is cos φ s + sin φ t.
		var s := _perpendicular(h)
		var t := h.cross(s)
		var branch_length := maxf(branch_end[k] - skeleton.branch_start[k], 1e-6)
		var weights := [
			Vector2(skeleton.path_start[k] / longest, (skeleton.path_start[k] - skeleton.branch_start[k]) / branch_length),
			Vector2(skeleton.path_end[k] / longest, (skeleton.path_end[k] - skeleton.branch_start[k]) / branch_length),
		]
		var centers := [a, e]
		var radii := [skeleton.radii_start[k], skeleton.radii_end[k]]
		var paths := [skeleton.path_start[k], skeleton.path_end[k]]
		var first := b.vertex_count()
		var bark_opaque := Color(bark.r, bark.g, bark.b, 0.0)
		for ring in 2:
			for i in sides:
				var phi := TAU * i / sides
				var n := s * cos(phi) + t * sin(phi)
				b.add(centers[ring] + n * float(radii[ring]), n, bark_opaque, Vector2(float(i) / sides, paths[ring]), weights[ring], skeleton.pivots[k], skeleton.orders[k])
		# Q: Which way round do the two triangles of each side go?
		# A: Godot's front faces are clockwise as seen by the camera. φ
		#    turns from s toward t = h × s, counterclockwise when seen from
		#    the tip of h. Seen from outside the tube, with h pointing up the
		#    screen, the side facing the camera then runs from left to
		#    right as i increases. Clockwise on screen is: start i (bottom
		#    left), end i (top left), end i + 1 (top right); then start i,
		#    end i + 1, start i + 1 (bottom right).
		for i in sides:
			var i0 := first + i
			var i1 := first + (i + 1) % sides
			b.triangle(i0, i0 + sides, i1 + sides)
			b.triangle(i0, i1 + sides, i1)
	var kept := 0
	for j in skeleton.leaf_count():
		if j % leaf_stride != 0:
			continue
		kept += 1
		var scale := sqrt(float(leaf_stride))
		_leaf(b, skeleton.leaf_positions[j], skeleton.leaf_frames[j], skeleton.leaf_sizes[j] * scale, leaf_width, leaf, skeleton.leaf_paths[j], longest, skeleton.leaf_orders[j])
	return b


## A leaf card: a diamond along the frame's y axis, its face along z.
static func _leaf(b: Builder, base: Vector3, frame: Basis, length: float, width: float, color: Color,
		path: float, longest: float, order: int) -> void:
	var across := frame.x * (0.5 * width * length)
	var along := frame.y * length
	var n := frame.z
	var corners := [
		[base, Vector2(0.5, 0.0), 0.0],
		[base + along * 0.45 - across, Vector2(0.0, 0.45), 0.45],
		[base + along, Vector2(0.5, 1.0), 1.0],
		[base + along * 0.45 + across, Vector2(1.0, 0.45), 0.45],
	]
	var first := b.vertex_count()
	var thin := Color(color.r, color.g, color.b, 1.0)
	for c in corners:
		var f: float = c[2]
		# Leaves keep the root weight they would have along their length,
		# so a whole-plant bend moves the tip of a leaf a little further.
		var root_weight := minf((path + f * length) / longest, 1.0)
		b.add(c[0], n, thin, c[1], Vector2(root_weight, f), base, order)
	b.triangle(first, first + 1, first + 2)
	b.triangle(first, first + 2, first + 3)


## A clump of grass blades around the origin.
##   blades      number of blades
##   height      [shortest, tallest] blade length, m
##   width       blade width at the base, m
##   radius      blades start within this distance of the center, m
##   lean        largest lean of a blade from vertical at its base, degrees
##   curl        extra bend from base to tip, degrees
##   segments    quads along a blade (the last one ends in a point)
static func grass_arrays(rng: RandomNumberGenerator, blades: int, height: Vector2, width: float, radius: float,
		lean: float, curl: float, segments: int, base_shade: float, builder: Builder = null) -> Builder:
	var b := builder if builder != null else Builder.new()
	var lengths := PackedFloat64Array()
	for i in blades:
		lengths.append(lerpf(height.x, height.y, rng.randf()))
	var longest := 0.0
	for l in lengths:
		longest = maxf(longest, l)
	for i in blades:
		var angle := TAU * rng.randf()
		var outward := Vector3(cos(angle), 0.0, sin(angle))
		var base := outward * radius * sqrt(rng.randf())
		# The blade's flat side faces sideways: its width runs along `across`.
		var facing := TAU * rng.randf()
		var across := Vector3(cos(facing), 0.0, sin(facing))
		var tilt0 := deg_to_rad(lean * rng.randf())
		var tilt1 := tilt0 + deg_to_rad(curl * (0.5 + 0.5 * rng.randf()))
		var l: float = lengths[i]
		var p := base
		var first := b.vertex_count()
		for k in segments + 1:
			var f := float(k) / segments
			# Q: Why bend by the angle at f, then step?
			# A: The blade is a polyline whose direction leans from
			#    tilt0 at the base to tilt1 at the tip; each step of length
			#    l / segments follows the current direction. The sum is an
			#    arc whose curvature grows from base to tip, like a blade
			#    that droops under its own weight.
			var tilt := lerpf(tilt0, tilt1, f * f)
			var direction := (Vector3.UP * cos(tilt) + outward * sin(tilt)).normalized()
			var normal := across.cross(direction).normalized()
			var half := 0.5 * width * (1.0 - f)
			var shade := lerpf(base_shade, 1.0, f)
			var color := Color(shade, shade, shade, 1.0)
			var uv2 := Vector2(f * l / longest, f)
			if k < segments:
				b.add(p - across * half, normal, color, Vector2(0.0, f), uv2, base, 0.0)
				b.add(p + across * half, normal, color, Vector2(1.0, f), uv2, base, 0.0)
			else:
				b.add(p, normal, color, Vector2(0.5, 1.0), uv2, base, 0.0)
			if k < segments:
				p += direction * (l / segments)
		for k in segments:
			var v := first + 2 * k
			if k < segments - 1:
				b.triangle(v, v + 2, v + 1)
				b.triangle(v + 1, v + 2, v + 3)
			else:
				b.triangle(v, v + 2, v + 1)
	return b


static func _perpendicular(v: Vector3) -> Vector3:
	var a := Vector3.RIGHT if absf(v.x) < 0.9 else Vector3.BACK
	return v.cross(a).normalized()


static func triangle_count(arrays: Array) -> int:
	return (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
