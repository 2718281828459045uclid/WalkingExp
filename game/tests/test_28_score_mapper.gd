extends SceneTree
## Lesson 28: checks the mapping layer, src/music/score_mapper.gd with
## src/music/score_mapping.gd and src/music/hysteresis_levels.gd, without a
## scene.
##   1. ScoreMapper.follow(): after a step, 1 - 1/e of the way at t = tau
##      and 90 % at tau ln 10, the same at 30, 60 and 144 ticks per second;
##      the rise and fall time constants apply by direction.
##   2. HysteresisLevels: plain levels; the dead band holds the level
##      between t - h and t + h; the dwell delays a change; one level per
##      update; a wobble of amplitude below h changes nothing, above h at
##      most once per dwell; band 0 and dwell 0 follow every crossing.
##   3. The targets of the default ScoreMapping: intensity from speed and
##      effort, density from wind and water, tension from margin, lean and
##      stillness, 1 in the air.
##   4. update_controls(): the traversal hold ignores 0.18 s in the air and
##      accepts a state after traversal_hold; /music/traversal is sent at
##      the start and on each accepted change; register and mode start at
##      their plain levels.
##   5. /music/controls: tags fffiii, 48 bytes, register -1/0/1.
## Run: Godot --headless --path game -s res://tests/test_28_score_mapper.gd

## Wait after the expected OSC messages, for a surplus one (see _receive).
const SETTLE_MS := 20

var _failures := 0


func _initialize() -> void:
	_check_follow()
	_check_hysteresis()
	_check_targets()
	_check_updates()
	_check_message()
	print("test_28_score_mapper: %s" % ("ok" if _failures == 0 else "%d failure(s)" % _failures))
	quit(0 if _failures == 0 else 1)


## Steps follow() from y0 toward x for `seconds` at `rate` ticks per second.
func _run_follow(y0: float, x: float, seconds: float, rate: float, rise: float, fall: float) -> float:
	var y := y0
	var dt := 1.0 / rate
	for i in int(round(seconds * rate)):
		y = ScoreMapper.follow(y, x, dt, rise, fall)
	return y


func _check_follow() -> void:
	var expected := 1.0 - exp(-1.0)
	var worst := 0.0
	for rate in [30.0, 60.0, 144.0]:
		worst = maxf(worst, absf(_run_follow(0.0, 1.0, 1.0, rate, 1.0, 4.0) - expected))
	_expect(worst < 1e-9, "step 0 -> 1, rise 1 s: %.6f after 1 s at 30, 60 and 144 Hz (1 - 1/e = %.6f; largest difference %.3f × 1e-12)" % [_run_follow(0.0, 1.0, 1.0, 60.0, 1.0, 4.0), expected, worst * 1e12])
	# tau ln 10 is not a whole number of ticks; compare with the exact value
	# at the tick count, exp(-n dt / tau).
	var n := int(round(log(10.0) * 60.0))
	var at_n := _run_follow(0.0, 1.0, n / 60.0, 60.0, 1.0, 4.0)
	_expect(absf(at_n - (1.0 - exp(-n / 60.0))) < 1e-9 and absf(at_n - 0.9) < 0.01, "90 %% after tau ln 10 = %.3f s: %.4f after %d ticks" % [log(10.0), at_n, n])
	var fallen := _run_follow(1.0, 0.0, 4.0, 60.0, 1.0, 4.0)
	_expect(absf(fallen - exp(-1.0)) < 1e-9, "step 1 -> 0, fall 4 s: %.6f after 4 s (1/e)" % fallen)
	var fall_90 := _run_follow(1.0, 0.0, 4.0 * log(10.0), 60.0, 1.0, 4.0)
	_expect(absf(fall_90 - 0.1) < 0.002, "falls to %.4f after 4 ln 10 = %.2f s" % [fall_90, 4.0 * log(10.0)])
	_expect(ScoreMapper.follow(0.5, 0.5, 1.0 / 60.0, 1.0, 4.0) == 0.5 and ScoreMapper.follow(0.0, 1.0, 0.0, 1.0, 4.0) == 0.0, "no step at the target, none with delta 0")


func _check_hysteresis() -> void:
	var thresholds := PackedFloat64Array([2.0, 7.0])
	_expect(HysteresisLevels.plain_level(1.0, thresholds) == 0 and HysteresisLevels.plain_level(2.5, thresholds) == 1 and HysteresisLevels.plain_level(9.0, thresholds) == 2, "plain levels of 1, 2.5, 9 m: 0, 1, 2")

	var levels := HysteresisLevels.new(thresholds, 0.75, 4.0)
	levels.reset(0.0)
	var held := levels.update(2.7, 0.1) == 0
	var up := levels.update(2.8, 0.1) == 1
	_expect(levels.level == 1 and held and up, "from level 0: stays at 2.7 m (t + h = 2.75), moves up at 2.8 m")
	var waited := 0.0
	while levels.update(1.0, 0.1) == 1 and waited < 10.0:
		waited += 0.1
	_expect(levels.level == 0 and absf(waited - 3.9) < 0.11, "back down at 1 m only after the 4 s dwell (%.1f s more updates)" % waited)
	levels.reset(0.0)
	levels.dwell = 0.0
	var first := levels.update(10.0, 0.1)
	var second := levels.update(10.0, 0.1)
	_expect(first == 1 and second == 2 and levels.changes == 2, "a jump from 0 m to 10 m: level 1, then 2 (one level per update)")

	# A wobble around the first threshold for 60 s at 60 Hz.
	var counts := []
	for setting in [[0.7, 0.75, 4.0], [0.8, 0.75, 4.0], [0.7, 0.0, 0.0]]:
		var wobble := HysteresisLevels.new(thresholds, setting[1], setting[2])
		wobble.reset(2.0)
		for i in 3600:
			wobble.update(2.0 + setting[0] * sin(TAU * 0.5 * i / 60.0), 1.0 / 60.0)
		counts.append(wobble.changes)
	_expect(counts[0] == 0, "wobble 2 ± 0.7 m at 0.5 Hz, band 0.75: no change in 60 s")
	_expect(counts[1] > 0 and counts[1] <= 16, "wobble 2 ± 0.8 m, band 0.75, dwell 4 s: %d changes in 60 s (at most 60 / 4 + 1)" % counts[1])
	_expect(counts[2] >= 59, "wobble 2 ± 0.7 m without band or dwell: %d changes in 60 s (two per period)" % counts[2])


func _check_targets() -> void:
	var m := ScoreMapping.new()
	var walk := ScoreMapper.Traversal.WALK
	var climb := ScoreMapper.Traversal.CLIMB
	var air := ScoreMapper.Traversal.AIR
	_expect(ScoreMapper.intensity_target(m, 0.0, walk) == 0.0 and is_equal_approx(ScoreMapper.intensity_target(m, 1.5, walk), 0.5) and is_equal_approx(ScoreMapper.intensity_target(m, 1.5, climb), 1.0) and ScoreMapper.intensity_target(m, 6.0, walk) == 1.0, "intensity: 0 standing, 0.5 walking at 1.5 m/s, 1.0 climbing at 1.5 m/s, capped at 1")
	var spot := ScoreMapper.density_target(m, 4.0, 6.0)
	_expect(is_equal_approx(ScoreMapper.density_target(m, 0.0, INF), 0.3) and is_equal_approx(ScoreMapper.density_target(m, 8.0, 0.0), 1.0) and is_equal_approx(spot, 0.3 + 0.2 + 0.3 * exp(-1.0)), "density: 0.3 calm and dry, 1.0 at 8 m/s on the water, %.4f at 4 m/s and 6 m from it" % spot)
	var full := 0.05
	var still := ScoreMapper.tension_target(m, 0.005, true, 0.0, full, walk)
	var moving := ScoreMapper.tension_target(m, -0.02, true, 0.3, full, walk)
	var half_lean := ScoreMapper.tension_target(m, -0.02, true, 0.0, -0.025, walk)
	_expect(ScoreMapper.tension_target(m, 0.03, true, 0.0, full, walk) == 0.0 and is_equal_approx(ScoreMapper.tension_target(m, -0.02, true, 0.0, full, walk), 1.0) and is_equal_approx(still, 0.5) and is_equal_approx(moving, 0.5), "tension leaning 5 cm: 0 at a 3 cm margin, 1 at -2 cm, 0.5 halfway, 0.5 at -2 cm and 0.3 m/s")
	_expect(ScoreMapper.tension_target(m, -0.2, true, 0.0, 0.0, walk) == 0.0 and is_equal_approx(half_lean, 0.5), "tension: 0 without a lean even at a -20 cm margin; 0.5 at -2 cm leaning 2.5 cm left")
	_expect(ScoreMapper.tension_target(m, -0.02, true, 0.6, full, walk) == 0.0 and ScoreMapper.tension_target(m, 0.0, false, 0.0, full, walk) == 0.0 and ScoreMapper.tension_target(m, 0.03, true, 3.0, 0.0, air) == 1.0, "tension: 0 at 0.6 m/s and without support, 1 in the air")


func _check_updates() -> void:
	var listener := PacketPeerUDP.new()
	var port := 9250
	while listener.bind(port, "127.0.0.1") != OK and port < 9300:
		port += 1
	var sender := OscSender.new()
	sender.set_destination("127.0.0.1", port)
	var mapper := ScoreMapper.new()
	mapper.mapping = ScoreMapping.new()
	mapper.sender = sender
	var dt := 1.0 / 60.0
	mapper.altitude = 7.5
	mapper.sun_degrees = 0.0
	mapper.traversal_now = ScoreMapper.Traversal.WALK
	mapper.update_controls(dt)
	_expect(mapper.register_value() == 1 and mapper.mode_level == 1 and mapper.traversal_sends == 1, "first update: register high (7.5 m), mode dorian (sun 0°), /music/traversal sent once")
	mapper.traversal_now = ScoreMapper.Traversal.AIR
	for i in 11:
		mapper.update_controls(dt)
	mapper.traversal_now = ScoreMapper.Traversal.WALK
	mapper.update_controls(dt)
	_expect(mapper.traversal == ScoreMapper.Traversal.WALK and mapper.traversal_sends == 1, "11 ticks (0.18 s) in the air: still walk, nothing sent")
	mapper.traversal_now = ScoreMapper.Traversal.CLIMB
	var ticks := 0
	while mapper.traversal != ScoreMapper.Traversal.CLIMB and ticks < 60:
		mapper.update_controls(dt)
		ticks += 1
	_expect(mapper.traversal == ScoreMapper.Traversal.CLIMB and ticks >= 19 and ticks <= 20 and mapper.traversal_sends == 2, "climb accepted after %d ticks (traversal_hold 0.3 s = 18 ticks after the first), sent" % ticks)
	mapper.hysteresis = false
	mapper.traversal_now = ScoreMapper.Traversal.WALK
	mapper.update_controls(dt)
	_expect(mapper.traversal == ScoreMapper.Traversal.WALK and mapper.traversal_sends == 3, "hysteresis off: the next tick's state counts at once")

	var names := []
	for message: OscDecoder.Message in _receive(listener, "/music/traversal", 3):
		names.append("%s %s" % [message.address, message.args[0]])
	_expect(names == ["/music/traversal walk", "/music/traversal climb", "/music/traversal walk"], "packets on the wire: %s" % [names])
	sender.free()
	mapper.free()
	listener.close()


func _drain(socket: PacketPeerUDP) -> Array:
	var out := []
	while socket.get_available_packet_count() > 0:
		var result := OscDecoder.decode(socket.get_packet())
		out.append_array(result.messages)
	return out


# Q: Why not read the socket right after the last update_controls()?
# A: send() returns once the operating system has the packet, not once
#    the listening socket can read it. The packet arrives some
#    microseconds to milliseconds later, and a read in the same call can
#    miss it. This reads until `count` messages to `address` have come in
#    or `timeout_ms` has passed, then waits SETTLE_MS and reads once more,
#    so that a message beyond the expected ones is counted too.
#    (test_33_settings.gd uses the same wait.)
func _receive(socket: PacketPeerUDP, address: String, count: int, timeout_ms := 500) -> Array:
	var out := _drain(socket)
	var deadline := Time.get_ticks_msec() + timeout_ms
	while _count(out, address) < count and Time.get_ticks_msec() < deadline:
		OS.delay_msec(1)
		out.append_array(_drain(socket))
	OS.delay_msec(SETTLE_MS)
	out.append_array(_drain(socket))
	return out


func _count(messages: Array, address: String) -> int:
	return messages.filter(func(m: OscDecoder.Message) -> bool: return m.address == address).size()


func _check_message() -> void:
	var mapper := ScoreMapper.new()
	mapper.intensity = 0.25
	mapper.density = 0.5
	mapper.tension = 0.75
	mapper.register_level = 0
	mapper.mode_level = 2
	mapper.traversal = ScoreMapper.Traversal.SCRAMBLE
	var message := mapper.controls_message()
	var bytes := OscEncoder.encode_message(message[0], message[1])
	var back := OscDecoder.decode(bytes)
	_expect(OscEncoder.type_tags(message[1]) == ",fffiii" and back.ok() and back.messages[0].tags == "fffiii" and bytes.size() == 48, "/music/controls: tags fffiii, %d bytes" % bytes.size())
	_expect(back.ok() and back.messages[0].args == [0.25, 0.5, 0.75, -1, 2, 3], "values read back: %s (register low = -1, scramble = 3)" % [back.messages[0].args])
	mapper.free()


func _expect(condition: bool, message: String) -> void:
	if condition:
		print("  ok   ", message)
	else:
		_failures += 1
		print("  FAIL ", message)
