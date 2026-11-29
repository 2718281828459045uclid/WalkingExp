// rock_detail.gdshader
//
// Lesson 20. The weathered rock of Lesson 09 with procedural normal
// detail: small relief that the mesh does not have, drawn by bending the
// normal per pixel.
//
// How this file relates to the others:
//   shaders/rock_weathering.gdshader        Lesson 09; this file repeats its
//                                           color rules and uniforms line for
//                                           line (tests/test_20_normal_detail.gd
//                                           compares the uniform lists and
//                                           defaults), so the U key and
//                                           Lesson 17's lit copies keep working
//   shaders/detail/detail_noise.gdshaderinc the height function (fBm) and its
//                                           gradient, analytic or by finite
//                                           differences
//   shaders/detail/triplanar_normals.gdshaderinc
//                                           triplanar weights, the bump's
//                                           tangent normal, the four blends
//   data/rocks/detail_rock_material.tres    the ShaderMaterial on the boulders,
//                                           the climbing face and the gallery
//                                           rocks of the Lesson 20 scene
//   src/render/detail_normal_switch.gd      DetailNormalSwitch writes
//                                           detail_source, detail_blend,
//                                           detail_view and detail_filter
//                                           (keys [ ] ' \)
//   src/render/lit_shader.gd                Lesson 17 appends its light() to
//                                           this shader as to any other (F5):
//                                           light() receives the bent NORMAL
//
// ---------------------------------------------------------------------------
// What changes against Lesson 09
// ---------------------------------------------------------------------------
// Q: What does fragment() write that Lesson 09's did not?
// A: NORMAL. Godot lights a pixel with whatever NORMAL fragment() leaves
//    behind (Lesson 01 O3: to the renderer a normal is an input). The
//    mesh, its silhouette, its collision and its shadow are unchanged.
//
// Q: Why does the shadow not follow the bent normal?
// A: Godot's shadow lookup offsets the sample point along the geometric
//    normal (normal bias, Lesson 18) and compares depths of the real
//    triangles. Bent normals change how bright a lit pixel is, not
//    whether it is in shadow. A detail normal that faces the sun inside a
//    shadow stays dark; a detail normal that faces away from the sun on a
//    lit face goes dark by N.L alone, without casting a shadow anywhere.
//
// Q: Which normal decides the color rules (dust on top)?
// A: The geometric one, as in Lesson 09: the color rules use the
//    interpolated world_normal, line for line. Dust collects on surfaces
//    that face up at the scale of centimeters and more; the bump's slopes
//    are too small to change where it holds.
// ---------------------------------------------------------------------------

shader_type spatial;

#include "res://shaders/detail/detail_noise.gdshaderinc"
#include "res://shaders/detail/triplanar_normals.gdshaderinc"

// ------------------------------------------- Lesson 09 (unchanged rules) ----

uniform int curvature_view : hint_range(0, 3) = 0;
uniform vec3 base_color : source_color = vec3(0.64, 0.56, 0.47);
uniform vec3 worn_color : source_color = vec3(0.86, 0.80, 0.70);
uniform vec3 cavity_color : source_color = vec3(0.30, 0.27, 0.20);
uniform vec3 dust_color : source_color = vec3(0.74, 0.62, 0.46);
uniform float wear_start = 0.9;
uniform float wear_full = 2.0;
uniform float cavity_start = 0.2;
uniform float cavity_full = -1.0;
uniform float dust_facing = 0.75;
uniform float dust_amount = 0.35;
uniform float map_scale = 2.0;

// ------------------------------------------------------- Lesson 20 detail ----

// 0 = none (Lesson 09's look), 1 = procedural, analytic gradient,
// 2 = procedural, finite differences, 3 = baked normal map (texture).
uniform int detail_source : hint_range(0, 3) = 1;
// 0 = swizzle, 1 = UDN, 2 = whiteout, 3 = reoriented (RNM).
uniform int detail_blend : hint_range(0, 3) = 2;
// 0 = lit; 1 = detail normal as a color; 2 = triplanar weights;
// 3 = bump height; 4 = octaves evaluated; 5 = tilt of the detail normal
// against the mesh normal; 6 = angle between the finite-difference and the
// analytic normal.
uniform int detail_view : hint_range(0, 6) = 0;
// Triplanar weights (triplanar_weights()).
uniform float detail_sharpness : hint_range(1.0, 32.0) = 4.0;
uniform float detail_weight_offset : hint_range(0.0, 0.55) = 0.2;
// Gray scale of views 5 and 6: degrees that show as white.
uniform float detail_view_degrees : hint_range(0.01, 90.0) = 30.0;

// The baked map (tools/bake_normal_map.py) and the world size of one tile.
//
// Q: What do the hints do?
// A: hint_normal makes a missing texture read as the flat normal
//    (0.5, 0.5, 1) instead of white. repeat_enable tiles the map.
//    filter_linear_mipmap_anisotropic picks a mipmap level by the pixel's
//    footprint and averages along the footprint's long axis on grazing
//    surfaces: the texture's answer to the shimmer that detail_filter
//    answers for the procedural detail.
uniform sampler2D detail_normal_texture : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform float detail_texture_meters : hint_range(0.1, 20.0) = 3.2;

varying vec4 curvature;
varying vec3 world_normal;

void vertex() {
	curvature = CUSTOM0;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

vec3 diverging(float value, float s) {
	float t = clamp(value / s, -1.0, 1.0);
	vec3 white = vec3(0.9);
	return t < 0.0 ? mix(white, vec3(0.1, 0.25, 0.85), -t)
	               : mix(white, vec3(0.85, 0.15, 0.1), t);
}


// The detail of one projection: vec4(tangent normal, height).
// q is the point in the plane's coordinates, meters.
//
// Q: Why does the analytic branch return the height as well?
// A: For the height view (3). The finite-difference branch has it too;
//    the texture stores only normals, so its height reads 0.
vec4 projection_detail(vec2 q, float footprint, out float octaves) {
	octaves = 0.0;
	if (detail_source == 3) {
		vec2 uv = q / detail_texture_meters;
		vec3 texel = detail_filter ? texture(detail_normal_texture, uv).rgb
		                           : textureLod(detail_normal_texture, uv, 0.0).rgb;
		return vec4(unpack_normal(texel), 0.0);
	}
	vec4 h = detail_source == 2 ? detail_fbm_finite(q, footprint) : detail_fbm(q, footprint);
	octaves = h.w;
	return vec4(height_normal(h.yz), h.x);
}


void fragment() {
	float h_mean = curvature.x;
	float k_gauss = curvature.y;
	vec3 color = base_color;

	if (curvature_view == 0) {
		float wear = smoothstep(wear_start, wear_full, h_mean);
		float shelter = smoothstep(-cavity_start, -cavity_full, -h_mean);
		float up = smoothstep(dust_facing, 1.0, world_normal.y);
		color = mix(color, worn_color, wear);
		color = mix(color, cavity_color, shelter);
		color = mix(color, dust_color, up * dust_amount * (1.0 - wear));
	} else if (curvature_view == 1) {
		color = diverging(h_mean, map_scale);
	} else if (curvature_view == 2) {
		color = diverging(sign(k_gauss) * sqrt(abs(k_gauss)), map_scale);
	} else {
		color = world_normal * 0.5 + 0.5;
	}

	ALBEDO = color;
	ROUGHNESS = 0.92;

	// Without detail (source 0) NORMAL is left as the rasterizer interpolated it.
	if (detail_source != 0) {
		// Q: Why normalize again?
		// A: The rasterizer blends the three vertex normals across the
		//    triangle with linear weights; a blend of unit vectors is shorter than 1
		//    inside the triangle. The weights and the blends below assume
		//    unit length. (The color rules above use world_normal as it
		//    arrives, as Lesson 09 does.)
		vec3 n = normalize(world_normal);

		// Q: Where does the world position come from?
		// A: VERTEX in fragment() is the pixel's position in view space;
		//    INV_VIEW_MATRIX takes it back to world space. The detail lives in
		//    world space so that it has the same size on every rock, whatever
		//    the rock's node transform.
		vec3 p = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;

		// Q: What is the footprint?
		// A: How far the world position moves from this pixel to its right
		//    and lower neighbors: dFdx and dFdy are differences between
		//    neighboring pixels, computed by the GPU for every 2 x 2 block of
		//    pixels. The longer of the two is the size of the pixel on the
		//    surface, in meters.
		float footprint = max(length(dFdx(p)), length(dFdy(p)));

		vec3 weights = triplanar_weights(n, detail_sharpness, detail_weight_offset);
		vec4 along_x = vec4(0.0, 0.0, 1.0, 0.0);
		vec4 along_y = along_x;
		vec4 along_z = along_x;
		float octaves_x = 0.0;
		float octaves_y = 0.0;
		float octaves_z = 0.0;
		// Projections with weight 0 are skipped (triplanar_weights() offset).
		if (weights.x > 0.0) {
			along_x = projection_detail(p.zy, footprint, octaves_x);
		}
		if (weights.y > 0.0) {
			along_y = projection_detail(p.xz, footprint, octaves_y);
		}
		if (weights.z > 0.0) {
			along_z = projection_detail(p.xy, footprint, octaves_z);
		}
		vec3 detail_n = triplanar_blend(n, along_x.xyz, along_y.xyz, along_z.xyz, weights, detail_blend);

		if (detail_view != 0) {
			// Debug views: the color is the answer; no lighting.
			ALBEDO = vec3(0.0);
			ROUGHNESS = 1.0;
			SPECULAR = 0.0;
			if (detail_view == 1) {
				EMISSION = detail_n * 0.5 + 0.5;
			} else if (detail_view == 2) {
				EMISSION = weights;
			} else if (detail_view == 3) {
				float h = dot(weights, vec3(along_x.w, along_y.w, along_z.w));
				EMISSION = vec3(0.5 + 0.5 * h / max(detail_height_meters, 1e-6));
			} else if (detail_view == 4) {
				float octaves = max(octaves_x, max(octaves_y, octaves_z));
				EMISSION = vec3(octaves / float(max(detail_octaves, 1)));
			} else if (detail_view == 5) {
				float tilt = degrees(acos(clamp(dot(detail_n, n), -1.0, 1.0)));
				EMISSION = vec3(tilt / detail_view_degrees);
			} else {
				// Q: Why compute both gradients here?
				// A: To show where they disagree. The angle between the two
				//    normals isolates the finite-difference error, since both
				//    use the same height function, weights and blend.
				vec3 fx = height_normal(detail_fbm_finite(p.zy, footprint).yz);
				vec3 fy = height_normal(detail_fbm_finite(p.xz, footprint).yz);
				vec3 fz = height_normal(detail_fbm_finite(p.xy, footprint).yz);
				vec3 ax = height_normal(detail_fbm(p.zy, footprint).yz);
				vec3 ay = height_normal(detail_fbm(p.xz, footprint).yz);
				vec3 az = height_normal(detail_fbm(p.xy, footprint).yz);
				vec3 finite_n = triplanar_blend(n, fx, fy, fz, weights, detail_blend);
				vec3 analytic_n = triplanar_blend(n, ax, ay, az, weights, detail_blend);
				float angle = degrees(acos(clamp(dot(finite_n, analytic_n), -1.0, 1.0)));
				EMISSION = vec3(angle / detail_view_degrees);
			}
		}

		// Q: Why multiply by VIEW_MATRIX?
		// A: In fragment(), NORMAL is in view space (camera space). The detail
		//    normal was built in world space; mat3(VIEW_MATRIX) is the rotation
		//    from world to view space. A rotation keeps lengths and angles, so
		//    the normal needs no inverse transpose here (README P3).
		NORMAL = normalize((VIEW_MATRIX * vec4(detail_n, 0.0)).xyz);
	}
}
