extends SceneTree
## Receiving half of tools/score_roundtrip.sh: listens with an OscReceiver
## (src/audio/osc_receiver.gd) and a BeatFollower (src/music/beat_follower.gd)
## for the beat bundles that tools/sc/score_beats.scd sends, then prints
## what arrived and quits.
##
## How the halves meet:
##   1. This script binds the first free UDP port from <first port> upward
##      and prints "PORT <n>".
##   2. score_roundtrip.sh reads that line and starts sclang with the port.
##   3. sclang runs block 3's beat routine of audio/supercollider/28_score.scd
##      against this port for <beats> beats.
##   4. This script prints one line per measurement and exits 0 when every
##      beat arrived before its tag with tag spacing equal to 60 / tempo
##      apart from clock steps (TAGS), 1 otherwise.
##
## Arguments after "--":  <beats> [max fps, 0 = uncapped] [first port]
##   defaults: 48 beats, 0, 9100
##
## Printed lines:
##   PORT       the bound port
##   FRAMES     max fps and the measured mean and largest frame interval
##   BEATS      beats received, bar messages, malformed packets, late beats
##   TAGS       tag spacing against 60 / tempo: largest error of the
##              regular gaps; clock steps (gaps off by more than 10 µs),
##              their sizes and their mean spacing
##   LATENCY    L = arrival - (tag - lead): median, 99th percentile, largest,
##              jitter (standard deviation)
##   HEADROOM   tag - arrival: smallest and median
##   ARRIVAL    arrival spacing against tag spacing: standard deviation of
##              the difference
##   CHORDS     the chord names of the /music/bar messages
##   RESULT     pass or fail

const TIMEOUT_SECONDS := 90.0

var _beats_wanted := 48
var _receiver: OscReceiver
var _follower: BeatFollower
var _started_usec := 0
## Per beat: [timetag, arrival_unix, tempo, lead].
var _beats: Array = []
var _chords := PackedStringArray()
var _frame_times := PackedFloat64Array()
var _done := false


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_beats_wanted = int(args[0])
	var max_fps := int(args[1]) if args.size() > 1 else 0
	var first_port := int(args[2]) if args.size() > 2 else 9100
	Engine.max_fps = max_fps

	_receiver = OscReceiver.new()
	_receiver.listen_on_ready = false
	root.add_child(_receiver)
	_follower = BeatFollower.new()
	_follower.window = 1024
	_follower.receiver = _receiver
	root.add_child(_follower)

	# Q: Why search for a port instead of taking 9000?
	# A: A running game (the Lesson 28 scene) holds 9000. The check must not
	#    depend on what else runs on the machine.
	var port := first_port
	while not _receiver.listen(port) and port < first_port + 50:
		port += 1
	if not _receiver.bound:
		print("RESULT fail: no free port from %d" % first_port)
		quit(1)
		return
	_receiver.register(BeatFollower.BEAT_ADDRESS, _record_beat)
	_receiver.register(BeatFollower.BAR_ADDRESS, _record_bar)
	_started_usec = Time.get_ticks_usec()
	print("PORT %d" % port)


func _process(_delta: float) -> bool:
	if _done:
		return true
	_frame_times.append(Time.get_ticks_usec() / 1e6)
	var elapsed := (Time.get_ticks_usec() - _started_usec) / 1e6
	if _beats.size() >= _beats_wanted or elapsed > TIMEOUT_SECONDS:
		_done = true
		_report()
	return false


func _record_beat(message: OscDecoder.Message) -> void:
	if message.args.size() >= 5:
		_beats.append([message.timetag, message.arrival_unix, float(message.args[3]), float(message.args[4])])


func _record_bar(message: OscDecoder.Message) -> void:
	if message.args.size() >= 3:
		_chords.append(String(message.args[1]))


func _report() -> void:
	var failures := 0
	var n := _beats.size()

	var frame_gaps := _differences(_frame_times)
	print("FRAMES max_fps %d: %d frames, mean interval %.2f ms, largest %.2f ms" % [Engine.max_fps, _frame_times.size(), _mean(frame_gaps) * 1000.0, _largest(frame_gaps) * 1000.0])
	print("BEATS %d of %d received, %d /music/bar, %d malformed packets, %d late" % [n, _beats_wanted, _chords.size(), _receiver.malformed, _follower.late])
	if n < _beats_wanted or _receiver.malformed > 0:
		failures += 1
	if n < 3:
		print("RESULT fail: too few beats")
		quit(1)
		return

	# Q: What should the tag spacing be?
	# A: Each tag is the routine's logical time plus the lead, and the
	#    routine waits one beat, so two tags differ by 60 / tempo.
	#    The tempo may change at a bar line; the spacing then uses the tempo
	#    of the earlier beat, which is the tempo the wait ran at.
	#
	# Q: Why are gaps over 10 µs counted apart, as clock steps?
	# A: An OSC time tag counts 2^-32 s (0.23 ns), but the tags reach this
	#    script as 64-bit Unix seconds near 1.8e9, whose spacing is about
	#    0.24 µs; a regular gap is within a few µs of 60 / tempo. sclang's
	#    logical time runs on a steady clock, and sclang converts it to the
	#    system clock (the time tag) with an offset that it re-estimates
	#    every 20 s (measured: one step every 32 beats at 96 bpm). Each
	#    re-estimate moves one gap by the change of that offset over the
	#    last 20 s: the drift between the two clocks, plus any adjustment
	#    the operating system made to the system clock in that time.
	#    Measured from -4675 to +138 µs (README O4); the size has no bound
	#    that this script could check.
	# Q: Then when do the tags fail?
	# A: When two steps lie less than 19 s apart. Tags taken from the moment
	#    the thread wakes, not from logical time, would be off on almost
	#    every gap, not once per 20 s. The size of a step is printed but not
	#    judged: it measures the system clock, not the beat routine.
	var tag_error := 0.0
	var step_sizes := PackedFloat64Array()
	var step_times := PackedFloat64Array()
	var arrival_minus_tag := PackedFloat64Array()
	for i in range(1, n):
		var tag_gap: float = _beats[i][0] - _beats[i - 1][0]
		var arrival_gap: float = _beats[i][1] - _beats[i - 1][1]
		var error := tag_gap - 60.0 / float(_beats[i - 1][2])
		if absf(error) > 10e-6:
			step_sizes.append(error)
			step_times.append(_beats[i][0])
		else:
			tag_error = maxf(tag_error, absf(error))
		arrival_minus_tag.append(arrival_gap - tag_gap)
	var steps := "no clock steps"
	if step_sizes.size() > 0:
		var sorted := step_sizes.duplicate()
		sorted.sort()
		steps = "%d clock steps of %+.1f to %+.1f µs" % [step_sizes.size(), sorted[0] * 1e6, sorted[-1] * 1e6]
		if step_times.size() > 1:
			steps += ", %.3f s apart on average" % ((step_times[-1] - step_times[0]) / (step_times.size() - 1))
	print("TAGS largest |tag spacing - 60/tempo| %.3f µs between steps; %s" % [tag_error * 1e6, steps])
	var steps_ok := true
	for k in range(1, step_times.size()):
		if step_times[k] - step_times[k - 1] < 19.0:
			steps_ok = false
	if not steps_ok:
		failures += 1

	var latencies := PackedFloat64Array()
	var headrooms := PackedFloat64Array()
	for entry: Array in _beats:
		latencies.append(BeatFollower.latency_of(entry[0], entry[3], entry[1]))
		headrooms.append(float(entry[0]) - float(entry[1]))
	print("LATENCY median %.2f ms, 99th percentile %.2f ms, largest %.2f ms, jitter %.2f ms (lead %.3f s)" % [_quantile(latencies, 0.5) * 1000.0, _quantile(latencies, 0.99) * 1000.0, _largest(latencies) * 1000.0, _deviation(latencies) * 1000.0, float(_beats[0][3])])
	print("HEADROOM smallest %.1f ms, median %.1f ms" % [_quantile(headrooms, 0.0) * 1000.0, _quantile(headrooms, 0.5) * 1000.0])
	print("ARRIVAL standard deviation of (arrival spacing - tag spacing) %.2f ms" % (_deviation(arrival_minus_tag) * 1000.0))
	print("CHORDS %s" % " ".join(_chords))
	if _follower.late > 0:
		failures += 1
	print("RESULT %s" % ("pass" if failures == 0 else "fail (%d)" % failures))
	quit(0 if failures == 0 else 1)


func _differences(values: PackedFloat64Array) -> PackedFloat64Array:
	var out := PackedFloat64Array()
	for i in range(1, values.size()):
		out.append(values[i] - values[i - 1])
	return out


func _mean(values: PackedFloat64Array) -> float:
	var total := 0.0
	for x in values:
		total += x
	return total / maxi(1, values.size())


func _largest(values: PackedFloat64Array) -> float:
	var top := -INF
	for x in values:
		top = maxf(top, x)
	return top


func _deviation(values: PackedFloat64Array) -> float:
	var mean := _mean(values)
	var total := 0.0
	for x in values:
		total += (x - mean) * (x - mean)
	return sqrt(total / maxi(1, values.size() - 1))


func _quantile(values: PackedFloat64Array, q: float) -> float:
	var sorted := values.duplicate()
	sorted.sort()
	return sorted[clampi(int(round(q * (sorted.size() - 1))), 0, sorted.size() - 1)]
