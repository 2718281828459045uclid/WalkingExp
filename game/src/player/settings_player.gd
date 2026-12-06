class_name SettingsPlayer
extends CrawlingPlayer
## A CrawlingPlayer whose camera look follows the look settings
## (Lesson 33): a sensitivity factor and inversion per axis.
##
## How the files relate:
##   Player (Lesson 00)            _rotate_camera(yaw, pitch) turns the
##                                 camera; the mouse (in _unhandled_input)
##                                 and the right stick (in
##                                 _physics_process) both call it
##   CrawlingPlayer (Lesson 16)    the body this scene uses since Lesson 16
##   SettingsPlayer (this file)    scales and flips the two angles before
##                                 Player turns the camera
##   GameSettings                  writes look_sensitivity, invert_look_x,
##                                 invert_look_y from the [look] section
##   scenes/settings_player.tscn   a copy of crawling_player.tscn with this
##                                 script
##
## Q: Why one override here and not a factor on stick_look_speed and
##    mouse_look_speed?
## A: Lesson 32's MovementHold sets stick_look_speed to 0 during a
##    conversation's choices and writes the saved value back afterward. A
##    setting written into stick_look_speed during the hold would be
##    overwritten at the release. A factor applied in _rotate_camera()
##    multiplies whatever speed is in force, 0 included, and both input
##    paths pass through it. The defaults (1, no inversion) leave every
##    angle as Lesson 00 computed it.

## Factor on both look speeds, mouse and stick.
@export_range(0.25, 3.0, 0.05) var look_sensitivity := 1.0
## Flip the horizontal look (yaw).
@export var invert_look_x := false
## Flip the vertical look (pitch).
@export var invert_look_y := false


func _rotate_camera(yaw_delta: float, pitch_delta: float) -> void:
	var yaw_sign := -1.0 if invert_look_x else 1.0
	var pitch_sign := -1.0 if invert_look_y else 1.0
	super(yaw_delta * look_sensitivity * yaw_sign, pitch_delta * look_sensitivity * pitch_sign)
