class_name WindField
extends Resource
## Lesson 27: the settings of the scene's one wind field, the waves built
## from them, and the values packed for the GPU and the CPU.
##
## How the files relate:
##   data/wind/valley_wind.tres   this Resource's values (the scene's)
##   WindDriver (wind_driver.gd)  owns the time: advances each wave's phase
##                                every frame, calls pack(), sends the
##                                result to the GPU and keeps it
##   WindMath (wind_math.gd)      evaluates the packed values on the CPU
##   shaders/wind/wind_field.gdshaderinc   evaluates them on the GPU
##
## The gust field is a sum of WAVES plane waves (README P1–P4):
##   g(p, t) = Σ_k a_k cos(K_k · p + θ_k − Ω_k t)
## A sum of waves with random phases is a noise field: its values are close
## to Gaussian (central limit theorem), and its correlation is the sum of
## the waves' cosines (P2). Each wave travels with the mean wind (Taylor's
## frozen turbulence) at a speed spread by ± drift, so that the pattern
## also changes while it moves (P3).
##
## Q: Why waves and not scrolling fractal noise (fBm), as for the terrain?
## A: Two reasons. A wave has one frequency at a fixed point, Ω_k, and a
##    damped oscillator answers a sinusoidal force with the same sinusoid,
##    scaled and delayed (P7). The shader can then compute the exact steady
##    response of each plant without remembering anything between frames.
##    Second, the correlation of the field follows from the list of waves in
##    one line (P2); for fBm it needs the noise's own spectrum.

## Base wind U0, world (x, z), m/s. With design_weight 1 it only sets the
## waves' direction and the wind before Lesson 24's design exists.
@export var velocity := Vector2(2.0, 0.2)
## Weight β of Lesson 24's designed field M(p) in U = s((1 − β)U0 + β M).
@export_range(0.0, 1.0) var design_weight := 1.0
## The standard deviation of the gust factor g.
@export_range(0.0, 0.5) var gust_amount := 0.2
## Wavelengths of the waves, spaced at equal ratios (equal steps on a log
## scale) between these, m.
@export var wavelength_min := 4.0
@export var wavelength_max := 48.0
## Largest angle between a wave's direction and the base wind, degrees.
@export_range(0.0, 80.0) var spread_degrees := 35.0
## A wave's speed is the mean wind's speed times (1 + ε), ε in ± drift.
@export_range(0.0, 0.5) var drift := 0.15
## Exponent of the amplitude spectrum: a_k ∝ λ_k^amplitude_exponent.
## 1/3 is the Kolmogorov spectrum in log-spaced bands (P4).
@export var amplitude_exponent := 1.0 / 3.0
@export var seed := 27

## Per wave (built by build_waves()): wave vector (rad/m), amplitude,
## starting phase θ_k (rad), drift ε_k, wavelength (m).
var wave_vectors := PackedVector2Array()
var amplitudes := PackedFloat64Array()
var start_phases := PackedFloat64Array()
var drifts := PackedFloat64Array()
var wavelengths := PackedFloat64Array()


## Draws the waves from the seed. Only the CPU draws them; the GPU receives
## the results.
##
## Q: Why are the wavelengths stratified on a log scale?
## A: Equal ratios between neighbors (here (48 / 4)^(1/8) = 1.36) cover
##    every scale from gusts to ripples with the same number of waves per
##    octave. A random draw inside each of the 8 strata keeps that coverage
##    and still varies between seeds.
func build_waves() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	wave_vectors.resize(WindMath.WAVES)
	amplitudes.resize(WindMath.WAVES)
	start_phases.resize(WindMath.WAVES)
	drifts.resize(WindMath.WAVES)
	wavelengths.resize(WindMath.WAVES)
	var direction := velocity.normalized() if velocity.length() > 1e-9 else Vector2(1.0, 0.0)
	var ratio := wavelength_max / wavelength_min
	var power := 0.0
	for k in WindMath.WAVES:
		var stratum := (k + 0.5 + 0.8 * (rng.randf() - 0.5)) / WindMath.WAVES
		var lambda := wavelength_min * pow(ratio, stratum)
		var angle := deg_to_rad(spread_degrees) * rng.randf_range(-1.0, 1.0)
		wavelengths[k] = lambda
		wave_vectors[k] = direction.rotated(angle) * (TAU / lambda)
		start_phases[k] = rng.randf() * TAU
		drifts[k] = rng.randf_range(-drift, drift)
		amplitudes[k] = pow(lambda, amplitude_exponent)
		power += amplitudes[k] * amplitudes[k] * 0.5
	# Q: Why divide by √(Σ a_k² / 2)?
	# A: A wave a cos(·) with a random phase has mean 0 and variance a²/2;
	#    independent phases add variances. After the division the variance
	#    of g is gust_amount² (P1(b)).
	var norm := gust_amount / sqrt(power) if power > 0.0 else 0.0
	for k in WindMath.WAVES:
		amplitudes[k] *= norm


## The velocity that carries the gusts: s ((1 − β) U0 + β · mean of M).
## mean_design is the area mean of the designed field (WindDriver).
func advection_velocity(strength: float, weight: float, mean_design: Vector2) -> Vector2:
	return strength * velocity.lerp(mean_design, weight)


## Ω_k = (K_k · V)(1 + ε_k) for the advection velocity V.
func omegas(advection: Vector2) -> PackedFloat64Array:
	var result := PackedFloat64Array()
	result.resize(WindMath.WAVES)
	for k in WindMath.WAVES:
		result[k] = wave_vectors[k].dot(advection) * (1.0 + drifts[k])
	return result


## The phases at time t for constant Ω: θ_k − Ω_k t, wrapped to [0, 2π).
## WindDriver advances the phases step by step instead, so that a change of
## strength changes the speed of the waves without a jump.
func phases_at(t: float, omega_values: PackedFloat64Array) -> PackedFloat64Array:
	var result := PackedFloat64Array()
	result.resize(WindMath.WAVES)
	for k in WindMath.WAVES:
		result[k] = fposmod(start_phases[k] - omega_values[k] * t, TAU)
	return result


## The global values both copies read, keyed by the names of
## WindMath.GLOBAL_NAMES (all but wind_map, which is a texture and is set
## by WindDriver).
##   strength   s, the multiplier of the whole field
##   weight     β as used now (WindDriver fades it in)
##   rect       (origin x, origin z, spacing, nodes per side) of the map
##   time       seconds, wrapped to [0, TIME_WRAP)
func pack(strength: float, weight: float, rect: Vector4, phases: PackedFloat64Array,
		omega_values: PackedFloat64Array, time: float) -> Dictionary:
	var g := {}
	g[&"wind_mean"] = Vector4(velocity.x, velocity.y, weight, strength)
	g[&"wind_map_rect"] = rect
	for lane in 2:
		var kx := Vector4()
		var kz := Vector4()
		var amp := Vector4()
		var om := Vector4()
		var ph := Vector4()
		for c in 4:
			var k := lane * 4 + c
			kx[c] = wave_vectors[k].x
			kz[c] = wave_vectors[k].y
			amp[c] = amplitudes[k]
			om[c] = omega_values[k]
			ph[c] = phases[k]
		g[WindMath.KX[lane]] = kx
		g[WindMath.KZ[lane]] = kz
		g[WindMath.AMPLITUDE[lane]] = amp
		g[WindMath.OMEGA[lane]] = om
		g[WindMath.PHASE[lane]] = ph
	g[&"wind_time"] = fposmod(time, WindMath.TIME_WRAP)
	return g
