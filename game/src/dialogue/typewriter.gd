class_name Typewriter
extends RefCounted
## The reveal rule of the dialogue box (Lesson 32): how many characters are
## visible after `elapsed` seconds at `rate` characters per second.
##
## How the files relate:
##   DialogueBox   accumulates elapsed time per frame and writes the count
##                 to RichTextLabel.visible_characters
##   RichTextLabel.get_total_character_count()   the total: the characters
##                 that are drawn, without BBCode tags. A tag such as
##                 [color=#c8a060] is 15 characters of the string and none
##                 of the text; counting the string would stall the reveal
##                 for half a second at 30 characters per second while the
##                 tag "appears" (README P3).
##
## The count is a function of elapsed time, not of frames: at 30 characters
## per second, 60 frames per second reveal one character every second
## frame, 144 frames per second one character in about five of them, and a
## frame that takes 0.1 s reveals 3. The line takes total / rate seconds at
## any frame rate.

## Rounding guard. Six frames of 1/60 s add up to 0.09999999999999999 s in
## 64-bit floats; at 30 characters per second that is 2.9999999999999996
## characters, and floor() gives 2 where 3 are due (measured). The guard
## makes it 3.
const EPSILON := 1e-9


## Characters visible after `elapsed` seconds: floor(elapsed * rate),
## between 0 and `total`. A rate of 0 or less shows everything at once.
static func visible_count(elapsed: float, rate: float, total: int) -> int:
	if total <= 0:
		return 0
	if rate <= 0.0:
		return total
	if elapsed <= 0.0:
		return 0
	return mini(total, int(floor(elapsed * rate + EPSILON)))


## Seconds until all `total` characters are visible.
static func duration(total: int, rate: float) -> float:
	if rate <= 0.0 or total <= 0:
		return 0.0
	return float(total) / rate
