class_name VoiceSample
extends Resource
## A recorded sound named for both engines (Lesson 29): the AudioStream
## that Godot plays and the index of the same file in ~mix.sampleFiles of
## audio/supercollider/29_mix.scd, which SuperCollider plays from a Buffer.
##
## How the files relate (decision 0004: a scene assigns a Data resource,
## and the Data resource refers to the export):
##   game/assets/audio/samples/vo_murmur_01.wav   the export, written by
##                                    tools/mix_assets.sh
##   game/data/audio/vo_murmur_01.tres   this Resource, pointing at it
##   VoiceLine (src/mix/voice_line.gd)   plays `stream` in Godot, or sends
##                                    /mix/voice sample_index
## Swapping the recording is one field edit in the .tres; the scene and
## the code stay as they are.

## The sample as Godot imports it (as PCM: game/assets/README.md).
@export var stream: AudioStream
## Index into ~mix.sampleFiles of 29_mix.scd: the same file, which block 3
## loads into a Buffer.
@export var sample_index := 0
