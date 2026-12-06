class_name WindAudioReporter
extends Node
## Lesson 27: sends what the wind does at the listener, and what it blows
## through there, to SuperCollider.
##
## How the files control each other:
##   wind (WindDriver)       sample(listener position): mean wind U and gust
##                           factor g
##   plants (PlantField)     results[k].positions and scales: how much foliage
##                           stands near the listener (built into a grid once
##                           the plants exist)
##                           world.rocks (PlantWorld.Rock): the signed
##                           distance to the nearest rock
##   RateClock               which physics ticks send
##   OscSender.send (the "Osc" autoload)
##   audio/supercollider/27_wind.scd   OSCdef(\envWind) drives \windDetail:
##                           leaf rustle, edge whistles, gust swell
##
## Message (README section 3.7, P12):
##   /env/wind  speed gust foliage edge    f f f f   send_rate_hz per s
##     speed    m/s, the mean speed |U| at the listener, without the gust;
##              not clamped
##     gust     the gust factor g at the listener (about ±0.6; 0 = mean)
##     foliage  0..1, plants near the listener, weighted by layer and size
##     edge     0..1, nearness of a rock surface (1 at the surface, 0 beyond
##              edge_reach)
##   The synth hears u = speed (1 + gust) = |U| (1 + g) = |w|, the speed of
##   the air (1 + g > 0 at the scene's gust amount: |g| ≤ Σ a_k = 0.777,
##   README P1(c)).
##
## Q: Why a second message when Lesson 06 already sends /wind?
## A: /wind carries a strength clamped to 0..1 and an azimuth, in Lesson 06's
##    bundle, for the bed. It cannot say how fast the air moves in m/s
##    (the pitch of an edge tone follows the speed itself, P12), its one
##    number holds the mean and the gust together, and it knows nothing of
##    what the wind blows through. Those are properties of the place, the
##    environment class of decision 0003 (/env/..., 1–10 Hz), like Lesson
##    25's /env/water.
##
## Q: Why send the mean speed |U| and g instead of |w| and g?
## A: The synth needs u = |w| for the pitch and the rustle, and the mean
##    apart from the gust for the swell (README P12(b)). From |U| and g it
##    forms u = |U| (1 + g) by a product. From |w| and g it would need
##    |U| = |w| / (1 + g), a division that fails where 1 + g nears 0.

const ADDRESS := "/env/wind"
## Side of the cells that hold the plants for foliage_at(), m.
const CELL := 4.0

@export var wind: WindDriver
## The listener: the scene assigns the camera, as for SpatialAudioReporter.
@export var listener: Node3D
@export var plants: PlantField
@export_range(0.0, 120.0) var send_rate_hz: float = 10.0:
	set(value):
		send_rate_hz = value
		_clock.rate_hz = value
@export_group("Foliage")
## Plants within this horizontal distance count, m.
@export var foliage_radius := 6.0
## Weight of one plant of each layer (by PlantField.layers order) at scale 1.
@export var layer_weights := PackedFloat64Array([0.05, 1.0, 3.0])
## The weighted sum that gives foliage 1 − 1/e ≈ 0.63.
@export var foliage_reference := 4.0
@export_group("Rock edges")
## Distance from a rock surface at which edge falls to 0, m.
@export var edge_reach := 3.0

## Where messages go. Left empty, _ready() takes the "Osc" autoload.
var sender: OscSender
## The last state, for the HUD and the tests: speed (|U|), gust, foliage,
## edge. Updated when a message is due (send_rate_hz times per second).
var last_state: Dictionary = {}
var sends := 0
## Plants per 4 m cell: Vector2i → Array of [Vector2 position, weight].
var _cells := {}
var _cells_built := false
var _clock := RateClock.new(10.0)


func _ready() -> void:
	_clock.rate_hz = send_rate_hz
	if sender == null:
		sender = get_node_or_null("/root/Osc") as OscSender


func _physics_process(delta: float) -> void:
	if wind == null or listener == null:
		return
	var just_built := false
	if not _cells_built and plants != null and plants.is_ready():
		_build_cells()
		just_built = true
	# Q: Why compute the state only when a message is due?
	# A: foliage_at() costs about 26 µs. At 60 physics ticks per second and
	#    10 messages, five of six results would never leave. The HUD reads
	#    last_state, and 10 updates per second suffice for it. Two more
	#    ticks compute the state without sending: the first one, so that
	#    the HUD has a state before the first message is due, and the one
	#    that sorts the plants into cells, so that the foliage appears with
	#    the plants.
	var due := _clock.tick(delta)
	if not due and not just_built and not last_state.is_empty():
		return
	var p := listener.global_position
	var s := wind.sample(p)
	last_state = {"speed": s.mean.length(), "gust": s.gust, "foliage": foliage_at(p), "edge": edge_at(p)}
	if due and sender != null:
		var message := message_for(last_state)
		if sender.send(message[0], message[1]):
			sends += 1


## True once the plants are sorted into cells (foliage_at() returns 0
## before).
func is_ready() -> bool:
	return _cells_built


## Q: Why a grid of cells?
## A: The scene has 7022 plants. Testing every one at 10 Hz costs a few
##    milliseconds in GDScript. With 4 m cells, foliage_at() visits the
##    5 × 5 cells around the point's cell (ceil(6 / 4) = 2 cells to each
##    side); a disk of radius 6 m overlaps at most 4 × 4 of them.
func _build_cells() -> void:
	_cells.clear()
	for k in plants.results.size():
		var weight := layer_weights[k] if k < layer_weights.size() else 0.0
		var result := plants.results[k]
		for i in result.count():
			var q := Vector2(result.positions[i].x, result.positions[i].z)
			var key := Vector2i(floori(q.x / CELL), floori(q.y / CELL))
			if not _cells.has(key):
				_cells[key] = []
			# A plant scaled by s has about s² the leaf area.
			_cells[key].append([q, weight * result.scales[i] * result.scales[i]])
	_cells_built = true


## Foliage near a point: 1 − exp(−Σ w_i K(d_i) / reference), with the
## kernel K(d) = (1 − (d / R)²)² for d < R.
##
## Q: Why 1 − exp(−x)?
## A: It is near x for small sums (each plant adds its share) and
##    approaches 1 for dense ground without a hard clip: a field twice as
##    dense does not rustle twice as loud forever.
func foliage_at(world_point: Vector3) -> float:
	if not _cells_built:
		return 0.0
	var p := Vector2(world_point.x, world_point.z)
	var reach := ceili(foliage_radius / CELL)
	var center := Vector2i(floori(p.x / CELL), floori(p.y / CELL))
	var total := 0.0
	for dz in range(-reach, reach + 1):
		for dx in range(-reach, reach + 1):
			var key := center + Vector2i(dx, dz)
			if not _cells.has(key):
				continue
			for entry in _cells[key]:
				var d2 := p.distance_squared_to(entry[0])
				if d2 < foliage_radius * foliage_radius:
					var u := 1.0 - d2 / (foliage_radius * foliage_radius)
					total += float(entry[1]) * u * u
	return 1.0 - exp(-total / foliage_reference)


## 1 − smoothstep(0, edge_reach, d), d the distance from the point to the
## nearest rock surface (Lesson 07's SDFs through PlantWorld's rocks;
## evaluate_bounded() divides by the Lipschitz bound, so d is never too
## large).
func edge_at(world_point: Vector3) -> float:
	if plants == null or plants.world == null or plants.terrain == null:
		return 0.0
	var local := plants.terrain.global_transform.affine_inverse() * world_point
	var best := INF
	for rock in plants.world.rocks:
		if not rock.box.grow(edge_reach).has_point(Vector2(local.x, local.z)):
			continue
		best = minf(best, rock.scale * rock.shape.evaluate_bounded(rock.to_shape * local))
	if best == INF:
		return 0.0
	return 1.0 - smoothstep(0.0, edge_reach, maxf(best, 0.0))


## The address and arguments of /env/wind for a state.
static func message_for(state: Dictionary) -> Array:
	return [ADDRESS, [float(state["speed"]), float(state["gust"]), clampf(float(state["foliage"]), 0.0, 1.0), clampf(float(state["edge"]), 0.0, 1.0)]]
