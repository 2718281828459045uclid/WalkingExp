class_name VoiceLine
extends Node
## The sampled voice line of Lesson 29, played by one of two engines:
##   SuperCollider   /mix/voice 0 -> 29_mix.scd plays the sample from a
##                   Buffer on the voice bus: its strip, the zone reverbs
##                   (crossfaded), the duck of music and ambience
##   Godot           internal AudioStreamPlayers play the same file (the
##                   stream of the `sample` export): one dry on the bus
##                   Voice, one per zone on that zone's reverb bus
##                   (MixBusLayout), each at the voice's send times
##                   sqrt(the zone's share)
##
## The rule for which engine plays what (README section 3.9, decision 0029):
## a sound whose material is a recording plays from a sample; a sound that
## follows the game's state from moment to moment (steps, wind, water, the score) is
## synthesized. The sample plays in SuperCollider while SuperCollider runs,
## so that one mix holds every sound; without it, in Godot, at the same
## loudness and with reverbs of the same RT60 and wet level.
##
## How the files control each other:
##   VoiceSample (data/audio/vo_murmur_01.tres)   names the sample for both
##                   engines: the AudioStream and the index in ~mix.sampleFiles
##   MusicIn (OscReceiver, Lesson 28)   delivers /mix/ready from 29_mix.scd
##                   block 4, once per second: "SuperCollider has the buffers"
##   ZoneAudio (ZoneReporter)   the zones' shares at the player
##   Osc (OscSender)  sends /mix/voice
##   tools/mix_godot.sh check   measures this node's Godot path against the
##                   SuperCollider render of the same line
##
## Levels (README P8). SuperCollider: dry = x * g, wet_k = (x * g * s) * h_k
## * w_k * sqrt(share_k), with g the voice fader, s its send, h_k the unit-
## energy impulse response and w_k the zone's wet gain. Godot: the dry
## player at g; the wet player of zone k at g * s * sqrt(share_k), into a
## reverb bus whose volume makes its impulse energy w_k^2 (MixBusLayout).
##
## Q: Why "auto" waits for /mix/ready instead of sending /mix/voice always?
## A: UDP gives no answer. Without the heartbeat the game cannot know
##    whether anyone plays the line; with it, a missing SuperCollider costs
##    2.5 s of silence at most, after which Godot plays the line itself.

enum Route { AUTO, SUPERCOLLIDER, GODOT }
const ROUTE_NAMES: PackedStringArray = ["auto", "SuperCollider", "Godot"]
const PLAY_ADDRESS := "/mix/voice"
const READY_ADDRESS := "/mix/ready"
## Below this volume a player counts as silent.
const SILENT_DB := -80.0

## The voice line for both engines (the scene assigns
## data/audio/vo_murmur_01.tres).
@export var sample: VoiceSample
## The zones and their shares at the player.
@export var zone_reporter: ZoneReporter
## The return channel from SuperCollider (the scene's MusicIn).
@export var receiver: OscReceiver
@export var route: Route = Route.AUTO
## The voice fader and send, dB: copies of ~mix.families voice gainDb and
## sendDb of 29_mix.scd, the one source. tools/mix_assets.sh writes them to
## ir_manifest.json (voice_gain_db, voice_send_db). Every Godot copy (these
## defaults, the Voice node of each scene from Lesson 29 on, and Lesson 32's
## DialogueSound.blip_volume_db) must equal the manifest:
## test_29_mix_scene.gd and test_32_dialogue_scene.gd check it.
@export var volume_db := -11.1
@export var send_db := -12.0
## Seconds after the last /mix/ready that SuperCollider counts as running.
@export var ready_timeout := 2.5

var sender: OscSender
## Time.get_ticks_usec() of the last /mix/ready, -1 before the first.
var last_ready_usec := -1
var plays_supercollider := 0
var plays_godot := 0
## The engine of the last play(), "" before the first.
var last_engine := ""
var _dry: AudioStreamPlayer
## One wet player per zone of zone_reporter, in its order.
var _wet: Array[AudioStreamPlayer] = []


func _ready() -> void:
	if sender == null:
		sender = get_node_or_null("/root/Osc") as OscSender
	if receiver != null:
		receiver.register(READY_ADDRESS, _on_ready_message)
	# Q: Why plain AudioStreamPlayers and not an AudioStreamPlayer3D?
	# A: The voice belongs to the player, at the player. The listener is the
	#    camera, meters behind; distance and panning would make the level
	#    depend on the camera. SuperCollider plays the line at the same level
	#    on every channel; a plain player does the same.
	_dry = _make_player("Dry", MixBusLayout.VOICE)
	if zone_reporter != null:
		for zone in zone_reporter.zones:
			_wet.append(_make_player("Wet_" + String(zone.zone_name), ReverbZone.bus_name_for(zone.zone_name)))


func _exit_tree() -> void:
	if receiver != null:
		receiver.unregister(READY_ADDRESS, _on_ready_message)
	for p in players():
		if p != null:
			p.stop()


func _process(_delta: float) -> void:
	# The shares change while the line plays (the player walks); the wet
	# volumes follow once per frame.
	if _dry != null and _dry.playing:
		_apply_volumes()


## Whether SuperCollider sent /mix/ready within ready_timeout seconds.
func supercollider_ready() -> bool:
	return last_ready_usec >= 0 and (Time.get_ticks_usec() - last_ready_usec) <= int(ready_timeout * 1e6)


## The engine that play() would use now.
func engine_now() -> Route:
	if route != Route.AUTO:
		return route
	return Route.SUPERCOLLIDER if supercollider_ready() else Route.GODOT


## Plays the line. Returns the engine used.
func play() -> Route:
	var engine := engine_now()
	if engine == Route.SUPERCOLLIDER:
		if sender != null:
			sender.send(PLAY_ADDRESS, [sample.sample_index if sample != null else 0])
		plays_supercollider += 1
	else:
		_apply_volumes()
		# Started in the same frame, the players begin in the same mix
		# block: the wet copies stay aligned with the dry line.
		_dry.play()
		for wet in _wet:
			wet.play()
		plays_godot += 1
	last_engine = ROUTE_NAMES[engine]
	return engine


## The wet volume (dB) of a zone with share `share`: fader + send +
## 20 log10(sqrt(share)) = fader + send + 10 log10(share).
static func wet_volume_db(fader_db: float, send: float, share: float) -> float:
	if share <= 0.0:
		return SILENT_DB
	return maxf(SILENT_DB, fader_db + send + 10.0 * log(share) / log(10.0))


func cycle_route() -> void:
	route = ((route + 1) % ROUTE_NAMES.size()) as Route


## The internal players: dry first, then one per zone (for the tools).
func players() -> Array[AudioStreamPlayer]:
	var out: Array[AudioStreamPlayer] = [_dry]
	out.append_array(_wet)
	return out


func describe() -> String:
	var state := "SuperCollider ready" if supercollider_ready() else "no /mix/ready"
	var now := ROUTE_NAMES[engine_now()]
	var text := "voice [F11]: route %s [Shift+F11] -> %s (%s)" % [ROUTE_NAMES[route], now, state]
	if last_engine != "":
		text += ", last played by %s" % last_engine
	return text


func _apply_volumes() -> void:
	_dry.volume_db = volume_db
	var shares := zone_reporter.shares if zone_reporter != null else PackedFloat64Array()
	for i in _wet.size():
		var share := shares[i] if i < shares.size() else 0.0
		_wet[i].volume_db = wet_volume_db(volume_db, send_db, share)


func _make_player(player_name: String, bus: StringName) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.name = player_name
	p.stream = sample.stream if sample != null else null
	p.bus = bus
	add_child(p, false, Node.INTERNAL_MODE_FRONT)
	return p


func _on_ready_message(_message: OscDecoder.Message) -> void:
	last_ready_usec = Time.get_ticks_usec()
