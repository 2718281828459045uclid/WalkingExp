extends SceneTree
## Lesson 26: the math of the plants, without a scene.
##   1. L-systems: the algae's lengths are Fibonacci numbers; F -> F[+F]F[-F]F
##      gives 1, 11, 61, 311, 1561 symbols and a bracket depth equal to the
##      generation; an unbalanced word is reported; a parametric rule with a
##      condition stops; weighted rules are chosen in proportion to their
##      weights; the same seed gives the same word.
##   2. Turtle: endpoints of "F+F", "F[&F]F" and "F[\F]F"; orders, parents
##      and pivots of a branch.
##   3. Poisson disk: Bridson and dart throwing keep the minimum distance
##      (periodic tiles across their seams too, one tile compared pair by
##      pair against a brute-force wrapped distance); Bridson leaves no gap
##      far wider than r, with at most 2k candidates per point; dart
##      throwing with the same patience leaves gaps.
##   4. Space colonization: growth ends before the iteration limit; every
##      node's parent comes before it, so every node connects to the root;
##      the skeleton has no gaps; pipe-model radii grow toward the root.
##   5. Vertex encoding (PlantMesher): UV2 in [0, 1], CUSTOM0.w a branch
##      order, COLOR.a 1 on cards and 0 on bark; the same seed builds the
##      same mesh.
##   6. Placement: PlantWorld on a synthetic flat world finds the water, a
##      rock and a keep-clear box; PlantLayer rejects them, and rejects
##      steep slopes; thinning keeps the expected fraction.
## Run: Godot --headless --path game -s res://tests/test_26_plant_math.gd

var _failures := 0


func _initialize() -> void:
	_check_l_systems()
	_check_turtle()
	_check_poisson()
	_check_colonization()
	_check_encoding()
	_check_placement()
	print("test_26_plant_math: %s" % ("ok" if _failures == 0 else "%d failure(s)" % _failures))
	quit(0 if _failures == 0 else 1)


func _check_l_systems() -> void:
	# 1. Plain strings.
	var lengths := PackedInt32Array()
	for g in 7:
		lengths.append(LSystem.rewrite_string("a", {"a": "ab", "b": "a"}, g).length())
	_expect(lengths == PackedInt32Array([1, 2, 3, 5, 8, 13, 21]), "algae a -> ab, b -> a: lengths 1, 2, 3, 5, 8, 13, 21 (got %s)" % lengths)
	var ok := true
	for g in 5:
		var w := LSystem.rewrite_string("F", {"F": "F[+F]F[-F]F"}, g)
		var expected := [1, 11, 61, 311, 1561][g] as int
		ok = ok and w.length() == expected and LSystem.bracket_depth_of_string(w) == g
	_expect(ok, "F -> F[+F]F[-F]F: lengths 1, 11, 61, 311, 1561; bracket depth = generation")
	_expect(LSystem.bracket_depth_of_string("F[+F]]") == -1 and LSystem.bracket_depth_of_string("F[[F]") == -1, "unbalanced brackets give −1")

	# Parametric with a condition.
	var system := LSystem.new()
	system.set_constants({"r": 0.5})
	_expect(system.add_rule("A(x) : x > 0.2 -> F(x) A(x * r)") == "", "parametric rule parses")
	var word := system.rewrite(system.parse_word("A(1)"), 4)
	var symbols := ""
	var params := PackedFloat64Array()
	for m in word:
		symbols += (m as LSystem.Module).symbol
		params.append_array((m as LSystem.Module).params)
	_expect(symbols == "FFFA" and params == PackedFloat64Array([1.0, 0.5, 0.25, 0.125]), "A(1), 4 generations: F(1) F(0.5) F(0.25) A(0.125); the condition stops the fourth rewrite of A (got %s)" % LSystem.to_text(word))
	_expect(LSystem.bracket_depth(system.parse_word("F [ + F [ - F ] ] F")) == 2, "bracket depth of a parametric word")
	_expect(system.add_rule("B -> F") == "" and system.add_rule("C F") != "", "a rule without -> is refused with an error text")

	# Stochastic: weights 3 : 1.
	var chance := LSystem.new()
	chance.add_rule("A ->(3) B")
	chance.add_rule("A ->(1) C")
	chance.rng.seed = 26
	var many: Array = []
	for i in 4000:
		many.append(LSystem.Module.new("A"))
	var b_count := 0
	for m in chance.rewrite(many, 1):
		if (m as LSystem.Module).symbol == "B":
			b_count += 1
	_expect(absf(b_count / 4000.0 - 0.75) < 0.03, "weights 3 : 1 choose B in %.3f of 4000 rewrites (expected 0.75 ± 0.03)" % (b_count / 4000.0))
	var creosote := load("res://data/plants/creosote.tres") as LSystemPlant
	_expect(LSystem.to_text(creosote.word(0)) == LSystem.to_text(creosote.word(0)) and LSystem.to_text(creosote.word(0)) != LSystem.to_text(creosote.word(1)), "creosote: the same variant gives the same word; variants 0 and 1 differ")
	_expect(LSystem.bracket_depth(creosote.word(0)) > 0, "creosote's word has balanced brackets")


func _check_turtle() -> void:
	# 2. Turtle: H = +y, L = −x, U = +z at the start.
	var system := LSystem.new()
	var turtle := PlantTurtle.new()
	turtle.angle_degrees = 90.0
	turtle.step = 1.0
	var s := turtle.interpret(system.parse_word("F+F"))
	_expect(s.segment_count() == 2 and _near(s.ends[0], Vector3(0, 1, 0)) and _near(s.ends[1], Vector3(-1, 1, 0)), "F+F (90°, step 1): (0,0,0) → (0,1,0) → (−1,1,0)")
	s = turtle.interpret(system.parse_word("F[&F]F"))
	_expect(_near(s.ends[0], Vector3(0, 1, 0)) and _near(s.ends[1], Vector3(0, 1, -1)) and _near(s.ends[2], Vector3(0, 2, 0)), "F[&F]F: the branch pitches down to (0,1,−1); the pop returns to (0,1,0)")
	_expect(s.orders == PackedInt32Array([0, 1, 0]) and s.parents == PackedInt32Array([-1, 0, 0]), "F[&F]F: orders 0, 1, 0; parents −1, 0, 0")
	_expect(_near(s.pivots[1], Vector3(0, 1, 0)) and _near(s.pivots[2], Vector3.ZERO), "F[&F]F: the branch pivots at its base (0,1,0); the stem at the root")
	_expect(s.disconnected_count() == 0 and is_equal_approx(s.longest_path(), 2.0), "F[&F]F: connected, longest path 2")
	s = turtle.interpret(system.parse_word("F[\\F]F"))
	_expect(_near(s.ends[1], Vector3(0, 2, 0)) and _near(s.ends[2], Vector3(0, 2, 0)), "F[\\F]F: rolling about H leaves the heading unchanged")
	var creosote := load("res://data/plants/creosote.tres") as LSystemPlant
	var c := creosote.skeleton(0)
	_expect(c.disconnected_count() == 0 and c.segment_count() > 50 and c.leaf_count() > 50, "creosote variant 0: %d segments, %d leaves, connected" % [c.segment_count(), c.leaf_count()])


func _check_poisson() -> void:
	# 3. Poisson disk.
	var rect := Rect2(0, 0, 20, 20)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var bridson := PoissonDisk.bridson(rect, 1.0, 30, rng)
	_expect(PoissonDisk.smallest_distance(bridson.points, rect, 1.0) >= 1.0 - 1e-6, "Bridson: no two points closer than r (smallest %.4f)" % PoissonDisk.smallest_distance(bridson.points, rect, 1.0))
	# Q: Why not demand that no probe lies farther than r from a point?
	# A: That would make the set maximal. Bridson stops trying around a
	#    point after k misses, so small gaps remain (README O3).
	var gaps := PoissonDisk.gaps(bridson.points, rect, 1.0, 0.1)
	_expect(gaps[0] < 0.02 and gaps[1] < 1.5, "Bridson covers the rectangle: %.4f of the probes farther than r from every point, largest distance %.3f r" % [gaps[0], gaps[1]])
	rng.seed = 3
	var darts := PoissonDisk.dart_throwing(rect, 1.0, 2000, rng)
	_expect(PoissonDisk.smallest_distance(darts.points, rect, 1.0) >= 1.0 - 1e-6, "dart throwing: no two points closer than r")
	# Q: What bounds Bridson's work?
	# A: Each pick of an active point either adds a point (at most k
	#    candidates) or retires the active point (exactly k). There are n
	#    additions and n retirements: at most 2k candidates per point.
	_expect(bridson.attempts <= 2 * 30 * bridson.points.size(), "Bridson: %d candidates for %d points, at most 2k per point" % [bridson.attempts, bridson.points.size()])
	rng.seed = 3
	var quick := PoissonDisk.dart_throwing(rect, 1.0, 30, rng)
	var quick_gaps := PoissonDisk.gaps(quick.points, rect, 1.0, 0.1)
	_expect(quick_gaps[0] > gaps[0] * 10.0, "dart throwing stopped after 30 misses in a row leaves %.3f of the probes uncovered (Bridson: %.4f)" % [quick_gaps[0], gaps[0]])
	rng.seed = 5
	var tile := PoissonDisk.bridson(Rect2(0, 0, 8, 8), 0.5, 30, rng, true)
	_expect(PoissonDisk.smallest_distance(tile.points, Rect2(0, 0, 8, 8), 0.5, true) >= 0.5 - 1e-6, "periodic tile: the spacing holds across the seams (distances wrap)")
	# Q: Why a second tile, checked by comparing every pair?
	# A: At 12 m and r = 0.7 m, cells of side r/√2 would leave a last column
	#    0.24 of a cell wide, and the grid's own search would miss pairs
	#    across the seam (seed 272 gave 0.64 m before whole cells were
	#    made to fill the tile). smallest_distance() uses that grid, so the
	#    check must not.
	rng.seed = 272
	var narrow := PoissonDisk.bridson(Rect2(0, 0, 12, 12), 0.7, 30, rng, true)
	var wrapped := _wrapped_smallest(narrow.points, Vector2(12, 12))
	_expect(wrapped >= 0.7 - 1e-5, "periodic 12 m tile at r 0.7: every pair at least r apart across the seams, compared pair by pair (smallest %.4f m)" % wrapped)
	var layer := load("res://data/plants/grass_layer.tres") as PlantLayer
	_expect(PlantField.candidates_of(layer, 128.0) == PlantField.candidates_of(layer, 128.0), "candidates_of(): the same seed gives the same candidates")
	_expect(PlantField._random(26, 7, 1) == PlantField._random(26, 7, 1) and PlantField._random(26, 7, 1) != PlantField._random(26, 8, 1), "_random(seed, i, k): a pure function of its arguments")


func _check_colonization() -> void:
	# 4. Space colonization.
	var willow := load("res://data/plants/desert_willow.tres") as ColonizedPlant
	var sc := willow.colonize(0)
	_expect(sc.ending != SpaceColonization.Ending.ITERATIONS and sc.iterations < sc.max_iterations, "colonization ends by itself: %s after %d iterations" % [SpaceColonization.ENDING_NAMES[sc.ending], sc.iterations])
	var ordered := sc.parents[0] == -1
	for k in range(1, sc.nodes.size()):
		ordered = ordered and sc.parents[k] >= 0 and sc.parents[k] < k
	_expect(ordered, "every node's parent has a smaller index: following parents from any node reaches the root")
	var thicker := true
	for k in range(1, sc.nodes.size()):
		thicker = thicker and sc.radii[sc.parents[k]] >= sc.radii[k] - 1e-12
	_expect(thicker and is_equal_approx(sc.radii[sc.nodes.size() - 1], sc.tip_radius) == (sc.child_counts[sc.nodes.size() - 1] == 0), "pipe model: a parent is at least as thick as each child")
	var skeleton := sc.to_skeleton()
	_expect(skeleton.disconnected_count() == 0 and skeleton.segment_count() == sc.nodes.size() - 1, "skeleton: one segment per node except the root, no gaps")
	_expect(sc.points_left < sc.points_start / 10, "most attraction points are removed (%d of %d left)" % [sc.points_left, sc.points_start])
	var top := 0.0
	for p in sc.nodes:
		top = maxf(top, p.y)
	_expect(top > willow.crown_center.y, "the tree grows into its crown (top %.2f m)" % top)


func _check_encoding() -> void:
	# 5. Vertex encoding.
	var creosote := load("res://data/plants/creosote.tres") as LSystemPlant
	var arrays := creosote.build(0, 0)
	var uv2: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
	var custom: PackedFloat32Array = arrays[Mesh.ARRAY_CUSTOM0]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var n := uv2.size()
	var in_range := custom.size() == n * 4 and colors.size() == n
	var cards := 0
	for i in n:
		in_range = in_range and uv2[i].x >= -1e-5 and uv2[i].x <= 1.0 + 1e-5 and uv2[i].y >= -1e-5 and uv2[i].y <= 1.0 + 1e-5
		var order := custom[i * 4 + 3]
		in_range = in_range and order >= 0.0 and is_equal_approx(order, roundf(order))
		in_range = in_range and (colors[i].a == 0.0 or colors[i].a == 1.0)
		if colors[i].a == 1.0:
			cards += 1
	_expect(in_range and cards > 0 and cards < n, "creosote mesh: UV2 in [0, 1], CUSTOM0.w whole orders, COLOR.a 0 (bark) or 1 (%d card vertices of %d)" % [cards, n])
	var again := creosote.build(0, 0)
	_expect(again[Mesh.ARRAY_VERTEX] == arrays[Mesh.ARRAY_VERTEX], "the same seed and variant build the same mesh")
	var far := creosote.build(0, 1)
	_expect(PlantMesher.triangle_count(far) < PlantMesher.triangle_count(arrays), "the far level of detail has fewer triangles (%d < %d)" % [PlantMesher.triangle_count(far), PlantMesher.triangle_count(arrays)])
	var grass := (load("res://data/plants/grass_clump.tres") as GrassClump).build(0, 0)
	var all_cards := true
	for c in grass[Mesh.ARRAY_COLOR]:
		all_cards = all_cards and (c as Color).a == 1.0
	_expect(all_cards, "grass blades are all cards (COLOR.a 1)")


func _check_placement() -> void:
	# 6. A flat world 64 m across: a stream along x at z = 0, a sphere rock
	#    of radius 2 m at (8, 0, 16), a keep-clear box around (−8, −16).
	var flat := HeightField.new()
	flat.tilt = Vector2.ZERO
	flat.mound_height = 0.0
	flat.ripple_amplitude = 0.0
	var world := PlantWorld.new()
	world.field = flat
	world.size = 64.0
	world.vertices_per_side = 65
	world.channel = StreamChannel.build(PackedVector3Array([Vector3(-32, 0, 0), Vector3(32, 0, 0)]), flat, null, PackedFloat64Array())
	var sphere := SdfSphere.new()
	sphere.radius = 2.0
	var rock := PlantWorld.Rock.new()
	rock.shape = sphere
	rock.to_shape = Transform3D(Basis(), Vector3(8, 0, 16)).affine_inverse()
	rock.box = Rect2(4, 12, 8, 8)
	world.rocks.append(rock)
	world.clear_boxes.append(Rect2(-10, -18, 4, 4))
	world.prepare(null, PackedFloat64Array())

	var in_water := world.site(Vector2(0, 0))
	var in_rock := world.site(Vector2(8, 16))
	var on_path := world.site(Vector2(-8, -16))
	var open := world.site(Vector2(-20, 26))
	_expect(in_water.water_distance < 0.0 and in_rock.rock_distance < 0.0 and on_path.on_path, "PlantWorld finds the water (%.2f m), the rock (%.2f m) and the box" % [in_water.water_distance, in_rock.rock_distance])
	_expect(open.water_distance > 12.0 and open.rock_distance > 12.0 and not open.on_path and is_zero_approx(open.slope_degrees), "an open point: far from water and rock, flat")
	_expect(in_water.moisture == 1.0 and open.moisture == 0.0, "moisture 1 in the water, 0 far from it on flat ground with no upstream area")

	var layer := PlantLayer.new()
	layer.water_clearance = 0.5
	layer.rock_clearance = 0.5
	layer.max_slope_degrees = 30.0
	_expect(layer.evaluate(in_water, 0.0) == PlantLayer.Reason.WATER and layer.evaluate(in_rock, 0.0) == PlantLayer.Reason.ROCK and layer.evaluate(on_path, 0.0) == PlantLayer.Reason.PATH and layer.evaluate(open, 0.0) == PlantLayer.Reason.KEPT, "PlantLayer: water, rock and path rejected; the open point kept")

	var steep := HeightField.new()
	steep.tilt = Vector2(1.0, 0.0)
	steep.mound_height = 0.0
	steep.ripple_amplitude = 0.0
	var hill := PlantWorld.new()
	hill.field = steep
	hill.size = 32.0
	hill.vertices_per_side = 33
	hill.prepare(null, PackedFloat64Array())
	var slope := hill.site(Vector2(3, 3))
	_expect(is_equal_approx(slope.slope_degrees, 45.0) and layer.evaluate(slope, 0.0) == PlantLayer.Reason.SLOPE, "a 45° slope (tilt 1) is rejected at max 30°")
	layer.max_slope_degrees = 50.0
	layer.slope_softness_degrees = 10.0
	_expect(layer.keep_probability(slope) > 0.0 and layer.keep_probability(slope) < 1.0, "inside the softness band the chance falls between 1 and 0 (%.3f)" % layer.keep_probability(slope))

	layer.slope_softness_degrees = 0.0
	layer.density = 0.25
	var kept := 0
	for i in 4000:
		if layer.evaluate(open, PlantField._random(1, i, 0)) == PlantLayer.Reason.KEPT:
			kept += 1
	_expect(absf(kept / 4000.0 - 0.25) < 0.03, "thinning at density 0.25 keeps %.3f of 4000 candidates" % (kept / 4000.0))


## The smallest distance between two points on a torus of the given size,
## by comparing every pair (n² / 2 pairs; a few hundred points here).
func _wrapped_smallest(points: PackedVector2Array, size: Vector2) -> float:
	var smallest := INF
	for i in points.size():
		for j in range(i + 1, points.size()):
			var d := points[j] - points[i]
			d.x -= size.x * roundf(d.x / size.x)
			d.y -= size.y * roundf(d.y / size.y)
			smallest = minf(smallest, d.length())
	return smallest


func _near(a: Vector3, b: Vector3) -> bool:
	return a.distance_to(b) < 1e-5


func _expect(condition: bool, message: String) -> void:
	if condition:
		print("  ok   ", message)
	else:
		_failures += 1
		print("  FAIL ", message)
