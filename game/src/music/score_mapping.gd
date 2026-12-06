class_name ScoreMapping
extends Resource
## The numbers of Lesson 28's mapping layer: how traversal state becomes
## musical controls. ScoreMapper (src/music/score_mapper.gd) reads them every
## physics tick, so edits in the Inspector take effect while the game runs.
## data/music/score_mapping.tres holds the scene's values; README section 3.3
## derives them.

@export_group("Intensity")
## Speed (m/s) that alone gives intensity 1.
@export var speed_full: float = 3.0
## Added effort per traversal, in the order of ScoreMapper.Traversal:
## walk, crouch, crawl, scramble, climb, air.
@export var effort := PackedFloat32Array([0.0, 0.05, 0.25, 0.45, 0.5, 0.3])
## Time constants (s) while intensity rises and while it falls.
@export var intensity_rise: float = 1.0
@export var intensity_fall: float = 4.0

@export_group("Density")
## Density with no wind and no water near.
@export var density_base: float = 0.3
## Wind speed |w| (m/s) that adds the full wind weight.
@export var wind_full: float = 8.0
@export var wind_weight: float = 0.4
## Water adds water_weight · exp(−d / water_distance), d in meters.
@export var water_distance: float = 6.0
@export var water_weight: float = 0.3
@export var density_time: float = 2.0

@export_group("Tension")
## Balance margin (m, Lesson 13) at and above which tension is 0 ...
@export var safe_margin: float = 0.03
## ... and at and below which it is 1.
@export var edge_margin: float = -0.02
## Sideways weight shift (m, Lesson 14) at and above which the margin
## counts in full; without a shift it counts for nothing.
@export var lean_full: float = 0.05
## Speed (m/s) at and above which the margin counts for nothing: a walking
## gait leaves the static support polygon in 93 % of the ticks (Lesson 13
## P8).
@export var still_speed: float = 0.6
@export var tension_rise: float = 0.3
@export var tension_fall: float = 2.5

@export_group("Register")
## Time constant (s) of the altitude filter before the levels.
@export var altitude_time: float = 3.0
## Altitudes (m, the player's feet) between low, mid and high.
@export var register_thresholds := PackedFloat64Array([2.0, 7.0])
@export var register_band: float = 0.75
@export var register_dwell: float = 4.0

@export_group("Mode")
## Sun elevations (degrees) between aeolian, dorian and ionian.
@export var mode_thresholds := PackedFloat64Array([-4.0, 8.0])
@export var mode_band: float = 1.5
@export var mode_dwell: float = 4.0

@export_group("Traversal")
## A new traversal state must last this long (s) before it counts.
@export var traversal_hold: float = 0.3
