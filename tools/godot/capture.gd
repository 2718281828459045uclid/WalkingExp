extends SceneTree
## Opens one scene in a window, waits a number of frames, saves a
## screenshot, and quits. Called by tools/render_check.sh.
##
## Headless runs draw nothing and have no GPU device. This windowed run
## shows the rendered result and can run compute shaders.
##
## Arguments after "--":  <res:// scene path> <output .png path> [frames]
##
## After the frames, the capture waits further while a node of the group
## "computes_after_start" reports is_ready() false (Lesson 23's WeatheredRock
## runs its start steps on a worker thread for a few hundred frames;
## Lesson 24's SurfaceFlow computes on a worker thread for about 80 frames
## after its scene starts;
## Lesson 25's StreamSurface starts its own task when SurfaceFlow is ready;
## Lesson 26's PlantField starts its task when the stream is ready;
## Lesson 27's WindDriver is ready once it has taken SurfaceFlow's design),
## at most MAX_EXTRA_FRAMES frames; past that it reports an error. After such
## a wait it lets SETTLE_FRAMES more frames pass.

const WAIT_GROUP := &"computes_after_start"
const MAX_EXTRA_FRAMES := 1800
const SETTLE_FRAMES := 3

var _frames_left := 60
var _extra_frames := 0
var _settle_left := SETTLE_FRAMES
var _output := ""
var _done := false


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		push_error("usage: -s capture.gd -- <scene> <output.png> [frames]")
		quit(2)
		return
	_output = args[1]
	if args.size() > 2:
		_frames_left = int(args[2])

	var packed := load(args[0]) as PackedScene
	if packed == null:
		push_error("cannot load scene: " + args[0])
		quit(2)
		return
	root.add_child(packed.instantiate())
	_release_mouse()


func _process(_delta: float) -> bool:
	_release_mouse()
	if _done:
		return false
	if _frames_left > 0:
		_frames_left -= 1
		if _frames_left > 0:
			return false
	# Q: Does a node still compute what the screenshot should show?
	# A: Then wait for it, up to MAX_EXTRA_FRAMES frames.
	if _still_computing():
		if _extra_frames < MAX_EXTRA_FRAMES:
			_extra_frames += 1
			return false
		push_error("still computing after %d extra frames" % MAX_EXTRA_FRAMES)
	# Q: Why more frames after the node reports ready?
	# A: A label that reads the node is written by its own script, which
	#    can run before the node in the same frame (Lesson 24's root is
	#    SurfaceFlow's parent and is processed first). The image is the last
	#    frame drawn, not the one being processed. Both lag the node.
	elif _extra_frames > 0 and _settle_left > 0:
		_settle_left -= 1
		return false
	_done = true
	var error := root.get_texture().get_image().save_png(_output)
	quit(0 if error == OK else 1)
	return false


func _still_computing() -> bool:
	for node in get_nodes_in_group(WAIT_GROUP):
		if node.has_method(&"is_ready") and not node.call(&"is_ready"):
			return true
	return false


## Q: Why release the mouse on every frame?
## A: Player scripts capture the mouse in _ready(). During an automated run
##    that capture would take the pointer away from the person at the desk.
func _release_mouse() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
