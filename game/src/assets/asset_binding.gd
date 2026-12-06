class_name AssetBinding
extends Resource
## One holder of an asset that the registry updates when the object behind
## a name changes (Lesson 30).
##
## `target` is a NodePath relative to the AssetRegistry node, with property
## names after colons, the same notation as an AnimationPlayer track:
##   ../Terrain:material
##   ../Voice:sample:stream
##   ../Stream:water_material:shader_parameter/ripple_normal
## The part before the first colon names a node; the rest is passed to
## Object.set_indexed(), which walks into sub-resources.
##
## Q: When does a holder need a binding?
## A: Only when the object changes. A reload with CACHE_MODE_REPLACE keeps
##    the object and refreshes its contents, so every holder sees the new
##    data without being told (README section 3.4). An override from
##    user:// is a new object (an ImageTexture is not the CompressedTexture2D
##    the scene assigned), and each holder must receive it.

## Logical name in the manifest.
@export var asset: StringName
## Node and property path, relative to the registry.
@export var target: NodePath


func _init(new_asset: StringName = &"", new_target: NodePath = NodePath()) -> void:
	asset = new_asset
	target = new_target


## The node part of the target, resolved from `from`, or null.
func node_from(from: Node) -> Node:
	if target.is_empty():
		return null
	return from.get_node_or_null(NodePath(target.get_concatenated_names()))


## The property part, for Object.set_indexed() and get_indexed(), as a
## path of subnames only (":sample:stream").
##
## Q: Why the leading colon?
## A: Without it, NodePath("sample:stream") reads "sample" as a node name.
##    set_indexed() and get_indexed() turn such names into the first
##    property names (NodePath.get_as_property_path()), so both forms reach
##    the same property (measured, README P10). The colon writes the path
##    in the form those methods use, and apply() builds its steps from the
##    subnames alone.
func property_path() -> NodePath:
	if target.get_subname_count() == 0:
		return NodePath()
	return NodePath(":" + target.get_concatenated_subnames())


## Writes `value` into the target. Returns false when the node or a step of
## the property path does not exist.
func apply(from: Node, value: Resource) -> bool:
	var node := node_from(from)
	var property := property_path()
	if node == null or property.is_empty():
		return false
	# Q: Why check every step before setting?
	# A: set_indexed() on a path through a null sub-resource does nothing
	#    and reports nothing. Checking the steps lets the registry report
	#    the binding as unresolved instead.
	for i in property.get_subname_count() - 1:
		var step := NodePath(":" + ":".join(_subnames(property, i + 1)))
		if node.get_indexed(step) == null:
			return false
	node.set_indexed(property, value)
	return node.get_indexed(property) == value


## The value the target holds now, or null.
func current(from: Node) -> Variant:
	var node := node_from(from)
	if node == null or property_path().is_empty():
		return null
	return node.get_indexed(property_path())


func _subnames(path: NodePath, count: int) -> PackedStringArray:
	var out := PackedStringArray()
	for i in count:
		out.append(path.get_subname(i))
	return out
