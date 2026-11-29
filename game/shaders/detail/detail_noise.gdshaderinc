// detail_noise.gdshaderinc
//
// Lesson 20. A height function for small-scale rock relief: fractal sums
// (fBm) of 2D gradient noise, with the gradient computed two ways:
// analytic (the chain rule, carried through every octave) and by central
// finite differences.
//
// How this file relates to the others:
//   shaders/detail/rock_detail.gdshader     includes this file; calls
//                                           detail_fbm() or
//                                           detail_fbm_finite() once per
//                                           triplanar projection
//   shaders/detail/triplanar_normals.gdshaderinc
//                                           turns the gradient into a
//                                           tangent-space normal and
//                                           blends three of them
//   src/render/normal_detail.gd             NormalDetail: the same hash,
//                                           noise and fBm in GDScript (tests
//                                           compare them with finite
//                                           differences)
//   tools/bake_normal_map.py                the same functions in Python;
//                                           bakes the periodic version into
//                                           a PNG normal map
// Change all three copies together.
//
// The functions read the uniforms declared at the top of this file, so
// a shader that includes it gets them as material parameters.
//
// ---------------------------------------------------------------------------
// The words of this file
// ---------------------------------------------------------------------------
// Q: What is "gradient noise"?
// A: A smooth random function built on a square grid (the lattice). At
//    every lattice corner sits a random unit vector g, the gradient there.
//    Each corner contributes the linear function g . (x - corner), which
//    is 0 at the corner and rises in the direction of g. Inside a cell the
//    four corner functions are blended with a smooth weight u(f). The
//    result is 0 at every corner, has slope g there, and wanders up and
//    down in between. Ken Perlin introduced it (1985) and revised the
//    blend (2002, "Improving Noise"); docs/references.md.
//
// Q: What is fBm?
// A: "Fractional Brownian motion": a sum of octaves of the same noise,
//    each at half the wavelength and `detail_gain` times the amplitude of
//    the previous one. Musicians know the construction: a tone with
//    partials at 1, 2, 4, 8 ... times the fundamental, each quieter. With
//    gain 0.5 the amplitude halves while the frequency doubles, so every
//    octave has the same slope (amplitude / wavelength): each one tilts
//    the normal as much as the first. With the default gain 0.6 each
//    octave is 1.2 times steeper than the one before, and the shortest
//    octave tilts the normal most (README P5). Either way the slope does
//    not converge as octaves are added, which is why the shader must
//    leave out the octaves a pixel cannot show (detail_octave_fade()).
//
// Q: Where do random numbers come from on a GPU?
// A: From a hash: a function that scrambles the bits of an integer so
//    that neighboring inputs give unrelated outputs. The same corner
//    always gets the same gradient, on every frame and on every machine.
//    detail_lowbias32() is Chris Wellons's "lowbias32" (2018): two
//    multiply-xorshift rounds on a 32-bit unsigned integer. Unsigned
//    multiplication wraps modulo 2^32, which is the point: the high bits
//    that fall off carry the scrambling.
// ---------------------------------------------------------------------------


// --------------------------------------------------------------- uniforms ----

// Height of the first octave, meters. The relief is a bump: the surface
// is imagined moved along its outward normal by h, without moving the
// mesh. Only the normal sees the bump.
uniform float detail_height_meters : hint_range(0.0, 0.2) = 0.05;
// Wavelength of the first octave (one lattice cell), meters.
uniform float detail_scale_meters : hint_range(0.01, 10.0) = 0.8;
// Number of octaves. Each halves the wavelength: 6 octaves from 0.8 m
// reach 0.025 m.
uniform int detail_octaves : hint_range(1, 10) = 6;
// Amplitude ratio between octaves. 0.5 keeps the slope per octave
// constant; above 0.5 the short octaves dominate the normal.
uniform float detail_gain : hint_range(0.0, 1.0) = 0.6;
// Lattice period of the first octave, in cells (0 = no period). With a
// period P the noise repeats every P * detail_scale_meters; octave k has
// period P * 2^k. tools/bake_normal_map.py bakes with period 4.
uniform int detail_period_cells : hint_range(0, 64) = 0;
// Step of the central differences in detail_fbm_finite(), meters.
uniform float detail_fd_step_meters : hint_range(0.00001, 0.05) = 0.002;
// Octave fading by the pixel's footprint (README section 3.5): an octave
// is at full strength when its wavelength covers detail_fade_end_pixels
// pixels or more, and absent below detail_fade_start_pixels.
uniform bool detail_filter = true;
uniform float detail_fade_start_pixels : hint_range(0.5, 16.0) = 2.0;
uniform float detail_fade_end_pixels : hint_range(0.5, 32.0) = 4.0;


// ------------------------------------------------------------------- hash ----

uint detail_lowbias32(uint x) {
	x ^= x >> 16u;
	x *= 0x7feb352du;
	x ^= x >> 15u;
	x *= 0x846ca68bu;
	x ^= x >> 16u;
	return x;
}


// One 32-bit random number per lattice corner and octave.
//
// Q: Why floor() in the wrap instead of GLSL's % operator?
// A: GLSL leaves % undefined for negative operands, and corners below
//    y = 0 have negative coordinates. c - P floor(c / P) is the
//    mathematical modulo for every sign, and the float division is exact
//    for integers of this size.
//
// Q: Why does uint(c.x) work for a negative c.x?
// A: GLSL converts int to uint by keeping the bit pattern (two's
//    complement): -1 becomes 4294967295. The GDScript and Python copies do
//    the same by masking with 0xFFFFFFFF.
uint detail_hash(ivec2 corner, uint seed, int period) {
	if (period > 0) {
		corner -= period * ivec2(floor(vec2(corner) / float(period)));
	}
	return detail_lowbias32(uint(corner.x) ^ detail_lowbias32(uint(corner.y) ^ detail_lowbias32(seed)));
}


// The random unit gradient at a corner: an angle in [0, 2 pi).
vec2 detail_corner_gradient(ivec2 corner, uint seed, int period) {
	float angle = float(detail_hash(corner, seed, period)) * (TAU / 4294967296.0);
	return vec2(cos(angle), sin(angle));
}


// ---------------------------------------------------------- one octave ----

// 2D gradient noise and its gradient, in lattice units.
// Returns vec3(n, dn/dx, dn/dy).
//
// Q: How is the gradient derived? (README P4 asks for it on paper.)
// A: Let f = x - floor(x) be the position in the cell and a, b, c, d the
//    corner values at (0,0), (1,0), (0,1), (1,1):
//        va = ga . f,           vb = gb . (f - (1,0)),
//        vc = gc . (f - (0,1)), vd = gd . (f - (1,1)).
//    The blend is bilinear in the weights u = u(f):
//        n = va + ux (vb - va) + uy (vc - va) + ux uy k,
//        k = va - vb - vc + vd.
//    Differentiate with the product rule. d(va)/dx = ga (each corner
//    function is linear), and d(ux)/dx = u'(fx), d(uy)/dx = 0. Both
//    components at once, as a 2-vector:
//        grad n = (dn/dx, dn/dy)
//               = ga + ux (gb - ga) + uy (gc - ga) + ux uy (ga - gb - gc + gd)
//                 + u'(f) * (uy k + (vb - va), ux k + (vc - va))
//    The first line is the blend of the corner slopes; the second is the
//    change of the blend weights themselves.
//
// Q: Why the quintic u(f) = 6f^5 - 15f^4 + 10f^3?
// A: u(0) = 0, u(1) = 1, and u', u'' vanish at both ends. With u' = 0 at
//    the cell walls the second line above vanishes there, and the
//    gradient is continuous across cells. With u'' = 0 the gradient's own
//    derivative (the curvature, which lighting shows as the change of the
//    normal) is continuous too. Perlin's original cubic 3f^2 - 2f^3 has
//    u'' = +-6 at the walls: the normals crease along the lattice lines.
vec3 detail_gradient_noise(vec2 x, uint seed, int period) {
	vec2 cell = floor(x);
	vec2 f = x - cell;
	ivec2 i = ivec2(cell);
	vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	vec2 du = 30.0 * f * f * (f * (f - 2.0) + 1.0);

	vec2 ga = detail_corner_gradient(i, seed, period);
	vec2 gb = detail_corner_gradient(i + ivec2(1, 0), seed, period);
	vec2 gc = detail_corner_gradient(i + ivec2(0, 1), seed, period);
	vec2 gd = detail_corner_gradient(i + ivec2(1, 1), seed, period);

	float va = dot(ga, f);
	float vb = dot(gb, f - vec2(1.0, 0.0));
	float vc = dot(gc, f - vec2(0.0, 1.0));
	float vd = dot(gd, f - vec2(1.0, 1.0));
	float k = va - vb - vc + vd;

	float value = va + u.x * (vb - va) + u.y * (vc - va) + u.x * u.y * k;
	vec2 gradient = ga + u.x * (gb - ga) + u.y * (gc - ga) + u.x * u.y * (ga - gb - gc + gd)
			+ du * (u.yx * k + vec2(vb - va, vc - va));
	return vec3(value, gradient);
}


// ------------------------------------------------------------ octaves ----

// Weight of an octave of the given wavelength at a pixel that covers
// `footprint` meters.
//
// Q: Why fade octaves at all?
// A: A pixel shows one sample of the normal. When an octave's wavelength
//    covers fewer than 2 pixels, the samples land on unrelated phases of
//    it (the sampling theorem of Lesson 01 T2): the octave folds back as
//    noise at a lower frequency, and that noise changes whenever the
//    camera moves by a fraction of a pixel. The screen shimmers. A
//    texture avoids it with mipmaps, smaller copies averaged in advance;
//    a function evaluated per pixel has no mipmaps, so it must leave out
//    the octaves the pixel cannot resolve. smoothstep() fades them out
//    over a range instead of cutting them, so no line appears where an
//    octave ends.
float detail_octave_fade(float wavelength, float footprint) {
	if (!detail_filter) {
		return 1.0;
	}
	return smoothstep(detail_fade_start_pixels, detail_fade_end_pixels, wavelength / max(footprint, 1e-6));
}


// fBm and its analytic gradient at a point q of a projection plane
// (meters). Returns vec4(h, dh/dq.x, dh/dq.y, octaves evaluated).
//
// Q: Why divide the gradient by the wavelength?
// A: The chain rule. Octave k is a * n(q / L): its derivative with respect
//    to q is a * n'(q / L) / L. Shorter waves are steeper by 1 / L.
//
// Q: What does `break` buy?
// A: Octaves are visited from long to short, so once one has faded to 0
//    every later one has too. At a distance the loop stops after two or
//    three octaves; close up it runs all of them. The cost follows the
//    detail the pixel can show.
vec4 detail_fbm(vec2 q, float footprint) {
	vec3 sum = vec3(0.0);
	float amplitude = detail_height_meters;
	float wavelength = detail_scale_meters;
	int period = detail_period_cells;
	float evaluated = 0.0;
	for (int octave = 0; octave < detail_octaves; octave++) {
		float fade = detail_octave_fade(wavelength, footprint);
		if (fade <= 0.0) {
			break;
		}
		vec3 n = detail_gradient_noise(q / wavelength, uint(octave), period);
		sum += fade * amplitude * vec3(n.x, n.yz / wavelength);
		evaluated += 1.0;
		amplitude *= detail_gain;
		wavelength *= 0.5;
		period *= 2;
	}
	return vec4(sum, evaluated);
}


// fBm alone, without the gradient: the input of the finite differences.
float detail_fbm_value(vec2 q, float footprint) {
	float sum = 0.0;
	float amplitude = detail_height_meters;
	float wavelength = detail_scale_meters;
	int period = detail_period_cells;
	for (int octave = 0; octave < detail_octaves; octave++) {
		float fade = detail_octave_fade(wavelength, footprint);
		if (fade <= 0.0) {
			break;
		}
		sum += fade * amplitude * detail_gradient_noise(q / wavelength, uint(octave), period).x;
		amplitude *= detail_gain;
		wavelength *= 0.5;
		period *= 2;
	}
	return sum;
}


// fBm and its gradient by central differences: four more evaluations of
// the whole sum. Returns vec4(h, dh/dq.x, dh/dq.y, octaves evaluated).
//
// Q: What decides the error?
// A: Two things pull in opposite directions (Lesson 01 O4 and E1). The
//    truncation error of a central difference grows with the step squared
//    and with the third derivative, which is large for short octaves. The
//    rounding error grows as the step shrinks: q is a 32-bit float, so
//    q + e differs from q by e rounded to the float spacing at q, and the
//    difference of two almost equal heights loses digits. On the front of
//    the climbing face the z projection reads q = (x, y) with x about
//    5.5 m, where adjacent floats are 4.8e-7 m apart; on the knobs' ends
//    the x projection reads q = (z, y) with z about 47 m, where they are
//    3.8e-6 m apart. README P9 b works out the smallest safe step;
//    section 3.4 measures both errors.
vec4 detail_fbm_finite(vec2 q, float footprint) {
	float e = detail_fd_step_meters;
	float h = detail_fbm_value(q, footprint);
	float hx = (detail_fbm_value(q + vec2(e, 0.0), footprint) - detail_fbm_value(q - vec2(e, 0.0), footprint)) / (2.0 * e);
	float hy = (detail_fbm_value(q + vec2(0.0, e), footprint) - detail_fbm_value(q - vec2(0.0, e), footprint)) / (2.0 * e);
	// The octave count, for the debug view: the same as detail_fbm() would report.
	float evaluated = 0.0;
	float wavelength = detail_scale_meters;
	for (int octave = 0; octave < detail_octaves; octave++) {
		if (detail_octave_fade(wavelength, footprint) <= 0.0) {
			break;
		}
		evaluated += 1.0;
		wavelength *= 0.5;
	}
	return vec4(h, hx, hy, evaluated);
}
