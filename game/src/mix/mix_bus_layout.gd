class_name MixBusLayout
extends RefCounted
## Builds Godot's audio buses for Lesson 29 through the AudioServer API.
## tools/mix_godot.sh (mode fit) calls build() with the fitted reverbs and
## saves AudioServer.generate_bus_layout() as
## game/data/audio/mix_bus_layout.tres; the Lesson 29 scene's root assigns
## that file (AudioServer.set_bus_layout) when the scene starts.
##
## The buses (each sends to Master):
##   Master            AudioEffectHardLimiter, ceiling -1 dB, as \mixMaster
##   Voice             the Godot voice line (VoiceLine), 0 dB: the fader is
##                     the player's volume_db
##   Reverb_<zone>     one per ReverbZone: AudioEffectReverb, dry 0, wet 1,
##                     room size and damping fitted to the zone's RT60,
##                     predelay the zone's; the bus volume scales the
##                     reverb's impulse energy to the zone's wet level
##
## How the files relate:
##   ReverbZone        names its reverb bus (bus_name_for())
##   VoiceLine         plays the dry line on the bus VOICE and one wet copy
##                     per zone on its reverb bus, at the zone's share
##   tools/godot/mix_godot.gd   fits room size per zone, measures energy,
##                     calls build(), saves the layout, checks it
##
## Q: Why build the layout with code and save it, instead of clicking the
##    buses together in the editor's Audio panel?
## A: The numbers come from measurements (room size by bisection, volume
##    from the measured energy). Code that measures and writes them can run
##    again when a zone changes; numbers typed by hand go stale.

const VOICE := &"Voice"
const CEILING_DB := -1.0


## Replaces every bus with the Lesson 29 layout. fits: one Dictionary per
## zone with name, room_size, damping, predelay_ms, volume_db.
static func build(fits: Array) -> void:
	# Bus 0 (Master) cannot be removed; the rest go.
	while AudioServer.bus_count > 1:
		AudioServer.remove_bus(AudioServer.bus_count - 1)
	while AudioServer.get_bus_effect_count(0) > 0:
		AudioServer.remove_bus_effect(0, 0)
	AudioServer.set_bus_volume_db(0, 0.0)
	var limiter := AudioEffectHardLimiter.new()
	limiter.ceiling_db = CEILING_DB
	AudioServer.add_bus_effect(0, limiter)
	_add_bus(VOICE, 0.0)
	for fit: Dictionary in fits:
		var index := _add_bus(ReverbZone.bus_name_for(StringName(fit["name"])), float(fit["volume_db"]))
		AudioServer.add_bus_effect(index, reverb_for(fit))


## The reverb effect of one zone's fit.
static func reverb_for(fit: Dictionary) -> AudioEffectReverb:
	var reverb := AudioEffectReverb.new()
	reverb.dry = 0.0
	reverb.wet = 1.0
	reverb.room_size = float(fit["room_size"])
	reverb.damping = float(fit["damping"])
	reverb.predelay_msec = float(fit["predelay_ms"])
	# Feedback on the predelay would add echoes the impulse response lacks.
	reverb.predelay_feedback = 0.0
	reverb.spread = 1.0
	reverb.hipass = 0.0
	return reverb


## The bus volume that scales a reverb with impulse energy `energy` (sum of
## squares of one channel's response to a unit impulse) to the zone's wet
## level: then a unit impulse returns energy 10^(wet_db / 10), as the unit-
## energy impulse response times wet in \mixZoneReverb does.
static func volume_for(energy: float, wet_db: float) -> float:
	return -10.0 * log(energy) / log(10.0) + wet_db


## The reverb of a bus by name, or null.
static func reverb_on(bus_name: StringName) -> AudioEffectReverb:
	var index := AudioServer.get_bus_index(bus_name)
	if index < 0:
		return null
	for k in AudioServer.get_bus_effect_count(index):
		var effect := AudioServer.get_bus_effect(index, k)
		if effect is AudioEffectReverb:
			return effect
	return null


static func _add_bus(bus_name: StringName, volume_db: float) -> int:
	AudioServer.add_bus()
	var index := AudioServer.bus_count - 1
	AudioServer.set_bus_name(index, bus_name)
	AudioServer.set_bus_send(index, &"Master")
	AudioServer.set_bus_volume_db(index, volume_db)
	return index
