class_name SdfSummary
extends RefCounted
## Lesson 31: what an SdfShape tree contains, for the Inspector.
##
## How the files relate:
##   SdfShape trees (src/sdf/, data/rocks/*.tres)   walked, never written
##   rock_handles.gd       collect() finds the leaves; this file counts them
##   addons/walkingexp_tools/resource_inspector_plugin.gd   shows text()
##   game/tests/test_31_editor_tools.gd   counts on boulder_pile.tres
##
## The summary answers the questions an author asks before dragging a
## handle: how many primitives does this rock have, and which of them are
## shared with other rocks? A Resource saved in its own .tres file is
## shared by every tree that refers to it (Lesson 00: one Resource, many
## holders). Dragging a handle of a shared leaf changes every rock that
## uses the file.


## Counts for the tree under `root`:
##   nodes          every Resource visited (a shared one once per visit)
##   primitives     leaves visited (instances drawn by the gizmo)
##   distinct       different leaf objects among them
##   shared         leaf objects visited more than once
##   by_class       {class name: visits}
##   files          external .tres files inside the tree (not the root's own)
##   depth          levels below the root
##   lipschitz      root.lipschitz_bound()
##   size           root.bounds().size
static func describe(root: SdfShape) -> Dictionary:
	var counts := {"nodes": 0, "by_class": {}, "files": PackedStringArray(), "depth": 0}
	_count(root, 0, root.resource_path if root != null else "", counts)
	var primitives := RockHandles.collect(root)
	var seen := {}
	for primitive in primitives:
		var id := primitive.shape.get_instance_id()
		seen[id] = int(seen.get(id, 0)) + 1
	var shared := 0
	for id in seen:
		if seen[id] > 1:
			shared += 1
	counts["primitives"] = primitives.size()
	counts["distinct"] = seen.size()
	counts["shared"] = shared
	counts["lipschitz"] = root.lipschitz_bound() if root != null else 0.0
	counts["size"] = root.bounds().size if root != null else Vector3.ZERO
	return counts


static func _count(shape: SdfShape, depth: int, root_path: String, counts: Dictionary) -> void:
	if shape == null:
		return
	counts["nodes"] += 1
	counts["depth"] = maxi(counts["depth"], depth)
	var name: String = shape.get_script().get_global_name()
	counts["by_class"][name] = int(counts["by_class"].get(name, 0)) + 1
	# Q: How does a Resource know whether it lives in its own file?
	# A: Its resource_path is "res://...tres" for a file of its own and
	#    "res://...tres::Resource_abc" for a sub-resource stored inside
	#    another file (Lesson 30 used the same test in path_of()).
	var path := shape.resource_path
	if path != "" and not path.contains("::") and path != root_path and not counts["files"].has(path):
		counts["files"].append(path)
	for property in ["shape", "base", "cutter"]:
		if property in shape:
			_count(shape.get(property), depth + 1, root_path, counts)
	if "shapes" in shape:
		for child in shape.get("shapes"):
			_count(child, depth + 1, root_path, counts)


## The Inspector's lines.
static func text(root: SdfShape) -> String:
	var d := describe(root)
	var classes := PackedStringArray()
	var names: Array = d["by_class"].keys()
	names.sort()
	for name in names:
		classes.append("%s %d" % [String(name).trim_prefix("Sdf"), d["by_class"][name]])
	var lines := PackedStringArray()
	lines.append("%d nodes, depth %d: %s" % [d["nodes"], d["depth"], ", ".join(classes)])
	lines.append("%d primitive instances, %d distinct leaves, %d shared by several instances" % [d["primitives"], d["distinct"], d["shared"]])
	lines.append("Lipschitz bound %.3f; bounds %.2f × %.2f × %.2f m" % [d["lipschitz"], d["size"].x, d["size"].y, d["size"].z])
	if not d["files"].is_empty():
		lines.append("uses: " + ", ".join(d["files"]))
	return "\n".join(lines)
