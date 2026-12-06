extends SceneTree
## Measurements for Lesson 26 (README sections 3, 4 and 8). Headless.
## Called by tools/plants_from_rules.sh; prints lines, changes nothing.
##
## Arguments after "--": [lsystem|poisson|colonize|placement|tweaks|all]
##   lsystem    word lengths of the algae and of F -> F[+F]F[-F]F, the
##              creosote's word, skeleton and mesh per generation and
##              variant; turtle endpoints (O2)
##   poisson    Bridson against dart throwing: points, candidates tried,
##              time, packing fraction, uncovered probes; the periodic
##              grass tile against one pass over the terrain (O3)
##   colonize   the desert willow: iterations, ending, nodes, points left
##              and their distance from the nearest node, radii, time;
##              the grass clump (O4)
##   placement  the Lesson 26 scene: candidates and rule counts per layer,
##              field timings, moisture, chunks and triangles (O1, O6)
##   tweaks     the numbers of the Tweak answers (T1-T7)

const SCENE := "res://scenes/lessons/26_plants_from_rules.tscn"
const CREOSOTE := "res://data/plants/creosote.tres"
const WILLOW := "res://data/plants/desert_willow.tres"
const GRASS := "res://data/plants/grass_clump.tres"

var _what := "all"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_what = args[0] if args.size() > 0 else "all"
	if _what in ["lsystem", "all"]:
		_lsystem()
	if _what in ["poisson", "all"]:
		_poisson()
	if _what in ["colonize", "all"]:
		_colonize()
	if _what in ["placement", "tweaks", "all"]:
		await _scene_measurements()
	if _what in ["tweaks", "all"]:
		_tweaks_without_scene()
	quit(0)


func _lsystem() -> void:
	var lengths := []
	for g in 8:
		lengths.append(LSystem.rewrite_string("a", {"a": "ab", "b": "a"}, g).length())
	print("LSYSTEM algae a -> ab, b -> a: lengths ", lengths)
	for g in 5:
		var started := Time.get_ticks_usec()
		var w := LSystem.rewrite_string("F", {"F": "F[+F]F[-F]F"}, g)
		print("LSYSTEM F -> F[+F]F[-F]F generation %d: %d symbols, bracket depth %d, %.2f ms" % [g, w.length(), LSystem.bracket_depth_of_string(w), (Time.get_ticks_usec() - started) / 1000.0])
	var system := LSystem.new()
	system.set_constants({"r": 0.5})
	system.add_rule("A(x) : x > 0.2 -> F(x) A(x * r)")
	print("LSYSTEM parametric A(1), 4 generations: ", LSystem.to_text(system.rewrite(system.parse_word("A(1)"), 4)))
	var turtle := PlantTurtle.new()
	turtle.angle_degrees = 90.0
	turtle.step = 1.0
	for text in ["F+F", "F[&F]F", "F[\\F]F", "F[/F]F", "F[-F]F", "F|F"]:
		var s := turtle.interpret(system.parse_word(text))
		print("LSYSTEM turtle %-8s ends %s orders %s parents %s" % [text, s.ends, s.orders, s.parents])
	var creosote := load(CREOSOTE) as LSystemPlant
	for g in range(1, creosote.generations + 1):
		var copy := creosote.duplicate() as LSystemPlant
		copy.generations = g
		var w := copy.word(0)
		var s := copy.skeleton(0)
		print("LSYSTEM creosote generation %d: %d modules, depth %d, %d segments, %d leaves, height %.2f m" % [g, w.size(), LSystem.bracket_depth(w), s.segment_count(), s.leaf_count(), s.bounds().end.y])
	for v in 3:
		for lod in 2:
			creosote.build(v, lod)
			var st := creosote.last_stats
			var s := creosote.skeleton(v)
			print("LSYSTEM creosote variant %d lod %d: %d segments, %d leaves, %d vertices, %d triangles, height %.2f m, longest path %.3f m, %d disconnected, %.1f ms" % [v, lod, st["segments"], st["leaves"], st["vertices"], st["triangles"], st["height"], s.longest_path(), s.disconnected_count(), st["milliseconds"]])


func _poisson() -> void:
	var rect := Rect2(0, 0, 64, 64)
	var r := 1.0
	for seed in [1, 2, 3]:
		var rng := RandomNumberGenerator.new()
		rng.seed = seed
		var b := PoissonDisk.bridson(rect, r, 30, rng)
		_print_poisson("bridson k 30", seed, b, rect, r)
		for failures in [30, 300, 3000]:
			rng.seed = seed
			var d := PoissonDisk.dart_throwing(rect, r, failures, rng)
			_print_poisson("darts %d misses" % failures, seed, d, rect, r)
	for k in [3, 5, 10, 30, 100]:
		var rng := RandomNumberGenerator.new()
		rng.seed = 1
		var b := PoissonDisk.bridson(rect, r, k, rng)
		_print_poisson("bridson k %d" % k, 1, b, rect, r)
	# The grass: one periodic tile against one pass over the terrain.
	var grass := load("res://data/plants/grass_layer.tres") as PlantLayer
	var started := Time.get_ticks_usec()
	var tiled := PlantField.candidates_of(grass, 128.0)
	print("POISSON grass candidates by a periodic %.0f m tile: %d points, %.0f ms" % [grass.tile_size, tiled.size(), (Time.get_ticks_usec() - started) / 1000.0])
	var rng := RandomNumberGenerator.new()
	rng.seed = grass.seed
	var tile := PoissonDisk.bridson(Rect2(0, 0, grass.tile_size, grass.tile_size), grass.spacing, 30, rng, true)
	print("POISSON grass tile alone: %d points, %.0f ms; across the seams smallest distance %.4f m" % [tile.points.size(), tile.milliseconds, PoissonDisk.smallest_distance(tile.points, Rect2(0, 0, grass.tile_size, grass.tile_size), grass.spacing, true)])
	rng.seed = grass.seed
	var whole := PoissonDisk.bridson(Rect2(-64, -64, 128, 128), grass.spacing, 30, rng)
	print("POISSON grass by one pass over 128 m: %d points, %.0f ms" % [whole.points.size(), whole.milliseconds])


func _print_poisson(name: String, seed: int, result: PoissonDisk.Result, rect: Rect2, r: float) -> void:
	var gaps := PoissonDisk.gaps(result.points, rect, r, 0.1 * r)
	print("POISSON %-17s seed %d: %5d points, %7d tried (%.1f per point), %6.1f ms, packing %.3f, smallest %.4f r, uncovered %.4f, largest gap %s" % [name, seed, result.points.size(), result.attempts, float(result.attempts) / result.points.size(), result.milliseconds, PoissonDisk.packing_fraction(result.points.size(), rect, r), PoissonDisk.smallest_distance(result.points, rect, r) / r, gaps[0], _gap_text(gaps, r)])


func _colonize() -> void:
	var willow := load(WILLOW) as ColonizedPlant
	for v in 3:
		var sc := willow.colonize(v)
		var s := sc.to_skeleton()
		print("COLONIZE willow variant %d: %d points, %d iterations, ending '%s', %d nodes, %d points left, root radius %.4f m, top %.2f m, longest path %.2f m, %d disconnected, %.1f ms" % [v, sc.points_start, sc.iterations, SpaceColonization.ENDING_NAMES[sc.ending], sc.nodes.size(), sc.points_left, sc.radii[0], s.bounds().end.y, s.longest_path(), s.disconnected_count(), sc.milliseconds])
		# How far is each point left from the nearest node? Within d_i it
		# still pulls a node (P5(c)).
		var distances := PackedStringArray()
		for q in sc.remaining_points():
			var nearest := INF
			for node in sc.nodes:
				nearest = minf(nearest, node.distance_to(q))
			distances.append("%.3f" % nearest)
		print("COLONIZE willow variant %d: points left lie %s m from the nearest node (d_k %.2f m, d_i %.2f m)" % [v, ", ".join(distances), sc.kill_distance, sc.influence_distance])
	for v in 2:
		for lod in 2:
			willow.build(v, lod)
			var st := willow.last_stats
			print("COLONIZE willow mesh variant %d lod %d: %d segments, %d leaves, %d vertices, %d triangles, %.1f ms" % [v, lod, st["segments"], st["leaves"], st["vertices"], st["triangles"], st["milliseconds"]])
	var grass := load(GRASS) as GrassClump
	for lod in 2:
		grass.build(0, lod)
		var st := grass.last_stats
		print("COLONIZE grass clump lod %d: %d blades, %d vertices, %d triangles, %.2f ms" % [lod, st["leaves"], st["vertices"], st["triangles"], st["milliseconds"]])


func _scene_measurements() -> void:
	var started := Time.get_ticks_msec()
	var scene: Node = (load(SCENE) as PackedScene).instantiate()
	root.add_child(scene)
	var plants := scene.get_node("Plants") as PlantField
	var stream := scene.get_node("Stream") as StreamSurface
	var stream_ready := -1
	while not plants.is_ready() and Time.get_ticks_msec() - started < 120000:
		await process_frame
		if stream_ready < 0 and stream.is_ready():
			stream_ready = Time.get_ticks_msec() - started
	var ready := Time.get_ticks_msec() - started
	if _what in ["placement", "all"]:
		print("PLACE stream ready %d ms, plants ready %d ms after the scene started (headless)" % [stream_ready, ready])
		print("PLACE world fields: ", plants.world.timings)
		print("PLACE worker %.0f ms, meshes and nodes %.0f ms, %d instances" % [plants.compute_milliseconds, plants.mesh_milliseconds, plants.total_instances()])
		for result in plants.results:
			var m := 0.0
			var wet := 0
			for x in result.moistures:
				m += x
				if x > 0.5:
					wet += 1
			var r := result.reasons
			var lods := 0
			for mmi in result.instances:
				if mmi.get_meta(&"lod") == 1:
					lods += 1
			print("PLACE %-6s %6d candidates (%.0f ms), kept %5d; path %d, water %d, rock %d, slope %d, thinned %d (rules %.0f ms); mean moisture %.2f, %d wet (> 0.5); %d chunk nodes (%d far); %d triangles at the near level; models %.0f ms" % [result.layer.title, result.candidates, result.candidate_milliseconds, result.count(), r[1], r[2], r[3], r[4], r[5], result.rule_milliseconds, m / maxi(1, result.count()), wet, result.instances.size(), lods, plants.layer_triangles(result), result.model_milliseconds])
		# Moisture of all grid vertices, for the rule's two terms.
		var w := plants.world
		var from_index := 0
		var from_water := 0
		for i in w.wetness.size():
			if smoothstep(w.wetness_dry, w.wetness_wet, w.wetness[i]) > 0.5:
				from_index += 1
			if w.water[i] < w.water_reach * 0.5:
				from_water += 1
		print("PLACE grid vertices %d: wetness index > midpoint at %d, within half of water_reach of the water at %d; wetness index range %.2f .. %.2f; H range %.3f .. %.3f 1/m" % [w.wetness.size(), from_index, from_water, _min(w.wetness), _max(w.wetness), _min(w.mean_curvature), _max(w.mean_curvature)])
		# The sign of H: the mound's top (Lesson 01's Gaussian at the origin)
		# against the valley's axis.
		var axis := Vector2(10.0, -42.0 + 5.0 * sin(TAU * 10.0 / 64.0))
		var top := w.site(Vector2.ZERO)
		var floor_site := w.site(axis)
		print("PLACE mound top (0, 0): H %.4f 1/m, wetness index %.2f, moisture %.2f; valley axis (%.1f, %.1f): H %.4f 1/m, wetness index %.2f, water distance %.2f m, moisture %.2f" % [top.mean_curvature, top.wetness_index, top.moisture, axis.x, axis.y, floor_site.mean_curvature, floor_site.wetness_index, floor_site.water_distance, floor_site.moisture])
	if _what in ["tweaks", "all"]:
		_tweaks_with_scene(plants)
	scene.queue_free()
	await process_frame


func _tweaks_with_scene(plants: PlantField) -> void:
	var scrub := plants.layers[1]
	var grass := plants.layers[0]
	var trees := plants.layers[2]
	# T2: the scrub's slope limit.
	for slope in [38.0, 20.0, 10.0]:
		var layer := scrub.duplicate() as PlantLayer
		layer.max_slope_degrees = slope
		layer.slope_softness_degrees = minf(layer.slope_softness_degrees, slope)
		var result := plants.place(layer)
		print("TWEAK T2 scrub max_slope_degrees %.0f: kept %d, slope %d, thinned %d" % [slope, result.count(), result.reasons[4], result.reasons[5]])
	# T3: the grass's curvature weight.
	for weight in [2.5, 0.0, -2.5]:
		var layer := grass.duplicate() as PlantLayer
		layer.curvature_weight = weight
		var result := plants.place(layer)
		print("TWEAK T3 grass curvature_weight %.1f: kept %d of %d" % [weight, result.count(), result.candidates])
	# T4: the trees' spacing.
	for spacing in [5.0, 3.0, 8.0]:
		var layer := trees.duplicate() as PlantLayer
		layer.spacing = spacing
		var result := plants.place(layer)
		print("TWEAK T4 trees spacing %.0f m: %d candidates, kept %d" % [spacing, result.candidates, result.count()])
	# T6: the scrub's chunk size.
	for chunk in [16.0, 8.0, 64.0]:
		var layer := scrub.duplicate() as PlantLayer
		layer.chunk_size = chunk
		var result := plants.place(layer)
		print("TWEAK T6 scrub chunk_size %.0f m: %d chunk keys (× 2 levels of detail)" % [chunk, result.buffers.size()])


func _tweaks_without_scene() -> void:
	# T1: the creosote's branching angle and generations.
	var creosote := load(CREOSOTE) as LSystemPlant
	for b in [32.0, 15.0, 60.0]:
		var copy := creosote.duplicate() as LSystemPlant
		var c := copy.constants.duplicate()
		c["b"] = b
		copy.constants = c
		var s := copy.skeleton(0)
		var box := s.bounds()
		print("TWEAK T1 creosote b %.0f°: %d segments, width %.2f m, height %.2f m" % [b, s.segment_count(), maxf(box.size.x, box.size.z), box.end.y])
	# T5: the willow's kill and influence distances.
	var willow := load(WILLOW) as ColonizedPlant
	for pair in [[0.36, 1.2], [0.18, 1.2], [0.72, 1.2], [0.36, 0.6], [0.36, 2.4]]:
		var copy := willow.duplicate() as ColonizedPlant
		copy.kill_distance = pair[0]
		copy.influence_distance = pair[1]
		var sc := copy.colonize(0)
		print("TWEAK T5 willow kill %.2f m influence %.1f m: %d nodes, %d iterations, %d points left, ending '%s', %.0f ms" % [pair[0], pair[1], sc.nodes.size(), sc.iterations, sc.points_left, SpaceColonization.ENDING_NAMES[sc.ending], sc.milliseconds])
	# T7: Bridson's k on the grass tile.
	for k in [30, 5, 1]:
		var rng := RandomNumberGenerator.new()
		rng.seed = 261
		var rect := Rect2(0, 0, 12, 12)
		var tile := PoissonDisk.bridson(rect, 0.55, k, rng, true)
		var gaps := PoissonDisk.gaps(tile.points, rect, 0.55, 0.05, true)
		print("TWEAK T7 grass tile k %d: %d points, uncovered %.4f, largest gap %s" % [k, tile.points.size(), gaps[0], _gap_text(gaps, 0.55)])


## gaps() returns [uncovered, largest, reach]; the largest is exact below
## the reach (three cells, 2.12 r without wrapping) and INF beyond.
static func _gap_text(gaps: PackedFloat64Array, r: float) -> String:
	return ">= %.2f r" % (gaps[2] / r) if is_inf(gaps[1]) else "%.3f r" % (gaps[1] / r)


static func _min(values: PackedFloat64Array) -> float:
	var m := INF
	for v in values:
		m = minf(m, v)
	return m


static func _max(values: PackedFloat64Array) -> float:
	var m := -INF
	for v in values:
		m = maxf(m, v)
	return m
