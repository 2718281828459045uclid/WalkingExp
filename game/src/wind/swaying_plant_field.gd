class_name SwayingPlantField
extends PlantField
## Lesson 27: Lesson 26's PlantField, with the plants bent by the wind.
##
## How the files control each other:
##   PlantField (Lesson 26)   places and draws the plants; this subclass
##                            changes nothing of that and adds three things
##                            after PlantField._finish():
##     1. every MultiMeshInstance3D of layer k gets the instance uniforms
##        wind_plant and wind_branch from responses[k] (StemResponse), and
##        an extra cull margin for its bent plants
##     2. each plant's phase is kept (PlantField writes it only into the
##        MultiMesh buffer), so that the CPU knows each plant's natural
##        frequency
##     3. one sample plant per layer, the nearest to `sample_near`, is
##        followed on the CPU twice: with WindMath.response() (the formula
##        the shader evaluates) and with a StemOscillator integrated every
##        frame (README O5)
##   material   data/plants/plant_wind_material.tres
##              (shaders/plants/plant_wind.gdshader) in the Lesson 27 scene;
##              PlantField draws with a copy, plant_material
##   wind       WindDriver: the global wind and its CPU copy (globals)
##   lesson root (src/lessons/wind.gd): Shift+Delete → cycle_wind_view();
##              describe_wind() for the HUD

enum WindView {OFF, GUST, BEND, AMPLIFICATION}
const WIND_VIEW_NAMES: Array[String] = ["off", "gust factor 1 + g", "bend angle", "dynamic amplification"]

## responses[k] belongs to layers[k]. A layer without one does not move.
@export var responses: Array[StemResponse] = []
@export var wind: WindDriver
## The sample plants are the ones nearest to this node when the plants
## appear (the scene assigns the player).
@export var sample_near: Node3D
## A plant bent by up to this angle stays inside its node's culling box,
## degrees (cull_margin()).
@export_range(0.0, 90.0) var cull_cover_degrees := 30.0

var wind_view: WindView = WindView.OFF
## One CPU follower per layer (Sample), filled in _finish().
var samples: Array = []

## LayerResult → PackedFloat64Array of the kept plants' phases, in the
## order of LayerResult.positions.
var _phases := {}


## The CPU side of one sample plant.
class Sample:
	var layer := 0
	var index := 0
	var position := Vector3.ZERO
	var scale := 1.0
	var phase := 0.0
	var omega := 0.0
	var zeta := 0.0
	## θ_ref (|U| / S_ref)², the plant's static bend now, radians.
	var static_bend := 0.0
	## The bend the shader shows now (WindMath, clamped), radians.
	var analytic := 0.0
	var oscillator: StemOscillator


## Q: Why override a private method of PlantField?
## A: PlantField computes each plant's phase in _add_instance() and writes
##    it only into the MultiMesh buffer, which the GPU reads and the CPU
##    cannot (in headless runs the buffer is not even kept). The override
##    computes the same number with the same hash and keeps it. PlantField
##    itself is unchanged; GDScript calls the subclass's version.
func _add_instance(result: LayerResult, layer: PlantLayer, s: PlantWorld.Site, i: int) -> void:
	super(result, layer, s, i)
	if not _phases.has(result):
		_phases[result] = PackedFloat64Array()
	_phases[result].append(_random(layer.seed, i, 5))


func plant_phase(layer_index: int, plant: int) -> float:
	var list: PackedFloat64Array = _phases.get(results[layer_index], PackedFloat64Array())
	return list[plant] if plant < list.size() else 0.0


func _finish() -> void:
	super()
	_apply_wind_parameters()
	_apply_wind_view()
	_pick_samples()


## Q: Why does a bent plant need an extra cull margin?
## A: Godot culls a MultiMeshInstance3D by the box around its instances'
##    meshes as they are stored, unbent. A vertex at distance r from its
##    root, turned by an angle α about the root, moves by 2 r sin(α / 2).
##    Growing the box by that much for α = cull_cover_degrees keeps a plant
##    from vanishing at the edge of the view while its top leans out of
##    the box.
func cull_margin(layer: PlantLayer, mesh: Mesh) -> float:
	if mesh == null:
		return 0.0
	var box := mesh.get_aabb()
	var reach := 0.0
	for c in 8:
		reach = maxf(reach, box.get_endpoint(c).length())
	return 2.0 * reach * layer.scale_range.y * sin(deg_to_rad(cull_cover_degrees) * 0.5)


func _apply_wind_parameters() -> void:
	for k in results.size():
		var response: StemResponse = responses[k] if k < responses.size() else null
		var values := response.instance_parameters() if response != null else {}
		for mmi in results[k].instances:
			for key in values:
				mmi.set_instance_shader_parameter(key, values[key])
			mmi.extra_cull_margin = cull_margin(results[k].layer, mmi.multimesh.mesh)


func cycle_wind_view() -> void:
	wind_view = ((wind_view + 1) % WindView.size()) as WindView
	_apply_wind_view()


func _apply_wind_view() -> void:
	if plant_material != null:
		plant_material.set_shader_parameter(&"wind_view", int(wind_view))


## A float uniform of the plant material, or `fallback` when the material
## leaves it at the shader's default (get_shader_parameter() then returns
## null). The fallbacks repeat the shader's defaults.
func shader_float(uniform_name: StringName, fallback: float) -> float:
	var value: Variant = plant_material.get_shader_parameter(uniform_name) if plant_material != null else null
	return float(value) if value != null else fallback


func reference_speed() -> float:
	return shader_float(&"wind_reference_speed", 8.0)


func max_bend() -> float:
	return shader_float(&"wind_max_bend", 1.2)


func _pick_samples() -> void:
	samples.clear()
	if sample_near == null:
		return
	var here := Vector2(sample_near.global_position.x, sample_near.global_position.z)
	for k in results.size():
		if k >= responses.size() or responses[k] == null or results[k].count() == 0:
			continue
		var best := -1
		var best_distance := INF
		for i in results[k].count():
			var p := results[k].positions[i]
			var d := Vector2(p.x, p.z).distance_to(here)
			if d < best_distance:
				best_distance = d
				best = i
		var s := Sample.new()
		s.layer = k
		s.index = best
		s.position = results[k].positions[best]
		s.scale = results[k].scales[best]
		s.phase = plant_phase(k, best)
		var response := responses[k]
		s.omega = WindMath.plant_frequency(TAU * response.natural_frequency_hz, s.scale, s.phase, response.frequency_jitter)
		s.zeta = response.damping_ratio
		s.oscillator = StemOscillator.new(s.omega, s.zeta)
		samples.append(s)
		_start_on_steady_state(s)


## Q: How can an integrator start without a transient?
## A: By starting where the steady state is: the analytic angle and its
##    time derivative now (WindMath.response() and response_rate()). From
##    there, a correct integrator stays on the analytic curve; any drift
##    is its error (README P8, O5).
func _start_on_steady_state(s: Sample) -> void:
	if wind == null:
		return
	var p := Vector2(s.position.x, s.position.z)
	s.static_bend = _static_bend(s, p)
	s.oscillator.position = s.static_bend * WindMath.response(wind.globals, p, s.omega, s.zeta)
	s.oscillator.velocity = s.static_bend * WindMath.response_rate(wind.globals, p, s.omega, s.zeta)


func _static_bend(s: Sample, p: Vector2) -> float:
	var mean := WindMath.mean_velocity(wind.globals, wind.design_map, p)
	var reference := reference_speed()
	return deg_to_rad(responses[s.layer].bend_degrees) * mean.length_squared() / (reference * reference)


func _process(delta: float) -> void:
	var had_samples := not samples.is_empty()
	super(delta)
	if wind == null or samples.is_empty():
		return
	var dt := delta * wind.time_scale
	var limit := max_bend()
	# Q: Why no step in the frame that picked the samples?
	# A: PlantField's _process() calls _finish() inside super() above, and
	#    _pick_samples() starts each oscillator on the steady state of the
	#    wind as it is now, at the end of this frame. A step from tau − dt
	#    would integrate the frame a second time and start a transient.
	if not had_samples:
		dt = 0.0
	for s: Sample in samples:
		var p := Vector2(s.position.x, s.position.z)
		s.static_bend = _static_bend(s, p)
		var forcing: float = s.omega * s.omega * s.static_bend
		var globals := wind.globals
		# The wind has already moved to the end of this frame (WindDriver runs
		# first): tau − dt reaches back to the start of the step.
		if dt > 0.0:
			s.oscillator.step(func(tau: float) -> float: return forcing * (1.0 + 2.0 * WindMath.gust(globals, p, tau - dt)), dt)
		s.analytic = clampf(s.static_bend * WindMath.response(globals, p, s.omega, s.zeta), -limit, limit)


func describe_wind() -> String:
	var parts := PackedStringArray()
	for s: Sample in samples:
		parts.append("%s %.2f°/%.2f° (f %.2f Hz)" % [layers[s.layer].title, rad_to_deg(s.analytic), rad_to_deg(s.oscillator.position), s.omega / TAU])
	return "sample plants, bend shader/integrated: " + ("; ".join(parts) if not parts.is_empty() else "waiting for the plants")
