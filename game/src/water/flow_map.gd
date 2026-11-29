class_name FlowMap
extends RefCounted
## A flow map of the terrain: an RGBA8 Image whose texels hold the
## direction and speed of the water and how much water passes (Lesson 24,
## README section 3.8; for Lesson 25).
##
## How the files relate:
##   HeightFieldMesh   locate(x, z): the triangle under each texel center
##   HeightFieldMesh   also the per-vertex planar field −∇h, interpolated in
##                     the triangle
##   FlowAccumulation  upstream area per vertex, interpolated the same way
##   SurfaceFlow       builds the map at load (or takes a baked texture) and
##                     hands it to Lesson 25 as flow_map / flow_map_texture
##   tools/bake_flow_map.sh  writes the same map to a PNG file
##
## Layout. size × size texels over the terrain square. Texel (i, j) covers
## x from x0 + i·Δ to x0 + (i + 1)·Δ and z from z0 + j·Δ to z0 + (j + 1)·Δ,
## Δ = size_meters / size, (x0, z0) = (−size_meters/2, −size_meters/2) in the
## Terrain node's coordinates. Image x is world +x; image y is world +z.
## A shader finds the texel with uv = ((x − x0), (z − z0)) / size_meters.
##
## Encoding (8 bits per channel, byte value 0–255):
##   R, G  v = −∇h (m per m, the slope vector pointing downhill), divided by
##         max_slope and clamped to length 1 (direction kept):
##           byte = 128 + round(127 · v_x / max_slope)    (R; G with v_z)
##         decoding: v_x = (byte − 128) / 127 · max_slope. Byte 128
##         decodes to 0. Speed = |v| (the slope, tan of the slope angle); the
##         direction is v / |v|.
##   B     accumulated flow: b = log(1 + a / a_cell) / log(1 + a_max / a_cell),
##         a the upstream area (m²) at the texel, a_cell = Δ_mesh², a_max the
##         largest a on the map; byte = round(255 · b).
##   A     255 (reserved).
## In a shader that samples the texture as unorm (texel value t = byte/255):
##   v = (t.rg · 255 − 128) / 127 · max_slope.

const ZERO_BYTE := 128
const SCALE := 127.0


static func encode_component(x: float) -> int:
	return clampi(ZERO_BYTE + roundi(SCALE * x), 1, 255)


static func decode_component(byte: int) -> float:
	return (byte - ZERO_BYTE) / SCALE


## The (R, G) bytes of a slope vector v (m per m).
static func encode_velocity(v: Vector2, max_slope: float) -> Vector2i:
	var u := v / max_slope
	if u.length() > 1.0:
		u = u.normalized()
	return Vector2i(encode_component(u.x), encode_component(u.y))


static func decode_velocity(rg: Vector2i, max_slope: float) -> Vector2:
	return Vector2(decode_component(rg.x), decode_component(rg.y)) * max_slope


## The slope vector stored at texel (i, j) of an image built by build().
static func velocity_at(image: Image, i: int, j: int, max_slope: float) -> Vector2:
	var c := image.get_pixel(i, j)
	return decode_velocity(Vector2i(roundi(c.r * 255.0), roundi(c.g * 255.0)), max_slope)


## Builds the map. planar: per vertex, v = −∇h (HeightFieldMesh.
## vertex_average() of the planar face gradients, negated); upstream: per
## vertex (FlowAccumulation).
static func build(terrain: HeightFieldMesh, planar: PackedVector2Array, upstream: PackedFloat64Array,
		size: int, max_slope: float) -> Image:
	var m := terrain.halfedges
	var delta := terrain.size_meters / size
	var half := terrain.size_meters * 0.5
	var a_cell := terrain.spacing * terrain.spacing
	var a_max := 0.0
	for a in upstream:
		a_max = maxf(a_max, a)
	var log_max := log(1.0 + a_max / a_cell)
	var data := PackedByteArray()
	data.resize(4 * size * size)
	for j in size:
		for i in size:
			var x := -half + (i + 0.5) * delta
			var z := -half + (j + 0.5) * delta
			var found := terrain.locate(x, z)
			var f: int = found[0]
			var b: Vector3 = found[1]
			var v := Vector2.ZERO
			var a := 0.0
			if f >= 0:
				for c in 3:
					var vertex := m.origin[3 * f + c]
					v += b[c] * planar[vertex]
					a += b[c] * upstream[vertex]
			var rg := encode_velocity(v, max_slope)
			var k := 4 * (j * size + i)
			data[k] = rg.x
			data[k + 1] = rg.y
			data[k + 2] = roundi(255.0 * log(1.0 + a / a_cell) / log_max) if log_max > 0.0 else 0
			data[k + 3] = 255
	return Image.create_from_data(size, size, false, Image.FORMAT_RGBA8, data)
