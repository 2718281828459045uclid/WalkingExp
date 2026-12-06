extends SceneTree
## Measurements of Lesson 28's mapping layer in the Lesson 28 scene, run by
## tools/score.sh. Nothing is sent to SuperCollider: the "Osc" autoload is
## pointed at a local socket that this script drains.
##
## How it uses the lesson's files:
##   scenes/lessons/28_generative_score.tscn   the scene, run in real time
##   src/music/score_mapper.gd                  read every tick (fields)
##   src/music/hysteresis_levels.gd             run offline on terrain
##                                              heights for CONTOUR
##   data/music/score_mapping.tres              the numbers (via the scene)
##
## Printed lines:
##   START    ticks until the score starts, the altitude, sun and levels
##   HEIGHTS  terrain heights over the 128 m square: range and the share
##            of the area in each register
##   WALK     the speed after 1.5 s at full stick in each direction
##   PAUSE    standing still 2 s after walking 1.5 s in each direction:
##            margin, balance state, tension
##   LEAN     a full weight shift right, then left: lean, margin, tension
##   CONTOUR  walks at 1.5 m/s around the mound on circles near the one
##            where the mound is 7 m high (offline, terrain heights as the
##            feet's altitude): the starting height and register, register
##            changes without filter or band, with the filter only, with
##            filter, band and dwell
##   TWEAK    the register changes on the same circles for other settings:
##            no filter, no band, no dwell, a wider band
##   COST     ScoreMapper.update_microseconds and one nearest_water() call
##   RATE     /music/controls per second and their bytes per second; all
##            OSC bytes per second the scene sends (Lessons 04-28)
##
## Arguments after "--": none.
## Run: tools/score.sh

const SCENE := "res://scenes/lessons/28_generative_score.tscn"

var _score: ScoreMapper
var _socket := PacketPeerUDP.new()


func _initialize() -> void:
	var osc := root.get_node("Osc") as OscSender
	var port := 9450
	while _socket.bind(port, "127.0.0.1") != OK and port < 9500:
		port += 1
	osc.set_destination("127.0.0.1", port)
	var scene: Node = (load(SCENE) as PackedScene).instantiate()
	root.add_child(scene)
	_score = scene.get_node("Score") as ScoreMapper

	# START
	var ticks := 0
	while _score.traversal_sends == 0 and ticks < 600:
		await physics_frame
		ticks += 1
	print("START after %d physics ticks: altitude %.2f m -> register %s; sun %.1f° -> mode %s; traversal %s" % [ticks, _score.altitude, ScoreMapper.REGISTER_NAMES[_score.register_level], _score.sun_degrees, ScoreMapper.MODE_NAMES[_score.mode_level], ScoreMapper.TRAVERSAL_NAMES[_score.traversal]])
	await create_timer(1.0).timeout
	_line("PAUSE at the spawn")

	_heights(scene.get_node("Terrain") as Node3D)

	# PAUSE and LEAN, in real time with the input actions.
	for action in ["move_forward", "move_left", "move_back", "move_right"]:
		Input.action_press(action)
		await create_timer(1.5).timeout
		print("WALK %s: speed %.2f m/s at full stick" % [action, _score.speed])
		Input.action_release(action)
		await create_timer(2.0).timeout
		_line("PAUSE after %s" % action)
	for action in ["shift_weight_right", "shift_weight_left"]:
		Input.action_press(action)
		await create_timer(1.5).timeout
		_line("LEAN %s" % action)
		Input.action_release(action)
		await create_timer(1.0).timeout

	_contour(scene.get_node("Terrain") as Node3D)

	# COST and RATE while walking 4 s.
	_drain()
	var sends := _score.sends
	var bytes := [0, 0]
	var total := 0
	var largest := 0
	Input.action_press("move_forward")
	for i in 240:
		await physics_frame
		total += _score.update_microseconds
		largest = maxi(largest, _score.update_microseconds)
		var drained := _drain()
		bytes[0] += drained[0]
		bytes[1] += drained[1]
	Input.action_release("move_forward")
	var stream := scene.get_node("Stream") as StreamSurface
	var p := (scene.get_node("Player") as Node3D).global_position
	var start := Time.get_ticks_usec()
	for i in 100:
		stream.nearest_water(p)
	var water_cost := (Time.get_ticks_usec() - start) / 100.0
	print("COST update_controls and inputs: mean %.1f µs, largest %d µs per tick; nearest_water() %.0f µs per call (called 10 times per second)" % [total / 240.0, largest, water_cost])
	print("RATE %.1f /music/controls per second, %.0f bytes per second; all OSC from the scene %.0f bytes per second" % [(_score.sends - sends) / 4.0, bytes[0] / 4.0, bytes[1] / 4.0])
	quit(0)


func _line(label: String) -> void:
	var state: String = ["none", "stable", "marginal", "outside"][_score.monitor.state]
	print("%s: margin %+.3f m (%s), lean %+.3f m, speed %.2f m/s -> tension target %.2f, tension %.2f" % [label, _score.margin, state, _score.lean, _score.speed, _score.tension_goal, _score.tension])


func _heights(terrain: Node3D) -> void:
	var counts := [0, 0, 0]
	var low := INF
	var high := -INF
	var n := 0
	var thresholds := _score.mapping.register_thresholds
	for i in 129:
		for j in 129:
			var h: float = terrain.height_at(-64.0 + i, -64.0 + j)
			low = minf(low, h)
			high = maxf(high, h)
			counts[HysteresisLevels.plain_level(h, thresholds)] += 1
			n += 1
	print("HEIGHTS %.2f to %.2f m over the 128 m square; area below 2 m %.0f %%, 2-7 m %.0f %%, above 7 m %.0f %%" % [low, high, 100.0 * counts[0] / n, 100.0 * counts[1] / n, 100.0 * counts[2] / n])


## Walks around the mound on circles. On the circle of radius
## 22 sqrt(2 ln(12 / 7)) = 22.8 m the mound alone is 7 m high (12 exp(-r² /
## (2 · 22²)) = 7); the tilt and the ripples move the terrain up and down
## across the register threshold along the way.
##
## The variants: [label, filtered altitude?, band (m), dwell (s)]. The
## first three are the CONTOUR lines; all of them go into the TWEAK line
## (README T1-T3).
func _contour(terrain: Node3D) -> void:
	var m := _score.mapping
	var variants := [
		["plain", false, 0.0, 0.0],
		["filter only", true, 0.0, 0.0],
		["filter + band + dwell", true, m.register_band, m.register_dwell],
		["no filter, band + dwell", false, m.register_band, m.register_dwell],
		["filter + dwell, band 0", true, 0.0, m.register_dwell],
		["filter + band, dwell 0", true, m.register_band, 0.0],
		["filter + band 1.5 m + dwell", true, 1.5, m.register_dwell],
	]
	var center := 22.0 * sqrt(2.0 * log(12.0 / 7.0))
	var totals := []
	totals.resize(variants.size())
	totals.fill(0)
	for radius in [center - 2.0, center - 1.0, center, center + 1.0, center + 2.0]:
		var counts := _walk_circle(terrain, m, radius, variants)
		for k in variants.size():
			totals[k] += counts[k]
	print("CONTOUR all five circles: plain %d, filter only %d, filter + band + dwell %d" % [totals[0], totals[1], totals[2]])
	var parts := PackedStringArray()
	for k in variants.size():
		parts.append("%s %d" % [variants[k][0], totals[k]])
	print("TWEAK register changes on the five circles: " + ", ".join(parts))


## One circle; prints a line and returns the change count of each variant.
func _walk_circle(terrain: Node3D, m: ScoreMapping, radius: float, variants: Array) -> Array:
	var speed := 1.5
	var dt := 1.0 / 60.0
	var steps := int(TAU * radius / speed / dt)
	var levels := []
	var h0: float = terrain.height_at(radius, 0.0)
	for v: Array in variants:
		var hl := HysteresisLevels.new(m.register_thresholds, v[2], v[3])
		hl.reset(h0)
		levels.append(hl)
	var y := h0
	var low := INF
	var high := -INF
	var filtered_low := INF
	var filtered_high := -INF
	for k in steps:
		var angle := TAU * k / steps
		var h: float = terrain.height_at(radius * cos(angle), radius * sin(angle))
		y = ScoreMapper.follow(y, h, dt, m.altitude_time, m.altitude_time)
		low = minf(low, h)
		high = maxf(high, h)
		filtered_low = minf(filtered_low, y)
		filtered_high = maxf(filtered_high, y)
		for i in variants.size():
			(levels[i] as HysteresisLevels).update(y if variants[i][1] else h, dt)
	var counts := []
	for hl: HysteresisLevels in levels:
		counts.append(hl.changes)
	# Q: Why print the start?
	# A: reset() starts every variant at the plain level of the first
	#    point, whatever its band. A lap that starts high and never falls
	#    below the lower edge of the band makes no change, however high it
	#    climbs (README T3).
	var start := ScoreMapper.REGISTER_NAMES[HysteresisLevels.plain_level(h0, m.register_thresholds)]
	print("CONTOUR r %.1f m, %.0f s: start %.2f m (%s), heights %.2f to %.2f m, filtered %.2f to %.2f m; register changes: plain %d, filter only %d, filter + band %.2f m + dwell %.0f s %d" % [radius, steps * dt, h0, start, low, high, filtered_low, filtered_high, counts[0], counts[1], m.register_band, m.register_dwell, counts[2]])
	return counts


## Reads every waiting packet; returns [bytes of /music/controls, all bytes].
func _drain() -> Array:
	var bytes := [0, 0]
	while _socket.get_available_packet_count() > 0:
		var packet := _socket.get_packet()
		bytes[1] += packet.size()
		var result := OscDecoder.decode(packet)
		if result.ok() and result.messages.size() == 1 and result.messages[0].address == ScoreMapper.CONTROLS_ADDRESS:
			bytes[0] += packet.size()
	return bytes
