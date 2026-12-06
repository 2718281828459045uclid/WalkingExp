class_name LSystem
extends RefCounted
## Lesson 26: string rewriting. An L-system replaces every symbol of a word
## at once, generation after generation (Prusinkiewicz and Lindenmayer,
## The Algorithmic Beauty of Plants, 1990, chapter 1).
##
## How the files relate:
##   LSystemPlant  (data/plants/*.tres) holds the axiom, the rules and the
##                 constants as text; it calls parse_word(), parse_rule()
##                 and rewrite()
##   PlantTurtle   reads the rewritten word and draws it (bracketed turtle
##                 interpretation in 3D)
##   tests and tools/godot/plants_from_rules.gd call the static functions
##
## Two forms are offered:
##   rewrite_string()  plain strings, one character per symbol, no
##                     parameters (ABOP sections 1.2 and 1.6): the algae
##                     a -> ab, b -> a, and F -> F[+F]F[-F]F
##   rewrite()         words of Modules with parameters (ABOP section 1.10),
##                     conditions, and rules chosen at random with weights
##                     (ABOP section 1.7)
##
## Text form of a parametric word: symbols, each optionally followed by its
## arguments in parentheses, e.g.  "!(0.03) F(0.5) [ +(30) A(0.4, 2) ]".
## Spaces are ignored. A symbol is any one character except ( ) , and
## space.
##
## Text form of a rule:
##   predecessor [: condition] -> successor
##   predecessor [: condition] ->(weight) successor
## The predecessor names its formal parameters: "A(l, w)". The condition
## and the successor's arguments are expressions in those names and in the
## plant's constants, evaluated by Godot's Expression class.
## Example:  A(l, w) : l > 0.05 ->(0.6) !(w) F(l) [ &(a) A(l * r, w * 0.7) ]
##
## Q: Why do expressions need "0.5" instead of "1/2"?
## A: Expression follows GDScript: 1 / 2 divides two integers and gives 0.
##    The parameters are always floats, so "l / 2" is safe; a constant
##    written as a fraction of two integer literals is not.

## One symbol with its actual parameters.
class Module:
	var symbol := ""
	var params := PackedFloat64Array()

	func _init(s: String = "", p: PackedFloat64Array = PackedFloat64Array()) -> void:
		symbol = s
		params = p

	func describe() -> String:
		if params.is_empty():
			return symbol
		var parts := PackedStringArray()
		for v in params:
			parts.append(str(snappedf(v, 0.0001)))
		return "%s(%s)" % [symbol, ", ".join(parts)]


## One production. Successor modules keep their argument expressions as
## text and as parsed Expressions (parsed once, executed many times).
class Rule:
	var symbol := ""
	var formals := PackedStringArray()
	var condition: Expression = null
	var condition_text := ""
	var weight := 1.0
	var successor_symbols := PackedStringArray()
	## Per successor module: an Array of Expression (empty: no arguments).
	var successor_arguments: Array = []
	var text := ""
	var error := ""


var rules: Array[Rule] = []
## Constant names and values usable in every expression.
var constants := {}
var rng := RandomNumberGenerator.new()
var _names := PackedStringArray()


## Plain rewriting of strings: every character with an entry in rules is
## replaced by its successor, all others are copied. One call = one
## generation.
static func rewrite_string(word: String, string_rules: Dictionary, generations: int = 1) -> String:
	var current := word
	for g in generations:
		var parts := PackedStringArray()
		for c in current:
			parts.append(string_rules.get(c, c))
		current = "".join(parts)
	return current


## Q: What does "balanced" mean for a bracketed word?
## A: Read left to right, counting +1 at "[" and -1 at "]". The count must
##    never fall below 0 (no pop without a push) and must end at 0 (no
##    branch left open). The largest count is the deepest nesting.
## Returns the deepest nesting, or -1 when the word is not balanced.
static func bracket_depth_of_string(word: String) -> int:
	var depth := 0
	var deepest := 0
	for c in word:
		if c == "[":
			depth += 1
			deepest = maxi(deepest, depth)
		elif c == "]":
			depth -= 1
			if depth < 0:
				return -1
	return deepest if depth == 0 else -1


static func bracket_depth(word: Array) -> int:
	var depth := 0
	var deepest := 0
	for m in word:
		var s: String = (m as Module).symbol
		if s == "[":
			depth += 1
			deepest = maxi(deepest, depth)
		elif s == "]":
			depth -= 1
			if depth < 0:
				return -1
	return deepest if depth == 0 else -1


## Sets the constants. Rules parsed afterwards may use their names.
func set_constants(values: Dictionary) -> void:
	constants = values.duplicate()
	_names = PackedStringArray()
	for key in constants:
		_names.append(String(key))


## Parses a rule and adds it. Returns the error text ("" when it parsed).
func add_rule(text: String) -> String:
	var rule := parse_rule(text)
	if rule.error.is_empty():
		rules.append(rule)
	return rule.error


func parse_rule(text: String) -> Rule:
	var rule := Rule.new()
	rule.text = text
	var arrow := text.find("->")
	if arrow < 0:
		rule.error = "no -> in rule: " + text
		return rule
	var left := text.substr(0, arrow).strip_edges()
	var right := text.substr(arrow + 2).strip_edges()
	# The weight: "->(0.6) successor".
	if right.begins_with("("):
		var close := right.find(")")
		if close < 0:
			rule.error = "unclosed weight in rule: " + text
			return rule
		rule.weight = right.substr(1, close - 1).to_float()
		right = right.substr(close + 1).strip_edges()
	# The condition: "A(l) : l > 1".
	var colon := left.find(":")
	if colon >= 0:
		rule.condition_text = left.substr(colon + 1).strip_edges()
		left = left.substr(0, colon).strip_edges()
	var head := _split_modules(left)
	if head.size() != 1:
		rule.error = "the predecessor must be one module: " + text
		return rule
	rule.symbol = head[0][0]
	for formal in head[0][1]:
		rule.formals.append(String(formal).strip_edges())
	var names := rule.formals + _names
	if not rule.condition_text.is_empty():
		rule.condition = Expression.new()
		if rule.condition.parse(rule.condition_text, names) != OK:
			rule.error = "condition: %s (%s)" % [rule.condition.get_error_text(), text]
			return rule
	for piece in _split_modules(right):
		rule.successor_symbols.append(piece[0])
		var expressions: Array = []
		for argument in piece[1]:
			var e := Expression.new()
			if e.parse(String(argument), names) != OK:
				rule.error = "argument '%s': %s (%s)" % [argument, e.get_error_text(), text]
				return rule
			expressions.append(e)
		rule.successor_arguments.append(expressions)
	return rule


## Parses a word whose arguments are numbers or expressions in the
## constants (no formal parameters).
func parse_word(text: String) -> Array:
	var word: Array = []
	for piece in _split_modules(text):
		var values := PackedFloat64Array()
		for argument in piece[1]:
			var e := Expression.new()
			if e.parse(String(argument), _names) != OK:
				push_error("LSystem: cannot parse '%s' in the word %s" % [argument, text])
				values.append(0.0)
				continue
			values.append(float(e.execute(_constant_values(), null, false, true)))
		word.append(Module.new(piece[0], values))
	return word


## One or more generations of parallel rewriting.
func rewrite(word: Array, generations: int = 1) -> Array:
	var current := word
	var constant_values := _constant_values()
	for g in generations:
		var next: Array = []
		for m in current:
			var module := m as Module
			var rule := _choose(module, constant_values)
			if rule == null:
				next.append(module)
				continue
			var inputs := Array(module.params) + constant_values
			for k in rule.successor_symbols.size():
				var values := PackedFloat64Array()
				for e in rule.successor_arguments[k]:
					values.append(float((e as Expression).execute(inputs, null, false, true)))
				next.append(Module.new(rule.successor_symbols[k], values))
		current = next
	return current


static func to_text(word: Array) -> String:
	var parts := PackedStringArray()
	for m in word:
		parts.append((m as Module).describe())
	return "".join(parts)


## Q: Which rule rewrites a module when several match?
## A: A rule matches when its symbol and its number of formal parameters
##    equal the module's and its condition (if any) is true. With one match
##    that rule applies. With several, one is drawn at random with
##    probability weight / (sum of the matching weights): a stochastic
##    L-system (ABOP section 1.7). The draw uses rng, whose seed the plant
##    sets, so the same seed gives the same plant.
func _choose(module: Module, constant_values: Array) -> Rule:
	var matching: Array[Rule] = []
	var total := 0.0
	for rule in rules:
		if rule.symbol != module.symbol or rule.formals.size() != module.params.size():
			continue
		if rule.condition != null:
			var inputs := Array(module.params) + constant_values
			if not bool(rule.condition.execute(inputs, null, false, true)):
				continue
		matching.append(rule)
		total += rule.weight
	if matching.is_empty():
		return null
	if matching.size() == 1:
		return matching[0]
	var x := rng.randf() * total
	for rule in matching:
		x -= rule.weight
		if x < 0.0:
			return rule
	return matching[matching.size() - 1]


func _constant_values() -> Array:
	var values: Array = []
	for key in constants:
		values.append(float(constants[key]))
	return values


## Splits text into [symbol, Array of argument texts] pairs.
##
## Q: Why count parentheses instead of splitting at every comma?
## A: An argument can contain a function call with its own commas,
##    "max(l, 0.1)". Only a comma at depth 1, directly inside the module's
##    own parentheses, separates two arguments.
static func _split_modules(text: String) -> Array:
	var pieces: Array = []
	var i := 0
	var n := text.length()
	while i < n:
		var c := text[i]
		if c == " " or c == "\t" or c == "\n":
			i += 1
			continue
		var symbol := c
		var arguments: Array = []
		i += 1
		# Spaces between a symbol and its "(" are allowed.
		var j := i
		while j < n and text[j] == " ":
			j += 1
		if j < n and text[j] == "(":
			var depth := 1
			var start := j + 1
			var k := start
			while k < n and depth > 0:
				if text[k] == "(":
					depth += 1
				elif text[k] == ")":
					depth -= 1
					if depth == 0:
						arguments.append(text.substr(start, k - start).strip_edges())
				elif text[k] == "," and depth == 1:
					arguments.append(text.substr(start, k - start).strip_edges())
					start = k + 1
				k += 1
			i = k
		pieces.append([symbol, arguments])
	return pieces
