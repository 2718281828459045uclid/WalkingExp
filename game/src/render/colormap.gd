class_name Colormap
extends RefCounted
## Numbers to colors for per-vertex data (Lesson 22). Static functions only.
##
## How the files relate:
##   this file       two colormaps as tables of sRGB colors, built once by
##                   interpolation in CIELAB; a robust range from percentiles
##   CurvatureMap    maps K, H, k1, k2 with diverging(), errors with
##                   sequential(), and writes the colors into the overlay
##                   mesh's ARRAY_COLOR
##
## Q: Why two kinds of map?
## A: A signed quantity has a special value, zero, and two directions away
##    from it. A diverging map shows zero as a light neutral color and the
##    two signs as two hues that darken with |t|. A magnitude (an error, a
##    length) runs from zero up: a sequential map, whose lightness rises
##    with the value.
##
## Q: Why interpolate in CIELAB and not in RGB?
## A: L* of CIELAB is close to perceived lightness, and equal steps in
##    (L*, a*, b*) come close to equal perceived steps of color. Along a
##    straight line in sRGB from blue to gray the lightness changes by
##    unequal amounts per step, so equal steps of the value would not look
##    equal.

## Moreland (2009), "Diverging Color Maps for Scientific Visualization":
## the endpoint and midpoint colors of his cool-warm map, sRGB in [0, 1].
## Moreland interpolates in his Msh space; here the line runs in CIELAB
## from the midpoint to each end, which keeps L* linear on each side.
const COOL := Color(0.230, 0.299, 0.754)
const NEUTRAL := Color(0.865, 0.865, 0.865)
const WARM := Color(0.706, 0.016, 0.150)

## Five samples of matplotlib's viridis (van der Walt and Smith, 2015) at
## 0, 0.25, 0.5, 0.75, 1, interpolated in CIELAB between them.
const VIRIDIS: Array[Color] = [
	Color("#440154"), Color("#3b528b"), Color("#21918c"), Color("#5ec962"), Color("#fde725"),
]

const WHITE_X := 0.9505
const WHITE_Z := 1.0890

## Entries per table. A value is rounded to the nearest entry.
const TABLE_SIZE := 256

static var _diverging_table: PackedColorArray
static var _sequential_table: PackedColorArray


## t in [-1, 1]: -1 cool (blue), 0 neutral gray, +1 warm (red). Values
## outside are clamped; NAN is the caller's to handle.
static func diverging(t: float) -> Color:
	if _diverging_table.is_empty():
		_diverging_table = _build_diverging()
	var i := roundi((clampf(t, -1.0, 1.0) + 1.0) * 0.5 * (TABLE_SIZE - 1))
	return _diverging_table[i]


## t in [0, 1]: dark purple to yellow.
static func sequential(t: float) -> Color:
	if _sequential_table.is_empty():
		_sequential_table = _build_sequential()
	var i := roundi(clampf(t, 0.0, 1.0) * (TABLE_SIZE - 1))
	return _sequential_table[i]


static func _build_diverging() -> PackedColorArray:
	var cool := srgb_to_lab(COOL)
	var neutral := srgb_to_lab(NEUTRAL)
	var warm := srgb_to_lab(WARM)
	var table := PackedColorArray()
	for i in TABLE_SIZE:
		var t := 2.0 * i / (TABLE_SIZE - 1) - 1.0
		var lab := neutral.lerp(cool, -t) if t < 0.0 else neutral.lerp(warm, t)
		table.append(lab_to_srgb(lab))
	return table


static func _build_sequential() -> PackedColorArray:
	var labs: Array[Vector3] = []
	for c in VIRIDIS:
		labs.append(srgb_to_lab(c))
	var table := PackedColorArray()
	var segments := labs.size() - 1
	for i in TABLE_SIZE:
		var s := float(i) / (TABLE_SIZE - 1) * segments
		var k := mini(int(s), segments - 1)
		table.append(lab_to_srgb(labs[k].lerp(labs[k + 1], s - k)))
	return table


# --- Color spaces ---
# sRGB (display) <-> linear RGB <-> CIE XYZ (D65 white) <-> CIELAB.

## (L*, a*, b*) of an sRGB color.
static func srgb_to_lab(c: Color) -> Vector3:
	var r := _decode(c.r)
	var g := _decode(c.g)
	var b := _decode(c.b)
	# Linear sRGB to XYZ (IEC 61966-2-1 matrix), divided by the white
	# point. The white point is the sum of each matrix row (D65 to four
	# digits), so that sRGB white lands on a* = b* = 0.
	var x := (0.4124 * r + 0.3576 * g + 0.1805 * b) / WHITE_X
	var y := (0.2126 * r + 0.7152 * g + 0.0722 * b) / 1.0
	var z := (0.0193 * r + 0.1192 * g + 0.9505 * b) / WHITE_Z
	var fx := _lab_f(x)
	var fy := _lab_f(y)
	var fz := _lab_f(z)
	return Vector3(116.0 * fy - 16.0, 500.0 * (fx - fy), 200.0 * (fy - fz))


## The sRGB color of (L*, a*, b*), clamped to the displayable range.
static func lab_to_srgb(lab: Vector3) -> Color:
	var fy := (lab.x + 16.0) / 116.0
	var fx := fy + lab.y / 500.0
	var fz := fy - lab.z / 200.0
	var x := WHITE_X * _lab_f_inverse(fx)
	var y := 1.0 * _lab_f_inverse(fy)
	var z := WHITE_Z * _lab_f_inverse(fz)
	var r := 3.2406 * x - 1.5372 * y - 0.4986 * z
	var g := -0.9689 * x + 1.8758 * y + 0.0415 * z
	var b := 0.0557 * x - 0.2040 * y + 1.0570 * z
	return Color(_encode(r), _encode(g), _encode(b))


## Q: What are _decode and _encode?
## A: The sRGB transfer curve: stored values are about linear^(1/2.2); the
##    exact curve is 1.055 · linear^(1/2.4) − 0.055, with a straight segment
##    near black. Colors are mixed by light intensity in linear values, and
##    stored and shown encoded.
static func _decode(v: float) -> float:
	return v / 12.92 if v <= 0.04045 else pow((v + 0.055) / 1.055, 2.4)


static func _encode(v: float) -> float:
	v = clampf(v, 0.0, 1.0)
	return v * 12.92 if v <= 0.0031308 else 1.055 * pow(v, 1.0 / 2.4) - 0.055


## Q: Why a cube root with a straight piece?
## A: L* follows the cube root of luminance, the CIE's fit of perceived
##    lightness; near black the cube root is replaced by a line of the same
##    value and slope at (6/29)³.
static func _lab_f(t: float) -> float:
	const DELTA := 6.0 / 29.0
	return pow(t, 1.0 / 3.0) if t > DELTA * DELTA * DELTA else t / (3.0 * DELTA * DELTA) + 4.0 / 29.0


static func _lab_f_inverse(t: float) -> float:
	const DELTA := 6.0 / 29.0
	return t * t * t if t > DELTA else 3.0 * DELTA * DELTA * (t - 4.0 / 29.0)


# --- Ranges ---

## The q-quantile (0 <= q <= 1) of the finite values, by sorting a copy and
## interpolating between the two nearest ranks. 0 if there is none.
static func percentile(values: PackedFloat64Array, q: float) -> float:
	var finite := PackedFloat64Array()
	for v in values:
		if is_finite(v):
			finite.append(v)
	if finite.is_empty():
		return 0.0
	finite.sort()
	var rank := clampf(q, 0.0, 1.0) * (finite.size() - 1)
	var below := int(rank)
	var above := mini(below + 1, finite.size() - 1)
	return lerpf(finite[below], finite[above], rank - below)


## The half-width s of a symmetric range [-s, s] for a diverging map: the
## q-quantile of |value|.
##
## Q: Why not the largest |value|?
## A: The climbing face's largest discrete |K| is 4800 /m², its 95 %
##    quantile 34.3 /m². A range set by the largest value maps almost every
##    vertex to the neutral middle of the map. A quantile ignores the few
##    largest values; they are clamped to the end colors instead.
static func robust_limit(values: PackedFloat64Array, q: float = 0.95) -> float:
	var magnitudes := PackedFloat64Array()
	for v in values:
		magnitudes.append(absf(v))
	return percentile(magnitudes, q)
