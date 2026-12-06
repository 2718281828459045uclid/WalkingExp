class_name SwappableVoiceLine
extends VoiceLine
## The Lesson 29 voice line, with players that follow its sample (Lesson 30).
##
## VoiceLine (src/mix/voice_line.gd) copies `sample.stream` into its five
## players once, in _ready(). When the asset registry later puts a new
## AudioStream into `sample.stream` (an override dropped into user://), the
## players still hold the old one: a copied reference goes stale. This
## subclass compares before each play and hands the new stream to every
## player. The Lesson 30 scene uses it for the node Voice; the Lesson 29
## scene keeps VoiceLine.
##
## A reload in place (the editor reimports the .wav) needs none of this:
## the AudioStreamWAV object stays the same and its data changes.

## Number of times play() found a new stream and handed it to the players.
var stream_swaps := 0


func play() -> Route:
	var stream := sample.stream if sample != null else null
	var swapped := false
	for p in players():
		# Q: Why compare object identity and not contents?
		# A: Identity is what went stale. A reload in place keeps the
		#    object, so the players already play the new data.
		if p != null and p.stream != stream:
			p.stop()
			p.stream = stream
			swapped = true
	if swapped:
		stream_swaps += 1
	return super()
