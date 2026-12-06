class_name WaterAudioReporter
extends Node
## Sends the state of the water nearest the listener to SuperCollider and
## keeps a sound emitter on that water (Lesson 25).
##
## How the files control each other:
##   stream (StreamSurface)    nearest_water(listener position): the point,
##                             speed, flow, foam, distance
##   emitter (SoundEmitter)    Lesson 06's emitter, kind \stream; this node
##                             moves it to the nearest water point every
##                             physics tick, and Lesson 06's
##                             SpatialAudioReporter sends its /emitter/pos
##                             (azimuth, elevation, distance) as for any
##                             other emitter
##   RateClock                 which physics ticks send
##   OscSender.send (the "Osc" autoload)
##   audio/supercollider/25_water.scd   OSCdef(\envWater) sets the \stream
##                             synth's speed, flow and foam
##
## Message (README section 3.8 and P12):
##   /env/water  speed flow foam distance    f f f f   send_rate_hz per s
##     speed     m/s, the channel speed at the nearest water point
##     flow      0..1, log(1 + a) / log(1 + a_max) with a the upstream area
##               there (Lesson 24's blue channel, per stream sample)
##     foam      0..1, foam density at that point (FoamField)
##     distance  m, from the listener to that point; the same distance
##               reaches the \stream synth through /emitter/pos, so this
##               argument serves receivers without Lesson 06's emitters
##               (Lesson 28's score)
## Nothing is sent before the stream exists.

const ADDRESS := "/env/water"

@export var stream: StreamSurface
## The listener: the scene assigns the camera, as for SpatialAudioReporter.
@export var listener: Node3D
## Moved to the nearest water point. Optional.
@export var emitter: SoundEmitter
@export_range(0.0, 120.0) var send_rate_hz: float = 10.0:
	set(value):
		send_rate_hz = value
		_clock.rate_hz = value

## Where messages go. Left empty, _ready() takes the "Osc" autoload.
var sender: OscSender
## The last state found, for the HUD and the tests (nearest_water()).
var last_state: Dictionary = {}
var sends := 0

var _clock := RateClock.new(10.0)


func _ready() -> void:
	_clock.rate_hz = send_rate_hz
	if sender == null:
		sender = get_node_or_null("/root/Osc") as OscSender


func _physics_process(delta: float) -> void:
	if stream == null or listener == null:
		return
	var state := stream.nearest_water(listener.global_position)
	if state.is_empty():
		return
	last_state = state
	# Q: Why move the emitter every tick and send only at send_rate_hz?
	# A: The emitter's position is read by SpatialAudioReporter at its own
	#    rate (30 Hz, Lesson 06). Moving it every tick keeps that reading
	#    current; the water's speed and flow change little from one meter
	#    of the stream to the next and need fewer messages.
	if emitter != null:
		emitter.global_position = state["point"]
	if sender != null and _clock.tick(delta):
		var message := message_for(state)
		if sender.send(message[0], message[1]):
			sends += 1


## The address and arguments of /env/water for a nearest_water() result.
static func message_for(state: Dictionary) -> Array:
	return [ADDRESS, [float(state["speed"]), clampf(float(state["flow"]), 0.0, 1.0), clampf(float(state["foam"]), 0.0, 1.0), float(state["distance"])]]
