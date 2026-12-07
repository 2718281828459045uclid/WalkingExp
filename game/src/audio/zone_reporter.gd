class_name ZoneReporter
extends Node
## Sends the reverb zones' shares at the player to SuperCollider (Lesson
## 29): ten times a second, one OSC bundle with one message per zone
##
##   /env/zone  id weight name     i f s
##
## The shares of one bundle sum to 1 (ZoneBlend.composite). 29_mix.scd
## (block 4, OSCdef \envZone) sets the weights of \mixZoneReverb, whose
## Lag (0.3 s) smooths the steps between bundles.
##
## How the files control each other:
##   ReverbZone (src/mix/reverb_zone.gd)   weight_at(player position)
##   ZoneBlend (src/mix/zone_blend.gd)     raw weights -> shares
##   Osc (src/audio/osc_sender.gd)         the autoload that sends
##   RateClock (src/audio/rate_clock.gd)   which physics ticks send
##
## Q: Why the player's position and not the camera's (the listener)?
## A: The reverb describes the space the body is in. The camera of the
##    third-person view hangs a few meters behind and above the player;
##    in the crawl gap it is outside the passage. VoiceLine's Godot path
##    reads the same shares, so both engines use the same point.
##
## Q: Why one bundle with all zones instead of messages for changed zones?
## A: UDP may drop a packet. With all shares in every bundle, the next
##    bundle repairs a lost one within 0.1 s, and SuperCollider never holds
##    shares from two different moments.

const ADDRESS := "/env/zone"

## The node whose position is sampled (the player).
@export var player: Node3D
## Every zone, the default one (the open field) included.
@export var zones: Array[ReverbZone] = []
@export_range(0.0, 120.0) var send_rate_hz: float = 10.0:
	set(value):
		send_rate_hz = value
		_clock.rate_hz = value
## Meters above the player's origin (the feet, at the bottom of the
## capsule) at which the zones are sampled.
@export var sample_height := 0.0

var sender: OscSender
## The shares at the last tick, one per entry of `zones`.
var shares := PackedFloat64Array()
## Bundles sent.
var sends := 0
var _clock := RateClock.new(10.0)


func _ready() -> void:
	_clock.rate_hz = send_rate_hz
	if sender == null:
		sender = get_node_or_null("/root/Osc") as OscSender


func _physics_process(delta: float) -> void:
	if player == null or zones.is_empty():
		return
	shares = shares_at(player.global_position + Vector3.UP * sample_height)
	if _clock.tick(delta) and sender != null:
		var messages: Array = []
		for i in zones.size():
			messages.append(message_for(zones[i].zone_id, shares[i], zones[i].zone_name))
		if sender.send_bundle(0.0, messages):
			sends += 1


## The shares of all zones at a world point.
func shares_at(world_point: Vector3) -> PackedFloat64Array:
	var weights := PackedFloat64Array()
	var priorities := PackedFloat64Array()
	var default_index := -1
	for i in zones.size():
		weights.append(zones[i].weight_at(world_point))
		priorities.append(zones[i].priority)
		if zones[i].is_default:
			default_index = i
	return ZoneBlend.composite(weights, priorities, default_index)


## One /env/zone message: [address, [id, weight, name]].
static func message_for(zone_id: int, weight: float, zone_name: StringName) -> Array:
	return [ADDRESS, [zone_id, weight, String(zone_name)]]


## The zone with the largest share, or null.
func dominant() -> ReverbZone:
	var i := ZoneBlend.dominant(shares)
	return zones[i] if i >= 0 and i < zones.size() else null


## One line for the HUD: the shares above 0.005.
func describe() -> String:
	var parts := PackedStringArray()
	for i in mini(zones.size(), shares.size()):
		if shares[i] > 0.005:
			parts.append("%s %.2f" % [zones[i].zone_name, shares[i]])
	return ", ".join(parts) if not parts.is_empty() else "no zone"
