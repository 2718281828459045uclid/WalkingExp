class_name NormalDetail
extends RefCounted
## CPU copies of the shader functions of Lesson 20: the hash, gradient
## noise and fBm of shaders/detail/detail_noise.gdshaderinc, and the
## triplanar weights and normal blends of
## shaders/detail/triplanar_normals.gdshaderinc.
##
## How this file relates to the others:
##   tests/test_20_normal_detail.gd   checks these functions (gradients
##                                    against finite differences, weights,
##                                    blends against quaternion rotations,
##                                    the baked PNG against fbm() and
##                                    height_normal())
##   tools/bake_normal_map.py         a third copy of the hash, noise and
##                                    fBm, in Python, that writes the PNG
## Change all three copies of a formula together.
##
## Q: Why do the GDScript numbers differ from the GPU's?
## A: GDScript's float is 64-bit, the shader's is 32-bit. The integer hash
##    matches bit for bit; the noise values differ in the seventh digit.

const MASK_32 := 0xFFFFFFFF

## Blend modes, in the order of the shader's detail_blend.
enum Blend { SWIZZLE, UDN, WHITEOUT, REORIENTED }
const BLEND_NAMES: Array[String] = ["swizzle", "UDN", "whiteout", "reoriented (RNM)"]


## The height function's parameters, with the shader's defaults.
class Params:
	var height_meters := 0.05
	var scale_meters := 0.8
	var octaves := 6
	var gain := 0.6
	var period_cells := 0


## Product of two 32-bit unsigned integers, modulo 2^32.
##
## Q: Why not a * b & MASK_32?
## A: Two 32-bit factors can give a 64-bit product, and GDScript's int is
##    a signed 64-bit integer: the top bit would overflow. Splitting b into
##    16-bit halves keeps every partial product below 2^48.
static func multiply_32(a: int, b: int) -> int:
	var low := a * (b & 0xFFFF)
	var high := ((a * (b >> 16)) & 0xFFFF) << 16
	return (low + high) & MASK_32


## Chris Wellons's lowbias32 (detail_lowbias32() in the shader).
static func lowbias32(x: int) -> int:
	x &= MASK_32
	x ^= x >> 16
	x = multiply_32(x, 0x7feb352d)
	x ^= x >> 15
	x = multiply_32(x, 0x846ca68b)
	x ^= x >> 16
	return x


## The hash of a lattice corner (detail_hash()). With period > 0 the
## corner is first wrapped into [0, period).
static func corner_hash(cx: int, cy: int, seed: int, period: int) -> int:
	if period > 0:
		cx = posmod(cx, period)
		cy = posmod(cy, period)
	return lowbias32((cx & MASK_32) ^ lowbias32((cy & MASK_32) ^ lowbias32(seed)))


static func corner_gradient(cx: int, cy: int, seed: int, period: int) -> Vector2:
	var angle := float(corner_hash(cx, cy, seed, period)) * (TAU / 4294967296.0)
	return Vector2(cos(angle), sin(angle))


## Gradient noise at x (lattice units): [n, dn/dx, dn/dy] as three floats
## (64-bit; a Vector3 would round them to 32 bits).
static func gradient_noise(x: float, y: float, seed: int, period: int) -> PackedFloat64Array:
	var cell_x := floorf(x)
	var cell_y := floorf(y)
	var fx := x - cell_x
	var fy := y - cell_y
	var ix := int(cell_x)
	var iy := int(cell_y)
	var ux := fx * fx * fx * (fx * (fx * 6.0 - 15.0) + 10.0)
	var uy := fy * fy * fy * (fy * (fy * 6.0 - 15.0) + 10.0)
	var dux := 30.0 * fx * fx * (fx * (fx - 2.0) + 1.0)
	var duy := 30.0 * fy * fy * (fy * (fy - 2.0) + 1.0)
	var ga := corner_gradient(ix, iy, seed, period)
	var gb := corner_gradient(ix + 1, iy, seed, period)
	var gc := corner_gradient(ix, iy + 1, seed, period)
	var gd := corner_gradient(ix + 1, iy + 1, seed, period)
	var va := ga.x * fx + ga.y * fy
	var vb := gb.x * (fx - 1.0) + gb.y * fy
	var vc := gc.x * fx + gc.y * (fy - 1.0)
	var vd := gd.x * (fx - 1.0) + gd.y * (fy - 1.0)
	var k := va - vb - vc + vd
	var value := va + ux * (vb - va) + uy * (vc - va) + ux * uy * k
	var dx := ga.x + ux * (gb.x - ga.x) + uy * (gc.x - ga.x) + ux * uy * (ga.x - gb.x - gc.x + gd.x) + dux * (uy * k + (vb - va))
	var dy := ga.y + ux * (gb.y - ga.y) + uy * (gc.y - ga.y) + ux * uy * (ga.y - gb.y - gc.y + gd.y) + duy * (ux * k + (vc - va))
	return PackedFloat64Array([value, dx, dy])


## Octave weight at a pixel footprint (detail_octave_fade()). A footprint
## of 0 means "no filtering".
static func octave_fade(wavelength: float, footprint: float, start_pixels: float = 2.0, end_pixels: float = 4.0) -> float:
	if footprint <= 0.0:
		return 1.0
	return smoothstep(start_pixels, end_pixels, wavelength / footprint)


## fBm and its analytic gradient at a plane point q (meters):
## [h, dh/dqx, dh/dqy, octaves evaluated].
static func fbm(qx: float, qy: float, p: Params, footprint: float = 0.0) -> PackedFloat64Array:
	var h := 0.0
	var gx := 0.0
	var gy := 0.0
	var amplitude := p.height_meters
	var wavelength := p.scale_meters
	var period := p.period_cells
	var evaluated := 0
	for octave in p.octaves:
		var fade := octave_fade(wavelength, footprint)
		if fade <= 0.0:
			break
		var n := gradient_noise(qx / wavelength, qy / wavelength, octave, period)
		h += fade * amplitude * n[0]
		gx += fade * amplitude * n[1] / wavelength
		gy += fade * amplitude * n[2] / wavelength
		evaluated += 1
		amplitude *= p.gain
		wavelength *= 0.5
		period *= 2
	return PackedFloat64Array([h, gx, gy, evaluated])


## The tangent-space normal of the bump (height_normal()).
static func height_normal(gx: float, gy: float) -> Vector3:
	return Vector3(-gx, -gy, 1.0).normalized()


## Triplanar weights with an offset (triplanar_weights()). With offset 0
## this is PaintMath.triplanar_weights() of Lesson 03.
static func triplanar_weights(n: Vector3, sharpness: float, offset: float) -> Vector3:
	var w := Vector3(
		pow(maxf(absf(n.x) - offset, 0.0), sharpness),
		pow(maxf(absf(n.y) - offset, 0.0), sharpness),
		pow(maxf(absf(n.z) - offset, 0.0), sharpness),
	)
	return w / (w.x + w.y + w.z)


## Encodes a tangent-space normal (axes a, b of the plane, z out of it)
## as a texel in Godot's NORMAL_MAP convention: red toward +u = +a,
## green toward the top of the image = -v = -b. Values in [0, 1].
static func pack_normal(n: Vector3) -> Color:
	return Color(n.x * 0.5 + 0.5, -n.y * 0.5 + 0.5, n.z * 0.5 + 0.5)


## The inverse of pack_normal() (unpack_normal()); blue is not read.
static func unpack_normal(texel: Color) -> Vector3:
	var x := texel.r * 2.0 - 1.0
	var y := -(texel.g * 2.0 - 1.0)
	return Vector3(x, y, sqrt(maxf(0.0, 1.0 - x * x - y * y)))


## Reoriented normal mapping (reoriented_blend()).
static func reoriented(base: Vector3, d: Vector3) -> Vector3:
	var t := base + Vector3(0.0, 0.0, 1.0)
	var u := d * Vector3(-1.0, -1.0, 1.0)
	return t * t.dot(u) / t.z - u


## One projection's blend (blend_one()).
static func blend_one(base: Vector3, d: Vector3, blend: Blend) -> Vector3:
	var side := -1.0 if base.z < 0.0 else 1.0
	match blend:
		Blend.SWIZZLE:
			return Vector3(d.x, d.y, d.z * side)
		Blend.UDN:
			return Vector3(d.x + base.x, d.y + base.y, base.z)
		Blend.WHITEOUT:
			return Vector3(d.x + base.x, d.y + base.y, absf(d.z) * base.z)
	var r := reoriented(Vector3(base.x, base.y, absf(base.z)), d)
	return Vector3(r.x, r.y, r.z * side)


## The world normal from the surface normal n and three detail normals
## (triplanar_blend()).
static func triplanar_blend(n: Vector3, detail_x: Vector3, detail_y: Vector3, detail_z: Vector3, weights: Vector3, blend: Blend) -> Vector3:
	var sum := Vector3.ZERO
	if weights.x > 0.0:
		var r := blend_one(Vector3(n.z, n.y, n.x), detail_x, blend)
		sum += weights.x * Vector3(r.z, r.y, r.x)
	if weights.y > 0.0:
		var r := blend_one(Vector3(n.x, n.z, n.y), detail_y, blend)
		sum += weights.y * Vector3(r.x, r.z, r.y)
	if weights.z > 0.0:
		sum += weights.z * blend_one(n, detail_z, blend)
	return sum.normalized()


## The detail normal at a world point p with surface normal n, as the
## shader computes it in its analytic mode.
static func world_normal(p: Vector3, n: Vector3, params: Params, blend: Blend, sharpness: float = 4.0, offset: float = 0.2) -> Vector3:
	var weights := triplanar_weights(n, sharpness, offset)
	var dx := Vector3(0.0, 0.0, 1.0)
	var dy := dx
	var dz := dx
	if weights.x > 0.0:
		var h := fbm(p.z, p.y, params)
		dx = height_normal(h[1], h[2])
	if weights.y > 0.0:
		var h := fbm(p.x, p.z, params)
		dy = height_normal(h[1], h[2])
	if weights.z > 0.0:
		var h := fbm(p.x, p.y, params)
		dz = height_normal(h[1], h[2])
	return triplanar_blend(n, dx, dy, dz, weights, blend)
