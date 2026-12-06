class_name DialogueCondition
extends Resource
## A test on one game-state flag (Lesson 32): "flag is expected".
##
## How the files relate:
##   DialogueLine.condition     the line is shown only when the test passes;
##                              otherwise the runner skips to the line's next
##   DialogueChoice.condition   the choice is offered only when it passes
##   DialogueRunner.flags       the state the test reads: a Dictionary from
##                              flag name (StringName) to bool, written by
##                              lines, choices, and game code (the lesson
##                              root sets climbed_face when a climb starts)
##
## A flag that was never written reads as false. One flag per condition
## keeps the data readable; Lesson 32 exercise E4 asks for and/or.

## The flag to read. Empty: the test always passes.
@export var flag: StringName = &""
## The value the flag must have.
@export var expected := true


## Whether the test passes for the given flags.
func passes(flags: Dictionary) -> bool:
	if flag == &"":
		return true
	return bool(flags.get(flag, false)) == expected


func describe() -> String:
	if flag == &"":
		return "always"
	return String(flag) if expected else "not " + String(flag)
