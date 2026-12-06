extends SceneTree
## Lesson 28: checks BeatFollower (src/music/beat_follower.gd) with
## messages built by hand, at chosen times (no clock, no socket).
##   1. latency_of(): L = arrival - (tag - lead).
##   2. A beat whose tag lies ahead waits; release() shows it at its tag,
##      not at its arrival; the downbeat pulses at 1, other beats at
##      offbeat_strength; pulse_value() decays as exp(-t / pulse_decay).
##   3. A beat read after its tag counts as late and pulses at once; a beat
##      tagged "immediately" pulses at once and gives no latency sample.
##   4. Median, quantiles and jitter of known latencies; the window keeps
##      the newest beats only.
##   5. /music/bar sets the chord and the mode; describe() reports them.
## Run: Godot --headless --path game -s res://tests/test_28_beat_follower.gd

const T0 := 1795385158.0

var _failures := 0


func _initialize() -> void:
	_check_latency()
	_check_waiting()
	_check_late()
	_check_statistics()
	_check_bar()
	print("test_28_beat_follower: %s" % ("ok" if _failures == 0 else "%d failure(s)" % _failures))
	quit(0 if _failures == 0 else 1)


func _beat(bar: int, beat: int, tag: float, arrival: float, lead: float = 0.2) -> OscDecoder.Message:
	var m := OscDecoder.Message.new()
	m.address = BeatFollower.BEAT_ADDRESS
	m.tags = "iiiff"
	m.args = [bar, beat, 4, 96.0, lead]
	m.timetag = tag
	m.arrival_unix = arrival
	return m


func _check_latency() -> void:
	var latency := BeatFollower.latency_of(T0 + 0.2, 0.2, T0 + 0.005)
	_expect(absf(latency - 0.005) < 1e-6, "latency_of(tag t + 0.2, lead 0.2, arrival t + 0.005) = %.3f ms" % (latency * 1000.0))


func _check_waiting() -> void:
	var follower := BeatFollower.new()
	follower.on_beat(_beat(0, 0, T0 + 0.2, T0 + 0.006))
	_expect(follower.pending_count() == 1 and follower.pulses == 0 and follower.late == 0, "a beat 194 ms ahead of its tag waits")
	follower.release(T0 + 0.1)
	_expect(follower.pulses == 0, "release(tag - 0.1 s): not yet")
	follower.release(T0 + 0.21)
	_expect(follower.pulses == 1 and follower.pulse_time == T0 + 0.2 and follower.pulse_strength == 1.0, "release(tag + 0.01 s): one pulse, dated at its tag, strength 1 (downbeat)")
	# Unix seconds near 1.8e9 are spaced 0.24 µs apart as 64-bit floats, so
	# the difference of two such times carries an error of that size.
	var decayed := follower.pulse_value(T0 + 0.2 + follower.pulse_decay)
	_expect(absf(decayed - exp(-1.0)) < 1e-5 and follower.pulse_value(T0 + 0.1) == 1.0, "pulse_value: 1 at and before its time, 1/e = %.4f one pulse_decay later" % decayed)
	follower.on_beat(_beat(0, 1, T0 + 0.825, T0 + 0.631))
	follower.release(T0 + 0.9)
	_expect(follower.pulses == 2 and follower.pulse_strength == follower.offbeat_strength and follower.beat == 1 and follower.tempo_bpm == 96.0, "beat 2 of the bar pulses at %.2f; bar, beat and tempo read" % follower.offbeat_strength)
	follower.free()


func _check_late() -> void:
	var follower := BeatFollower.new()
	follower.on_beat(_beat(0, 0, T0 + 0.2, T0 + 0.23))
	_expect(follower.late == 1 and follower.pulses == 1 and follower.pulse_time == T0 + 0.23 and follower.pending_count() == 0 and absf(follower.smallest_headroom + 0.03) < 1e-6, "a beat read 30 ms after its tag: late 1, pulses at once, headroom -30 ms")
	follower.on_beat(_beat(0, 1, 0.0, T0 + 1.0))
	_expect(follower.pulses == 2 and follower.latencies.size() == 1 and follower.late == 1, "a beat tagged immediately pulses at once and gives no latency sample")
	follower.free()


func _check_statistics() -> void:
	var follower := BeatFollower.new()
	follower.window = 8
	_expect(is_nan(follower.latency_median()) and is_nan(follower.latency_jitter()), "no beats: median and jitter NAN")
	# Latencies 1, 2, ..., 10 ms; the window keeps 3 .. 10 ms.
	for k in 10:
		var arrival := T0 + k
		follower.on_beat(_beat(0, k % 4, arrival - 0.001 * (k + 1) + 0.2, arrival))
	var kept := follower.latencies.size()
	var median := follower.latency_median()
	var jitter := follower.latency_jitter()
	# Standard deviation (n - 1) of 3, 4, ..., 10 ms: sqrt(6) ms.
	_expect(kept == 8 and absf(follower.latencies[0] - 0.003) < 1e-6, "window 8: the newest 8 of 10 beats kept")
	_expect(absf(median - 0.007) < 1e-6 and absf(follower.latency_quantile(1.0) - 0.010) < 1e-6 and absf(jitter - sqrt(6.0) * 0.001) < 1e-6, "median %.1f ms, largest %.1f ms, jitter %.3f ms (sqrt 6 = %.3f)" % [median * 1000.0, follower.latency_quantile(1.0) * 1000.0, jitter * 1000.0, sqrt(6.0)])
	follower.free()


func _check_bar() -> void:
	var follower := BeatFollower.new()
	_expect(follower.describe().begins_with("no /music/beat yet"), "describe() before any beat: '%s'" % follower.describe())
	var bar := OscDecoder.Message.new()
	bar.address = BeatFollower.BAR_ADDRESS
	bar.args = [3, "vi", "aeolian"]
	follower.on_bar(bar)
	follower.on_beat(_beat(3, 0, T0 + 0.2, T0 + 0.005))
	follower.on_beat(_beat(3, 1, T0 + 0.825, T0 + 0.633))
	_expect(follower.chord == "vi" and follower.mode_name == "aeolian" and follower.describe().contains("chord vi aeolian") and follower.describe().contains("latency median"), "after /music/bar 3 vi aeolian: '%s'" % follower.describe())
	follower.free()


func _expect(condition: bool, message: String) -> void:
	if condition:
		print("  ok   ", message)
	else:
		_failures += 1
		print("  FAIL ", message)
