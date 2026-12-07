# 0021. Halfedge mesh in parallel integer arrays, non-manifold input cut and split

Status: accepted, 2026-11-28 (Lesson 21).

## Context

Lessons 21–24 ("DDG on meshes") compute on the triangle meshes the game already builds: the surface-nets meshes of `SdfMesher`, `CurvatureMesher` and `ClimbableRock` (Lessons 08, 09, 15) and the height-field grid of `Terrain` (Lesson 01). Lesson 22 needs per-vertex one-rings (angle defect, cotangent weights), Lesson 23 edge and face incidence (the cotan Laplacian as a sparse matrix), Lesson 24 faces, edges and boundary (vector fields, Hodge decomposition). Constraints and measured facts:

- GDScript objects are slow to create and to reach through; packed arrays of integers are stored in one block and indexed by the engine.
- The meshes share vertices (one per surface-nets cell or grid point), so no weld is needed for them; Godot's `BoxMesh` and `SphereMesh` duplicate vertices at seams (24 and 2210 vertices where 8 and 2050 are distinct).
- The boulder pile is not a manifold surface: 8 edges in four triangles each and 33 vertices whose triangles form more than one fan (measured; Lesson 08 P5 reports the 8 edges and χ = −17; all lie inside the split boulder's cleft, where the grid bridges the 0.20 m gap between its halves). The climbing face is a closed manifold sphere (χ 2); the terrain a disk with one boundary loop of 512 edges.
- Measured build times on an Apple M1 Pro (headless, Godot 4.6.2): 28 ms for the pile (8500 triangles), 56 ms for the climbing face (16 980), 108 ms for the terrain (32 768); about 3.3 µs per triangle. Memory 0.77, 1.53 and 2.97 MB.

## Decision

1. **Structure of arrays.** `HalfedgeMesh` (RefCounted, `src/mesh/halfedge_mesh.gd`) stores `twin`, `next`, `origin`, `edge`, `face` per halfedge, `vertex_halfedge`, `face_halfedge`, `edge_halfedge` per element, as `PackedInt32Array`, plus `positions` (`PackedVector3Array`). No object per element.
2. **Triangles only; halfedge 3f + c leaves corner c of face f.** `next` stays inside a block of three; `face_halfedge[f] = 3f`. Halfedges from 3F on are boundary halfedges (face −1), one cycle per hole (DDG §2.5, p. 21). Every halfedge has a twin.
3. **Twins by sorting.** Each face halfedge gets the key (lo · V + hi) · H + h; one `PackedInt64Array.sort()` brings the halfedges of each undirected edge together. A run of 1 is a boundary edge, 2 of opposite direction an interior edge, 2 of the same direction an inconsistent orientation, 3 or more a non-manifold edge.
4. **Non-manifold input is cut and split, and reported.** Halfedges of inconsistent and non-manifold edges are left without a face twin (each side becomes boundary); a vertex whose triangles form k fans becomes k vertices (copies appended after the input vertices, `input_vertex` maps back). The lists `non_manifold_edges`, `inconsistent_edges`, `non_manifold_vertices`, `degenerate_faces`, `isolated_vertices` and `input_euler_characteristic` describe the input. The result always satisfies `validate()`.
5. **Vertex indices are kept.** Vertex v of the halfedge mesh is input vertex v for every v below the input's vertex count, so per-vertex results of Lessons 22–24 can be written back to the `ArrayMesh` (and its `CUSTOM0`) without a remap, as long as the input was not welded. Face f maps to input triangle `input_face[f]`.
6. **Built on demand and cached per mesh.** `HalfedgeInspector` builds a target's halfedge mesh at the first pick and keeps it until the target shows a different `Mesh` object (a rebuild of `SdfMesher` or `Terrain` makes a new `ArrayMesh`). The meshers themselves are not changed.
7. **The public names are an interface.** Lessons 22–24 extend by new classes that read a `HalfedgeMesh` (geometry, operators, fields), not by editing it; `docs/architecture.md` lists the names.

## Consequences

- No Lesson 00–20 script, shader or scene changes. `test_20_detail_scene.gd` hands its `run/main_scene` check to `test_21_halfedge_scene.gd`.
- The structure represents oriented surfaces with boundary only. A Möbius band is cut into a disk; edges in three or more triangles become boundary. A cut surface can have two edges between the same two vertices (boundary loops of length 2 on the pile): the halfedge mesh describes more than a simplicial complex (DDG p. 19–20).
- Per-component χ and genus describe the cut surface, not the input complex. For the pile: input χ −17 with 2 components; after the cut 3 components of χ 2, −5, −5, each of genus 0: the tor boulder with the perched stone (closed), and the two halves of the split boulder (7 holes each).
- Polygon faces (quads) are not supported; surface nets quads arrive already split.
- Geometry (lengths, angles, areas, normals) is not part of the class. Lesson 22 adds it in its own files.
- A first pick of the terrain costs about 0.14 s (one hitch); later picks cost about 0.05 ms.
- Adjacency matrices (DDG §2.4) are not built here; Lesson 21 exercise E3 builds them, and Lesson 23 builds its own sparse matrices without depending on that exercise.
