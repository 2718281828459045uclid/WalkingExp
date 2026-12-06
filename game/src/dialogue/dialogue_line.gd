class_name DialogueLine
extends Resource
## One line of a conversation (Lesson 32): who speaks, what is said, what
## comes next.
##
## How the files relate:
##   DialogueGraph.lines    holds the lines of one conversation by id
##   DialogueRunner         walks from line to line and emits line_started
##   DialogueBox            shows speaker and text, reveals the text at a
##                          rate, makes buttons for the choices
##   DialogueSound          plays `voice` through the scene's VoiceLine
##                          (Lesson 29), or typewriter blips when it is empty
##   VoiceSample (src/mix/voice_sample.gd, Lesson 29)   names a recording for
##                          both audio engines
##
## The text is BBCode for RichTextLabel: [b]bold[/b], [i]italic[/i],
## [color=#c8a060]color[/color], [wave]...[/wave]. Tags take no time in the
## reveal: the box counts visible characters (README P3).
##
## What follows a line:
##   no choices        `next`, when the player presses ui_accept
##   choices           the `next` of the picked choice; when no choice is
##                     available (all conditions fail), `next`
##   empty next        the conversation ends

## The name above the text. Empty: no speaker label.
@export var speaker := ""
## BBCode text.
@export_multiline var text := ""
## A recorded line to play when this line starts. Empty: blips.
@export var voice: VoiceSample
## Id of the line that follows. Empty: the conversation ends.
@export var next: StringName = &""
## Answers to pick from. Empty: the line is advanced with ui_accept.
@export var choices: Array[DialogueChoice] = []
## Shown only when this passes; otherwise the runner moves on to `next`
## without showing the line. Empty: always shown.
@export var condition: DialogueCondition
## Set to true when the line is shown. Empty: none.
@export var sets_flag: StringName = &""


func is_shown(flags: Dictionary) -> bool:
	return condition == null or condition.passes(flags)


## The choices whose condition passes, in their order.
func available_choices(flags: Dictionary) -> Array[DialogueChoice]:
	var out: Array[DialogueChoice] = []
	for choice in choices:
		if choice != null and choice.is_available(flags):
			out.append(choice)
	return out
