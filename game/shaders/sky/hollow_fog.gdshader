// hollow_fog.gdshader - ground fog that pools in a hollow (Lesson 19).
//
// How this file relates to the others:
//   data/sky/hollow_fog_material.tres   the ShaderMaterial that uses it
//   scenes/lessons/19_sky_and_time_of_day.tscn
//                                       node HollowFog (a FogVolume, box
//                                       shape) over the hollow in front of
//                                       the climbing face
//   Environment (same scene)            volumetric_fog_enabled must be on;
//                                       key ; toggles it
//
// ---------------------------------------------------------------- the idea
// Godot's volumetric fog is a 3D grid of cells (froxels: frustum-aligned
// voxels) laid over the view frustum, from the camera out to
// Environment.volumetric_fog_length (64 m by default): about 64 cells
// across the screen (the project setting
// rendering/environment/volumetric_fog/volume_size, scaled by the aspect
// ratio) and 64 slices in depth (.../volume_depth).
// Each frame the engine:
//   1. asks every FogVolume, for each cell its box covers, how dense the
//      fog is there: the fog() function below writes DENSITY (extinction
//      per meter), ALBEDO (the color of the light it scatters) and
//      EMISSION (light it glows by itself);
//   2. lights every cell: directional lights (with their shadows), omni and
//      spot lights, and the ambient light, through the phase function set
//      by Environment.volumetric_fog_anisotropy (a Henyey-Greenstein g);
//   3. marches from the camera through the slices, accumulating
//      transmittance exp(-sum of density * step) and scattered light,
//      the same single-scattering sum as the sky shader, with the light's
//      own shadow map in place of the planet's shadow.
// Then every pixel looks up the slice at its depth. Fog is therefore cheap
// to change per cell (this function) and expensive to resolve (the grid),
// and its resolution is coarse: about 64 cells across the screen.
//
// The density this function writes adds to Environment.volumetric_fog_density
// (set to 0 in the Lesson 19 scene, so that only this volume has fog).
//
// Shape of the fog:
//   height   cold air collects in the low ground: the density is largest
//            at the hollow's floor and falls as exp(-(y - floor) / H), the
//            same law as the atmosphere's (with H = 0.8 m instead of 8 km).
//   edges    SDF is the signed distance to the box's surface (negative
//            inside); the density fades to 0 over the outer edge_meters so
//            that the box's faces do not show.
//   drift    a value noise in world space, moved by `wind` over TIME, makes
//            the fog patchy; noise_amount 0 makes it uniform.

shader_type fog;

// Extinction per meter at the hollow's floor. 1 / density is the distance
// over which the light falls to 1 / e: 1.5 per meter, 0.67 m.
uniform float density : hint_range(0.0, 8.0) = 1.5;
// World height of the hollow's floor, meters.
uniform float floor_height = -0.3;
// Height over which the density falls by the factor e, meters.
uniform float scale_height : hint_range(0.05, 5.0) = 0.8;
uniform float edge_meters : hint_range(0.01, 5.0) = 1.5;
uniform vec3 albedo : source_color = vec3(0.9, 0.92, 0.95);
uniform float noise_scale_meters = 3.0;
uniform float noise_amount : hint_range(0.0, 1.0) = 0.6;
// Drift of the noise, meters per second.
uniform vec3 wind = vec3(0.3, 0.0, 0.1);

// A hash: maps a lattice point to a pseudo-random number in [0, 1).
// Any function that scrambles its input well enough will do; this one
// (from the fract-sin family) is short and has no visible pattern at the
// scale of a fog grid cell.
float hash(vec3 p) {
	return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453);
}

// Value noise: random values at the integer lattice points, blended
// across each cube with a smooth weight 3u^2 - 2u^3 (zero slope at the
// lattice, so the cubes join without creases). Range [0, 1].
float value_noise(vec3 p) {
	vec3 i = floor(p);
	vec3 u = fract(p);
	u = u * u * (3.0 - 2.0 * u);
	float n000 = hash(i);
	float n100 = hash(i + vec3(1.0, 0.0, 0.0));
	float n010 = hash(i + vec3(0.0, 1.0, 0.0));
	float n110 = hash(i + vec3(1.0, 1.0, 0.0));
	float n001 = hash(i + vec3(0.0, 0.0, 1.0));
	float n101 = hash(i + vec3(1.0, 0.0, 1.0));
	float n011 = hash(i + vec3(0.0, 1.0, 1.0));
	float n111 = hash(i + vec3(1.0, 1.0, 1.0));
	return mix(
		mix(mix(n000, n100, u.x), mix(n010, n110, u.x), u.y),
		mix(mix(n001, n101, u.x), mix(n011, n111, u.x), u.y),
		u.z);
}

void fog() {
	// Height above the floor; below the floor (inside the terrain) the fog
	// is hidden by the ground anyway, so the density is held at its floor
	// value there.
	float height = max(WORLD_POSITION.y - floor_height, 0.0);
	float layer = exp(-height / scale_height);

	// SDF < 0 inside the box; -SDF is the distance to the nearest face.
	float edge = smoothstep(0.0, edge_meters, -SDF);

	// Two octaves of noise: a broad one and one at twice the frequency
	// with half the weight, normalized back to [0, 1].
	vec3 q = (WORLD_POSITION - wind * TIME) / noise_scale_meters;
	float n = (value_noise(q) + 0.5 * value_noise(2.0 * q + 17.0)) / 1.5;
	float patchiness = mix(1.0, n * 2.0, noise_amount);

	DENSITY = density * layer * edge * patchiness;
	ALBEDO = albedo;
}
