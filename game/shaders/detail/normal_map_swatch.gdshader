// normal_map_swatch.gdshader
//
// Lesson 20. A normal map applied the usual way: through the mesh's
// texture coordinates and tangents, with Godot's NORMAL_MAP. Drawn on the
// right and middle swatch spheres of the Lesson 20 scene as seen from the
// start view (Swatches/NormalMap and Swatches/NormalMapFlipped), beside
// the triplanar swatch, to show the convention the triplanar shader has
// to reproduce by hand.
//
// How this file relates to the others:
//   data/debug/swatch_normal_map_material.tres       flip_green false
//   data/debug/swatch_normal_map_flipped_material.tres flip_green true
//   assets/textures/tex_dome_test_normal.png         the map (domes),
//                                                    written by
//                                                    tools/bake_normal_map.py
//   SphereMesh                                       supplies UV, TANGENT
//                                                    and the binormal sign
//
// ---------------------------------------------------------------------------
// What NORMAL_MAP does (Godot 4.6.2, measured in README section 3.2 and
// visible in the scene shader's source)
// ---------------------------------------------------------------------------
// Q: What happens to the value written to NORMAL_MAP?
// A: After fragment(), Godot runs
//        xy = NORMAL_MAP.xy * 2 - 1
//        z  = sqrt(1 - x^2 - y^2)          (blue is ignored)
//        NORMAL = normalize(mix(NORMAL, TANGENT x + BINORMAL y + NORMAL z,
//                               NORMAL_MAP_DEPTH))
//    TANGENT points where u increases, BINORMAL where v decreases (up the
//    image). The tangent-space vector (x, y, z) is written in the basis
//    (TANGENT, BINORMAL, NORMAL): a change of basis.
//
// Q: What does flip_green show?
// A: A map made for the other convention (DirectX: green points down
//    the image). Every bump then tilts the wrong way along v: lit from the
//    side the domes still look like domes, but lit from above or below
//    they look like dents, while the left/right shading stays correct.
// ---------------------------------------------------------------------------

shader_type spatial;

uniform sampler2D normal_texture : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
// Tiles of the map around the sphere (u) and from pole to pole (v).
// A SphereMesh's u runs around the equator (length 2 pi r) and v from pole
// to pole (pi r), so (2k, k) keeps the tiles square at the equator.
uniform vec2 uv_scale = vec2(4.0, 2.0);
uniform bool flip_green = false;
uniform float normal_depth : hint_range(0.0, 2.0) = 1.0;
uniform vec3 albedo : source_color = vec3(0.64, 0.56, 0.47);

void fragment() {
	ALBEDO = albedo;
	ROUGHNESS = 0.92;
	vec3 texel = texture(normal_texture, UV * uv_scale).rgb;
	if (flip_green) {
		texel.g = 1.0 - texel.g;
	}
	NORMAL_MAP = texel;
	NORMAL_MAP_DEPTH = normal_depth;
}
