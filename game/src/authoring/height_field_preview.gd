class_name HeightFieldPreview
extends RefCounted
## Lesson 31: a small top-down picture of a HeightField and a few numbers
## about it, for the Inspector.
##
## How the files relate:
##   HeightField (src/terrain/height_field.gd)   sampled with height() and
##                         normal(), never written
##   addons/walkingexp_tools/resource_inspector_plugin.gd   shows render()'s
##                         image and stats() above a HeightField's properties
##   game/tests/test_31_editor_tools.gd   orientation and statistics
##
## The picture is the field seen from above, as the editor's Top view shows
## the terrain: +x to the right, +z down (Godot's Top view looks along −y
## with −z up). Brightness mixes height (dark low, light high) with a
## hillshade, the Lambert term n · l (Lesson 17) for a light from the
## north-west, so slopes read as relief.

## Direction toward the light: from the north-west (−x, −z), 45° up.
const LIGHT := Vector3(-0.5, 0.7071, -0.5)


## Samples the field on a pixels × pixels grid covering a square of
## size_meters centered on the origin (the Terrain's extent) and returns
## an RGB8 image.
static func render(field: HeightField, size_meters: float = 128.0, pixels: int = 96) -> Image:
	var heights := PackedFloat32Array()
	heights.resize(pixels * pixels)
	var shades := PackedFloat32Array()
	shades.resize(pixels * pixels)
	var low := INF
	var high := -INF
	var light := LIGHT.normalized()
	for j in pixels:
		for i in pixels:
			var p := sample_point(i, j, size_meters, pixels)
			var h := field.height(p)
			heights[j * pixels + i] = h
			shades[j * pixels + i] = maxf(field.normal(p).dot(light), 0.0)
			low = minf(low, h)
			high = maxf(high, h)
	var image := Image.create(pixels, pixels, false, Image.FORMAT_RGB8)
	# Q: Why guard the range?
	# A: A flat field has high == low; dividing by zero would give NAN.
	var span := high - low if high - low > 1e-6 else 1.0
	for j in pixels:
		for i in pixels:
			var k := j * pixels + i
			var level := (heights[k] - low) / span
			var value := 0.15 + 0.45 * level + 0.4 * shades[k]
			image.set_pixel(i, j, Color(value, value, value))
	return image


## The field point at the center of pixel (i, j).
static func sample_point(i: int, j: int, size_meters: float, pixels: int) -> Vector2:
	var step := size_meters / pixels
	var half := size_meters * 0.5
	return Vector2(-half + (i + 0.5) * step, -half + (j + 0.5) * step)


## Lowest and highest height, mean height and steepest slope (degrees) on
## the same grid as render(). The slope is atan |∇h| (Lesson 01 P4).
static func stats(field: HeightField, size_meters: float = 128.0, pixels: int = 96) -> Dictionary:
	var low := INF
	var high := -INF
	var total := 0.0
	var steepest := 0.0
	for j in pixels:
		for i in pixels:
			var p := sample_point(i, j, size_meters, pixels)
			var h := field.height(p)
			low = minf(low, h)
			high = maxf(high, h)
			total += h
			steepest = maxf(steepest, field.gradient(p).length())
	return {
		"min": low,
		"max": high,
		"mean": total / (pixels * pixels),
		"max_slope_degrees": rad_to_deg(atan(steepest)),
	}
