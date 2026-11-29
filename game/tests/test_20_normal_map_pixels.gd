extends SceneTree
## Lesson 20, windowed: Godot's NORMAL_MAP convention and the GPU's detail
## noise, read back from rendered pixels. In a headless run
## (tools/check.sh) there is no renderer; the test prints "skipped" and
## passes. Run it in a window:
##   Godot --path game -s res://tests/test_20_normal_map_pixels.gd
##
## Setup: a PlaneMesh (u along +x, v along +z, normal +y; it carries UVs and
## tangents), a 16-bit float SubViewport (linear values), Linear
## tonemapping, no ambient light, one directional light, an orthographic
## camera 2000 m above looking down.
##
## Q: How can a test read the normal that Godot computed from NORMAL_MAP?
## A: Through light(): it receives the final NORMAL, after Godot has
##    applied NORMAL_MAP. A light() that writes the world-space normal into
##    DIFFUSE_LIGHT (with ALBEDO 1, so nothing scales it) turns the normal
##    into the pixel's color.
##
## Checks:
##   1. NORMAL_MAP (0.5, 0.5, 1) leaves the normal at +y.
##   2. Red 0.75 tilts it toward +x (TANGENT, increasing u) by 30°.
##   3. Green 0.75 tilts it toward -z (BINORMAL, decreasing v: the top of
##      the image) by 30°; green 0.25 toward +z. This is the "OpenGL" or
##      "Y+" convention.
##   4. Blue is ignored: (0.75, 0.5, 0) gives the same normal as
##      (0.75, 0.5, 1).
##   5. TANGENT and BINORMAL read in fragment() are +x and -z;
##      TangentFrame.tbn() of the PlaneMesh's stored tangent maps the
##      tangent-space vectors to the same world normals.
##   6. detail_fbm() on the GPU (an unshaded QuadMesh whose UV picks the
##      plane point) equals NormalDetail.fbm() on a 64 x 64
##      grid of plane points from -3.2 to 3.2 m (negative coordinates
##      included), with and without a period, within the float16 readback.

var _failures := 0
var _viewport: SubViewport
var _quad: MeshInstance3D
var _camera: Camera3D


func _initialize() -> void:
	if DisplayServer.get_name() == "headless":
		print("test_20_normal_map_pixels: skipped (headless; run it in a window)")
		quit(0)
		return
	_build()
	await _check_normal_map()
	await _check_noise()
	print("test_20_normal_map_pixels: %s" % ("ok" if _failures == 0 else "%d failure(s)" % _failures))
	quit(0 if _failures == 0 else 1)


func _build() -> void:
	_viewport = SubViewport.new()
	_viewport.size = Vector2i(64, 64)
	_viewport.use_hdr_2d = true
	_viewport.msaa_3d = Viewport.MSAA_DISABLED
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_viewport)
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color.BLACK
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color.BLACK
	environment.ambient_light_energy = 0.0
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var world_environment := WorldEnvironment.new()
	world_environment.environment = environment
	_viewport.add_child(world_environment)
	var light := DirectionalLight3D.new()
	light.look_at_from_position(Vector3.ZERO, Vector3(0, -1, -0.2), Vector3.FORWARD)
	_viewport.add_child(light)
	_camera = Camera3D.new()
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.size = 2.0
	_camera.far = 5000.0
	_viewport.add_child(_camera)
	_camera.look_at_from_position(Vector3(0, 2000, 0), Vector3.ZERO, Vector3.FORWARD)
	_quad = MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(2, 2)
	_quad.mesh = plane
	_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_viewport.add_child(_quad)


func _material(code: String) -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = code
	var material := ShaderMaterial.new()
	material.shader = shader
	return material


## The color at the image center, decoded from c * 0.5 + 0.5.
func _center_vector(material: Material) -> Vector3:
	_quad.material_override = material
	for k in 4:
		await process_frame
	var c := _viewport.get_texture().get_image().get_pixel(32, 32)
	return Vector3(c.r, c.g, c.b) * 2.0 - Vector3.ONE


func _normal_for(texel: Vector3) -> Vector3:
	var m := _material("shader_type spatial;\nuniform vec3 texel;\nvoid fragment() { ALBEDO = vec3(1.0); NORMAL_MAP = texel; }\nvoid light() { DIFFUSE_LIGHT = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz * 0.5 + 0.5; }\n")
	m.set_shader_parameter("texel", texel)
	return await _center_vector(m)


func _check_normal_map() -> void:
	var tolerance := 2e-3
	var flat := await _normal_for(Vector3(0.5, 0.5, 1.0))
	var red := await _normal_for(Vector3(0.75, 0.5, 1.0))
	var green := await _normal_for(Vector3(0.5, 0.75, 1.0))
	var green_low := await _normal_for(Vector3(0.5, 0.25, 1.0))
	var no_blue := await _normal_for(Vector3(0.75, 0.5, 0.0))
	var c := sqrt(0.75)
	_expect(flat.distance_to(Vector3.UP) < tolerance, "NORMAL_MAP (0.5, 0.5, 1) -> %s (up)" % flat)
	_expect(red.distance_to(Vector3(0.5, c, 0.0)) < tolerance, "red 0.75 -> %s: toward +x (TANGENT, +u)" % red)
	_expect(green.distance_to(Vector3(0.0, c, -0.5)) < tolerance and green_low.distance_to(Vector3(0.0, c, 0.5)) < tolerance, "green 0.75 -> %s, 0.25 -> %s: toward -z (BINORMAL, top of the image)" % [green, green_low])
	_expect(no_blue.distance_to(red) < tolerance, "blue is ignored: (0.75, 0.5, 0) -> %s" % no_blue)
	var tangent := await _center_vector(_material("shader_type spatial;\nrender_mode unshaded;\nvoid fragment() { ALBEDO = (INV_VIEW_MATRIX * vec4(TANGENT, 0.0)).xyz * 0.5 + 0.5; }\n"))
	var binormal := await _center_vector(_material("shader_type spatial;\nrender_mode unshaded;\nvoid fragment() { ALBEDO = (INV_VIEW_MATRIX * vec4(BINORMAL, 0.0)).xyz * 0.5 + 0.5; }\n"))
	_expect(tangent.distance_to(Vector3.RIGHT) < tolerance and binormal.distance_to(Vector3.FORWARD) < tolerance, "TANGENT %s (+x), BINORMAL %s (-z)" % [tangent, binormal])
	var arrays := (_quad.mesh as PlaneMesh).get_mesh_arrays()
	var t: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT]
	var frame := TangentFrame.tbn(Vector3.UP, Vector4(t[0], t[1], t[2], t[3]))
	_expect((frame * Vector3(0.5, 0.0, c)).distance_to(red) < tolerance and (frame * Vector3(0.0, 0.5, c)).distance_to(green) < tolerance, "TangentFrame.tbn() reproduces the rendered normals")


func _check_noise() -> void:
	# A QuadMesh facing +z, seen from +z with +y up: u runs to the right of
	# the image and v down it, so pixel (i, j) has UV ((i + 0.5) / 64,
	# (j + 0.5) / 64).
	var quad := QuadMesh.new()
	quad.size = Vector2(2, 2)
	_quad.mesh = quad
	_camera.look_at_from_position(Vector3(0, 0, 10), Vector3.ZERO, Vector3.UP)
	var code := """shader_type spatial;
render_mode unshaded;
#include "res://shaders/detail/detail_noise.gdshaderinc"
void fragment() {
	vec2 q = (UV * 2.0 - 1.0) * 3.2 + vec2(0.0137, 0.0071);
	vec4 h = detail_fbm(q, 0.0);
	ALBEDO = vec3(h.x / 0.05 * 0.25 + 0.5, h.y * 0.25 + 0.5, h.z * 0.25 + 0.5);
}
"""
	for period in [0, 4]:
		var m := _material(code)
		m.set_shader_parameter("detail_period_cells", period)
		_quad.material_override = m
		for k in 4:
			await process_frame
		var image := _viewport.get_texture().get_image()
		var p := NormalDetail.Params.new()
		p.period_cells = period
		var worst_h := 0.0
		var worst_g := 0.0
		for j in 64:
			for i in 64:
				var qx := ((i + 0.5) / 64.0 * 2.0 - 1.0) * 3.2 + 0.0137
				var qy := ((j + 0.5) / 64.0 * 2.0 - 1.0) * 3.2 + 0.0071
				var cpu := NormalDetail.fbm(qx, qy, p)
				var color := image.get_pixel(i, j)
				worst_h = maxf(worst_h, absf((color.r - 0.5) / 0.25 * 0.05 - cpu[0]))
				worst_g = maxf(worst_g, maxf(absf((color.g - 0.5) / 0.25 - cpu[1]), absf((color.b - 0.5) / 0.25 - cpu[2])))
		_expect(worst_h < 3e-4 and worst_g < 6e-3, "period %d: GPU detail_fbm = NormalDetail.fbm at 4096 points (worst height %.5f m, worst gradient %.4f)" % [period, worst_h, worst_g])


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("FAIL: " + message)
	else:
		print("ok    " + message)
