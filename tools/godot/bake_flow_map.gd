extends SceneTree
## Bakes Lesson 24's flow map to a PNG file, headless. Called by
## tools/bake_flow_map.sh.
##
## Arguments after "--": <output .png path> [size] [vertices per side]
## [height field .tres] [max_slope] [terrain size in m]. The defaults are
## 128, 129, the terrain of the lesson scenes
## (res://data/terrain/sandbox_height_field.tres), 1 and 128: the values of
## the Lesson 24 scene. An empty field argument ("") selects the default
## field, so a later argument can be given without naming it. The map is
## built as SurfaceFlow builds it at load (HeightFieldMesh, FaceGeometry,
## FlowAccumulation, FlowMap.build); the encoding is in the header of
## src/water/flow_map.gd.
##
## The PNG does not record max_slope or the terrain size. The SurfaceFlow
## node that receives the map as baked_flow_map must have the same
## max_slope, and its Terrain the same size_meters; otherwise the decoded
## slopes are scaled, or the texels cover other ground.

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		push_error("usage: -s bake_flow_map.gd -- <output.png> [size] [vertices] [field.tres] [max_slope] [meters]")
		quit(2)
		return
	var size := int(args[1]) if args.size() > 1 else 128
	var n := int(args[2]) if args.size() > 2 else 129
	var path := args[3] if args.size() > 3 and not args[3].is_empty() else "res://data/terrain/sandbox_height_field.tres"
	var max_slope := float(args[4]) if args.size() > 4 else 1.0
	var meters := float(args[5]) if args.size() > 5 else 128.0
	# Q: Why check the field before building?
	# A: A misspelled path, or a resource of another class, gives null. The
	#    build would then stop on a script error and Godot would not quit,
	#    so the shell script would wait with no output.
	var field := load(path) as HeightField
	if field == null:
		push_error("cannot load a HeightField from: %s" % path)
		quit(2)
		return
	var started := Time.get_ticks_msec()
	var mesh := HeightFieldMesh.build(field, meters, n)
	var geo := FaceGeometry.compute(mesh.halfedges)
	var planar := mesh.planar_gradients()
	for f in planar.size():
		planar[f] = -planar[f]
	var accumulation := FlowAccumulation.compute(geo, mesh.heights)
	var image := FlowMap.build(mesh, mesh.vertex_average(planar), accumulation.upstream, size, max_slope)
	var error := image.save_png(args[0])
	print("flow map %d² from %s (%d vertices per side, %s m, max_slope %s) -> %s in %d ms: %s" % [size, path, n, str(meters), str(max_slope), args[0], Time.get_ticks_msec() - started, error_string(error)])
	quit(0 if error == OK else 1)
