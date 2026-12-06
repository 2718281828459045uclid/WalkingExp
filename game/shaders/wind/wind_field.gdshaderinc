// wind_field.gdshaderinc
//
// Lesson 27. The scene's one wind field, read by any shader that includes
// this file, and the steady response of a damped oscillator to it.
//
// How this file relates to the others:
//   project.godot [shader_globals]   declares every `global uniform` below
//                                    (type and default value), so that any
//                                    shader in the project may read them
//   src/wind/wind_driver.gd          WindDriver: sets their values every
//                                    frame with
//                                    RenderingServer.global_shader_parameter_set()
//   src/wind/wind_field.gd           WindField.pack(): the values
//   src/wind/wind_math.gd            WindMath: the same functions in
//                                    GDScript, on the same values
//   shaders/plants/plant_wind.gdshader   includes this file; bends the
//                                    plants in vertex()
// Change this file and wind_math.gd together. tests/test_27_wind_math.gd
// checks that both declare the same globals; tools/wind_gpu.sh renders
// these functions and compares them with WindMath number by number.
//
// ---------------------------------------------------------------------------
// The words of this file
// ---------------------------------------------------------------------------
// Q: What is a global uniform, and how does it differ from the other ways
//    a value reaches a shader?
// A: Four scopes, from widest to narrowest (README section 3.3):
//      global uniform    one value for every shader of the project that
//                        declares it. Set once per frame by one call;
//                        here: the wind.
//      uniform           one value per material. The plant material's
//                        views and the reference speed.
//      instance uniform  one value per node (GeometryInstance3D). Each
//                        MultiMeshInstance3D holds plants of one layer, so
//                        the layer's stiffness goes here.
//      INSTANCE_CUSTOM   one value per plant inside a MultiMesh: phase,
//                        moisture, scale (Lesson 26).
//    A global uniform must exist in the project settings before a shader
//    can compile with it; its declaration here only names it and its type.
//
// Q: What is the field?
// A: A horizontal velocity w(p, t) in m/s at every ground point p = (x, z):
//      w(p, t) = U(p) (1 + g(p, t))
//    U(p) is the local mean wind: a blend of a base wind U0 and the field
//    that Lesson 24 designed over the terrain (README P11). g(p, t) is the
//    gust factor, a sum of eight plane waves that travel with the wind:
//      g(p, t) = sum over k of  a_k cos(K_k . p + P_k(t))
//    a_k the amplitude, K_k the wave vector (its direction is the direction
//    of travel, its length 2 pi / wavelength), P_k the wave's phase now.
//    Eight waves are two vec4 "lanes" (_a: waves 0-3, _b: waves 4-7), so
//    that one vec4 operation handles four waves at once.
//
// Q: What can a vertex shader do, and what can it not do?
// A: It runs once for every vertex of every drawn instance, every frame,
//    in parallel, each run independent of all others. It reads the
//    vertex's attributes (position, normal, UV2, CUSTOM0), the instance's
//    data, uniforms of all four scopes and textures, and it writes the
//    vertex's new position and normal. It cannot write anything that
//    survives the frame, and it cannot read another vertex. So it has no
//    "previous angle" and no "previous velocity" of a stem: it cannot
//    integrate x'' = ... step by step as the CPU does (StemOscillator).
//    What it can do is evaluate a formula of the time and the position.
//    wind_response() below is such a formula: the exact steady state of
//    the oscillator for a force that is a sum of waves (README P7, P8).

// (base wind x, base wind z, design weight beta, strength s)
global uniform vec4 wind_mean;
// Lesson 24's designed velocity at the nodes of a square grid (RG = x, z
// in m/s). Read with texelFetch(), never filtered (wind_design_velocity()).
global uniform sampler2D wind_map : filter_nearest, repeat_disable;
// (origin x, origin z, node spacing, nodes per side)
global uniform vec4 wind_map_rect;
// Wave vectors (rad/m), x and z components, two lanes of four waves.
global uniform vec4 wind_kx_a;
global uniform vec4 wind_kx_b;
global uniform vec4 wind_kz_a;
global uniform vec4 wind_kz_b;
// Amplitudes a_k (the gust factor's standard deviation is about 0.2).
global uniform vec4 wind_amplitude_a;
global uniform vec4 wind_amplitude_b;
// Angular frequencies Omega_k (rad/s) at which the waves pass a fixed point.
global uniform vec4 wind_omega_a;
global uniform vec4 wind_omega_b;
// Phases P_k = theta_k - Omega_k t, advanced and wrapped to [0, 2 pi) by
// the CPU in 64-bit arithmetic (README P10).
global uniform vec4 wind_phase_a;
global uniform vec4 wind_phase_b;
// Seconds, wrapped to [0, 64): only for leaf flutter, whose frequencies are
// multiples of 1/64 Hz so that the wrap is invisible (README P9).
global uniform float wind_time;

// The designed velocity M(p): bilinear interpolation between the four map
// nodes around p, clamped at the edge of the map.
//
// Q: Why texelFetch() and our own interpolation, instead of a sampler with
//    filter_linear?
// A: A linear filter is done by the texture hardware, which rounds the
//    interpolation weight to 1/256 on this machine (measured: 1.203125
//    where 1.2 was exact). texelFetch() reads one texel by integer index,
//    without rounding; the weights are then computed here in 32-bit
//    floats, as the CPU computes them (WindMath.design_velocity()).
vec2 wind_design_velocity(vec2 p) {
	int n = int(wind_map_rect.w);
	vec2 s = (p - wind_map_rect.xy) / wind_map_rect.z;
	int i0 = clamp(int(floor(s.x)), 0, n - 1);
	int j0 = clamp(int(floor(s.y)), 0, n - 1);
	int i1 = min(i0 + 1, n - 1);
	int j1 = min(j0 + 1, n - 1);
	vec2 f = clamp(s - vec2(float(i0), float(j0)), 0.0, 1.0);
	vec2 m00 = texelFetch(wind_map, ivec2(i0, j0), 0).rg;
	vec2 m10 = texelFetch(wind_map, ivec2(i1, j0), 0).rg;
	vec2 m01 = texelFetch(wind_map, ivec2(i0, j1), 0).rg;
	vec2 m11 = texelFetch(wind_map, ivec2(i1, j1), 0).rg;
	return mix(mix(m00, m10, f.x), mix(m01, m11, f.x), f.y);
}

// U(p) = s ((1 - beta) U0 + beta M(p)).
//
// Q: Why not use the designed field alone?
// A: The design exists only after Lesson 24's worker thread has finished
//    (about 7 s into the scene in a headless run, README O1). Until then
//    beta is 0 and the wind is the uniform U0; WindDriver then fades beta
//    to its setting over 2 s.
vec2 wind_mean_velocity(vec2 p) {
	vec2 designed = wind_mean.z > 0.0 ? wind_design_velocity(p) : wind_mean.xy;
	return wind_mean.w * mix(wind_mean.xy, designed, wind_mean.z);
}

// g(p, t): eight cosines, four per vec4 operation.
//
// Q: What does one term a cos(K . p + P) look like on the ground?
// A: Parallel bands of stronger and weaker wind, perpendicular to K,
//    2 pi / |K| meters apart. As the CPU decreases P by Omega dt each
//    frame, the bands move along K at Omega / |K| meters per second: the
//    speed of the mean wind (times 1 + drift). Eight such band patterns of
//    different widths and directions add up to patches that drift
//    downwind and change shape as they go: gusts sweeping over the grass.
float wind_gust(vec2 p) {
	vec4 psi_a = wind_kx_a * p.x + wind_kz_a * p.y + wind_phase_a;
	vec4 psi_b = wind_kx_b * p.x + wind_kz_b * p.y + wind_phase_b;
	return dot(wind_amplitude_a, cos(psi_a)) + dot(wind_amplitude_b, cos(psi_b));
}

// w(p, t) = U(p) (1 + g(p, t)).
vec2 wind_velocity(vec2 p) {
	return wind_mean_velocity(p) * (1.0 + wind_gust(p));
}

// |H(Omega)| for four waves at once: the steady amplitude of a damped
// oscillator (natural frequency omega, damping ratio zeta) driven at the
// frequency Omega, divided by its static deflection.
//
// Q: Where does the formula come from?
// A: Try x(t) = Re(X e^(i Omega t)) in x'' + 2 zeta omega x' + omega^2 x =
//    omega^2 Re(e^(i Omega t)). Each derivative multiplies by i Omega:
//      (-Omega^2 + 2 i zeta omega Omega + omega^2) X = omega^2
//    so X = omega^2 / (omega^2 - Omega^2 + 2 i zeta omega Omega). Its
//    modulus is the gain below, its argument minus the lag (README P7).
//    Small Omega: the gain is 1 and the stem follows the force (quasi-
//    static). Omega near omega: the gain approaches 1 / (2 zeta), the
//    resonance. Large Omega: the gain falls as (omega / Omega)^2, the stem
//    is too heavy to follow.
vec4 wind_gain(float omega, float zeta, vec4 frequency) {
	float w2 = omega * omega;
	vec4 a = w2 - frequency * frequency;
	vec4 b = 2.0 * zeta * omega * frequency;
	return w2 / sqrt(a * a + b * b);
}

// phi(Omega): how far the response lags behind the force, in radians.
vec4 wind_lag(float omega, float zeta, vec4 frequency) {
	return atan(2.0 * zeta * omega * frequency, omega * omega - frequency * frequency);
}

// The steady bend of a stem at p divided by its static bend in the mean
// wind U(p):
//   1 + 2 sum over k of  a_k |H(Omega_k)| cos(K_k . p + P_k + phi_k)
//
// Q: Why the 2?
// A: Drag grows with the square of the speed: F ~ |w| w = |U| U (1 + g)^2.
//    For small g, (1 + g)^2 = 1 + 2g + g^2 is close to 1 + 2g. Keeping
//    only the linear term keeps the force a sum of waves, and the response
//    of a linear oscillator to a sum is the sum of its responses (README
//    P8 measures what the dropped g^2 costs).
//
// Q: Why "+ phi" when the response lags?
// A: At a fixed p the wave is cos(K . p + theta - Omega t). A response
//    delayed by phi / Omega seconds replaces t by t - phi / Omega, which
//    adds + phi inside the cosine.
//
// Q: Why can this be evaluated without any memory of earlier frames?
// A: It is the solution that every start converges to: after a few times
//    1 / (zeta omega) seconds the free motion from the start has decayed,
//    and what remains depends only on the force at this moment and its
//    known history (the waves). The shader shows that limit from the first
//    frame. What it cannot show is a transient, such as the ringing after
//    the wind changes strength (README O5).
float wind_response(vec2 p, float omega, float zeta) {
	vec4 psi_a = wind_kx_a * p.x + wind_kz_a * p.y + wind_phase_a;
	vec4 psi_b = wind_kx_b * p.x + wind_kz_b * p.y + wind_phase_b;
	vec4 sum_a = wind_amplitude_a * wind_gain(omega, zeta, wind_omega_a) * cos(psi_a + wind_lag(omega, zeta, wind_omega_a));
	vec4 sum_b = wind_amplitude_b * wind_gain(omega, zeta, wind_omega_b) * cos(psi_b + wind_lag(omega, zeta, wind_omega_b));
	return 1.0 + 2.0 * (dot(sum_a, vec4(1.0)) + dot(sum_b, vec4(1.0)));
}

// The RMS of a stem's gust response over that of a stem without dynamics:
// above 1 near resonance, below 1 for heavy, slow stems (wind view 3).
float wind_amplification(float omega, float zeta) {
	vec4 ga = wind_gain(omega, zeta, wind_omega_a) * wind_amplitude_a;
	vec4 gb = wind_gain(omega, zeta, wind_omega_b) * wind_amplitude_b;
	float bottom = dot(wind_amplitude_a, wind_amplitude_a) + dot(wind_amplitude_b, wind_amplitude_b);
	return bottom > 0.0 ? sqrt((dot(ga, ga) + dot(gb, gb)) / bottom) : 1.0;
}
