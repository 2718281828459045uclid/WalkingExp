// Lesson 27: the plants of Lesson 26, bent by the scene's wind field.
//
// How the files relate:
//   shaders/plants/plant.gdshader   Lesson 26's shader. Its uniforms,
//                                   varyings, ramp(), band() and the whole
//                                   body of fragment() are copied here
//                                   unchanged (tests/test_27_wind_math.gd
//                                   compares them); this file adds the
//                                   wind in vertex() and three wind views.
//   shaders/wind/wind_field.gdshaderinc   the global wind (WindDriver sets
//                                   it every frame) and wind_response(),
//                                   the stateless oscillator
//   src/plants/plant_mesher.gd      the vertex encoding read below (UV2,
//                                   CUSTOM0, COLOR.a; its header)
//   src/plants/plant_field.gd       draws the plants with
//                                   MultiMeshInstance3D nodes and fills
//                                   INSTANCE_CUSTOM = (phase, moisture,
//                                   scale, 0); its material is a copy of
//                                   data/plants/plant_wind_material.tres
//                                   in the Lesson 27 scene
//   src/wind/swaying_plant_field.gd SwayingPlantField: sets the instance
//                                   uniforms wind_plant and wind_branch on every
//                                   MultiMeshInstance3D from its layer's
//                                   StemResponse; Shift+Delete sets
//                                   wind_view
//   src/wind/wind_math.gd           WindMath: the CPU copy of the bend
//                                   (WindMath.bend(), plant_frequency())
//
// What the vertex shader does to one vertex (README section 3.4):
//   1. Reads the local mean wind U at the plant's root and the plant's
//      natural frequency omega (layer value / scale, spread by the phase).
//   2. Plant bend: angle theta = theta_ref (|U| / S_ref)^2 * response, the
//      steady response of a damped oscillator to the gust waves.
//   3. Branch bend: the same at the branch's pivot (CUSTOM0.xyz), with a
//      higher frequency for higher orders (CUSTOM0.w); plus flutter on
//      leaves and blades (COLOR.a = 1).
//   4. Rotates the vertex about the branch's pivot by (branch angle) times
//      the branch weight (UV2.y), then about the root by theta times the
//      root weight (UV2.x). Both rotations turn about the horizontal axis
//      perpendicular to the wind, so the tips lean downwind.
// The normal turns with the vertex. The shadow pass runs the same vertex
// shader, so the shadows move with the plants.

shader_type spatial;

// Q: Why cull_disabled?
// A: Leaves and blades are single cards seen from both sides. Godot flips
//    the normal of a back face when culling is off (measured in Lesson 26
//    O7), so both sides are lit as facing the viewer. The tubes do not
//    need it, but one material serves all plants.
render_mode cull_disabled;

// 0 lit; 1 root weight (UV2.x); 2 branch weight (UV2.y); 3 branch order
// (CUSTOM0.w); 4 instance phase (INSTANCE_CUSTOM.x); 5 moisture
// (INSTANCE_CUSTOM.y).
uniform int plant_view : hint_range(0, 5) = 0;
// How much darker a plant is at its base than at its tips: a cheap stand-in
// for the light that the plant itself and its neighbors block near the
// ground (ambient occlusion).
uniform float base_darkening : hint_range(0.0, 1.0) = 0.45;
uniform float roughness : hint_range(0.0, 1.0) = 0.85;
// Light passing through thin leaves and blades, seen from the shaded side.
uniform vec3 translucency = vec3(0.18, 0.22, 0.08);

varying vec2 weights;   // (root weight, branch weight)
varying float order;
varying vec2 instance_data;   // (phase, moisture)

#include "res://shaders/wind/wind_field.gdshaderinc"

// Wind views, drawn as emitted color like Lesson 26's views. 0: off (the
// plant_view above applies); 1: gust factor 1 + g at the root (ramp over
// 0..2); 2: the plant's bend angle over wind_max_bend; 3: dynamic
// amplification of the plant (ramp over 0..2; above 1 near resonance).
uniform int wind_view : hint_range(0, 3) = 0;
// The wind speed at which a plant bends by its StemResponse.bend_degrees,
// m/s.
uniform float wind_reference_speed = 8.0;
// No bend beyond this angle, radians (69 degrees).
uniform float wind_max_bend = 1.2;
// Leaf and blade flutter frequencies, Hz (rounded to multiples of 1/64).
uniform float flutter_min_hz = 2.0;
uniform float flutter_max_hz = 6.0;

// Q: Why instance uniforms for the layer's stiffness?
// A: One material serves every plant (Lesson 26), so a material uniform
//    would give grass and trees the same stiffness. An instance uniform has
//    one value per node; PlantField draws each layer with its own
//    MultiMeshInstance3D nodes, and SwayingPlantField sets these values on
//    every node of a layer (measured on this machine: an instance uniform
//    reaches every instance of a MultiMesh). With the default 0 a plant
//    does not move.
// (omega rad/s at scale 1, damping ratio, bend rad at the reference speed,
//  frequency jitter)
instance uniform vec4 wind_plant = vec4(0.0);
// (branch frequency ratio, branch damping ratio, branch bend rad,
//  flutter rad)
instance uniform vec4 wind_branch = vec4(0.0);

// (gust factor 1 + g, |bend| / max bend, amplification) for the wind views.
varying vec3 wind_debug;

// Rotation of v about the unit axis k by the angle a (Rodrigues' formula):
// the part of v along k stays, the part across k turns in the plane
// perpendicular to k.
vec3 rotate_about(vec3 v, vec3 k, float a) {
	float c = cos(a);
	float s = sin(a);
	return v * c + cross(k, v) * s + k * dot(k, v) * (1.0 - c);
}

// A number in [0, 1) that differs between branches: from the pivot.
float pivot_hash(vec3 q) {
	return fract(sin(dot(q, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
}

void vertex() {
	weights = UV2;
	order = CUSTOM0.w;
	instance_data = INSTANCE_CUSTOM.xy;
	wind_debug = vec3(1.0, 0.0, 0.0);

	// Q: Which point decides the plant's wind?
	// A: The root, the instance's origin: the last column of MODEL_MATRIX.
	//    Every vertex of a plant computes the same value there; the GPU has
	//    no stage that runs once per instance, so the work is repeated, and
	//    tools/wind_gpu.sh measures what that costs.
	vec2 p = MODEL_MATRIX[3].xz;
	vec2 mean = wind_mean_velocity(p);
	float speed = length(mean);
	float omega = wind_plant.x / max(INSTANCE_CUSTOM.z, 0.05) * (1.0 + wind_plant.w * (2.0 * INSTANCE_CUSTOM.x - 1.0));
	if (speed > 1e-4 && omega > 0.0) {
		// (|U| / S_ref)^2: drag grows with the square of the speed.
		float s2 = (speed * speed) / (wind_reference_speed * wind_reference_speed);
		float response = wind_response(p, omega, wind_plant.y);
		float plant_angle = clamp(wind_plant.z * s2 * response, -wind_max_bend, wind_max_bend);

		// Q: In which coordinates does the rotation happen?
		// A: VERTEX is still in the plant's own coordinates (root at the
		//    origin, +y up along the plant); MODEL_MATRIX takes it to the
		//    world after this function. The wind direction is a world
		//    vector, so it is brought into plant coordinates first. The
		//    instance's basis is a rotation R times its scale s; its
		//    transpose is s R^T, the inverse rotation times s, and the
		//    normalization removes s.
		mat3 basis = mat3(MODEL_MATRIX);
		vec3 downwind = normalize(transpose(basis) * vec3(mean.x, 0.0, mean.y));
		// The axis about which "up" turns toward "downwind": up x downwind.
		vec3 axis = normalize(cross(vec3(0.0, 1.0, 0.0), downwind));

		// The branch: its own oscillator, at its pivot, faster for higher
		// orders (shorter, thinner branches are stiffer for their mass).
		vec3 pivot = CUSTOM0.xyz;
		vec2 q = (MODEL_MATRIX * vec4(pivot, 1.0)).xz;
		float omega_branch = omega * wind_branch.x * (1.0 + CUSTOM0.w);
		float branch_angle = clamp(wind_branch.z * s2 * wind_response(q, omega_branch, wind_branch.y), -wind_max_bend, wind_max_bend);

		// Q: What is flutter, and why no oscillator?
		// A: A leaf in a steady wind shakes at a few hertz because the flow
		//    behind it sheds vortices (a self-excited motion, README P9);
		//    it does not follow the slow gust waves. A sine per leaf, with
		//    a frequency and phase from the pivot, and an amplitude that
		//    grows with the local speed squared, stands in for it. COLOR.a
		//    is 1 on leaves and blades and 0 on bark (Lesson 26).
		float h = pivot_hash(pivot);
		float flutter_hz = round(mix(flutter_min_hz, flutter_max_hz, fract(h + INSTANCE_CUSTOM.x)) * 64.0) / 64.0;
		float local = 1.0 + wind_gust(q);
		float flutter = COLOR.a * wind_branch.w * s2 * local * local * sin(TAU * (flutter_hz * wind_time + h));

		// The branch turns about its pivot, then the whole plant about its
		// root (the order of a child transform before its parent's).
		float a_branch = (branch_angle + flutter) * UV2.y;
		vec3 v = pivot + rotate_about(VERTEX - pivot, axis, a_branch);
		vec3 n = rotate_about(NORMAL, axis, a_branch);
		// Q: Why scale the angle by the root weight instead of turning the
		//    plant as a rigid body?
		// A: A vertex at path fraction u turns by theta u. A point of a
		//    straight stem at height uL then moves sideways by about
		//    uL * theta u = theta L u^2: zero slope at the ground and the
		//    largest bend at the tip, the shape of a bent cantilever
		//    (README P6(c)). A rigid turn would tilt the stem at its base.
		float a_plant = plant_angle * UV2.x;
		VERTEX = rotate_about(v, axis, a_plant);
		NORMAL = rotate_about(n, axis, a_plant);

		// Q: Why compute the debug values only when a wind view is on?
		// A: wind_amplification() evaluates the gain of all eight waves once
		//    more, for every vertex. The condition reads a material uniform,
		//    the same for every vertex, so the GPU skips the whole block
		//    while the views are off.
		if (wind_view > 0) {
			wind_debug = vec3(1.0 + wind_gust(p), abs(plant_angle) / wind_max_bend, wind_amplification(omega, wind_plant.y));
		}
	}
}

// A ramp from dark blue through green to yellow, for values in [0, 1].
// Q: Why not plain gray?
// A: Equal steps of a single brightness are hard to tell apart in the
//    middle; a ramp that also changes hue makes 0.4 and 0.6 distinct.
vec3 ramp(float t) {
	t = clamp(t, 0.0, 1.0);
	vec3 a = vec3(0.05, 0.05, 0.35);
	vec3 b = vec3(0.10, 0.60, 0.30);
	vec3 c = vec3(0.98, 0.90, 0.15);
	return t < 0.5 ? mix(a, b, t * 2.0) : mix(b, c, t * 2.0 - 1.0);
}

// Distinct colors for small integers (branch orders 0, 1, 2, 3, ...).
vec3 band(float k) {
	vec3 colors[5] = vec3[5](vec3(0.55, 0.35, 0.20), vec3(0.90, 0.55, 0.10),
		vec3(0.30, 0.70, 0.25), vec3(0.20, 0.45, 0.90), vec3(0.85, 0.30, 0.75));
	return colors[clamp(int(round(k)), 0, 4)];
}

void fragment() {
	// FRAGMENT 26 BEGIN (Lesson 26's fragment(), unchanged)
	if (plant_view == 0) {
		// Q: Why multiply by mix(1 − base_darkening, 1, root weight)?
		// A: The root weight is 0 at the ground and 1 at the tips. Light
		//    from the sky reaches the outer twigs and the tips of blades
		//    more than the base, inside the tuft or the crown. Scaling
		//    the albedo by a ramp along the plant imitates that at no cost.
		ALBEDO = COLOR.rgb * mix(1.0 - base_darkening, 1.0, weights.x);
		ROUGHNESS = roughness;
		// BACKLIGHT is light that passes through a thin surface from
		// behind: Godot adds it on the side away from the light. Leaves and
		// blades are thin; bark is not. PlantMesher marks the thin cards
		// with COLOR.a = 1 and the bark with COLOR.a = 0 (the instance
		// color's alpha is 1, so the product keeps the mark).
		BACKLIGHT = translucency * COLOR.a;
	} else {
		// Debug views: the value is drawn as emitted light on black, so that
		// shading and the sun do not change the colors.
		vec3 c = vec3(0.0);
		if (plant_view == 1) {
			c = ramp(weights.x);
		} else if (plant_view == 2) {
			c = ramp(weights.y);
		} else if (plant_view == 3) {
			c = band(order);
		} else if (plant_view == 4) {
			c = ramp(instance_data.x);
		} else {
			c = ramp(instance_data.y);
		}
		ALBEDO = vec3(0.0);
		EMISSION = c;
	}
	// FRAGMENT 26 END
	// Wind views (Shift+Delete) cover the colors set above.
	if (wind_view > 0) {
		float t = wind_view == 1 ? 0.5 * wind_debug.x : (wind_view == 2 ? wind_debug.y : 0.5 * wind_debug.z);
		ALBEDO = vec3(0.0);
		BACKLIGHT = vec3(0.0);
		EMISSION = ramp(t);
	}
}
