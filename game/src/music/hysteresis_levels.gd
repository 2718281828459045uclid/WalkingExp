class_name HysteresisLevels
extends RefCounted
## Chooses one of several levels for a continuous value, with a dead band
## around each threshold and a least time between changes (Lesson 28).
## A Schmitt trigger (Schmitt, 1938) with more than two states.
##
##   value ──────────────────────────────────────────────────────▶
##   level 0          │ t1 │          level 1          │ t2 │  level 2
##                 t1-h  t1+h                       t2-h  t2+h
##   up:   from level k to k + 1 when value > t(k+1) + h
##   down: from level k to k - 1 when value < t(k) - h
##   between t - h and t + h the level stays what it was
##
## ScoreMapper uses one for the register (altitude) and one for the mode
## (sun elevation). tests/test_28_score_mapper.gd checks the steps, the band
## and the dwell.
##
## Q: Why both a band and a least time ("dwell")?
## A: The band stops a value that wobbles across a threshold from switching
##    back and forth, as long as the wobble's amplitude stays below h
##    (README P5). The dwell bounds how often the level can change at all,
##    whatever the input does: at most once per dwell seconds. A musical
##    change (a new mode, a new register) needs time to be heard as one.

## Ascending thresholds t1 < t2 < ...; there are thresholds.size() + 1 levels.
var thresholds := PackedFloat64Array()
## Half-width h of the dead band around each threshold.
var band := 0.0
## Least time between two changes, in seconds.
var dwell := 0.0
## The current level, 0 .. thresholds.size().
var level := 0
## Seconds since the last change.
var since_change := INF
## Number of changes so far.
var changes := 0


func _init(new_thresholds: PackedFloat64Array = PackedFloat64Array(), new_band: float = 0.0, new_dwell: float = 0.0) -> void:
	thresholds = new_thresholds
	band = new_band
	dwell = new_dwell


## The level of a value without hysteresis: the number of thresholds below it.
static func plain_level(value: float, list: PackedFloat64Array) -> int:
	var k := 0
	for t in list:
		if value > t:
			k += 1
	return k


## Starts at the plain level of a value, with no dwell to wait out.
func reset(value: float) -> void:
	level = plain_level(value, thresholds)
	since_change = INF
	changes = 0


## Advances by delta seconds with the input value; returns the level.
func update(value: float, delta: float) -> int:
	since_change += delta
	var target := level
	if level < thresholds.size() and value > thresholds[level] + band:
		target = level + 1
	elif level > 0 and value < thresholds[level - 1] - band:
		target = level - 1
	# Q: Why one level per update, even when the value jumped past two
	#    thresholds?
	# A: The next update moves on (after the dwell), so a jump arrives one
	#    level at a time. A score that leaps from the low register to the
	#    high one passes through the middle, which keeps the change audible
	#    as motion rather than as a cut.
	if target != level and since_change >= dwell:
		level = target
		since_change = 0.0
		changes += 1
	return level
