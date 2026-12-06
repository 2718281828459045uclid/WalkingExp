class_name BeatFollower
extends Node
## Follows the beat clock of SuperCollider's score (Lesson 28): reads
## /music/beat and /music/bar from an OscReceiver, schedules a pulse at the
## moment each beat sounds, and measures latency and jitter.
##
## How the files control each other:
##   receiver (OscReceiver)     calls on_beat() and on_bar() per message
##   audio/supercollider/28_score.scd   the beat routine of block 3
##                              (started by block 4) sends, on every beat
##                              of its TempoClock, one bundle:
##     time tag   the time the beat sounds: the routine's logical time plus
##                `lead` (the server latency, s.latency)
##     /music/beat  bar beat beats_per_bar tempo lead     i i i f f
##       bar            bar number since the clock started (0, 1, ...)
##       beat           beat within the bar (0 = downbeat)
##       beats_per_bar  4
##       tempo          beats per minute
##       lead           seconds between sending and sounding (s.latency)
##     /music/bar   bar chord mode      i s s   (in the downbeat's bundle)
##       chord          Roman numeral of the bar's chord ("I", "IV", ...)
##       mode           "ionian", "dorian" or "aeolian"
##   src/music/beat_pulse.gd    reads pulse_value() every frame and draws it
##   src/lessons/generative_score.gd   prints describe() on the HUD
##
## Times: Unix seconds from Time.get_unix_time_from_system() on this side;
## sclang converts its logical time to the same system clock when it writes
## a time tag. Both programs run on one machine, so the clocks agree to the
## extent that both read the same system time (README P9).
##
##   sclang logical time s ─── send ──▶ arrival a (poll) ─── wait ──▶ tag
##                         └──────────── lead ────────────────────────┘
##   latency  L = a - (tag - lead)     how late the message is read
##   headroom   = tag - a = lead - L   how early it arrives before it sounds
##   jitter       standard deviation of L over the last `window` beats

const BEAT_ADDRESS := "/music/beat"
const BAR_ADDRESS := "/music/bar"

@export var receiver: OscReceiver
## Number of recent beats in the statistics.
@export_range(4, 1024) var window: int = 64
## Time constant of the pulse's decay, in seconds.
@export_range(0.01, 1.0, 0.01) var pulse_decay: float = 0.12
## Strength of a pulse on beats 1-3; the downbeat pulses at 1.
@export_range(0.0, 1.0, 0.05) var offbeat_strength: float = 0.55

var bar := -1
var beat := -1
var beats_per_bar := 4
var tempo_bpm := 0.0
var lead := 0.0
var chord := ""
var mode_name := ""
var beats_received := 0
## Beats read after their tag time: their pulse comes late.
var late := 0
## Latencies of the last `window` beats, seconds, oldest first.
var latencies := PackedFloat64Array()
## Smallest headroom seen, seconds.
var smallest_headroom := INF
## Pulses shown so far, and the Unix time and strength of the last one.
var pulses := 0
var pulse_time := -INF
var pulse_strength := 0.0

## Pulses waiting for their time: [tag (Unix s), strength]. Kept in arrival
## order; the tags of one clock only grow, so the first is the earliest.
var _pending: Array = []


func _ready() -> void:
	if receiver != null:
		receiver.register(BEAT_ADDRESS, on_beat)
		receiver.register(BAR_ADDRESS, on_bar)


func _process(_delta: float) -> void:
	release(Time.get_unix_time_from_system())


## Handles one /music/beat message.
func on_beat(message: OscDecoder.Message) -> void:
	if message.args.size() < 5:
		return
	bar = int(message.args[0])
	beat = int(message.args[1])
	beats_per_bar = maxi(1, int(message.args[2]))
	tempo_bpm = float(message.args[3])
	lead = float(message.args[4])
	beats_received += 1
	var strength := 1.0 if beat == 0 else offbeat_strength
	# Q: What if the bundle carries no time (tag 0 = "immediately")?
	# A: Then nothing says when the beat sounds; the pulse shows at once and
	#    the beat gives no latency sample.
	if message.timetag <= 0.0:
		_show(message.arrival_unix, strength)
		return
	var headroom := message.timetag - message.arrival_unix
	smallest_headroom = minf(smallest_headroom, headroom)
	latencies.append(latency_of(message.timetag, lead, message.arrival_unix))
	if latencies.size() > window:
		latencies = latencies.slice(latencies.size() - window)
	# Q: Why wait for the tag instead of pulsing on arrival?
	# A: The bundle leaves sclang `lead` seconds before the synths sound
	#    (sclang schedules its own sound bundles with the same latency). A
	#    pulse on arrival would flash about lead - L early: 190 ms at the
	#    default latency of 0.2 s. The sound would then trail the picture by
	#    190 ms, far above the 125 ms by which sound may trail the picture
	#    before people notice (ITU-R BT.1359, cited in Lesson 05).
	if headroom < 0.0:
		late += 1
		_show(message.arrival_unix, strength)
	else:
		_pending.append([message.timetag, strength])


## Handles one /music/bar message.
func on_bar(message: OscDecoder.Message) -> void:
	if message.args.size() < 3:
		return
	chord = String(message.args[1])
	mode_name = String(message.args[2])


## Shows the pulses whose time has come. Called every frame with the
## current Unix time; the tests call it with chosen times.
func release(now: float) -> void:
	while not _pending.is_empty() and float(_pending[0][0]) <= now:
		var entry: Array = _pending.pop_front()
		_show(float(entry[0]), float(entry[1]))


## Brightness of the pulse at a time: the last pulse's strength decaying
## as exp(-t / pulse_decay).
func pulse_value(now: float = Time.get_unix_time_from_system()) -> float:
	if pulses == 0:
		return 0.0
	var t := maxf(0.0, now - pulse_time)
	return pulse_strength * exp(-t / pulse_decay)


func pending_count() -> int:
	return _pending.size()


## L = a - (tag - lead): seconds between the moment sclang meant to send
## (its logical time) and the moment this game read the packet.
static func latency_of(tag: float, lead_seconds: float, arrival: float) -> float:
	return arrival - (tag - lead_seconds)


## The q-quantile (0..1) of the recent latencies, by sorting; NAN if none.
func latency_quantile(q: float) -> float:
	if latencies.is_empty():
		return NAN
	var sorted := latencies.duplicate()
	sorted.sort()
	var index := clampi(int(round(q * (sorted.size() - 1))), 0, sorted.size() - 1)
	return sorted[index]


func latency_median() -> float:
	return latency_quantile(0.5)


## Standard deviation of the recent latencies (the jitter); NAN with fewer
## than two.
func latency_jitter() -> float:
	var n := latencies.size()
	if n < 2:
		return NAN
	var mean := 0.0
	for x in latencies:
		mean += x
	mean /= n
	var sum := 0.0
	for x in latencies:
		sum += (x - mean) * (x - mean)
	return sqrt(sum / (n - 1))


## One line for the HUD.
func describe() -> String:
	if beats_received == 0:
		return "no /music/beat yet (run blocks 1-4 of 28_score.scd)"
	var text := "bar %d beat %d/%d at %.0f bpm" % [bar, beat + 1, beats_per_bar, tempo_bpm]
	if not chord.is_empty():
		text += ", chord %s %s" % [chord, mode_name]
	if latencies.size() >= 2:
		text += "; latency median %.1f ms, jitter %.1f ms, headroom min %.0f ms, late %d" % [latency_median() * 1000.0, latency_jitter() * 1000.0, smallest_headroom * 1000.0, late]
	return text


func _show(time: float, strength: float) -> void:
	pulse_time = time
	pulse_strength = strength
	pulses += 1
