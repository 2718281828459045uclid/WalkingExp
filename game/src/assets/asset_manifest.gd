@tool
class_name AssetManifest
extends Resource
## Logical names for the project's assets (Lesson 30).
##
## How the files relate:
##   data/assets/asset_manifest.tres   this Resource: a table from a name
##                   (StringName) to a Resource in game/data/ or game/assets/
##   AssetRegistry (src/assets/asset_registry.gd)   resolves the names,
##                   watches the files behind them, applies overrides
##
## The table holds Resources, not path strings. Each entry is saved as an
## ext_resource, a dependency the editor knows: moving or renaming a file in
## the FileSystem dock rewrites the reference, and an exported build packs
## every listed file (decision 0030). A path string would be neither.
##
## Naming: the names of exported files follow decision 0004
## (<category>_<name>_<variant>, the file name without extension), so a file
## with the same name dropped into the override folder replaces it. Data
## resources carry a descriptive name (terrain_material, voice_line).

## Logical name -> Resource. Edit in the Inspector: add a key, drag a file
## onto its value.
@export var entries: Dictionary[StringName, Resource] = {}


func has_name(asset_name: StringName) -> bool:
	return entries.has(asset_name)


## The names in alphabetical order.
func names() -> Array[StringName]:
	var out: Array[StringName] = []
	out.assign(entries.keys())
	out.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	return out


func resource_of(asset_name: StringName) -> Resource:
	return entries.get(asset_name, null)


## The file behind a name, or "" for an unknown name, an empty entry, or a
## resource that lives inside another file (a sub-resource has no file of
## its own to watch).
func path_of(asset_name: StringName) -> String:
	var resource := resource_of(asset_name)
	if resource == null or resource.resource_path == "" or resource.resource_path.contains("::"):
		return ""
	return resource.resource_path


## Problems a person editing the table should see: names whose value is
## empty (a deleted file) or has no file of its own.
func problems() -> PackedStringArray:
	var out := PackedStringArray()
	for asset_name in names():
		if resource_of(asset_name) == null:
			out.append("%s: empty entry" % asset_name)
		elif path_of(asset_name) == "":
			out.append("%s: no file of its own (built-in resource)" % asset_name)
	return out
