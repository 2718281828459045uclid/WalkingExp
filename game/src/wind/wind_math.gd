class_name WindMath
extends RefCounted
## Lesson 27: the wind field and the stem response on the CPU, the same
## formulas as shaders/wind/wind_field.gdshaderinc, function by function.
## Change both copies together.
##
## How the files relate:
##   WindField (wind_field.gd)        builds the waves and packs the values
##                                    that both copies read (pack())
##   WindDriver (wind_driver.gd)      advances the phases, sends the packed
##                                    values to the GPU as global shader
##                                    parameters and keeps them in `globals`
##   shaders/wind/wind_field.gdshaderinc   wind_design_velocity(),
##                                    wind_mean_velocity(), wind_gust(),
##                                    wind_velocity(), wind_gain(),
##                                    wind_lag(), wind_response()
##   SwayingPlantField, FieldWindReporter, WindAudioReporter   read the wind here
##   tests/test_27_wind_math.gd, tools/godot/wind.gd, wind_gpu.gd
##
## Q: How can a GDScript function and a shader function be "the same"?
## A: Both read the same numbers: a Dictionary of global values built once
##    per frame by WindField.pack(). WindDriver hands that Dictionary to
##    RenderingServer.global_shader_parameter_set() for the GPU and keeps it
##    for the CPU. The vectors in it are Vector4, Vector2 (32-bit floats),
##    so both copies start from identical inputs. The arithmetic differs
##    only in precision: GDScript computes in 64 bits, the GPU in 32 bits
##    with its own cos() and atan(). tools/wind_gpu.sh measures the
##    difference (README O2).
##
## The field (README section 2, P1–P4):
##   w(p, t) = U(p) (1 + g(p, t))
##   U(p)    = s ((1 − β) U0 + β M(p))        the local mean wind, m/s
##   g(p, t) = Σ_k a_k cos(K_k · p + P_k(t))   the gust factor
##   P_k(t)  = θ_k − Ω_k t                      a wave's phase, from the CPU
## U0 the base wind, M(p) the designed field of Lesson 24 (a map), β its
## weight, s the strength (Delete). K_k, a_k, Ω_k: wave vectors (rad/m),
## amplitudes, angular frequencies (rad/s).
##
## The stem (README P5–P8): a bend angle θ along the local wind,
##   θ'' + 2 ζ ω θ' + ω² θ = ω² θ_ref |U| U / S_ref² · (1 + 2 g(p, t))
## whose steady state is, wave by wave,
##   θ(t) = θ_ref |U| U / S_ref² · (1 + 2 Σ_k a_k |H(Ω_k)| cos(K_k·p + P_k + φ_k))
## with the normalized gain |H| and the lag φ of response().

## Waves in the gust field: two lanes of four (vec4 in the shader).
const WAVES := 8
## Leaf flutter frequencies are multiples of 1 / TIME_WRAP Hz, so that
## sin(ω t) is periodic in the wrapped time (README P9).
const TIME_WRAP := 64.0

## Names of the global shader parameters, in the order of the README's
## table. The project declares them in [shader_globals] (project.godot);
## shaders/wind/wind_field.gdshaderinc declares them as `global uniform`.
const GLOBAL_NAMES: Array[StringName] = [
	&"wind_mean", &"wind_map", &"wind_map_rect",
	&"wind_kx_a", &"wind_kx_b", &"wind_kz_a", &"wind_kz_b",
	&"wind_amplitude_a", &"wind_amplitude_b", &"wind_omega_a", &"wind_omega_b",
	&"wind_phase_a", &"wind_phase_b", &"wind_time",
]

## The keys of the two lanes of each wave quantity: index 0 is lane a
## (waves 0-3), index 1 lane b (waves 4-7).
##
## Q: Why constants instead of building "wind_kx_" + lane in the loops?
## A: gust() and response() run several times per frame (RK4 asks for the
##    force three times per sample plant, and the reporters and the HUD
##    sample the wind). Joining two Strings and converting the result to a
##    StringName allocates on every call; constant StringNames do not.
const KX: Array[StringName] = [&"wind_kx_a", &"wind_kx_b"]
const KZ: Array[StringName] = [&"wind_kz_a", &"wind_kz_b"]
const AMPLITUDE: Array[StringName] = [&"wind_amplitude_a", &"wind_amplitude_b"]
const OMEGA: Array[StringName] = [&"wind_omega_a", &"wind_omega_b"]
const PHASE: Array[StringName] = [&"wind_phase_a", &"wind_phase_b"]


## The designed velocity M(p) from a map of vectors at the nodes of a
## square grid: bilinear between the four nodes around p, clamped at the
## edges. rect = (origin x, origin z, spacing, nodes per side);
## node (i, j) sits at origin + (i, j) · spacing and is map[i + j · n].
##
## Q: Why not let the GPU's texture filter interpolate?
## A: Measured on this machine (Apple M1 Pro, Metal): a linear filter
##    returned 1.203125 where the exact value was 1.2. The hardware rounds
##    the interpolation weight to 1/256. The shader fetches the four texels
##    with texelFetch() and interpolates itself, so that both copies
##    compute the same weights.
static func design_velocity(map: PackedVector2Array, rect: Vector4, p: Vector2) -> Vector2:
	var n := int(rect.w)
	if n < 1 or map.size() < n * n:
		return Vector2.ZERO
	var s := (p - Vector2(rect.x, rect.y)) / rect.z
	var i0 := clampi(floori(s.x), 0, n - 1)
	var j0 := clampi(floori(s.y), 0, n - 1)
	var i1 := mini(i0 + 1, n - 1)
	var j1 := mini(j0 + 1, n - 1)
	var fx := clampf(s.x - i0, 0.0, 1.0)
	var fz := clampf(s.y - j0, 0.0, 1.0)
	var bottom := map[i0 + j0 * n].lerp(map[i1 + j0 * n], fx)
	var top := map[i0 + j1 * n].lerp(map[i1 + j1 * n], fx)
	return bottom.lerp(top, fz)


## U(p) = s ((1 − β) U0 + β M(p)), with wind_mean = (U0.x, U0.z, β, s).
static func mean_velocity(globals: Dictionary, map: PackedVector2Array, p: Vector2) -> Vector2:
	var m: Vector4 = globals[&"wind_mean"]
	var base := Vector2(m.x, m.y)
	var designed := design_velocity(map, globals[&"wind_map_rect"], p) if m.z > 0.0 else base
	return m.w * base.lerp(designed, m.z)


## g(p, t) = Σ a_k cos(K_k · p + P_k). tau shifts the time by tau seconds
## from the phases in `globals` (P_k − Ω_k tau), for the substeps of an
## integrator.
static func gust(globals: Dictionary, p: Vector2, tau: float = 0.0) -> float:
	var total := 0.0
	for lane in 2:
		var kx: Vector4 = globals[KX[lane]]
		var kz: Vector4 = globals[KZ[lane]]
		var amp: Vector4 = globals[AMPLITUDE[lane]]
		var omega: Vector4 = globals[OMEGA[lane]]
		var phase: Vector4 = globals[PHASE[lane]]
		for c in 4:
			total += amp[c] * cos(kx[c] * p.x + kz[c] * p.y + phase[c] - omega[c] * tau)
	return total


## w(p, t) = U(p) (1 + g(p, t)).
static func velocity(globals: Dictionary, map: PackedVector2Array, p: Vector2, tau: float = 0.0) -> Vector2:
	return mean_velocity(globals, map, p) * (1.0 + gust(globals, p, tau))


## |H(Ω)| = ω² / √((ω² − Ω²)² + (2 ζ ω Ω)²): the amplitude of the steady
## response to a force of frequency Ω, divided by the static response.
## 1 at Ω = 0; largest near Ω = ω √(1 − 2ζ²); falls as (ω/Ω)² above.
static func gain(omega: float, zeta: float, frequency: float) -> float:
	var w2 := omega * omega
	var a := w2 - frequency * frequency
	var b := 2.0 * zeta * omega * frequency
	return w2 / sqrt(a * a + b * b)


## φ(Ω) = atan2(2 ζ ω Ω, ω² − Ω²): how far, in radians, the response lags
## behind the force. 0 at Ω = 0, π/2 at Ω = ω, toward π above. For a
## negative Ω (a wave that runs against the wind) the sign flips, which is
## what the same atan2 returns.
static func lag(omega: float, zeta: float, frequency: float) -> float:
	return atan2(2.0 * zeta * omega * frequency, omega * omega - frequency * frequency)


## The response factor 1 + 2 Σ a_k |H(Ω_k)| cos(K_k · p + P_k + φ_k): the
## steady bend of a stem (ω, ζ) at p divided by its static bend in the mean
## wind. Without dynamics (ω → ∞) it is 1 + 2 g, the linearized drag.
static func response(globals: Dictionary, p: Vector2, omega: float, zeta: float, tau: float = 0.0) -> float:
	var total := 0.0
	for lane in 2:
		var kx: Vector4 = globals[KX[lane]]
		var kz: Vector4 = globals[KZ[lane]]
		var amp: Vector4 = globals[AMPLITUDE[lane]]
		var freq: Vector4 = globals[OMEGA[lane]]
		var phase: Vector4 = globals[PHASE[lane]]
		for c in 4:
			var psi := kx[c] * p.x + kz[c] * p.y + phase[c] - freq[c] * tau
			total += amp[c] * gain(omega, zeta, freq[c]) * cos(psi + lag(omega, zeta, freq[c]))
	return 1.0 + 2.0 * total


## The time derivative of response(), used to start an integrator on the
## steady state (no transient).
##
## Q: What is d/dt of 2 Σ a_k |H_k| cos(ψ_k + φ_k)?
## A: The chain rule gives −2 Σ a_k |H_k| sin(ψ_k + φ_k) · dψ_k/dt. The
##    phase falls with time, dψ_k/dt = −Ω_k, so the derivative is
##    +2 Σ a_k |H_k| Ω_k sin(ψ_k + φ_k).
static func response_rate(globals: Dictionary, p: Vector2, omega: float, zeta: float, tau: float = 0.0) -> float:
	var total := 0.0
	for lane in 2:
		var kx: Vector4 = globals[KX[lane]]
		var kz: Vector4 = globals[KZ[lane]]
		var amp: Vector4 = globals[AMPLITUDE[lane]]
		var freq: Vector4 = globals[OMEGA[lane]]
		var phase: Vector4 = globals[PHASE[lane]]
		for c in 4:
			var psi := kx[c] * p.x + kz[c] * p.y + phase[c] - freq[c] * tau
			total += amp[c] * gain(omega, zeta, freq[c]) * freq[c] * sin(psi + lag(omega, zeta, freq[c]))
	return 2.0 * total


## The dynamic amplification of a stem: the RMS of its gust response over
## the RMS of the quasi-static one, √(Σ a_k² |H_k|²) / √(Σ a_k²). The wind
## view 3 of the plant shader draws it (resonance).
static func amplification(globals: Dictionary, omega: float, zeta: float) -> float:
	var top := 0.0
	var bottom := 0.0
	for lane in 2:
		var amp: Vector4 = globals[AMPLITUDE[lane]]
		var freq: Vector4 = globals[OMEGA[lane]]
		for c in 4:
			var h := gain(omega, zeta, freq[c])
			top += amp[c] * amp[c] * h * h
			bottom += amp[c] * amp[c]
	return sqrt(top / bottom) if bottom > 0.0 else 1.0


## The bend vector of a stem: θ_ref |U| U / S_ref² · response, along the
## local mean wind, its length limited to max_bend (radians).
static func bend(mean: Vector2, response_factor: float, bend_reference: float, reference_speed: float, max_bend: float) -> Vector2:
	var b := mean * (mean.length() * bend_reference / (reference_speed * reference_speed) * response_factor)
	var length := b.length()
	return b * (max_bend / length) if length > max_bend else b


## The natural frequency of one plant: the layer's ω at scale 1, divided by
## the plant's scale (P6: ω ∝ 1/L for plants of one shape), spread by
## ± jitter with the plant's phase in [0, 1).
static func plant_frequency(omega_reference: float, scale: float, phase: float, jitter: float) -> float:
	return omega_reference / maxf(scale, 0.05) * (1.0 + jitter * (2.0 * phase - 1.0))
