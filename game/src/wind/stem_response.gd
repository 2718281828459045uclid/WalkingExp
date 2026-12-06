class_name StemResponse
extends Resource
## Lesson 27: how one layer of plants answers the wind. SwayingPlantField
## gives the values to the plant shader as instance uniforms of every
## MultiMeshInstance3D of the layer.
##
## How the files relate:
##   data/wind/grass_sway.tres, scrub_sway.tres, tree_sway.tres   values
##   SwayingPlantField (swaying_plant_field.gd)   responses[k] belongs to
##                               PlantField.layers[k]
##   shaders/plants/plant_wind.gdshader   instance uniforms wind_plant and
##                               wind_branch (instance_parameters())
##
## Two oscillators per vertex (README section 3.5): the whole plant bends
## about its root, and each branch, leaf or blade bends about its own base
## on top of that. A third motion, flutter, shakes leaves and blades at a
## few hertz without an oscillator (P9).

## Natural frequency of the whole plant at scale 1, Hz. A plant scaled by s
## has f / s (P6).
@export_range(0.05, 10.0) var natural_frequency_hz := 1.0
## Damping ratio ζ of the whole plant.
@export_range(0.01, 1.0) var damping_ratio := 0.15
## Static bend of the whole plant about its root in a steady wind of the
## shader's reference speed (wind_reference_speed, 8 m/s), degrees.
@export_range(0.0, 60.0) var bend_degrees := 10.0
## Plants of a layer differ by ± this fraction in natural frequency.
@export_range(0.0, 0.5) var frequency_jitter := 0.15
@export_group("Branches")
## A branch of order n has the frequency f · branch_frequency_ratio · (1 + n).
@export_range(0.5, 10.0) var branch_frequency_ratio := 2.0
@export_range(0.01, 1.0) var branch_damping_ratio := 0.15
## Static bend of a branch about its base at the reference speed, degrees.
@export_range(0.0, 60.0) var branch_bend_degrees := 5.0
## Flutter of leaves and blades (cards) at the reference speed, degrees.
@export_range(0.0, 45.0) var flutter_degrees := 4.0


## The two instance uniforms of the plant shader:
##   wind_plant  = (ω rad/s, ζ, bend rad, jitter)
##   wind_branch = (frequency ratio, branch ζ, branch bend rad, flutter rad)
func instance_parameters() -> Dictionary:
	return {
		&"wind_plant": Vector4(TAU * natural_frequency_hz, damping_ratio, deg_to_rad(bend_degrees), frequency_jitter),
		&"wind_branch": Vector4(branch_frequency_ratio, branch_damping_ratio, deg_to_rad(branch_bend_degrees), deg_to_rad(flutter_degrees)),
	}
