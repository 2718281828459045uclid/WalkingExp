class_name DetailNormalSwitch
extends Node
## Switches the rock detail of Lesson 20 between its sources, blends and
## debug views (keys [ ] ' \).
##
## How this file relates to the others:
##   shaders/detail/rock_detail.gdshader   declares the uniforms written here:
##                                         detail_source, detail_blend,
##                                         detail_view, detail_filter
##   data/rocks/detail_rock_material.tres  `material`: the one material the
##                                         boulders, the climbing face and
##                                         the triplanar swatch share
##   ShadingSwitch (Lesson 17)             makes a lit copy of `material` for
##                                         F5; the copy receives every write
##                                         too, so a key works in any
##                                         shading mode
##   ShadingGallery (Lesson 17)            each column draws its rock with its
##                                         own copy; those receive the writes
##   src/lessons/detail_normals.gd         calls the cycle_*() functions and
##                                         reads the names for the HUD
##
## Q: Why write to every copy instead of to the material on screen?
## A: Lesson 17's switch copies uniforms from the material shown to the
##    material shown next, but the gallery's columns hold copies made once
##    at their build (src/render/shading_gallery.gd, Column.rock_material).
##    Writing the same value to every copy keeps all of them in step
##    whatever F5 shows.

enum Source {
	NONE,        ## the Lesson 09 look: no detail
	ANALYTIC,    ## procedural, gradient by the chain rule
	FINITE,      ## procedural, gradient by central differences
	TEXTURE,     ## the baked normal map (tools/bake_normal_map.py)
}

enum View {
	LIT,        ## lighting with the detail normal
	NORMAL,     ## the detail normal as a color
	WEIGHTS,    ## the triplanar weights as a color (x red, y green, z blue)
	HEIGHT,     ## the bump height, gray
	OCTAVES,    ## octaves evaluated, gray (white = all)
	TILT,       ## angle between detail and mesh normal, gray (white = 30°)
	FD_ERROR,   ## angle between finite-difference and analytic normal
}

const SOURCE_NAMES: Array[String] = ["none (Lesson 09)", "procedural, analytic", "procedural, finite differences", "baked texture"]
const VIEW_NAMES: Array[String] = ["lit", "detail normal", "triplanar weights", "height", "octaves", "tilt", "finite-difference error"]

## The material whose shader is rock_detail.gdshader.
@export var material: ShaderMaterial
## Optional: Lesson 17's switch; its lit copy of `material` is kept in step.
@export var shading: ShadingSwitch
## Optional: Lesson 17's gallery; its rock copies are kept in step.
@export var gallery: ShadingGallery

@export var source: Source = Source.ANALYTIC
@export var blend: NormalDetail.Blend = NormalDetail.Blend.WHITEOUT
@export var view: View = View.LIT
## Octave fading (procedural) or mipmaps (texture).
@export var filter: bool = true


func _ready() -> void:
	# Q: Why wait one frame?
	# A: ShadingSwitch and ShadingGallery build their copies in their own
	#    _ready(). Nodes become ready in tree order, and this node may come
	#    first; deferring the call lets every copy exist before it is written.
	apply.call_deferred()


## Every material that draws with rock_detail.gdshader in the scene.
func materials() -> Array[ShaderMaterial]:
	var found: Array[ShaderMaterial] = []
	if material == null:
		return found
	found.append(material)
	if shading != null and shading.lit_materials.has(material):
		found.append(shading.lit_materials[material])
	if gallery != null:
		for column in gallery.columns:
			if column.rock_material != null and _has_detail(column.rock_material):
				found.append(column.rock_material)
	return found


## Writes the four settings to every material.
func apply() -> void:
	for m in materials():
		m.set_shader_parameter("detail_source", int(source))
		m.set_shader_parameter("detail_blend", int(blend))
		m.set_shader_parameter("detail_view", int(view))
		m.set_shader_parameter("detail_filter", filter)


func cycle_source() -> void:
	source = ((int(source) + 1) % Source.size()) as Source
	apply()


func cycle_blend() -> void:
	blend = ((int(blend) + 1) % NormalDetail.Blend.size()) as NormalDetail.Blend
	apply()


func cycle_view() -> void:
	view = ((int(view) + 1) % View.size()) as View
	apply()


func toggle_filter() -> void:
	filter = not filter
	apply()


func describe() -> String:
	return "detail: %s   blend: %s   view: %s   filter: %s" % [
		SOURCE_NAMES[source],
		NormalDetail.BLEND_NAMES[blend],
		VIEW_NAMES[view],
		"on" if filter else "off",
	]


static func _has_detail(m: ShaderMaterial) -> bool:
	if m.shader == null:
		return false
	for uniform in m.shader.get_shader_uniform_list():
		if uniform["name"] == "detail_source":
			return true
	return false
