class_name ScoreMapper
extends Node
## The game-state mapping layer of Lesson 28: reduces what the player is
## doing and where to five musical controls, filters them so that the music
## does not flicker, and sends them to SuperCollider.
##
## How the files control each other:
##   player (Player subclass)    position (speed, altitude), ground state
##   climb (ClimbController)     climbing or not (Lesson 15)
##   posture (PostureController) crouch, crawl, scramble (Lessons 14, 16)
##   monitor (BalanceMonitor)    balance margin and support (Lesson 13)
##   day_cycle (DayCycle)        sun elevation (Lesson 19)
##   wind (WindDriver)           |w| at the player (Lesson 27)
##   stream (StreamSurface)      distance to the water (Lesson 25)
##   mapping (ScoreMapping)      every number of the mapping
##   HysteresisLevels            register and mode with dead bands
##   OscSender (the "Osc" autoload)   sends the messages below
##   audio/supercollider/28_score.scd   block 4's OSCdefs write the values
##                               into Pdefns that the patterns read
##
## Messages (README section 3.4):
##   /music/controls  intensity density tension register mode traversal
##                    f f f i i i      send_rate_hz per second (10)
##     intensity  0..1  speed and effort, rises in about 1 s, falls in 4 s
##     density    0..1  wind and water near the player
##     tension    0..1  balance margin while leaning (Lesson 14's weight
##                       shift) and standing still; 1 in the air
##     register   -1, 0, 1   low, mid, high: altitude with hysteresis
##     mode       0, 1, 2    aeolian, dorian, ionian: sun elevation with
##                           hysteresis
##     traversal  0..5  walk, crouch, crawl, scramble, climb, air
##   /music/traversal  name   s   on each change (after traversal_hold) and
##                    once at the start; the same state as a word
##
## Order in a physics tick: BalanceMonitor runs at priority -1 (Lesson 13)
## and has measured the pose; this node runs at priority 0 and reads it.

enum Traversal { WALK, CROUCH, CRAWL, SCRAMBLE, CLIMB, AIR }

const TRAVERSAL_NAMES: PackedStringArray = ["walk", "crouch", "crawl", "scramble", "climb", "air"]
const REGISTER_NAMES: PackedStringArray = ["low", "mid", "high"]
const MODE_NAMES: PackedStringArray = ["aeolian", "dorian", "ionian"]
const CONTROLS_ADDRESS := "/music/controls"
const TRAVERSAL_ADDRESS := "/music/traversal"

@export var mapping: ScoreMapping
@export var player: Player
@export var climb: ClimbController
@export var posture: PostureController
@export var monitor: BalanceMonitor
@export var day_cycle: DayCycle
@export var wind: WindDriver
@export var stream: StreamSurface
@export_range(0.0, 60.0) var send_rate_hz: float = 10.0:
	set(value):
		send_rate_hz = value
		_clock.rate_hz = value
## Off: the controls jump to their targets every tick (README T1).
@export var smoothing := true
## Off: plain thresholds without band or dwell (README T2).
@export var hysteresis := true

## Where messages go. Left empty, _ready() takes the "Osc" autoload.
var sender: OscSender

## Inputs of the last tick.
var speed := 0.0
var altitude := 0.0
var margin := 0.0
var supported := false
## Sideways weight shift of Lesson 14, meters (negative is left).
var lean := 0.0
var sun_degrees := 0.0
var wind_speed := 0.0
## Meters to the nearest water; INF until the stream exists.
var water_distance := INF
## The traversal state of this tick, before the hold.
var traversal_now := Traversal.WALK

## Targets (unfiltered) and controls (filtered).
var intensity_goal := 0.0
var density_goal := 0.0
var tension_goal := 0.0
var intensity := 0.0
var density := 0.0
var tension := 0.0
var altitude_filtered := 0.0
var register_level := 1
var mode_level := 2
var traversal := Traversal.WALK

var sends := 0
var traversal_sends := 0
var update_microseconds := 0

var _register := HysteresisLevels.new()
var _mode := HysteresisLevels.new()
var _clock := RateClock.new(10.0)
var _water_clock := RateClock.new(10.0)
var _last_position := Vector3.ZERO
var _started := false
var _candidate := Traversal.WALK
var _candidate_time := 0.0


func _ready() -> void:
	_clock.rate_hz = send_rate_hz
	if sender == null:
		sender = get_node_or_null("/root/Osc") as OscSender


func _physics_process(delta: float) -> void:
	if player == null or mapping == null:
		return
	var start := Time.get_ticks_usec()
	read_inputs(delta)
	# Q: Why wait until the player stands on something?
	# A: The scene drops the player onto the terrain: on the first tick the
	#    position still reads 0, and then the capsule falls for 27 ticks
	#    (README O1). Started then, the score would begin with "air",
	#    tension 1 and the register of altitude 0. The music starts on the
	#    first tick with ground (or a grip) under the player.
	if not _started and traversal_now == Traversal.AIR:
		return
	update_controls(delta)
	update_microseconds = Time.get_ticks_usec() - start
	if sender != null and _clock.tick(delta):
		var message := controls_message()
		if sender.send(message[0], message[1]):
			sends += 1


## Reads the game's state into the input fields.
func read_inputs(delta: float) -> void:
	var p := player.global_position
	# Q: Why speed from the position and not player.velocity?
	# A: While climbing the capsule is moved by the climb controller, not by
	#    move_and_slide(), and its velocity stays 0 (Lesson 15). The change of
	#    position covers walking, crawling and climbing alike. The first tick
	#    has no previous position and reads 0.
	if _started and delta > 0.0:
		speed = minf((p - _last_position).length() / delta, 10.0)
	_last_position = p
	altitude = p.y
	traversal_now = classify()
	if monitor != null:
		supported = monitor.state != BalanceMonitor.State.NO_SUPPORT
		margin = monitor.margin if supported else 0.0
	if posture != null:
		lean = posture.shift.x
	if day_cycle != null:
		sun_degrees = rad_to_deg(day_cycle.sun_elevation)
	if wind != null:
		wind_speed = wind.sample(p).speed()
	# Q: Why look for the water only 10 times per second?
	# A: nearest_water() scans every segment of the stream (Lesson 26's
	#    handoff: the channel's buckets stay empty); README O6 measures its
	#    cost. The distance changes by at most 0.3 m in 0.1 s at walking speed.
	if stream != null and _water_clock.tick(delta):
		var near := stream.nearest_water(p)
		if not near.is_empty():
			water_distance = float(near["distance"])


## The traversal state of this tick, from the controllers.
func classify() -> Traversal:
	if climb != null and climb.state != ClimbController.State.WALKING:
		return Traversal.CLIMB
	var crawler := player as CrawlingPlayer
	if crawler != null:
		if crawler.mode == CrawlingPlayer.Mode.CRAWL:
			return Traversal.CRAWL
		if crawler.mode == CrawlingPlayer.Mode.SCRAMBLE:
			return Traversal.SCRAMBLE
	if player.get_ground_state() == Player.GroundState.AIR:
		return Traversal.AIR
	if posture != null and posture.posture == PostureController.Posture.CROUCH:
		return Traversal.CROUCH
	return Traversal.WALK


## Advances the traversal state, the targets, the filters and the levels.
func update_controls(delta: float) -> void:
	var m := mapping
	# Q: Why do the targets read the held traversal state and not this
	#    tick's?
	# A: A step down a 25 cm ledge puts the player in the air for 0.18 s
	#    (Lesson 02). Read as is, it would set the tension target to 1
	#    for 11 ticks: a blip of 0.45 in the tension through the 0.3 s rise.
	#    The held state ignores it, as the lead does.
	if _started:
		_hold_traversal(delta)
	else:
		traversal = traversal_now
		_candidate = traversal_now
	intensity_goal = intensity_target(m, speed, traversal)
	density_goal = density_target(m, wind_speed, water_distance)
	tension_goal = tension_target(m, margin, supported, speed, lean, traversal)
	if not _started:
		_start()
	if smoothing:
		intensity = follow(intensity, intensity_goal, delta, m.intensity_rise, m.intensity_fall)
		density = follow(density, density_goal, delta, m.density_time, m.density_time)
		tension = follow(tension, tension_goal, delta, m.tension_rise, m.tension_fall)
		altitude_filtered = follow(altitude_filtered, altitude, delta, m.altitude_time, m.altitude_time)
	else:
		intensity = intensity_goal
		density = density_goal
		tension = tension_goal
		altitude_filtered = altitude
	_register.thresholds = m.register_thresholds
	_register.band = m.register_band if hysteresis else 0.0
	_register.dwell = m.register_dwell if hysteresis else 0.0
	_mode.thresholds = m.mode_thresholds
	_mode.band = m.mode_band if hysteresis else 0.0
	_mode.dwell = m.mode_dwell if hysteresis else 0.0
	register_level = _register.update(altitude_filtered, delta)
	mode_level = _mode.update(sun_degrees, delta)


## The register as sent: -1 low, 0 mid, 1 high.
func register_value() -> int:
	return register_level - 1


## The address and arguments of /music/controls.
func controls_message() -> Array:
	return [CONTROLS_ADDRESS, [intensity, density, tension, register_value(), mode_level, int(traversal)]]


## Steps y toward x by one tick of a one-pole filter whose time constant is
## `rise` while x > y and `fall` while x < y.
##
## Q: Why two time constants?
## A: Music may answer a burst of effort at once and let go of it over
##    seconds: a phrase that collapses the moment the player stops sounds
##    like a switch. With rise 1 s and fall 4 s, a sprint is heard within a
##    second and fades over about 9 s (to 10 %, 4 ln 10 s; README P3).
static func follow(y: float, x: float, delta: float, rise: float, fall: float) -> float:
	var tau := rise if x > y else fall
	return y + (x - y) * OnePoleFilter.blend(delta, tau)


static func intensity_target(m: ScoreMapping, speed_now: float, state: Traversal) -> float:
	var effort := m.effort[int(state)] if int(state) < m.effort.size() else 0.0
	return clampf(speed_now / m.speed_full + effort, 0.0, 1.0)


static func density_target(m: ScoreMapping, wind_now: float, water_now: float) -> float:
	var water := exp(-water_now / m.water_distance) if is_finite(water_now) else 0.0
	return clampf(m.density_base + m.wind_weight * clampf(wind_now / m.wind_full, 0.0, 1.0) + m.water_weight * water, 0.0, 1.0)


## danger × lean × stillness; 1 in the air.
##   danger     0 with a safe margin, 1 at the edge of the support polygon
##   lean       0 without a weight shift, 1 at lean_full and beyond
##   stillness  1 standing, 0 at still_speed and faster
##
## Q: Why multiply by stillness?
## A: Lesson 13 measured a walking gait outside the static support polygon
##    in 93 % of the ticks at 3 m/s: walking is a controlled fall. Tension
##    from the margin would then follow every step.
## Q: Why multiply by the lean?
## A: Standing still, the margin depends on where the walk cycle left the
##    feet. Measured at the spawn and after four stops on the valley, in
##    seven runs of tools/score.sh: 26 of 35 pauses outside the polygon,
##    margins from -0.234 to +0.075 m (README O2). Tension from
##    the margin alone would then be 1 in most pauses. The weight shift of
##    Lesson 14 is the player's own act of balancing: the margin counts
##    while the player leans, in proportion to the lean.
static func tension_target(m: ScoreMapping, margin_now: float, has_support: bool, speed_now: float, lean_now: float, state: Traversal) -> float:
	if state == Traversal.AIR:
		return 1.0
	if not has_support:
		return 0.0
	var danger := clampf((m.safe_margin - margin_now) / (m.safe_margin - m.edge_margin), 0.0, 1.0)
	var leaning := clampf(absf(lean_now) / m.lean_full, 0.0, 1.0)
	var stillness := clampf(1.0 - speed_now / m.still_speed, 0.0, 1.0)
	return danger * leaning * stillness


## Lines for the HUD.
func describe() -> PackedStringArray:
	var lines := PackedStringArray()
	lines.append("score (Lesson 28): %s | intensity %.2f  density %.2f  tension %.2f | register %s | mode %s%s" % [TRAVERSAL_NAMES[traversal], intensity, density, tension, REGISTER_NAMES[register_level], MODE_NAMES[mode_level], "" if smoothing and hysteresis else "  (smoothing %s, hysteresis %s)" % ["on" if smoothing else "off", "on" if hysteresis else "off"]])
	var water := "%.1f m" % water_distance if is_finite(water_distance) else "-"
	lines.append("  in: speed %.2f m/s, altitude %.2f m (filtered %.2f), margin %s, lean %+.3f m, sun %.1f°, |w| %.2f m/s, water %s; %d /music/controls sent" % [speed, altitude, altitude_filtered, "%+.3f m" % margin if supported else "none", lean, sun_degrees, wind_speed, water, sends])
	return lines


## First tick: the controls start at their targets and the levels at their
## plain values, so the music begins where the player is.
func _start() -> void:
	_started = true
	intensity = intensity_goal
	density = density_goal
	tension = tension_goal
	altitude_filtered = altitude
	_register.thresholds = mapping.register_thresholds
	_register.reset(altitude)
	_mode.thresholds = mapping.mode_thresholds
	_mode.reset(sun_degrees)
	register_level = _register.level
	mode_level = _mode.level
	_send_traversal()


## The traversal state changes only after a new state has lasted
## traversal_hold seconds.
##
## Q: Why a hold here instead of a dead band?
## A: The traversal state is already discrete: there is no number to put a
##    band around. What makes it flicker are short episodes, such as the 11
##    ticks (0.18 s) in the air that Lesson 02 measured on a 25 cm step down.
##    A state must persist before it counts: a debounce, as for a switch.
func _hold_traversal(delta: float) -> void:
	if traversal_now != _candidate:
		_candidate = traversal_now
		_candidate_time = 0.0
	else:
		_candidate_time += delta
	var hold := mapping.traversal_hold if hysteresis else 0.0
	if _candidate != traversal and _candidate_time >= hold:
		traversal = _candidate
		_send_traversal()


func _send_traversal() -> void:
	if sender != null and sender.send(TRAVERSAL_ADDRESS, [TRAVERSAL_NAMES[traversal]]):
		traversal_sends += 1
