// Lesson 26: the plants' surface. One shader draws grass tufts, the
// L-system scrub and the colonized trees.
//
// How the files relate:
//   src/plants/plant_mesher.gd  writes the vertex data this shader reads
//                               (its header lists the encoding)
//   src/plants/plant_field.gd   draws the meshes with MultiMeshInstance3D
//                               and fills each instance's color and custom
//                               data; it works on a copy of
//                               data/plants/plant_material.tres and sets
//                               plant_view (key Home)
//   Lesson 27                   adds the wind: it will move VERTEX in
//                               vertex() using the same inputs that the
//                               debug views below display
//
// Q: What does one instance of a MultiMesh give the shader?
// A: Three things per instance, all set by PlantField:
//      MODEL_MATRIX     the instance's transform (position, yaw, scale),
//                       applied by Godot before the vertex reaches the
//                       screen; VERTEX in vertex() is still in the plant's
//                       own coordinates
//      COLOR            the vertex color multiplied by the instance color
//                       (Godot does the multiplication; measured in
//                       Lesson 26 O7). Its alpha marks thin cards (1:
//                       leaves and blades) against bark (0).
//      INSTANCE_CUSTOM  four free numbers: (phase, moisture, scale, 0).
//                       phase is a random number in [0, 1) per plant, so
//                       that plants of one field do not move in step
//                       (Lesson 27); moisture is the placement rules'
//                       moisture at the plant (0 dry .. 1 wet).
//
// Q: Why are the vertex data passed through varyings when the debug views
//    only need them in fragment()?
// A: CUSTOM0 and INSTANCE_CUSTOM exist in vertex() only: in fragment()
//    the compiler reports "Unknown identifier" (measured on Godot 4.6.2).
//    A varying carries a value from vertex() to fragment(), interpolated
//    across the triangle. UV2 can be read in fragment() too; it goes
//    through the varying `weights` only so that every view reads its
//    input the same way.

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

void vertex() {
	weights = UV2;
	order = CUSTOM0.w;
	instance_data = INSTANCE_CUSTOM.xy;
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
}
