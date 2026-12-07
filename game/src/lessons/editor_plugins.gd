extends "res://src/lessons/asset_registry.gd"
## Root script of scenes/lessons/31_editor_plugins.tscn.
##
## Extends src/lessons/asset_registry.gd (Lesson 30), so every key of
## the Lesson 30 scene still works. Lesson 31 changes the editor, not the
## running game: its plugin (game/addons/walkingexp_tools/) adds handles,
## Inspector controls and a dock, and is never loaded by the game. The
## scene is the Lesson 30 scene with one node added:
##   Cairn   a CurvatureMesher (Lesson 09) with data/rocks/cairn.tres, a rock
##           of five primitives on the stream's south bank, 6 m west of the
##           spawn; the rock the lesson's handles edit. Listed in
##           Plants.rocks, so no plant grows through it.
## This script adds no keys and no HUD lines.
