// stream_water.gdshader
//
// Lesson 25. The surface of the stream: ripples carried by the flow with
// the two-phase flow-map technique, foam carried by the CPU, and the
// shallow edges faded by the water's depth.
//
// How this file relates to the others:
//   src/water/stream_surface.gd   StreamSurface builds the mesh (a strip
//                                 along the stream, flat across) and sets
//                                 the textures and the stream's grid below
//   src/water/foam_field.gd       FoamField writes channel_map (velocity,
//                                 wet weight, distance to stones) once and
//                                 foam_map (foam density, source) after
//                                 every foam step
//   src/water/surface_flow.gd     Lesson 24's flow map: sheet_flow_map
//                                 (−∇h of the bed), used by technique 3
//   src/water/flow_phases.gd      FlowPhases: the same phase and weight
//                                 formulas in GDScript, for the tests
//   data/water/stream_water_material.tres   the uniform values
//   assets/textures/tex_water_ripple_normal.png   the ripple normal map
//                                 (tools/bake_normal_map.py, 2 m tile)
//   shaders/lighting/custom_light.gdshaderinc   Lesson 17's light(),
//                                 included at the end; the material sets
//                                 light_model 3 (GGX) and light_f0 0.02
//
// ---------------------------------------------------------------------------
// The problem
// ---------------------------------------------------------------------------
// Q: How can a still mesh look like moving water?
// A: The mesh never moves. What moves is the normal: the fragment shader
//    reads a ripple normal map at a texture coordinate that changes with
//    time, and the lighting follows the normal. If the coordinate moved
//    the same way everywhere (uv + u t), the ripples would slide like a
//    conveyor belt. Water moves at a different velocity u(p) at every
//    point: fast in the middle, slow at the banks, turning in a bend.
//
// Q: Why not use uv − u(p) t with the local velocity?
// A: Try it on paper (README P3). Two neighboring pixels with velocities
//    differing by Δu read texture points that drift apart by Δu t. After
//    a few seconds the pattern is stretched without limit, and in a bend
//    it shears into streaks. The pattern must be reset before the
//    stretching shows, and the reset must be hidden.
//
// Q: How is the reset hidden?
// A: Two copies of the pattern, each carried for one period T and then
//    restarted, half a period apart (Vlachos, "Water Flow in Portal 2",
//    2010). Each copy fades out as its restart approaches:
//
//      phase_0 = fract(t/T)          phase_1 = fract(t/T + 1/2)
//      w_0 = 1 − |2 phase_0 − 1|     w_1 = 1 − w_0
//
//      w_0:  0 ──── 1 ──── 0 ──── 1 ──── 0       (a triangle wave)
//      w_1:  1 ──── 0 ──── 1 ──── 0 ──── 1
//            t=0   T/2     T    3T/2    2T
//
//    Copy 0 restarts at t = 0, T, 2T ..., the moments where w_0 = 0, so its
//    jump is invisible; copy 1 restarts at T/2, 3T/2 ... where w_1 = 0.
//    w_0 + w_1 = 1 at every moment.
//
// Q: How far is a copy carried?
// A: Copy k reads the map at p − u τ_k with τ_k = (phase_k − 1/2) T, which
//    runs from −T/2 to +T/2 (README P3: centering halves the worst
//    stretch and puts it where the copy's weight is 0).
//
// Q: Where does u come from?
// A: Inside the stream from channel_map: the speed U(s) of the channel
//    (Manning's formula from the water level's slope) along the stream's
//    direction. Technique 3 reads Lesson 24's flow map instead: −∇h of the
//    bed, the direction a thin sheet of rain water takes. Across a valley
//    floor that field points toward the middle, which a stream with a
//    level surface does not do (README P2, O3).
// ---------------------------------------------------------------------------

shader_type spatial;
render_mode blend_mix, cull_back, depth_draw_opaque;

// What the pixel shows: 0 lit, 1 flow, 2 phase weights, 3 stretch
// checkers, 4 foam, 5 depth (StreamSurface.WaterView).
uniform int water_view : hint_range(0, 5) = 0;
// 0 two phases, 1 one phase, 2 still, 3 two phases on the sheet flow
// (StreamSurface.Technique).
uniform int flow_technique : hint_range(0, 3) = 0;

group_uniforms flow;
// The period T of one copy, seconds. README P3 derives a bound from the
// largest velocity gradient; tools/flowing_water.sh phases measures it.
// Q: Why do the default values divide 3600?
// A: Godot's TIME starts again from 0 after 3600 s (the project setting
//    rendering/limits/time/time_rollover_secs). If T divides 3600, the
//    phases do not jump at the rollover.
uniform float flow_period : hint_range(0.1, 10.0) = 1.2;
// Meters of water surface per tile of the ripple map.
uniform float ripple_tile_meters : hint_range(0.1, 10.0) = 2.0;
// Multiplies the ripple slopes. 0 is a mirror.
uniform float ripple_strength : hint_range(0.0, 4.0) = 1.0;
// Divide the blended slopes by √(w_0² + w_1²) (README P4).
uniform bool preserve_contrast = true;
uniform sampler2D ripple_normal : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;

group_uniforms channel;
// Written by StreamSurface from FoamField: one texel per grid node.
// channel_map: R, G velocity (FlowMap's bytes, range channel_max_speed),
//              B wet weight, A distance to a stone / rock_meters.
// foam_map:    R foam density, G foam source.
uniform sampler2D channel_map : filter_linear, repeat_disable;
uniform sampler2D foam_map : filter_linear, repeat_disable;
uniform vec2 stream_origin = vec2(0.0);
uniform vec2 stream_extent = vec2(1.0);
uniform vec2 stream_texels = vec2(2.0);
uniform float channel_max_speed = 2.5;

group_uniforms sheet;
// Lesson 24's flow map over the whole terrain and its range.
uniform sampler2D sheet_flow_map : filter_linear, repeat_disable;
uniform float sheet_max_slope = 1.0;
uniform float terrain_extent = 128.0;
// Speed of sheet flow per unit of slope, m/s.
uniform float sheet_speed_per_slope = 10.0;

group_uniforms water;
// Light absorbed per meter of water traveled (Beer–Lambert), 1/m.
uniform float absorption : hint_range(0.0, 20.0) = 2.5;
// The color of the light the water scatters back.
uniform vec3 water_color : source_color = vec3(0.05, 0.12, 0.11);
// Depth over which the edge fades in, m.
uniform float edge_fade_meters : hint_range(0.001, 1.0) = 0.12;
uniform float water_roughness : hint_range(0.0, 1.0) = 0.05;
// Built-in reflections (sky, ambient): f0 = 0.16 · SPECULAR², Lesson 17.
// 0.354 gives f0 = 0.02, water's reflectance at normal incidence.
uniform float water_specular : hint_range(0.0, 1.0) = 0.354;

group_uniforms foam;
uniform vec3 foam_color : source_color = vec3(0.86, 0.88, 0.86);
uniform float foam_strength : hint_range(0.0, 4.0) = 1.4;
// The foam shows where the ripple slope exceeds this; foam follows the
// carried ripples (README section 3.6).
uniform float foam_crest_slope : hint_range(0.0, 1.0) = 0.12;
// Width of the ring of foam at a stone, as a fraction of rock_meters.
uniform float rock_ring : hint_range(0.0, 1.0) = 0.35;
group_uniforms;

varying vec3 local_position;
varying float water_depth;


void vertex() {
	// Q: Why the mesh's own (model) coordinates and not world coordinates?
	// A: StreamSurface writes the mesh in the Terrain's coordinates and
	//    gives it the Terrain's transform. Every texture here is laid out in
	//    Terrain coordinates (Lesson 24's flow map, the stream's grid), so
	//    VERTEX in model space is the right lookup even if the Terrain is
	//    moved.
	local_position = VERTEX;
	// UV2.x = water level − bed height at the vertex (negative under the
	// banks). Interpolated across each triangle: piecewise linear.
	water_depth = UV2.x;
}


// The (R, G) bytes of FlowMap's encoding back to a vector:
// v = (byte − 128) / 127 · range, byte = texel · 255.
vec2 decode_velocity(vec2 texel_rg, float range) {
	return (texel_rg * 255.0 - 128.0) / 127.0 * range;
}


// Texture coordinates of a point on the stream's grid: node (i, j) at
// origin + (i, j) · spacing must land on the center of texel (i, j),
// (i + 0.5) / texels.
vec2 stream_uv(vec2 xz) {
	return ((xz - stream_origin) / stream_extent * (stream_texels - 1.0) + 0.5) / stream_texels;
}


// The slope of the ripple map at a texture coordinate, as (∂/∂u, ∂/∂v) of
// a height: the map stores a unit normal n; the height's gradient is
// −n.xy / n.z in the map's frame.
//
// Q: Why blend slopes and not normals?
// A: A normal is a direction; the mean of two directions depends on how
//    long the vectors are, and renormalizing tilts the result. Slopes are
//    derivatives of heights, and the derivative of a weighted sum of two
//    heights is the weighted sum of their slopes: exact (README P4).
//
// Q: Which way does green point?
// A: Toward the top of the image, which is decreasing v (Lesson 20's
//    measurement of Godot's NORMAL_MAP convention). With u = x and v = z,
//    green points to −z, so the slope along +z is +n.y / n.z.
vec2 ripple_slope(vec2 uv) {
	vec3 texel = texture(ripple_normal, uv).rgb;
	vec2 xy = texel.rg * 2.0 - 1.0;
	float z = sqrt(max(1.0 - dot(xy, xy), 1e-4));
	return vec2(-xy.x, xy.y) / z;
}


void fragment() {
	vec2 xz = local_position.xz;
	vec4 channel = texture(channel_map, stream_uv(xz));

	// --- 1. The velocity u at this pixel, m/s -----------------------------
	vec2 u = decode_velocity(channel.rg, channel_max_speed);
	if (flow_technique == 3) {
		// Lesson 24's map: texel (i, j) covers x0 + iΔ to x0 + (i + 1)Δ, so
		// uv = (x − x0) / size, x0 = −size / 2 (flow_map.gd's header).
		vec2 sheet_uv = (xz + 0.5 * terrain_extent) / terrain_extent;
		vec2 slope = decode_velocity(texture(sheet_flow_map, sheet_uv).rg, sheet_max_slope);
		u = slope * sheet_speed_per_slope;
		float speed = length(u);
		if (speed > channel_max_speed) {
			u *= channel_max_speed / speed;
		}
	}
	if (flow_technique == 2) {
		u = vec2(0.0);
	}

	// --- 2. Two phases ----------------------------------------------------
	float phase0 = fract(TIME / flow_period);
	float phase1 = fract(TIME / flow_period + 0.5);
	float w0 = 1.0 - abs(2.0 * phase0 - 1.0);
	float w1 = 1.0 - w0;
	if (flow_technique == 1) {
		// One copy only, at full weight: its restart once per period is a
		// visible jump (README O2).
		w0 = 1.0;
		w1 = 0.0;
	}
	// Where each copy reads the map: p − u τ, τ = (phase − 1/2) T, in tiles.
	// The second copy is shifted by an arbitrary fraction of a tile so the
	// two copies show different ripples; otherwise, at the moment both
	// read the same point, they would add up to one pattern twice.
	vec2 uv0 = (xz - u * (phase0 - 0.5) * flow_period) / ripple_tile_meters;
	vec2 uv1 = (xz - u * (phase1 - 0.5) * flow_period) / ripple_tile_meters + vec2(0.37, 0.61);

	// --- 3. Blend the slopes ----------------------------------------------
	vec2 slope = w0 * ripple_slope(uv0) + w1 * ripple_slope(uv1);
	if (preserve_contrast) {
		// Q: What does this division fix?
		// A: Two independent ripple patterns weighted (1/2, 1/2) add to a
		//    pattern only 1/√2 as rough as one (README P4). Without the
		//    division the surface goes flat twice per period: a pulse at
		//    2/T Hz that the eye catches.
		slope /= max(sqrt(w0 * w0 + w1 * w1), 1e-3);
	}
	slope *= ripple_strength;

	// --- 4. The normal, in world space, then in view space -----------------
	// A height surface with slope (s_x, s_z) has the upward normal
	// (−s_x, 1, −s_z) (Lesson 01 P3). The strip is flat (normal +y), so
	// no tangent frame is needed: the map's u and v are world x and z.
	// Q: What about a Terrain node that is rotated?
	// A: MODEL_MATRIX takes the normal from the mesh's coordinates to the
	//    world; VIEW_MATRIX from the world to the camera (Lesson 03).
	vec3 model_normal = normalize(vec3(-slope.x, 1.0, -slope.y));
	vec3 world_normal = normalize((MODEL_MATRIX * vec4(model_normal, 0.0)).xyz);
	NORMAL = normalize((VIEW_MATRIX * vec4(world_normal, 0.0)).xyz);

	// --- 5. Foam ----------------------------------------------------------
	// foam_map.r: the density FoamField carries down the stream on the CPU.
	// The density is smooth (0.5 m texels); the ripples break it up: foam
	// shows on the steeper parts of the carried ripple pattern, so it moves
	// with the water between two CPU steps.
	vec2 foam_texel = texture(foam_map, stream_uv(xz)).rg;
	float crest = smoothstep(foam_crest_slope, 2.0 * foam_crest_slope, length(slope));
	// channel.a = distance to the nearest stone / rock_meters: a thin ring
	// where the water meets the rock.
	float ring = 1.0 - smoothstep(0.0, rock_ring, channel.a);
	float foam = clamp(foam_texel.r * foam_strength * (0.35 + 0.65 * crest) + ring, 0.0, 1.0);

	// --- 6. Depth: how much of the bed shows through ----------------------
	// Q: How much light survives the way down to the bed and back up?
	// A: Beer–Lambert: through a length L of water a fraction e^(−α L)
	//    survives. Seen at an angle, the way through a layer of depth d is
	//    longer: L ≈ 2 d / cos θ, θ between the view ray and the vertical
	//    (down to the bed and back; README P9).
	// Q: Does the ray not bend where it enters the water?
	// A: It does. Snell's law, sin θ_w = sin θ / 1.33, turns it steeper:
	//    at θ = 60° in air, θ_w = 40.6° in the water, and the true path is
	//    2 d / cos θ_w = 2.63 d instead of 2 d / cos θ = 4 d. This shader
	//    keeps the air angle θ, a simplification: the water turns opaque
	//    toward the horizon sooner than real water (at 60°, with α = 2.5 /m
	//    and d = 0.27 m, 0.067 of the light comes back instead of 0.17).
	//    Toward the horizon the Fresnel term below takes over the pixel in
	//    any case (0.40 at 80°).
	vec3 world_view = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	float cos_view = max(abs(world_view.y), 0.15);
	float depth = max(water_depth, 0.0);
	float transmitted = exp(-absorption * 2.0 * depth / cos_view);
	// Q: Why add a Fresnel term to the alpha?
	// A: The pixel's color is blended over the bed with ALPHA. The water's
	//    own contribution has two parts: the reflection (fraction F,
	//    Schlick's approximation with f0 = 0.02) and the light scattered
	//    inside the water ((1 − F)(1 − e^(−αL))). Without F, shallow water
	//    would lose its sky reflection at grazing angles, where a real
	//    stream is a mirror.
	float cos_normal = clamp(dot(world_normal, world_view), 0.0, 1.0);
	float fresnel = 0.02 + 0.98 * pow(1.0 - cos_normal, 5.0);
	float edge = smoothstep(0.0, edge_fade_meters, water_depth);
	float alpha = edge * clamp(fresnel + (1.0 - fresnel) * (1.0 - transmitted), 0.0, 1.0);

	ALBEDO = mix(water_color, foam_color, foam);
	ROUGHNESS = mix(water_roughness, 0.7, foam);
	METALLIC = 0.0;
	SPECULAR = water_specular;
	ALPHA = clamp(max(alpha, foam * edge), 0.0, 1.0);

	// --- 7. Debug views (unlit colors through EMISSION) --------------------
	if (water_view != 0) {
		vec3 c = vec3(0.0);
		if (water_view == 1) {
			// Hue from the direction, brightness from the speed.
			float angle = atan(u.y, u.x) / 6.2831853 + 0.5;
			vec3 hue = clamp(abs(fract(angle + vec3(0.0, 2.0 / 3.0, 1.0 / 3.0)) * 6.0 - 3.0) - 1.0, 0.0, 1.0);
			c = hue * clamp(length(u) / channel_max_speed, 0.0, 1.0);
		} else if (water_view == 2) {
			c = vec3(w0, w1, 0.0);
		} else if (water_view == 3) {
			// Checkers of 1/4 tile carried by each copy, blended by weight:
			// where u varies, the squares of each copy shear and stretch.
			vec2 a = step(0.5, fract(uv0 * 4.0));
			vec2 b = step(0.5, fract(uv1 * 4.0));
			float ca = abs(a.x - a.y);
			float cb = abs(b.x - b.y);
			c = vec3(w0 * ca + w1 * cb);
		} else if (water_view == 4) {
			c = vec3(foam_texel.r) + vec3(0.6, 0.0, 0.0) * foam_texel.g + vec3(0.0, 0.0, 0.8) * ring;
		} else {
			// Depth: yellow at 0 m to blue at 0.6 m, a dark contour every
			// 0.1 m (Lesson 03's fract + fwidth lines); red under the banks.
			float t = clamp(water_depth / 0.6, 0.0, 1.0);
			c = mix(vec3(0.9, 0.7, 0.1), vec3(0.02, 0.08, 0.5), t);
			float band = fract(water_depth / 0.1);
			float line_width = fwidth(water_depth / 0.1);
			float contour = 1.0 - smoothstep(0.0, 1.5 * line_width, min(band, 1.0 - band));
			c *= 1.0 - 0.8 * contour;
			if (water_depth < 0.0) {
				c = vec3(0.6, 0.0, 0.0);
			}
		}
		ALBEDO = vec3(0.0);
		ROUGHNESS = 1.0;
		SPECULAR = 0.0;
		EMISSION = c;
		ALPHA = 1.0;
	}
}

#include "res://shaders/lighting/custom_light.gdshaderinc"
