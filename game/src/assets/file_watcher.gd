class_name FileWatcher
extends RefCounted
## Finds files that changed on disk by polling, and reports each change once
## after it has settled (Lesson 30).
##
## How the files relate:
##   AssetRegistry (src/assets/asset_registry.gd)   owns one FileWatcher,
##                   calls poll(now) four times per second, reloads what it
##                   reports
##   tests/test_30_asset_registry.gd   calls poll(now) with its own clock
##
## A file's "signature" is its modification time, its size and, for small
## files, the MD5 of its bytes. A change is reported when the signature
## differs from the one reported last and has stayed the same for
## debounce_seconds:
##
##   poll         0.00   0.25   0.50   0.75   1.00
##   file         old    new    new    new    new        (written at 0.1)
##   seen         old    new    new    new    new
##   moving since        0.25
##   reported                   yes                       once
##
## Q: Why the MD5 for small files?
## A: FileAccess.get_modified_time() counts whole seconds (measured: 20
##    rewrites within 0.28 s gave one or two values). Two saves within one
##    second with the same size would look identical. Hashing a 1.2 kB .tres
##    costs 36-55 us; hashing a 598 kB PNG costs 977-1110 us, so files above
##    hash_limit_bytes skip it (README P2).
##
## Q: Why poll instead of asking the operating system for file events?
## A: Godot has no file-event API for the game process. A poll of the
##    Lesson 30 scene's nine files costs about 0.24 ms (README P4), the same
##    code runs on every platform, and a test can drive it with a fake
##    clock.

## Seconds a new signature must stay unchanged before it is reported.
var debounce_seconds := 0.2
## Files up to this size are hashed as part of their signature.
var hash_limit_bytes := 65536
## Number of poll() calls, and of paths reported.
var polls := 0
var reports := 0
## Duration of the last poll(), in microseconds.
var last_poll_microseconds := 0

# Signature last reported (or the one found by watch()).
var _committed: Dictionary[String, String] = {}
# Signature found by the last poll.
var _seen: Dictionary[String, String] = {}
# Time at which the signature was last seen to move, for pending changes.
var _moving_since: Dictionary[String, float] = {}


## Starts watching a path. With `report_existing`, a file that exists now
## is reported once it has settled, as if it had just been written (used
## for files that appear in the override folder).
func watch(path: String, report_existing := false) -> void:
	var sig := signature(path, hash_limit_bytes)
	_committed[path] = "" if report_existing else sig
	_seen[path] = "" if report_existing else sig


func unwatch(path: String) -> void:
	_committed.erase(path)
	_seen.erase(path)
	_moving_since.erase(path)


func is_watching(path: String) -> bool:
	return _seen.has(path)


func paths() -> PackedStringArray:
	return PackedStringArray(_seen.keys())


## Paths whose change was seen but has not settled yet.
func pending() -> PackedStringArray:
	return PackedStringArray(_moving_since.keys())


func clear() -> void:
	_committed.clear()
	_seen.clear()
	_moving_since.clear()


## "mtime:size" plus ":md5" for files up to hash_limit bytes; "" when the
## file does not exist.
static func signature(path: String, hash_limit: int = 65536) -> String:
	if not FileAccess.file_exists(path):
		return ""
	var size := FileAccess.get_size(path)
	var sig := "%d:%d" % [FileAccess.get_modified_time(path), size]
	if size >= 0 and size <= hash_limit:
		sig += ":" + FileAccess.get_md5(path)
	return sig


## Reads every watched file's signature. Returns the paths whose change
## settled during this call, each once.
func poll(now: float) -> PackedStringArray:
	var start := Time.get_ticks_usec()
	polls += 1
	var settled := PackedStringArray()
	for path: String in _seen.keys():
		var sig := signature(path, hash_limit_bytes)
		if sig != _seen[path]:
			# Still moving (or moving for the first time): restart the wait.
			_seen[path] = sig
			_moving_since[path] = now
		elif _moving_since.has(path) and now - _moving_since[path] >= debounce_seconds:
			_moving_since.erase(path)
			# Q: Can a change settle on the signature that was reported last?
			# A: Yes: an editor that saves twice and ends on the old bytes,
			#    or a file deleted and restored. Nothing changed, so nothing
			#    is reported.
			if sig != _committed[path]:
				_committed[path] = sig
				settled.append(path)
	reports += settled.size()
	last_poll_microseconds = Time.get_ticks_usec() - start
	return settled
