class_name SettingsStore
extends RefCounted
## A list of settings, their values, and their file (Lesson 33).
##
## How the files relate:
##   SettingsStore (this file)    which settings exist (one Spec each: a
##                                section, a key, a range or a bool, a
##                                default), the current values, and the
##                                ConfigFile they are saved to
##   GameSettings                 defines the game's settings, reads their
##     (game_settings.gd)         defaults from the scene's objects, and
##                                applies every change to those objects
##   SettingsMenu                 one row per Spec: a slider or a check
##     (settings_menu.gd)         button, built from the list in order
##
## The store knows nothing about the game. A setting is a pair of names,
## the same pair ConfigFile uses:
##
##   [stick]                 <- section
##   inner_deadzone=0.12     <- key = value
##
## Q: Why check every value read from the file?
## A: The file lives in user:// and a person can edit it. A value can be
##    out of range (exponent=40), of the wrong type (exponent="steep"), or
##    missing. Each value is clamped to its range or refused and left at
##    its default, one key at a time, so one bad line does not cost the
##    other settings.

## Emitted when a value changes through set_value() or reset().
signal changed(section: StringName, key: StringName, value: Variant)

## The version written to [meta] version. A file with another version is
## not read (a later format could reuse a key with another meaning).
const VERSION := 1

## What the last load() found.
enum Status {
	DEFAULTS,  ## Nothing loaded yet: every value is its default.
	LOADED,    ## The file was read; `rejected` lists the keys refused.
	MISSING,   ## No file at the path: defaults.
	CORRUPT,   ## The file could not be parsed, or is not a settings file: defaults.
}

const STATUS_NAMES: Array[String] = ["defaults", "loaded", "missing", "corrupt"]


## One setting: where it is saved and which values it accepts.
class Spec:
	var section: StringName
	var key: StringName
	var label: String
	## A float setting has a range and a step; a bool setting has neither.
	var is_bool := false
	var default_value: Variant
	var minimum := 0.0
	var maximum := 1.0
	var step := 0.01
	## Format for the value next to the slider, as in "%.2f".
	var format := "%.2f"

	## The value made acceptable: clamped into the range for a float, true
	## or false for a bool. Returns null for a wrong type.
	##
	## Q: Why not also snap to the step?
	## A: minimum + snappedf(v - minimum, step) is not exact in binary
	##    floats: for minimum 0.5 and step 0.01 it turned 0.57 into
	##    0.57000000000000006, and snappedf(0.35, 0.01) gave
	##    0.35000000000000003 (measured). A value read from a .tres would
	##    then differ from the file. The slider snaps what the player sets;
	##    the store keeps every value it accepts as it is.
	func accept(value: Variant) -> Variant:
		if is_bool:
			return value if value is bool else null
		if not (value is float or value is int):
			return null
		return clampf(float(value), minimum, maximum)


## Status of the last load().
var status := Status.DEFAULTS
## Godot's error code of the last load() or save().
var last_error := OK
## Keys of the last load() that were present but refused, as "section/key".
var rejected := PackedStringArray()

var _specs: Array[Spec] = []
var _values := {}


## Adds a float setting. The default is clamped into the range.
func define(section: StringName, key: StringName, label: String, default_value: float, minimum: float, maximum: float, step: float, format := "%.2f") -> Spec:
	var spec := Spec.new()
	spec.section = section
	spec.key = key
	spec.label = label
	spec.minimum = minimum
	spec.maximum = maximum
	spec.step = step
	spec.format = format
	spec.default_value = clampf(default_value, minimum, maximum)
	return _add(spec)


## Adds a bool setting.
func define_bool(section: StringName, key: StringName, label: String, default_value: bool) -> Spec:
	var spec := Spec.new()
	spec.section = section
	spec.key = key
	spec.label = label
	spec.is_bool = true
	spec.default_value = default_value
	return _add(spec)


func specs() -> Array[Spec]:
	return _specs


func spec(section: StringName, key: StringName) -> Spec:
	for candidate in _specs:
		if candidate.section == section and candidate.key == key:
			return candidate
	return null


## The sections in the order of their first definition.
func sections() -> Array[StringName]:
	var out: Array[StringName] = []
	for candidate in _specs:
		if not out.has(candidate.section):
			out.append(candidate.section)
	return out


func has(section: StringName, key: StringName) -> bool:
	return _values.has(_id(section, key))


func value(section: StringName, key: StringName) -> Variant:
	return _values.get(_id(section, key))


## Sets one value (clamped). Returns false for an unknown key or
## a refused type. Emits `changed` only when the value differs.
func set_value(section: StringName, key: StringName, new_value: Variant) -> bool:
	var target := spec(section, key)
	if target == null:
		return false
	var accepted: Variant = target.accept(new_value)
	if accepted == null:
		return false
	var id := _id(section, key)
	if _values[id] == accepted:
		return true
	_values[id] = accepted
	changed.emit(section, key, accepted)
	return true


## Every value back to its default; `changed` for each one that moves.
func reset() -> void:
	for target in _specs:
		set_value(target.section, target.key, target.default_value)


## True when every value equals its default.
func is_default() -> bool:
	for target in _specs:
		if _values[_id(target.section, target.key)] != target.default_value:
			return false
	return true


## The values as a ConfigFile: one section per Spec section, plus
## [meta] version.
func to_config() -> ConfigFile:
	var config := ConfigFile.new()
	config.set_value("meta", "version", VERSION)
	for target in _specs:
		config.set_value(target.section, target.key, _values[_id(target.section, target.key)])
	return config


func save(path: String) -> Error:
	last_error = to_config().save(path)
	return last_error


## Reads the file at `path`. Every value starts from its default, so a
## missing or broken file leaves the defaults, and a file without some
## keys leaves those at their defaults. Emits `changed` for each value
## that moves. Returns OK, ERR_FILE_NOT_FOUND, Godot's parse error, or
## ERR_FILE_UNRECOGNIZED for a file without [meta] version = VERSION.
func load(path: String) -> Error:
	reset()
	rejected = PackedStringArray()
	if not FileAccess.file_exists(path):
		status = Status.MISSING
		last_error = ERR_FILE_NOT_FOUND
		return last_error
	var config := ConfigFile.new()
	var error := config.load(path)
	# Q: The file was parsed. Is it a settings file of this version?
	# A: A file of random bytes can parse as a ConfigFile with no sections
	#    (measured). Without [meta] version it is treated as broken.
	if error == OK and config.get_value("meta", "version", -1) != VERSION:
		error = ERR_FILE_UNRECOGNIZED
	if error != OK:
		status = Status.CORRUPT
		last_error = error
		return error
	for target in _specs:
		if not config.has_section_key(target.section, target.key):
			continue
		if not set_value(target.section, target.key, config.get_value(target.section, target.key)):
			rejected.append(_id(target.section, target.key))
	status = Status.LOADED
	last_error = OK
	return OK


func _add(spec: Spec) -> Spec:
	var id := _id(spec.section, spec.key)
	assert(not _values.has(id), "setting defined twice: " + id)
	_specs.append(spec)
	_values[id] = spec.default_value
	return spec


static func _id(section: StringName, key: StringName) -> String:
	return "%s/%s" % [section, key]
