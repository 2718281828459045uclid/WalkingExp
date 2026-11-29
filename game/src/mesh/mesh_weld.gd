class_name MeshWeld
extends RefCounted
## Merges vertices that sit at the same point (Lesson 21).
##
## How the files relate:
##   IndexedTriangles   input and output
##   HalfedgeMesh       expects one vertex index per point of the surface;
##                      HalfedgeMesh.from_mesh() calls weld() first
##
## Q: Why would a mesh store one point twice?
## A: A vertex carries more than a position: a normal, texture
##    coordinates, a color. Where these jump, at a cube's edge (three
##    normals) or a sphere's texture seam (u = 0 and u = 1), the mesh
##    needs several vertices at one point. The renderer is content; the
##    connectivity is not: two triangles that meet at a seam share no
##    vertex index, so the seam looks like a cut.
##
## The meshes of Lessons 01, 08 and 09 already share vertices (one vertex
## per grid point or per surface-nets cell); Godot's BoxMesh and SphereMesh
## do not.

## The result of weld().
class Result:
	extends RefCounted
	## The welded mesh. Its triangles keep their order; a triangle whose
	## corners merged is kept (HalfedgeMesh drops and reports it).
	var triangles := IndexedTriangles.new()
	## remap[i] is the welded index of input vertex i.
	var remap := PackedInt32Array()
	## Number of input vertices that merged into an earlier one.
	var merged := 0


## Merges vertices whose positions round to the same point of a grid of
## spacing `tolerance` (meters). The first vertex of each group keeps its
## position.
##
## Q: Why round to a grid instead of comparing every pair?
## A: Comparing every pair costs n² / 2 distance tests: 1.4e8 for the
##    16 641 vertices of the terrain. Rounding gives each point a key,
##    and a Dictionary finds equal keys in about constant time, so the
##    whole weld is linear in n.
##
## Q: Can two points closer than `tolerance` fail to merge?
## A: Yes. Two points 0.1 * tolerance apart, on either side of a rounding
##    boundary, get different keys. Exact duplicates, the case of seams,
##    always merge. Exercise E2 closes the gap.
static func weld(input: IndexedTriangles, tolerance: float = 1e-5) -> Result:
	var result := Result.new()
	var first_at := {}
	var positions := PackedVector3Array()
	result.remap.resize(input.positions.size())
	for i in input.positions.size():
		var p := input.positions[i]
		var key := Vector3i(roundi(p.x / tolerance), roundi(p.y / tolerance), roundi(p.z / tolerance))
		var found: int = first_at.get(key, -1)
		if found < 0:
			found = positions.size()
			first_at[key] = found
			positions.append(p)
		else:
			result.merged += 1
		result.remap[i] = found
	var indices := PackedInt32Array()
	indices.resize(input.indices.size())
	for k in input.indices.size():
		indices[k] = result.remap[input.indices[k]]
	result.triangles = IndexedTriangles.new(positions, indices)
	return result
