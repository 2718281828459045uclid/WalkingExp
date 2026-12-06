class_name PoissonDisk
extends RefCounted
## Lesson 26: points in a rectangle, no two closer than a radius r, spread
## without gaps (Poisson-disk samples).
##
## How the files relate:
##   PlantField  places each layer's candidates with bridson() (scrub and
##               trees over the whole terrain) or with a periodic tile
##               (grass), then thins them by the placement rules
##   tests and tools/godot/plants_from_rules.gd compare bridson() with
##               dart_throwing()
##
## Two methods:
##   dart_throwing()  (Cook 1986) draw a uniform random point; keep it if no
##                    kept point lies within r; stop after max_failures
##                    rejections in a row
##   bridson()        (Bridson 2007) grow the set outward from a first
##                    point: take a random "active" point, try up to k
##                    candidates in the annulus r..2r around it, keep the
##                    first that is far enough from all points; an active
##                    point whose k candidates all fail is retired
## Both use the same background grid: square cells of side r / √2 (a
## little narrower in a periodic rectangle, see below).
##
## Q: Why cells of side r / √2?
## A: The diagonal of such a cell is r. Two points in one cell would be
##    closer than r, so each cell holds at most one point, and a grid of
##    ints (-1 for empty) is enough. A point within r of p lies at most
##    ceil(√2) = 2 cells away in x and in y: 5 × 5 cells are searched.
##
## With periodic = true the rectangle wraps around like a torus: distances
## are measured to the nearest copy of each point. Copies of the result
## placed side by side then keep the radius across the seams (the grass
## tile, P7). On a torus the cells are made a little narrower, so that
## whole cells fill the rectangle (read the Q/A in _Grid._init()).

## Statistics of the last call.
class Result:
	var points := PackedVector2Array()
	## Candidates tested against the grid.
	var attempts := 0
	var milliseconds := 0.0


static func bridson(rect: Rect2, r: float, k: int, rng: RandomNumberGenerator, periodic: bool = false) -> Result:
	var started := Time.get_ticks_usec()
	var result := Result.new()
	var grid := _Grid.new(rect, r, periodic)
	var active := PackedInt32Array()
	var first := rect.position + Vector2(rng.randf(), rng.randf()) * rect.size
	grid.insert(first)
	active.append(0)
	while not active.is_empty():
		var slot := rng.randi_range(0, active.size() - 1)
		var center := grid.points[active[slot]]
		var found := false
		for attempt in k:
			# Q: How is a candidate drawn uniformly in the annulus r..2r?
			# A: The area inside radius ρ grows as ρ². Draw u uniform in
			#    [0, 1] and set ρ² = r² + u (4r² − r²): equal steps of u
			#    then cover equal areas. ρ = r (1 + u) would crowd the
			#    candidates toward the inner circle.
			var rho := sqrt(r * r * (1.0 + 3.0 * rng.randf()))
			var theta := TAU * rng.randf()
			var candidate := center + Vector2(cos(theta), sin(theta)) * rho
			result.attempts += 1
			if periodic:
				candidate = _wrap(candidate, rect)
			elif not rect.has_point(candidate):
				continue
			if grid.is_free(candidate):
				grid.insert(candidate)
				active.append(grid.points.size() - 1)
				found = true
				break
		if not found:
			# Retire the active point: swap it with the last and drop it.
			active[slot] = active[active.size() - 1]
			active.resize(active.size() - 1)
	result.points = grid.points
	result.milliseconds = (Time.get_ticks_usec() - started) / 1000.0
	return result


static func dart_throwing(rect: Rect2, r: float, max_failures: int, rng: RandomNumberGenerator, periodic: bool = false) -> Result:
	var started := Time.get_ticks_usec()
	var result := Result.new()
	var grid := _Grid.new(rect, r, periodic)
	var failures := 0
	while failures < max_failures:
		var candidate := rect.position + Vector2(rng.randf(), rng.randf()) * rect.size
		result.attempts += 1
		if grid.is_free(candidate):
			grid.insert(candidate)
			failures = 0
		else:
			failures += 1
	result.points = grid.points
	result.milliseconds = (Time.get_ticks_usec() - started) / 1000.0
	return result


## The smallest distance between two points (periodic: to the nearest copy).
## Brute force over the grid's neighborhoods; for tests and tools.
static func smallest_distance(points: PackedVector2Array, rect: Rect2, r: float, periodic: bool = false) -> float:
	var grid := _Grid.new(rect, r, periodic)
	var smallest := INF
	for p in points:
		smallest = minf(smallest, grid.nearest_distance(p))
		grid.insert(p)
	return smallest


## Q: How is "without gaps" measured?
## A: Probe points on a fine square grid; a probe farther than r from
##    every sample marks a gap where one more disk could have been placed.
##    A maximal set (no sample can be added) has no such probe. Returns
##    [fraction of probes farther than r, largest probe distance, reach]:
##    distances below the reach are exact; INF means "reach or more".
static func gaps(points: PackedVector2Array, rect: Rect2, r: float, probe_spacing: float, periodic: bool = false) -> PackedFloat64Array:
	var grid := _Grid.new(rect, r, periodic)
	for p in points:
		grid.insert(p)
	# Q: How far does a search of three cells around a probe see?
	# A: A sample closer than three cell widths lies at most three columns
	#    and three rows away, so the 7 × 7 search finds it: up to
	#    3 r / √2 = 2.12 r (a little less in a periodic rectangle, whose
	#    cells are narrower). A sample found farther away, in a corner of
	#    the search square, is only an upper bound on the true distance;
	#    such probes count as INF.
	var reach := 3.0 * minf(grid.cell_width, grid.cell_height)
	var far := 0
	var count := 0
	var largest := 0.0
	var nx := int(rect.size.x / probe_spacing)
	var ny := int(rect.size.y / probe_spacing)
	for j in ny:
		for i in nx:
			var p := rect.position + Vector2(i + 0.5, j + 0.5) * probe_spacing
			var d := grid.nearest_distance(p, 3)
			if d >= reach:
				d = INF
			largest = maxf(largest, d)
			if d > r:
				far += 1
			count += 1
	return PackedFloat64Array([float(far) / maxi(count, 1), largest, reach])


## Fraction of the area covered by disks of radius r / 2 around the
## samples (they never overlap): n π r² / 4 / area.
static func packing_fraction(count: int, rect: Rect2, r: float) -> float:
	return count * PI * r * r * 0.25 / rect.get_area()


static func _wrap(p: Vector2, rect: Rect2) -> Vector2:
	return rect.position + Vector2(fposmod(p.x - rect.position.x, rect.size.x), fposmod(p.y - rect.position.y, rect.size.y))


## The background grid: one int per cell, -1 when empty, and the points.
class _Grid:
	var points := PackedVector2Array()
	var origin := Vector2.ZERO
	var size := Vector2.ZERO
	## Width and height of one cell, each at most r / √2 (64-bit floats,
	## not a Vector2, so that r / √2 is not rounded up to 32 bits).
	var cell_width := 1.0
	var cell_height := 1.0
	var columns := 1
	var rows := 1
	var cells := PackedInt32Array()
	var radius := 1.0
	var periodic := false

	func _init(rect: Rect2, r: float, wrap: bool) -> void:
		origin = rect.position
		size = rect.size
		radius = r
		periodic = wrap
		var side := r / sqrt(2.0)
		columns = maxi(1, ceili(size.x / side))
		rows = maxi(1, ceili(size.y / side))
		# Q: Why, on a torus, must whole cells fill the rectangle?
		# A: With cells of side r/√2 the last column is narrower than the
		#    others unless the width is a whole multiple of r/√2. Wrapping
		#    makes that column the neighbor of column 0. If it is narrow,
		#    two points within r of each other across the seam can lie
		#    three columns apart, outside the 5 × 5 search (measured: a
		#    12 m tile at r = 0.7 m, last column 0.24 of a cell wide, gave
		#    pairs 0.91 r apart). Cells of width size.x / columns are all
		#    equal and at most r/√2 wide, because columns was rounded up.
		#    With five or more columns they are also wider than r/2 (at
		#    least 4/5 of r/√2), so a point within r is at most two columns
		#    away; with fewer, the 5 × 5 search wraps over every column.
		#    The same holds for the rows. Without wrapping the narrow
		#    column lies at the edge, with nothing beyond it, and the
		#    cells keep the side r/√2.
		if periodic:
			cell_width = size.x / columns
			cell_height = size.y / rows
		else:
			cell_width = side
			cell_height = side
		cells.resize(columns * rows)
		cells.fill(-1)

	func _cell_of(p: Vector2) -> Vector2i:
		return Vector2i(clampi(floori((p.x - origin.x) / cell_width), 0, columns - 1), clampi(floori((p.y - origin.y) / cell_height), 0, rows - 1))

	func insert(p: Vector2) -> void:
		var c := _cell_of(p)
		points.append(p)
		cells[c.y * columns + c.x] = points.size() - 1

	## Q: Why does the periodic distance subtract whole tile sizes?
	## A: On a torus the copies of q sit at q + (a W, b H) for all whole a,
	##    b. The nearest copy is found by shifting the difference into
	##    [−W/2, W/2] × [−H/2, H/2].
	func delta(p: Vector2, q: Vector2) -> Vector2:
		var d := q - p
		if periodic:
			d.x -= size.x * roundf(d.x / size.x)
			d.y -= size.y * roundf(d.y / size.y)
		return d

	func is_free(p: Vector2) -> bool:
		return nearest_distance(p) >= radius

	## Distance from p to the nearest stored point, searched reach cells
	## around p's cell (INF when none is that close).
	func nearest_distance(p: Vector2, reach: int = 2) -> float:
		var c := _cell_of(p)
		var best := INF
		for dj in range(-reach, reach + 1):
			for di in range(-reach, reach + 1):
				var x := c.x + di
				var y := c.y + dj
				if periodic:
					x = posmod(x, columns)
					y = posmod(y, rows)
				elif x < 0 or y < 0 or x >= columns or y >= rows:
					continue
				var k := cells[y * columns + x]
				if k >= 0:
					best = minf(best, delta(p, points[k]).length())
		return best
