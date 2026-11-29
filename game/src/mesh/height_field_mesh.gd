class_name HeightFieldMesh
extends RefCounted
## Lesson 01's height field sampled on a square grid and built into a
## HalfedgeMesh, with a lookup from a point (x, z) to its triangle (Lesson
## 24).
##
## How the files relate:
##   HeightField   (Lesson 01) h(x, z) and its analytic gradient
##   Terrain       (Lesson 01) draws the same grid at 129 vertices per side;
##                 this class uses the same vertex order (row · n + col) and
##                 the same diagonal (i00 → i10 → i11, i00 → i11 → i01), so at
##                 129 vertices its triangles are the Terrain's triangles
##   HalfedgeMesh  (Lesson 21) built from the grid without a weld
##   SurfaceFlow   builds one at 129 vertices per side for water and one at
##                 33 for the designed wind field
##
## Coordinates are those of the Terrain node: x and z from −size/2 to
## +size/2, y = h(x, z).

var field: HeightField
var size_meters := 128.0
var vertices_per_side := 129
var spacing := 1.0
var halfedges: HalfedgeMesh
## h at each vertex, 64-bit (the positions hold it in 32 bits).
var heights := PackedFloat64Array()
var build_milliseconds := 0.0


static func build(height_field: HeightField, size: float = 128.0, n: int = 129) -> HeightFieldMesh:
	var result := HeightFieldMesh.new()
	result._build(height_field, size, n)
	return result


func _build(height_field: HeightField, size: float, n: int) -> void:
	var started := Time.get_ticks_usec()
	field = height_field
	size_meters = size
	vertices_per_side = n
	spacing = size / float(n - 1)
	var half := size * 0.5
	var positions := PackedVector3Array()
	positions.resize(n * n)
	heights.resize(n * n)
	for row in n:
		for col in n:
			var p := Vector2(-half + col * spacing, -half + row * spacing)
			var i := row * n + col
			heights[i] = field.height(p)
			positions[i] = Vector3(p.x, heights[i], p.y)
	var indices := PackedInt32Array()
	indices.resize((n - 1) * (n - 1) * 6)
	var k := 0
	for row in n - 1:
		for col in n - 1:
			var i00 := row * n + col
			var i10 := i00 + 1
			var i01 := i00 + n
			var i11 := i01 + 1
			indices[k] = i00
			indices[k + 1] = i10
			indices[k + 2] = i11
			indices[k + 3] = i00
			indices[k + 4] = i11
			indices[k + 5] = i01
			k += 6
	halfedges = HalfedgeMesh.new()
	halfedges.build(positions, indices)
	build_milliseconds = (Time.get_ticks_usec() - started) / 1000.0


## The face under (x, z) and the barycentric coordinates of the point in it
## (corners in the face's order), or face −1 outside the grid.
##
## Q: Why no search?
## A: The grid is regular. The square is found by dividing by the spacing;
##    inside the square, the diagonal from i00 to i11 separates the first
##    triangle (u ≥ w) from the second (u < w), with (u, w) the position in
##    the square, each from 0 to 1.
func locate(x: float, z: float) -> Array:
	var n := vertices_per_side
	var half := size_meters * 0.5
	var gx := (x + half) / spacing
	var gz := (z + half) / spacing
	if gx < 0.0 or gz < 0.0 or gx > n - 1 or gz > n - 1:
		return [-1, Vector3.ZERO]
	var col := mini(int(gx), n - 2)
	var row := mini(int(gz), n - 2)
	var u := gx - col
	var w := gz - row
	var square := row * (n - 1) + col
	if u >= w:
		# Corners i00 (0, 0), i10 (1, 0), i11 (1, 1).
		return [2 * square, Vector3(1.0 - u, u - w, w)]
	# Corners i00 (0, 0), i11 (1, 1), i01 (0, 1).
	return [2 * square + 1, Vector3(1.0 - w, u, w - u)]


## The nearest grid vertex to (x, z), clamped to the grid.
func nearest_vertex(x: float, z: float) -> int:
	var n := vertices_per_side
	var half := size_meters * 0.5
	var col := clampi(roundi((x + half) / spacing), 0, n - 1)
	var row := clampi(roundi((z + half) / spacing), 0, n - 1)
	return row * n + col


## Per face, the gradient of the piecewise linear height in the xz plane,
## (∂h/∂x, ∂h/∂z): the quantity HeightField.gradient() gives for the smooth
## surface. 64-bit until stored.
##
## Q: How does it relate to the surface gradient g = ∇_S y of FaceGeometry?
## A: On a plane with upward normal n = (−h_x, 1, −h_z)/s, s² = 1 + |∇h|²,
##    g = up − (up · n) n has horizontal part ∇h / s² and |g|² = |∇h|² / s²,
##    so ∇h = (g.x, g.z) / (1 − |g|²) (README P3(c)).
func planar_gradients() -> PackedVector2Array:
	var m := halfedges
	var result := PackedVector2Array()
	result.resize(m.face_count())
	for f in m.face_count():
		var q := []
		var hv := PackedFloat64Array()
		for c in 3:
			var v := m.origin[3 * f + c]
			q.append(Vector2(m.positions[v].x, m.positions[v].z))
			hv.append(heights[v])
		# ∇φ_c in 2D: (q_{c+1}.y − q_{c+2}.y, q_{c+2}.x − q_{c+1}.x) / D,
		# D = (q1 − q0) × (q2 − q0); README P1(e).
		var d: float = (q[1].x - q[0].x) * (q[2].y - q[0].y) - (q[1].y - q[0].y) * (q[2].x - q[0].x)
		var gx := 0.0
		var gz := 0.0
		for c in 3:
			var a: Vector2 = q[(c + 1) % 3]
			var b: Vector2 = q[(c + 2) % 3]
			gx += hv[c] * (a.y - b.y) / d
			gz += hv[c] * (b.x - a.x) / d
		result[f] = Vector2(gx, gz)
	return result


## Compares the mesh's planar gradients with HeightField.gradient() at the
## face centroids: [mean |difference|, largest |difference|, mean angle
## (degrees, faces with |∇h| > 0.02), largest angle, face of the largest
## difference].
func analytic_error(planar: PackedVector2Array) -> Array:
	var m := halfedges
	var total := 0.0
	var largest := 0.0
	var worst := -1
	var angle_total := 0.0
	var angle_largest := 0.0
	var angle_count := 0
	for f in m.face_count():
		var c := Vector3.ZERO
		for k in 3:
			c += m.positions[m.origin[3 * f + k]]
		c /= 3.0
		var exact := field.gradient(Vector2(c.x, c.z))
		var difference := planar[f].distance_to(exact)
		total += difference
		if difference > largest:
			largest = difference
			worst = f
		if exact.length() > 0.02:
			var angle := rad_to_deg(absf(exact.angle_to(planar[f])))
			angle_total += angle
			angle_largest = maxf(angle_largest, angle)
			angle_count += 1
	return [total / m.face_count(), largest, angle_total / maxi(angle_count, 1), angle_largest, worst]


## Per vertex, the mean of the planar vectors of its faces (every face of
## the grid has the same projected area, s²/2, so the plain mean is the
## area-weighted one).
func vertex_average(per_face: PackedVector2Array) -> PackedVector2Array:
	var m := halfedges
	var sums := PackedVector2Array()
	sums.resize(m.vertex_count())
	sums.fill(Vector2.ZERO)
	var counts := PackedInt32Array()
	counts.resize(m.vertex_count())
	counts.fill(0)
	for f in m.face_count():
		for c in 3:
			var v := m.origin[3 * f + c]
			sums[v] += per_face[f]
			counts[v] += 1
	for v in sums.size():
		if counts[v] > 0:
			sums[v] /= counts[v]
	return sums
