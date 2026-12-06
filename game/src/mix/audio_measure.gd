class_name AudioMeasure
extends RefCounted
## Measurements of sampled sound: level, loudness, decay time, clarity,
## settling times (Lesson 29). Static functions on PackedFloat32Array
## channels; every sum runs in 64-bit floats.
##
## How the files relate:
##   WavFile (wav_file.gd)          reads the files measured here
##   ImpulseResponse                the CPU twin of the impulse-response
##                                  generator; its tail is measured here in
##                                  the tests
##   tools/godot/mix_measure.gd     measures the offline renders of
##                                  SuperCollider (tools/mix_assets.sh,
##                                  tools/mix_nrt.sh)
##   tools/godot/mix_godot.gd       measures Godot's own output (captured
##                                  from a bus) with the same functions, so
##                                  that both engines are judged alike
##
## Loudness follows ITU-R BS.1770-4: K-weighting (a high shelf that models
## the head, then a high-pass), mean square per channel, the sum over
## channels, -0.691 + 10 log10(...) in LUFS (LKFS). A 997 Hz sine of
## amplitude 1 on one channel reads -3.01 LUFS. Integrated loudness gates
## 400 ms blocks (75 % overlap): blocks below -70 LUFS are dropped, then
## blocks more than 10 LU below the mean of the rest.
##
## Decay time follows ISO 3382-1: Schroeder's backward integration gives
## the energy decay curve EDC(t) = sum of h^2 from t to the end; a line
## fitted to it between -5 and -25 dB (T20) or -5 and -35 dB (T30),
## extended to -60 dB, gives the reverberation time RT60.

const LOUDNESS_OFFSET := -0.691
const BLOCK_SECONDS := 0.4
const BLOCK_STEP_SECONDS := 0.1
const ABSOLUTE_GATE := -70.0
const RELATIVE_GATE := -10.0
## The analog prototypes of the two K-weighting stages (shelf and
## high-pass), from which the coefficients of any sample rate follow; at
## 48 kHz they give BS.1770's published coefficients (test_29_mix_math.gd).
const SHELF_HZ := 1681.974450955533
const SHELF_GAIN_DB := 3.999843853973347
const SHELF_Q := 0.7071752369554196
const HIGH_PASS_HZ := 38.13547087602444
const HIGH_PASS_Q := 0.5003270373238773


static func to_db(amplitude: float) -> float:
	return 20.0 * log(maxf(amplitude, 1e-12)) / log(10.0)


static func peak(samples: PackedFloat32Array) -> float:
	var largest := 0.0
	for x in samples:
		largest = maxf(largest, absf(x))
	return largest


static func rms(samples: PackedFloat32Array, from: int = 0, to: int = -1) -> float:
	var end := samples.size() if to < 0 else mini(to, samples.size())
	var sum := 0.0
	for i in range(from, end):
		sum += samples[i] * samples[i]
	return sqrt(sum / maxi(1, end - from))


## Samples that are NaN or infinite.
static func bad_count(samples: PackedFloat32Array) -> int:
	var count := 0
	for x in samples:
		if is_nan(x) or is_inf(x):
			count += 1
	return count


## The largest change between two neighboring samples: a click shows as a
## step much larger than the signal's usual change.
static func largest_step(samples: PackedFloat32Array, from: int = 0, to: int = -1) -> float:
	var end := samples.size() if to < 0 else mini(to, samples.size())
	var largest := 0.0
	for i in range(maxi(from, 1), end):
		largest = maxf(largest, absf(samples[i] - samples[i - 1]))
	return largest


## Energy of a stretch of samples: the sum of squares.
static func energy(samples: PackedFloat32Array, from: int = 0, to: int = -1) -> float:
	var end := samples.size() if to < 0 else mini(to, samples.size())
	var sum := 0.0
	for i in range(from, end):
		sum += samples[i] * samples[i]
	return sum


## The first sample whose magnitude reaches threshold_db below the peak.
static func first_arrival(samples: PackedFloat32Array, threshold_db: float = -20.0) -> int:
	var limit := peak(samples) * pow(10.0, threshold_db / 20.0)
	for i in samples.size():
		if absf(samples[i]) >= limit:
			return i
	return -1


# --- Decay ---------------------------------------------------------------

## Schroeder's energy decay curve in dB: 10 log10(sum_{k>=i} h_k^2 / sum h^2).
## The sum of several channels (pass them all) is integrated together.
##
## Q: Why integrate backward instead of looking at h^2 itself?
## A: h^2 of a noise-like tail jumps by tens of dB from sample to sample.
##    Schroeder (1965) showed that the backward integral equals the average
##    over many decays of an interrupted noise, a smooth curve whose slope
##    is the decay rate. The integral from t to the end of the energy
##    e^(-2t/tau) is itself proportional to e^(-2t/tau).
static func energy_decay_db(channels: Array[PackedFloat32Array]) -> PackedFloat64Array:
	var n := 0
	for c in channels:
		n = maxi(n, c.size())
	var curve := PackedFloat64Array()
	curve.resize(n)
	var sum := 0.0
	for i in range(n - 1, -1, -1):
		for c in channels:
			if i < c.size():
				sum += c[i] * c[i]
		curve[i] = sum
	var total := maxf(curve[0], 1e-300) if n > 0 else 1.0
	for i in n:
		curve[i] = 10.0 * log(maxf(curve[i] / total, 1e-300)) / log(10.0)
	return curve


## Fits a line to the decay curve between from_db and to_db (both
## negative, from_db above to_db) by least squares. Returns
## {rt60 (s), slope (dB/s), start (s), end (s), r2}; rt60 is INF when the
## curve never reaches to_db.
static func decay_fit(curve_db: PackedFloat64Array, rate: float, from_db: float = -5.0, to_db: float = -25.0) -> Dictionary:
	var start := -1
	var end := -1
	for i in curve_db.size():
		if start < 0 and curve_db[i] <= from_db:
			start = i
		if curve_db[i] <= to_db:
			end = i
			break
	if start < 0 or end <= start:
		return {"rt60": INF, "slope": 0.0, "start": 0.0, "end": 0.0, "r2": 0.0}
	# Least squares of y = a + b t over the samples start..end.
	var n := float(end - start + 1)
	var st := 0.0
	var sy := 0.0
	var stt := 0.0
	var sty := 0.0
	for i in range(start, end + 1):
		var t := i / rate
		st += t
		sy += curve_db[i]
		stt += t * t
		sty += t * curve_db[i]
	var slope := (n * sty - st * sy) / (n * stt - st * st)
	var intercept := (sy - slope * st) / n
	var residual := 0.0
	var spread := 0.0
	var mean_y := sy / n
	for i in range(start, end + 1):
		var t := i / rate
		residual += pow(curve_db[i] - (intercept + slope * t), 2.0)
		spread += pow(curve_db[i] - mean_y, 2.0)
	return {
		"rt60": -60.0 / slope if slope < 0.0 else INF,
		"slope": slope,
		"start": start / rate,
		"end": end / rate,
		"r2": 1.0 - residual / maxf(spread, 1e-300),
	}


## RT60 of an impulse response from T20 (from_db -5, to_db -25) or T30.
static func reverberation_time(channels: Array[PackedFloat32Array], rate: float, from_db: float = -5.0, to_db: float = -25.0) -> float:
	return decay_fit(energy_decay_db(channels), rate, from_db, to_db)["rt60"]


## Clarity C_t in dB: energy before t (ms) against energy after, counted
## from sample 0 (here the moment of emission; ISO 3382 counts from the
## direct sound, which these impulse responses leave out).
static func clarity_db(channels: Array[PackedFloat32Array], rate: float, milliseconds: float = 50.0) -> float:
	var split := int(round(milliseconds * 0.001 * rate))
	var early := 0.0
	var late := 0.0
	for c in channels:
		early += energy(c, 0, split)
		late += energy(c, split)
	return 10.0 * log(maxf(early, 1e-300) / maxf(late, 1e-300)) / log(10.0)


# --- Loudness ------------------------------------------------------------

## The two biquads of K-weighting at a sample rate: [[b0, b1, b2, a1, a2],
## [b0, b1, b2, a1, a2]] with a0 = 1 (shelf, then high-pass).
##
## Q: How do analog filters become these numbers?
## A: The bilinear transform maps the analog frequency axis onto the unit
##    circle; K = tan(pi f0 / rate) is where f0 lands. The formulas below
##    are the standard second-order shelf and high-pass in that variable.
static func k_weighting(rate: float) -> Array:
	var k := tan(PI * SHELF_HZ / rate)
	var vh := pow(10.0, SHELF_GAIN_DB / 20.0)
	var vb := pow(vh, 0.4996667741545416)
	var a0 := 1.0 + k / SHELF_Q + k * k
	var shelf := [
		(vh + vb * k / SHELF_Q + k * k) / a0,
		2.0 * (k * k - vh) / a0,
		(vh - vb * k / SHELF_Q + k * k) / a0,
		2.0 * (k * k - 1.0) / a0,
		(1.0 - k / SHELF_Q + k * k) / a0,
	]
	k = tan(PI * HIGH_PASS_HZ / rate)
	a0 = 1.0 + k / HIGH_PASS_Q + k * k
	var high_pass := [1.0, -2.0, 1.0, 2.0 * (k * k - 1.0) / a0, (1.0 - k / HIGH_PASS_Q + k * k) / a0]
	return [shelf, high_pass]


## A channel through both K-weighting stages (direct form I, 64 bit).
static func k_filter(samples: PackedFloat32Array, rate: float) -> PackedFloat64Array:
	var out := PackedFloat64Array()
	out.resize(samples.size())
	for i in samples.size():
		out[i] = samples[i]
	for stage: Array in k_weighting(rate):
		var b0: float = stage[0]
		var b1: float = stage[1]
		var b2: float = stage[2]
		var a1: float = stage[3]
		var a2: float = stage[4]
		var x1 := 0.0
		var x2 := 0.0
		var y1 := 0.0
		var y2 := 0.0
		for i in out.size():
			var x := out[i]
			var y := b0 * x + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
			x2 = x1
			x1 = x
			y2 = y1
			y1 = y
			out[i] = y
	return out


## Loudness in LUFS of one or more channels (weights 1, as for left and
## right). gated = true: integrated loudness with the two gates; false: the
## mean square over the whole stretch. -INF for silence.
static func loudness(channels: Array[PackedFloat32Array], rate: float, gated: bool = true) -> float:
	var filtered: Array[PackedFloat64Array] = []
	for c in channels:
		filtered.append(k_filter(c, rate))
	var n := filtered[0].size() if not filtered.is_empty() else 0
	if n == 0:
		return -INF
	if not gated:
		var sum := 0.0
		for f in filtered:
			for y in f:
				sum += y * y
		return _lufs(sum / n)
	# Block mean squares, summed over channels.
	var block := int(round(BLOCK_SECONDS * rate))
	var step := int(round(BLOCK_STEP_SECONDS * rate))
	var powers := PackedFloat64Array()
	var start := 0
	while start + block <= n:
		var sum := 0.0
		for f in filtered:
			for i in range(start, start + block):
				sum += f[i] * f[i]
		powers.append(sum / block)
		start += step
	if powers.is_empty():
		return loudness(channels, rate, false)
	# Q: Why two gates?
	# A: The absolute gate drops silence. The relative gate drops quiet
	#    stretches (pauses between words, a tail) relative to what remains,
	#    so a programme's loudness is that of its active parts.
	var kept := _mean_above(powers, ABSOLUTE_GATE)
	if kept <= 0.0:
		return -INF
	var relative := _lufs(kept) + RELATIVE_GATE
	return _lufs(_mean_above(powers, maxf(relative, ABSOLUTE_GATE)))


static func _lufs(mean_square: float) -> float:
	if mean_square <= 0.0:
		return -INF
	return LOUDNESS_OFFSET + 10.0 * log(mean_square) / log(10.0)


static func _mean_above(powers: PackedFloat64Array, gate_lufs: float) -> float:
	var sum := 0.0
	var count := 0
	for p in powers:
		if _lufs(p) > gate_lufs:
			sum += p
			count += 1
	return sum / count if count > 0 else 0.0


# --- Settling --------------------------------------------------------------

## The time after `from` until `curve` has covered `fraction` of its change
## from curve[from] to `final_value`. INF if it never does.
static func settle_time(curve: PackedFloat64Array, rate: float, from: int, final_value: float, fraction: float = 0.9) -> float:
	var initial := curve[from]
	var change := final_value - initial
	if absf(change) < 1e-12:
		return 0.0
	for i in range(from, curve.size()):
		if (curve[i] - initial) / change >= fraction:
			return (i - from) / rate
	return INF


## Mean of a stretch of a curve.
static func mean(curve: PackedFloat64Array, from: int, to: int) -> float:
	var sum := 0.0
	var end := mini(to, curve.size())
	for i in range(from, end):
		sum += curve[i]
	return sum / maxi(1, end - from)


## A channel's samples as 20 log10 |x| (a gain curve in dB).
static func db_curve(samples: PackedFloat32Array) -> PackedFloat64Array:
	var out := PackedFloat64Array()
	out.resize(samples.size())
	for i in samples.size():
		out[i] = to_db(absf(samples[i]))
	return out
