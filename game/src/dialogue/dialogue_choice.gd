class_name DialogueChoice
extends Resource
## One answer the player can pick at a line (Lesson 32).
##
## How the files relate:
##   DialogueLine.choices   holds these, in the order the box shows them
##   DialogueRunner.choose(index)   takes an index into the *available*
##                          choices (those whose condition passes), follows
##                          `next`, and writes `sets_flag`
##   DialogueBox            makes one Button per available choice

## The button's text (plain text; Buttons do not parse BBCode).
@export var text := ""
## Id of the line that follows this choice. Empty: the conversation ends.
@export var next: StringName = &""
## Offered only when this passes. Empty: always offered.
@export var condition: DialogueCondition
## Set to true when the choice is made. Empty: none.
@export var sets_flag: StringName = &""


func is_available(flags: Dictionary) -> bool:
	return condition == null or condition.passes(flags)
