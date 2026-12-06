class_name MovementHold
extends RefCounted
## Holds the player's stick and stick look while the dialogue needs the
## stick for its buttons, and gives them back afterward (Lesson 32).
##
## Q: Why is this needed when DialogueBox already marks UI events handled?
## A: Marking an event handled stops the _unhandled_input() readers. The
##    player does not read movement there: Player._read_stick() polls
##    Input.get_vector() every physics tick, and polling sees the device's
##    state, handled or not. The left stick is also ui_up / ui_down
##    (Godot's defaults), and the arrow keys are look_up / look_down
##    (Lesson 00), so moving through the choices would walk the body and
##    turn the camera.
##
## Q: Why swap the StickResponse instead of setting walk_speed to 0?
## A: BodyPlayer divides by walk_speed (the walk cycle's amount, Lesson 11):
##    0 / 0 gave NaN bone rotations (measured). Every movement path reads
##    Player.stick_shaped: walking (Lesson 02), the crawl and scramble
##    wish (16), the forward lean (14), the climbing stick (15). A
##    StickResponse that returns zero for every raw vector holds them all,
##    and nothing else changes.
##
## Q: Why a subclass that returns zero, and not a plain StickResponse with
##    inner and outer deadzone 1.0?
## A: Input.get_vector() divides a vector longer than 1 by its length, in
##    32-bit floats. For some directions the quotient has length
##    1.0000001192 = 1 + 2^-23, one 32-bit step above 1 (measured: 32 of
##    3600 directions with the stick pushed past the rim). The plain
##    response tests magnitude <= inner_deadzone; 1.0000001192 <= 1.0 is
##    false, shape() clamps inverse_lerp(1, 1, m) = +inf to 1, and the raw
##    vector passes at full length: the player walked at 2.9 m/s with the
##    choices on screen. HeldStickResponse makes no comparison at all.
##
## Only properties the object has are touched: stick_response and
## stick_look_speed (Player, Lessons 02 and 00). No earlier script changes.


## A StickResponse that maps every raw vector to zero, whatever its length.
class HeldStickResponse extends StickResponse:
	func apply(_raw: Vector2) -> Vector2:
		return Vector2.ZERO

	func shape(_magnitude: float) -> float:
		return 0.0


var target: Object
## Property name -> value before the hold.
var saved: Dictionary = {}
## The response that holds the stick: every raw vector maps to zero.
var held_response := HeldStickResponse.new()


func is_held() -> bool:
	return target != null


## The property values while held.
func held_values() -> Dictionary:
	return {"stick_response": held_response, "stick_look_speed": 0.0}


## Saves the properties of `object` and sets the held values. A second
## hold while held does nothing (the first values stay saved).
func hold(object: Object) -> void:
	if object == null or is_held():
		return
	target = object
	var values := held_values()
	for property in values:
		if property in object:
			saved[property] = object.get(property)
			object.set(property, values[property])


## Writes the saved values back.
func release() -> void:
	if not is_held():
		return
	if is_instance_valid(target):
		for property in saved:
			target.set(property, saved[property])
	saved.clear()
	target = null
