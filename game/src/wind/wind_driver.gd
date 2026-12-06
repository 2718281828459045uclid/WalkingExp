class_name WindDriver
extends Node
## Lesson 27: the one wind of the scene. Owns its time, sends it to every
## shader as global shader parameters, and answers CPU questions about it.
##
## How the files control each other:
##   field (WindField, data/wind/valley_wind.tres)   settings and waves;
##                    pack() builds the values both copies read
##   surface_flow (SurfaceFlow, Lesson 24, optional)  its designed wind
##                    (FieldDesign, the scene's wind_points/wind_vectors)
##                    becomes the map M(p) once is_ready()
##   RenderingServer.global_shader_parameter_set()   every global named in
##                    WindMath.GLOBAL_NAMES, declared in project.godot
##                    [shader_globals]; any shader that includes
##                    shaders/wind/wind_field.gdshaderinc reads them
##   WindMath         sample(): the same formulas on the CPU, from `globals`
##   SwayingPlantField, FieldWindReporter, WindAudioReporter, the lesson root
##                    read sample(), globals, strength
##
## Order in a frame: this node has process_priority −1, so its _process()
## runs before the _process() of SwayingPlantField and the root, and they read the
## wind of the frame that is about to be drawn.
##
## Q: Why send phases instead of the time?
## A: The phase of wave k is θ_k − Ω_k t. Sent as t, the shader would form
##    Ω_k t in 32-bit floats: after an hour at Ω = 6 rad/s that is about
##    21 600 rad, where neighboring 32-bit floats lie 0.002 rad apart, and
##    the waves would start to jitter. The CPU advances each phase in 64 bits
##    and wraps it to [0, 2π), where neighboring 32-bit floats lie at most
##    4.8e-7 rad apart (README P10).

## Strength multipliers cycled by Delete: calm, as designed, windy, gale.
const STRENGTHS: Array[float] = [0.0, 1.0, 2.0, 3.0]
const STRENGTH_NAMES: Array[String] = ["calm", "as designed", "windy", "gale"]
const COMPUTES_AFTER_START := &"computes_after_start"

@export var field: WindField
@export var surface_flow: SurfaceFlow
## Index into STRENGTHS at the start.
@export_range(0, 3) var start_strength := 2
## Seconds over which the designed field fades in once it exists (the wind
## would otherwise turn at once, about 7 s after the start in a headless
## run, README O1).
@export var design_fade_seconds := 2.0
## Multiplies the passing of time (0 freezes the wind; tools use it).
@export var time_scale := 1.0

var strength_index := 2
## Seconds since the start, 64-bit.
var time := 0.0
## Each wave's phase, wrapped to [0, 2π), 64-bit.
var phases := PackedFloat64Array()
var omega_values := PackedFloat64Array()
## The designed field at the map's nodes, world (x, z), m/s.
var design_map := PackedVector2Array()
## (origin x, origin z, spacing, nodes per side).
var map_rect := Vector4()
var design_mean := Vector2.ZERO
var map_texture: ImageTexture
## The weight of the designed field used now (fades from 0 to field.design_weight).
var design_weight := 0.0
## The values sent to the GPU this frame; WindMath reads them.
var globals: Dictionary = {}
var update_microseconds := 0.0

var _design_age := -1.0


func _ready() -> void:
	add_to_group(COMPUTES_AFTER_START)
	process_priority = -1
	strength_index = start_strength
	if field == null:
		field = WindField.new()
	field.build_waves()
	omega_values = field.omegas(advection())
	phases = field.phases_at(0.0, omega_values)
	# An empty 1 × 1 map until the design exists, so that the sampler is
	# never unset.
	var blank := Image.create(1, 1, false, Image.FORMAT_RGF)
	map_texture = ImageTexture.create_from_image(blank)
	RenderingServer.global_shader_parameter_set(&"wind_map", map_texture)
	_pack()


## True once the designed field is in use (or when there is none to wait for).
func is_ready() -> bool:
	return surface_flow == null or _design_age >= 0.0


func strength() -> float:
	return STRENGTHS[strength_index]


func cycle_strength() -> void:
	strength_index = (strength_index + 1) % STRENGTHS.size()


## The velocity that carries the gusts now.
func advection() -> Vector2:
	return field.advection_velocity(strength(), design_weight, design_mean)


func _process(delta: float) -> void:
	advance(delta)


## Advances the wind by delta seconds and sends it.
func advance(delta: float) -> void:
	var started := Time.get_ticks_usec()
	if _design_age < 0.0 and surface_flow != null and surface_flow.is_ready() and surface_flow.design != null:
		build_design_map()
	if _design_age >= 0.0:
		_design_age += delta
		var fade := clampf(_design_age / design_fade_seconds, 0.0, 1.0) if design_fade_seconds > 0.0 else 1.0
		design_weight = field.design_weight * fade
	var dt := delta * time_scale
	time += dt
	omega_values = field.omegas(advection())
	# Q: Why step the phases instead of computing θ_k − Ω_k t?
	# A: Ω_k changes when the strength changes (Delete). θ_k − Ω_k t with
	#    the new Ω would jump to a different place in the pattern; adding
	#    −Ω_k dt each frame only changes how fast the pattern moves from
	#    where it is.
	for k in WindMath.WAVES:
		phases[k] = fposmod(phases[k] - omega_values[k] * dt, TAU)
	_pack()
	update_microseconds = Time.get_ticks_usec() - started


func _pack() -> void:
	globals = field.pack(strength(), design_weight, map_rect, phases, omega_values, time)
	for key in globals:
		RenderingServer.global_shader_parameter_set(key, globals[key])


## Samples Lesson 24's designed field at the nodes of its own grid and
## makes the map (CPU array and GPU texture).
##
## Q: Why put the map's nodes on the design mesh's vertices?
## A: FieldDesign stores one vector per vertex of a 33 × 33 grid, 4 m apart.
##    With the texels on the vertices (origin −64 m, spacing 4 m), bilinear
##    interpolation between texels uses the solver's own values and adds no
##    second resampling. The design's vectors are tangent to the terrain;
##    their (x, z) parts are the horizontal wind.
func build_design_map() -> void:
	var mesh := surface_flow.design_mesh
	var vectors := surface_flow.design.field.vectors
	var n := mesh.vertices_per_side
	var spacing := mesh.spacing
	var to_world := surface_flow.terrain.global_transform if surface_flow.terrain != null else Transform3D.IDENTITY
	var origin := to_world * mesh.halfedges.positions[0]
	map_rect = Vector4(origin.x, origin.z, spacing, n)
	design_map.resize(n * n)
	var image := Image.create(n, n, false, Image.FORMAT_RGF)
	var sum := Vector2.ZERO
	for j in n:
		for i in n:
			var v := to_world.basis * vectors[i + j * n]
			var w := Vector2(v.x, v.z)
			design_map[i + j * n] = w
			image.set_pixel(i, j, Color(w.x, w.y, 0.0))
			sum += w
	design_mean = sum / float(n * n)
	map_texture = ImageTexture.create_from_image(image)
	RenderingServer.global_shader_parameter_set(&"wind_map", map_texture)
	_design_age = 0.0


## The wind at a world point now.
class Sample:
	## w = U (1 + g), m/s, world (x, z).
	var velocity := Vector2.ZERO
	## U, the local mean wind.
	var mean := Vector2.ZERO
	## g, the gust factor.
	var gust := 0.0

	func speed() -> float:
		return velocity.length()


func sample(world_point: Vector3) -> Sample:
	var s := Sample.new()
	var p := Vector2(world_point.x, world_point.z)
	s.mean = WindMath.mean_velocity(globals, design_map, p)
	s.gust = WindMath.gust(globals, p)
	s.velocity = s.mean * (1.0 + s.gust)
	return s


func describe() -> String:
	var design := "Lesson 24 design %.2f" % design_weight if _design_age >= 0.0 else "uniform until Lesson 24's design"
	return "x%.0f (%s), gusts carried at %.2f m/s, %s" % [strength(), STRENGTH_NAMES[strength_index], advection().length(), design]
