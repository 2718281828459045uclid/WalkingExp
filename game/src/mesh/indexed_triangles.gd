class_name IndexedTriangles
extends RefCounted
## A triangle mesh in its plainest form: a list of points and a list of
## corners (Lesson 21).
##
## How the files relate:
##   this file         the input and output format of the mesh classes;
##                     reads an ArrayMesh surface or the arrays of
##                     ArrayMesh.add_surface_from_arrays()
##   MeshWeld          merges points that coincide (seams of primitive
##                     meshes) and returns a new IndexedTriangles
##   MeshPrimitives    builds test shapes as IndexedTriangles
##   HalfedgeMesh      reads positions and indices, adds connectivity
##
## Triangle t has the corners indices[3t], indices[3t + 1], indices[3t + 2].
## Each corner is an index into positions. As everywhere in Godot, a
## triangle whose corners run clockwise, seen by the camera, shows its
## front.

var positions := PackedVector3Array()
var indices := PackedInt32Array()


func _init(p_positions := PackedVector3Array(), p_indices := PackedInt32Array()) -> void:
	positions = p_positions
	indices = p_indices


## From the arrays of one surface (Mesh.ARRAY_VERTEX, Mesh.ARRAY_INDEX).
##
## Q: What if the surface has no index array?
## A: Then every three consecutive vertices form a triangle, and no two
##    triangles share a vertex index even where they share a point. The
##    indices 0, 1, 2, ... say that. MeshWeld joins them again.
static func from_arrays(arrays: Array) -> IndexedTriangles:
	var result := IndexedTriangles.new()
	if arrays.size() <= Mesh.ARRAY_INDEX:
		return result
	result.positions = arrays[Mesh.ARRAY_VERTEX]
	var index_array: Variant = arrays[Mesh.ARRAY_INDEX]
	if index_array == null or (index_array as PackedInt32Array).is_empty():
		result.indices.resize(result.positions.size())
		for i in result.positions.size():
			result.indices[i] = i
	else:
		result.indices = index_array
	return result


## From surface `surface` of any Mesh (ArrayMesh or PrimitiveMesh).
static func from_mesh(mesh: Mesh, surface: int = 0) -> IndexedTriangles:
	if mesh == null or surface >= mesh.get_surface_count():
		return IndexedTriangles.new()
	return from_arrays(mesh.surface_get_arrays(surface))


func triangle_count() -> int:
	return indices.size() / 3


## Arrays for ArrayMesh.add_surface_from_arrays().
func to_arrays() -> Array:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = positions
	arrays[Mesh.ARRAY_INDEX] = indices
	return arrays
