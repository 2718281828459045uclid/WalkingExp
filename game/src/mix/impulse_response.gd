class_name ImpulseResponse
extends RefCounted
## The CPU twin of the impulse-response generator of
## audio/supercollider/29_mix.scd (SynthDef \mixImpulseResponse; Lesson 29):
## noise under an exponential decay with a delayed onset, plus discrete taps.
## The game does not convolve with it; the tests check its decay rate
## against the target and the measurement in AudioMeasure.
##
## How the files relate:
##   29_mix.scd block 2   \mixImpulseResponse, rendered offline by
##                        tools/mix_assets.sh into game/assets/audio/ir/
##   AudioMeasure         measures RT60 from Schroeder's backward integral
##   test_29_mix_math.gd  synthesizes tails here and measures them
##
## The decay (README P2): RT60 is the time in which the energy falls by
## 60 dB, the amplitude by 10^3, so
##   a(t) = 10^(-3 t / RT60) = e^(-t / tau),   tau = RT60 / (3 ln 10).
## The energy a^2 falls with time constant tau / 2.


## The amplitude envelope at time t (s) for a reverberation time rt60.
static func decay_amplitude(t: float, rt60: float) -> float:
	return pow(10.0, -3.0 * t / rt60)


## The time constant tau of the amplitude envelope e^(-t / tau).
static func time_constant(rt60: float) -> float:
	return rt60 / (3.0 * log(10.0))


## A decaying noise tail: uniform white noise in [-1, 1] times
## decay_amplitude(t), silent before `predelay` and rising over `rise`
## seconds along the onset of \mixImpulseResponse (onset()), `seconds`
## long at `rate`. The same seed gives the same samples.
static func tail(rt60: float, seconds: float, rate: float, seed: int, predelay: float = 0.0, rise: float = 0.0) -> PackedFloat32Array:
	var random := RandomNumberGenerator.new()
	random.seed = seed
	var n := int(round(seconds * rate))
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := i / rate
		out[i] = random.randf_range(-1.0, 1.0) * decay_amplitude(t, rt60) * onset(t, predelay, rise)
	return out


## The tail's onset at time t: 0 before `predelay`, 1 after `predelay +
## rise`, and between them the segment Env([0, 0, 1], [predelay, rise],
## [0, 2]) of \mixImpulseResponse draws.
static func onset(t: float, predelay: float, rise: float) -> float:
	if t < predelay:
		return 0.0
	if rise <= 0.0 or t >= predelay + rise:
		return 1.0
	# Q: What shape does Env's curve value 2 give?
	# A: For a curve value c, SuperCollider's Env moves from a to b as
	#    a + (b - a) (1 - e^(c u)) / (1 - e^c), u the fraction of the
	#    segment's time. With a = 0, b = 1, c = 2 this is
	#    (e^(2u) - 1) / (e^2 - 1): 0.27 at u = 0.5, slow at first.
	var u := (t - predelay) / rise
	return (exp(2.0 * u) - 1.0) / (exp(2.0) - 1.0)


## Adds discrete taps (delays in s, gains) to samples, in place.
static func add_taps(samples: PackedFloat32Array, rate: float, delays: PackedFloat64Array, gains: PackedFloat64Array) -> void:
	for k in delays.size():
		var i := int(round(delays[k] * rate))
		if i >= 0 and i < samples.size():
			samples[i] += gains[k]


## Scales samples to unit energy (sum of squares 1), in place.
static func normalize_energy(samples: PackedFloat32Array) -> void:
	var sum := 0.0
	for x in samples:
		sum += x * x
	if sum <= 0.0:
		return
	var scale := 1.0 / sqrt(sum)
	for i in samples.size():
		samples[i] *= scale
