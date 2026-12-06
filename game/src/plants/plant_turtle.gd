class_name PlantTurtle
extends RefCounted
## Lesson 26: the turtle interpretation of a bracketed word in 3D (ABOP
## sections 1.3, 1.5 and 1.6). The turtle walks through the word module
## by module; some modules move it, some turn it, brackets save and
## restore it. Each forward step draws one segment of a PlantSkeleton.
##
## How the files relate:
##   LSystem        produces the word (an Array of LSystem.Module)
##   LSystemPlant   holds the settings below and calls interpret()
##   PlantSkeleton  receives the segments and leaves
##
## The turtle's state: a position P and three unit vectors, the heading H
## (where it walks), the left L and the up U, with H × L = U. It starts at
## the origin with H = +y (plants grow up), L = −x, U = +z.
##
## Symbols (δ = angle_degrees unless the module carries an argument):
##   F(l)  move forward l (default step) and draw a segment
##   f(l)  move forward l without drawing
##   +(a)  turn left:   rotate the frame by +a about U   (H toward L)
##   -(a)  turn right:  rotate by −a about U
##   &(a)  pitch down:  rotate by +a about L             (H toward −U)
##   ^(a)  pitch up:    rotate by −a about L
##   \(a)  roll left:   rotate by +a about H             (L toward U)
##   /(a)  roll right:  rotate by −a about H
##   |     turn around: rotate by 180° about U
##   $     roll about H until L is horizontal (L = V × H / |V × H|, V = +y)
##   [  ]  push and pop the whole state (position, frame, radius, branch)
##   !(r)  set the radius to r (m); "!" alone multiplies it by width_ratio
##   L(s)  a leaf of length s (default leaf_size) at the current position
## Every other symbol is skipped: it exists only for rewriting.
##
## Q: What does "rotate by +a about an axis" mean here?
## A: The right-hand rule: with the thumb along the axis, the fingers curl
##    in the direction of a positive angle. All three vectors of the frame
##    turn together, so they stay perpendicular and keep H × L = U.
##    Example: H = +y, U = +z. A positive turn about +z sends +y toward −x,
##    which is L: the turtle turns to its left.
##
## Tropism (ABOP chapter 2): after each F the heading bends toward a
## vector T by the angle e |H × T|, about the axis H × T. With T = (0, −1, 0)
## branches droop; with T = (0, 1, 0) they turn upward. The bend is largest
## where H is perpendicular to T and zero where H is parallel to it.

var angle_degrees := 25.0
var step := 0.1
var radius := 0.01
var width_ratio := 0.7
## Each segment's end radius is its start radius times this.
var segment_taper := 1.0
var leaf_size := 0.1
var tropism := Vector3.ZERO
var tropism_strength := 0.0


class State:
	var position := Vector3.ZERO
	var heading := Vector3.UP
	var left := Vector3.LEFT
	var up := Vector3.BACK
	var radius := 0.01
	## Index of the last segment drawn on this path (-1: none yet).
	var parent := -1
	var order := 0
	var pivot := Vector3.ZERO
	var pivot_path := 0.0
	var path := 0.0
	## True after "[" until the first segment of the new branch.
	var branching := false

	func copy() -> State:
		var s := State.new()
		s.position = position
		s.heading = heading
		s.left = left
		s.up = up
		s.radius = radius
		s.parent = parent
		s.order = order
		s.pivot = pivot
		s.pivot_path = pivot_path
		s.path = path
		s.branching = branching
		return s


func interpret(word: Array) -> PlantSkeleton:
	var skeleton := PlantSkeleton.new()
	var state := State.new()
	state.radius = radius
	var stack: Array[State] = []
	for m in word:
		var module := m as LSystem.Module
		var argument := module.params[0] if module.params.size() > 0 else NAN
		match module.symbol:
			"F":
				_forward(state, argument if not is_nan(argument) else step, skeleton)
			"f":
				state.position += state.heading * (argument if not is_nan(argument) else step)
				state.path += argument if not is_nan(argument) else step
			"+":
				_rotate(state, state.up, _angle(argument))
			"-":
				_rotate(state, state.up, -_angle(argument))
			"&":
				_rotate(state, state.left, _angle(argument))
			"^":
				_rotate(state, state.left, -_angle(argument))
			"\\":
				_rotate(state, state.heading, _angle(argument))
			"/":
				_rotate(state, state.heading, -_angle(argument))
			"|":
				_rotate(state, state.up, PI)
			"$":
				_level(state)
			"[":
				stack.append(state.copy())
				state.branching = true
			"]":
				if stack.is_empty():
					push_error("PlantTurtle: ']' without '['")
				else:
					state = stack.pop_back()
			"!":
				state.radius = argument if not is_nan(argument) else state.radius * width_ratio
			"L":
				var size := argument if not is_nan(argument) else leaf_size
				# Q: Why Basis(−L, H, U) for the leaf?
				# A: The leaf lies along H with its face toward U. The columns
				#    are the leaf's x (across), y (along) and z (normal).
				#    (−L) × H = H × L = U, so the basis is right-handed.
				skeleton.add_leaf(state.position, Basis(-state.left, state.heading, state.up), size, state.order + 1, state.path)
	return skeleton


func _angle(argument: float) -> float:
	return deg_to_rad(argument if not is_nan(argument) else angle_degrees)


## Q: Which order and pivot does a new segment get?
## A: A segment that follows a "[" starts a branch: its order is its
##    parent's plus one and its pivot (the branch's base, used to bend the
##    branch in Lesson 27) is the current position. A segment drawn from
##    the root has no parent: order 0, pivot at the root, even inside
##    brackets, so that several stems can start at the ground. Any other
##    segment continues the branch it is on.
func _forward(state: State, length: float, skeleton: PlantSkeleton) -> void:
	var a := state.position
	var b := a + state.heading * length
	if state.branching and state.parent >= 0:
		state.order = skeleton.orders[state.parent] + 1
		state.pivot = a
		state.pivot_path = state.path
	elif state.parent < 0:
		state.order = 0
		state.pivot = a
		state.pivot_path = state.path
	state.branching = false
	var r1 := state.radius * segment_taper
	state.parent = skeleton.add_segment(a, b, state.radius, r1, state.parent, state.order, state.path, state.pivot, state.pivot_path)
	state.radius = r1
	state.position = b
	state.path += length
	_bend(state)


static func _rotate(state: State, axis: Vector3, angle: float) -> void:
	var basis := Basis(axis.normalized(), angle)
	state.heading = (basis * state.heading).normalized()
	state.left = (basis * state.left).normalized()
	state.up = state.heading.cross(state.left).normalized()


func _bend(state: State) -> void:
	if tropism_strength == 0.0 or tropism == Vector3.ZERO:
		return
	var axis := state.heading.cross(tropism)
	var s := axis.length()
	if s < 1e-9:
		return
	_rotate(state, axis / s, tropism_strength * s)


## Q: Why can "$" not keep L horizontal when H points straight up?
## A: V × H is zero when H is parallel to V: every horizontal L is then
##    perpendicular to H, and none is preferred. The turtle keeps its frame.
static func _level(state: State) -> void:
	var l := Vector3.UP.cross(state.heading)
	if l.length() < 1e-6:
		return
	state.left = l.normalized()
	state.up = state.heading.cross(state.left).normalized()
