# Lesson 21. Halfedge mesh

Lesson scene: `game/scenes/lessons/21_halfedge_mesh.tscn`. Open it and press **Cmd+R** (Run Current Scene; F6 on Windows and Linux). **Cmd+B** (Run Project; F5 on Windows and Linux) runs the newest lesson's scene instead (`run/main_scene`). The scenes of Lessons 00–20 are unchanged.

## 1. Orientation

Lessons 01, 08 and 15 built triangle meshes and asked each vertex for a position and a normal. Lessons 22–24 ask other questions of the same meshes: which vertices surround this one, and in which order; which two faces share this edge; where the surface ends; how many handles it has. A list of triangles answers these questions by search alone. This lesson builds the connectivity once and answers each question by following a few integers. It treats five questions:

1. What is a surface once its positions are forgotten? (An abstract simplicial complex, DDG §2.1.)
2. How is the neighborhood of a vertex named? (Star, closure and link, DDG §2.2.)
3. When is a complex a surface? (Every vertex link a single loop, or a single path on the boundary; a consistent orientation. DDG §2.2.1, §2.3.)
4. How is connectivity stored so that a neighbor costs a fixed number of steps? (Adjacency matrices, DDG §2.4; the halfedge mesh, DDG §2.5.)
5. Which number survives any remeshing, and what does it say about the shape? (The Euler characteristic χ = V − E + F, and χ = 2 − 2g − b for each connected component.)

The method: a class `HalfedgeMesh` stores the connectivity of a triangle mesh in parallel integer arrays and builds it from the index list of an `ArrayMesh` surface in eight steps, linear apart from one sort. Input that is not a manifold surface, such as the boulder pile of Lesson 08 inside the split boulder's cleft, is cut along its non-manifold edges and split at its non-manifold vertices, and the build lists what it changed. A debug view in the Lesson 21 scene (the Lesson 20 scene plus three nodes) picks the vertex nearest a crosshair on the climbing face, the boulders or the terrain, draws its star, closure and link on the rock, and lists V, E, F, χ, genus and boundary loops of every component of the picked mesh. The class is the base of Lessons 22–24; section 3.8 lists the names they rely on.

Goal served (`plan.md`): "as much as possible I want to use (differential) geometry (see the DiscreteDifferentialGeometry pdf) to create surfaces and effects", and "walkthroughs of the technical (coding) that this project requires".

Files:

| File | Role |
|---|---|
| `game/src/mesh/indexed_triangles.gd` | `IndexedTriangles`: positions and three corner indices per triangle; read from an `ArrayMesh` surface or its arrays. The input and output format of the classes below. |
| `game/src/mesh/mesh_weld.gd` | `MeshWeld` (static): merges vertices that sit at one point (seams of Godot's primitive meshes). |
| `game/src/mesh/halfedge_mesh.gd` | `HalfedgeMesh`: the arrays `twin`, `next`, `origin`, `edge`, `face`, `vertex_halfedge`, `face_halfedge`, `edge_halfedge`, `positions`; `build()`; traversal queries; star, link, closed star; components, boundary loops, χ and genus; the report of non-manifold input; `validate()`. |
| `game/src/mesh/mesh_primitives.gd` | `MeshPrimitives` (static): tetrahedron, cube, torus, grid with shared vertices and outward faces; the shapes of the tests. |
| `game/src/mesh/halfedge_inspector.gd` | `HalfedgeInspector` (Node3D): the pick ray, the cache of halfedge meshes, the drawing, the HUD text. |
| `game/src/mesh/crosshair_mark.gd` | `CrosshairMark` (Control): four ticks around an open center. |
| `game/src/lessons/halfedge_mesh.gd` | Scene root. Extends `detail_normals.gd` (Lesson 20); keys **-** and **=**; `HUD/MeshLabel`; places the crosshair. |
| `game/scenes/lessons/21_halfedge_mesh.tscn` | The Lesson 20 scene plus `Halfedges`, `HUD/MeshLabel`, `HUD/Crosshair`; the camera starts pitched 8° up (Lesson 20: 5° down). |
| `game/project.godot` | Input actions `cycle_halfedge_view`, `toggle_halfedge_pin`; `run/main_scene`. |
| `game/tests/test_21_halfedge_mesh.gd`, `test_21_halfedge_scene.gd` | Tests (section 3.9). |
| `docs/decisions/0021-halfedge-mesh.md` | Why parallel arrays, triangles only, twins by sorting, cutting and splitting instead of refusing, vertex indices kept, a cache. |

Controls, in the running game: **-** steps the halfedge view: off, star / closure / link (the start value), the same plus every boundary loop and cut edge of the picked mesh, drawn through the rock. **=** pins the selection, so that the drawing stays while the player walks around it; **=** again releases it. The crosshair, four ticks above the screen center, marks where the pick ray passes. Every key of the Lesson 20 scene still works. No standard gamepad button is free; the two keys have none.

The HUD label `MeshLabel` (top right) is shown while the view is on and Lesson 17's label is shown (F7 swaps both out for the labels of Lessons 01–16). Its lines: the view and the pin; the picked mesh with V, E, F, χ, the number of components, the build time and the memory; one line per component (at most three) with V, E, F, boundary loops b, χ and genus, the picked vertex's component marked "<"; the input's χ and what the build cut, split and dropped; the picked vertex with its valence, interior or boundary, and the shape and length of its link; the sizes of St, Lk and Cl(St).

Reading:

- Keenan Crane, *Discrete Differential Geometry* (`discreteDifferentialGeometry.pdf`), chapter 2. §2.1, pp. 8–10: an abstract k-simplex is a set of k + 1 distinct vertices; a simplicial complex contains every face of each of its simplices; pure complexes. §2.2, pp. 10–12: star, closure, link, Lk(S) = Cl(St(S)) \ St(Cl(S)); boundary and interior (p. 12). §2.2.1, pp. 12–14: oriented simplices and relative orientation. §2.3, pp. 14–16: simplicial surfaces (the link of every vertex a single loop), the non-manifold configurations (p. 15), boundary vertices whose link is a path (p. 15), the Möbius band (pp. 15–16). §2.4, pp. 16–17: adjacency matrices A0 and A1, signed adjacency matrices. §2.5, pp. 18–21: halfedges, the maps twin η and next ρ; faces, edges and vertices as orbits of ρ, η and ρ ∘ η (p. 19); every permutation of an even number of halfedges describes a surface (p. 19); the cone and the one-vertex torus that no simplicial complex describes (p. 20); boundary loops treated as polygons (p. 21). §2.6: Exercise 2.1 and the Euler–L'Huilier formula V − E + F = 2 − 2g (p. 22), valence and regular vertices (p. 23), Exercises 2.4–2.5 (p. 24), 2.8–2.15 (pp. 25–27). §2.7, Coding 1–9 (pp. 27–28): the source of exercises E3–E5.
- Allen Hatcher, *Algebraic Topology*, Cambridge University Press, 2002: chapter 0 (CW complexes, the cell structure a halfedge mesh encodes, cited by DDG p. 18) and chapter 2 (the Euler characteristic).
- Mario Botsch, Leif Kobbelt, Mark Pauly, Pierre Alliez, Bruno Lévy, *Polygon Mesh Processing*, A K Peters, 2010, chapter 2 "Data Structures": face-based, edge-based and halfedge structures, their memory and their traversal.
- Lutz Kettner, "Using generic programming for designing a data structure for polyhedral surfaces", *Computational Geometry* 13(1), 1999: the halfedge data structure of CGAL.
- Bruce G. Baumgart, "A polyhedron representation for computer vision", AFIPS National Computer Conference, 1975: the winged-edge structure, the ancestor of the halfedge.
- Nicholas Sharp, Keenan Crane, "A Laplacian for Nonmanifold Triangle Meshes", *Computer Graphics Forum* 39(5), 2020 (SGP): how a Laplacian can be built on meshes like the boulder pile without cutting them (Reflect R2).

Full entries: `docs/references.md`.

No earlier exercise is solved here. Lesson 01 E5 (own vertex normals) and E7 (curvature of the height field), Lesson 08 E6 (one mesh per stone) and Lesson 09 E6 (curvature at the crease) stay open: this lesson computes connectivity and no geometry. No Lesson 00–20 script, shader or scene changes; `test_20_detail_scene.gd` hands its `run/main_scene` check to `test_21_halfedge_scene.gd`, and the Lesson 20 README says so.

Earlier questions that point here: Lesson 08 R4 (which repair for the non-manifold pile), Lesson 08 P5 (χ = −17 of the pile) and Lesson 20 R1 (curvature on the mesh, which Lesson 22 computes on this lesson's halfedge mesh). The answer to Lesson 08 P5 now names the place of the pile's non-manifold edges, measured in this lesson (O4). Reread them before section 4.

## 2. Predict

Notation: V, E, F the numbers of vertices, edges and triangles; H the number of halfedges; b the number of boundary loops; g the genus. "Valence" is the number of edges at a vertex (DDG p. 23). Godot's front faces run clockwise as seen by the camera.

- **P1. Complexes.** DDG Figure 1 (p. 9) shows a complex of 6 vertices, 10 edges, 5 triangles and 1 tetrahedron. (a) The five triangles alone, without their edges and vertices: is that a simplicial complex? (b) The surface of a tetrahedron, as a 2-complex: list its simplices of each degree. What is V − E + F? (c) For Figure 1's complex, compute the alternating sum V − E + F − T (T the number of tetrahedra).
- **P2. Star, closure, link by counting.** On a triangle mesh, an interior vertex v of valence k. (a) How many vertices, edges and faces are in St(v), in Lk(v) and in Cl(St(v))? (b) The same for a boundary vertex with k edges. How many faces does it have? (c) Which of the three sets is a simplicial complex, and which is not?
- **P3. When is it a surface?** (a) The link of an edge {i, j} in a pure 2-complex is the set of vertices k with {i, j, k} a triangle. How many points may it have in a surface, in the interior and on the boundary? (b) Describe the link of the offending vertex in three configurations: three triangles sharing one edge (a "book"); two triangles sharing one vertex and nothing else (a "bowtie"); two tetrahedra glued at one corner. (c) In DDG's Möbius band (pp. 15–16), is every vertex link a loop or a path? What fails instead?
- **P4. Halfedge counts.** (a) A closed triangle mesh has F faces. Express H, E and χ in terms of V and F. Why must F be even? (b) With boundary, every edge still has two halfedges, but 3F of them belong to faces. How many boundary edges are there? Compute it for a grid of m × n squares, each split into two triangles (V = (m + 1)(n + 1), E = 3mn + m + n). (c) The torus `MeshPrimitives.torus(24, 12)` has 576 triangles and no boundary. Find E and, with χ = 0, V.
- **P5. Which way does the rotation turn?** Around a vertex v, `outgoing_halfedges()` steps from a halfedge h leaving v to next(twin(h)). Draw two triangles that share the edge from v to a, with the front facing you (corners clockwise). Seen from the front, does the rotation turn clockwise or counterclockwise? Which way would twin(prev(h)) turn?
- **P6. Euler characteristic.** (a) Compute χ for the tetrahedron, the cube with each square split into two triangles (8 vertices), the m × n torus grid with wrap-around (V = mn, E = 3mn, F = 2mn), the m × n grid of P4, and a 3 × 3 grid whose middle square is removed. (b) Gluing one polygon into a hole adds one face and no vertex or edge. Use this and the Euler–L'Huilier formula (DDG p. 22) to derive χ = 2 − 2g − b for a connected oriented surface with b boundary loops. (c) Two disjoint tetrahedra in one mesh: what is χ? What do χ and the formula of (b) say if each component is not counted on its own?
- **P7. Mean valence.** (a) For a closed triangle mesh, show that the mean valence 2E/V equals 6 − 6χ/V. (b) The climbing face mesh has V = 8492 and is a closed sphere. Predict its mean valence to five digits. (c) The terrain is a 129 × 129 grid of vertices with 128 × 128 squares, each split in two. Compute E and the mean valence. Why is it lower than 6?
- **P8. Adjacency matrices.** (a) For the tetrahedron, give the sizes of A0 (edges × vertices) and A1 (faces × edges) of DDG §2.4, the number of 1s in each row, and the sums of their columns. (b) For the climbing face (V = 8492, E = 25 470, F = 16 980), how many entries does A0 have, and how many are nonzero? Stored dense as 8-byte floats, how large is it? (c) With the signed matrices of DDG p. 17, what is the product A1 A0, and why? (d) What does the halfedge mesh know about a vertex's neighbors that the matrices do not record?
- **P9. Sorting keys.** `_pair_twins()` gives each halfedge from vertex a to vertex b the key lo · V + hi (lo = min(a, b), hi = max(a, b)) and sorts the numbers key · H + h, with H here the number of face halfedges 3F. (a) Why does lo · V + hi give different keys to different unordered pairs? (b) What is the largest possible value of key · H + h for the terrain (V = 16 641, F = 32 768)? (c) A closed mesh has 3F ≈ 6V. Up to which V do the numbers fit in a signed 64-bit integer?
- **P10. Cutting and splitting.** (a) An edge shared by four triangles is cut: each of its four face halfedges keeps its own edge. By how much do E and χ change? (b) A vertex whose triangles form k separate fans becomes k vertices. By how much do V and χ change? (c) Lesson 08 P5 measured the pile: χ = −17, with 8 edges in four triangles each. The build splits 33 vertices into two fans each. Predict χ after the repair. (d) The 8 cut edges have 16 endpoints. Where can the other split vertices come from?

## 3. Read

### 3.1 The input: `indexed_triangles.gd`, `mesh_weld.gd`

`IndexedTriangles` is the form every mesh of the project reaches through `Mesh.surface_get_arrays()`: `positions` and `indices`, three per triangle. Read `from_arrays()`: its Q/A explains what a surface without an index array means.

`MeshWeld.weld()` merges vertices whose positions round to the same point of a grid of spacing `tolerance`. Read the header's Q/A on why a mesh stores one point twice (normals and texture coordinates that jump at a seam) and the two Q/A comments of `weld()`: why rounding replaces the comparison of every pair, and the case in which two close points fail to merge (exercise E2). The meshes of Lessons 01, 08, 09 and 15 share their vertices already; Godot's `BoxMesh` and `SphereMesh` do not (`test_21_halfedge_mesh.gd`, section 3.9).

### 3.2 Storage: the header of `halfedge_mesh.gd`

Read the header's table first. Every element is an integer and every map between elements is a `PackedInt32Array`. A halfedge h has five numbers: `twin[h]` (DDG's η), `next[h]` (DDG's ρ), `origin[h]`, `edge[h]`, `face[h]`. A vertex has one outgoing halfedge, a face its first halfedge, an edge one of its halfedges.

Two conventions shorten the code:

- Halfedges 0 to 3F − 1 belong to triangles, and halfedge 3f + c leaves corner c of face f. So `next[h]` stays inside a block of three, and `face_halfedge[f]` is 3f.
- Halfedges from 3F on circle the holes. DDG p. 21 treats each boundary loop "as a single polygon with many sides"; here such a polygon has no face number, and `face[h]` is −1. Every halfedge has a twin, so traversal code never meets a missing neighbor.

The inner classes `SimplexSet` (vertices, edges, faces by index) and `Component` (V, E, F, b, χ, genus of one connected component) carry results.

### 3.3 `build()`, step by step

`build(positions, indices)` empties the arrays (`_clear()`) and runs eight steps, one private function each. Each step is linear in the size of the mesh, apart from the sort of step 2.

1. `_add_faces()`: three halfedges per triangle, `next` and `face` by the 3f + c rule. Triangles with a repeated corner are dropped and listed (`degenerate_faces`); read the Q/A on why {a, a, b} is not a simplex. A helper, `_count_used_vertices()`, then counts the vertices that some triangle uses and lists the others (`isolated_vertices`); the count is the V of `input_euler_characteristic`.
2. `_pair_twins()`: the halfedges of each undirected edge are brought together by one sort of 64-bit keys (P9). Read both Q/A comments. The length of a run of equal keys classifies the edge: one halfedge is a boundary edge, two of opposite direction an interior edge (they become twins), two of the same direction an inconsistent orientation, three or more a non-manifold edge. Halfedges of the last two cases get no face twin: the edge is cut. Every halfedge receives an edge number here. The function returns the number of distinct edges, which gives `input_euler_characteristic`.
3. `_split_fans()`: around each vertex, the triangles reachable by stepping across the edges at the vertex form a fan. Read the Q/A: one fan means the link is one loop or one path (DDG §2.3); several fans mean several disks touch at one point. Each extra fan gets a copy of the vertex, appended after the input vertices, and `input_vertex` records the original. Follow the two walks: backward with twin(prev(g)) to the start of an open fan, forward with next(twin(g)).
4. `_add_boundary_halfedges()`: a boundary twin for every face halfedge still without one, and the boundary `next` by a table of "the boundary halfedge leaving vertex i". The Q/A explains why step 3 makes that table well defined.
5. `_find_vertex_halfedges()`: one outgoing halfedge per vertex, the boundary halfedge where there is one.
6. `_find_components()`: union-find over the edges. Read the Q/A on parents and path halving.
7. `_find_boundary_loops()`: the orbits of `next` among the boundary halfedges.
8. `_count_components()`: V, E, F, b, χ and genus per component. The Q/A explains why 2 − b − χ is even.

### 3.4 Queries

Under "Elementary queries" and "Traversal": `tip(h)` is the origin of the twin; `prev(h)` walks `next` around the face or loop; `outgoing_halfedges(v)` is the rotation next(twin(h)) from `vertex_halfedge[v]` (P5); `valence()`, `vertex_neighbors()`, `vertex_faces()` are built from it. `face_vertices()`, `face_neighbors()`, `edge_vertices()`, `edge_faces()` read the arrays without a loop.

Under "Star, closure, link": `star(v)`, `link(v)` and `closed_star(v)` take a vertex and return `SimplexSet`s; read the Q/A of `link()` on the edge opposite v. Compare the three functions with the definitions of DDG pp. 10–11. DDG §2.7 computes the same sets for any subset of simplices with matrices (exercises E3–E4).

`validate()` checks local invariants: twin(twin(h)) = h and twin(h) ≠ h, a twin has the same edge, next(h) starts where h ends, faces have cycles of length 3 without a repeated vertex, every edge has at least one face, `vertex_halfedge[v]` leaves v. It does not read `edge_halfedge` or `face_halfedge`, and does not check that `next` permutes the boundary halfedges; T3 shows a wrong build that passes it. `memory_bytes()` sums the arrays; `to_triangles()` returns the faces as an `IndexedTriangles`.

### 3.5 Test shapes: `mesh_primitives.gd`

Four shapes with the topology written in the header. Read the Q/A of `torus()` on how the wrap-around indices close the surface without duplicated vertices, and compare the triangle order of `grid()` with the terrain's first triangle (Lesson 01, section 3.2).

### 3.6 The debug view: `halfedge_inspector.gd`, `crosshair_mark.gd`, `src/lessons/halfedge_mesh.gd`

`HalfedgeInspector` runs `pick()` every physics tick while the view is on and nothing is pinned:

- The ray goes from the camera through the point `aim` of the viewport. Read the Q/A of `aim`: the third-person camera of Lesson 00 turns about a pivot inside the player's head, so the screen center always lies on the head. The scene sets `aim` to (0.5, 0.36).
- `_target_of()` walks up from the collider to one of `targets` (the Terrain, the Boulders, the ClimbFace). `mesh_instance_of()` finds the target's internal `MeshInstance3D`.
- `_entry_for()` returns the cached halfedge mesh, or builds it. Read the Q/A on when the cache is stale: SdfMesher and Terrain make a new `ArrayMesh` at every rebuild, and the cache compares the objects.
- `_nearest_vertex()` looks in 27 buckets around the hit. Read the Q/A of `_fill_buckets()` on the cell size, and the Q/A inside it on packed arrays stored in a Dictionary (a missing key returns a new array that must be stored; a stored array read into a variable is shared, not copied; read through an `as` cast it is copied, as Lesson 25 section 3.4 records).

`_redraw()` draws when the view, the halfedge mesh or the vertex changed, and not otherwise; read its Q/A on why the key holds the halfedge mesh and not the mesh instance. `_draw_star()` paints St(v) orange and a band of each star triangle along its link edge cyan; read its Q/A on why bands replace lines. `_face_lift()` explains which cross product points outward under Godot's clockwise convention. `_draw_topology()` draws the boundary loops yellow and the cut edges red, with a second material without depth test (the Q/A in `_ready()`), so that cuts hidden by the rock (inside the split boulder's cleft) show through it. `describe()` writes the HUD lines; the build time it prints is that of the picked mesh (`HalfedgeMesh.build_milliseconds`).

The lesson root adds the two keys, writes `describe()` into `HUD/MeshLabel`, and places the `CrosshairMark` at `aim`.

### 3.7 The scene

`21_halfedge_mesh.tscn` is the Lesson 20 scene with the root renamed `HalfedgeMeshLesson`, its script `src/lessons/halfedge_mesh.gd`, `start_pitch_degrees` 8 (Lesson 20: −5) so that the aim point starts on the climbing face, and three new nodes: `Halfedges` (player, the three targets, `start_view` 1, `aim` (0.5, 0.36)), `HUD/MeshLabel` and `HUD/Crosshair`.

### 3.8 The interface for Lessons 22–24

Lessons 22–24 read these names and do not change them; they add their own classes beside `HalfedgeMesh` (decision 0021).

| Need | Names |
|---|---|
| Build | `HalfedgeMesh.from_mesh(mesh, surface, weld_tolerance)`, `from_triangles(triangles, weld_tolerance)`, `build(positions, indices)`; `HalfedgeInspector.mesh_for(node)` (cached) |
| Arrays | `twin`, `next`, `origin`, `edge`, `face`, `vertex_halfedge`, `face_halfedge`, `edge_halfedge`, `positions` (writable: connectivity stays) |
| Counts | `vertex_count()`, `edge_count()`, `face_count()`, `halfedge_count()`, `component_count()`, `euler_characteristic()` |
| Traversal | `tip()`, `prev()`, `outgoing_halfedges()` (counterclockwise seen from the front; boundary halfedge first), `valence()`, `vertex_neighbors()`, `vertex_faces()`, `face_halfedges()`, `face_vertices()`, `face_neighbors()`, `edge_vertices()`, `edge_faces()` |
| Boundary | `is_boundary_halfedge()`, `is_boundary_edge()`, `is_boundary_vertex()`, `boundary_loops`, `loop_component` |
| Topology | `components` (`Component`: `vertices`, `edges`, `faces`, `boundary_loops`, `euler_characteristic`, `genus`, `is_closed()`), `vertex_component`, `face_component` |
| Provenance and report | `input_vertex`, `input_face`, `non_manifold_edges`, `inconsistent_edges`, `non_manifold_vertices`, `degenerate_faces`, `isolated_vertices`, `input_euler_characteristic`, `is_manifold_input()` |
| Checks | `validate()`, `memory_bytes()`, `to_triangles()`, `build_milliseconds` |

Vertex v of the halfedge mesh is input vertex v for every v below the input's vertex count, so a per-vertex result can be written back to the `ArrayMesh` arrays without a remap when the input was not welded (the rock and terrain meshes need no weld).

### 3.9 Tests

`test_21_halfedge_mesh.gd` builds each shape of `MeshPrimitives`, an annulus, two tetrahedra in one mesh, and six inputs that are not manifold surfaces (an edge in three triangles, a bowtie, two triangles of opposite orientation, a Möbius band, a degenerate triangle, isolated vertices); it compares V, E, F, χ, genus and b per component with the values of P4 and P6, and checks on every mesh that `validate()` is empty, that twin(twin(h)) = h, that every face cycle has length 3 and that the valences sum to 2E. It checks the rotation direction, star, link and closed star at interior and boundary vertices, and the weld of `BoxMesh` and `SphereMesh`.

`test_21_halfedge_scene.gd` runs the scene: wiring, the start pick on the climbing face (the nearest vertex to the hit), the climbing face (one closed component, χ 2, genus 0), the pile (input χ −17, 8 cut edges, the counts after the cut derived from the counts before, an even and non-negative 2 − b − χ on every component), the terrain (one disk with a loop of 512 edges), the cache, the keys, the HUD, and the input map with the bindings of Lessons 15–20. (Its `run/main_scene` check moved to `test_22_curvature_scene.gd` when Lesson 22 became the newest lesson.)

## 4. Run and observe

Open `scenes/lessons/21_halfedge_mesh.tscn` and press Cmd+R. The view starts on, with the crosshair on the climbing face.

- **O1. The climbing face.** Read the HUD: V, E, F, χ, components, genus. Check P4's relations (H = 2E, E = 3F/2) and P7's mean valence against the numbers. Then move the crosshair over flat parts of the face, over the knobs and along the knob edges, and record the valences the vertex line reports. Which values appear, and which not?
- **O2. Star, closure, link.** Walk up to the face (about 1 m) and look at the drawing: orange triangles, a cyan ring, a white diamond. Count the orange triangles and compare with the valence. Press **=**, walk to one side and look at the drawing at a grazing angle; press **=** again. Compare the St / Lk / Cl(St) line with your answer to P2. Which colored region is Cl(St(v)), and which simplices of it are not in St(v)?
- **O3. The terrain.** Look down until the crosshair lies on the ground. Watch for a pause the first time; compare the HUD with P7(c). Press **-** for the topology view and walk to the edge of the terrain, 64 m from the origin (south of the climbing face, z = 64). What does the yellow band mark, how long is the loop, and what does the vertex line say for a vertex on the edge and at a corner?
- **O4. The boulder pile.** Walk to the pile at (4, 30) with the topology view on and the crosshair on a stone. Read the input χ, the cuts, and the component lines, and compare with P10. Where do the red marks lie, and which stone or stones does each component line describe? Lesson 08 counted two connected pieces: how many components are there after the cut, and why can the number change? What does a boundary loop of length 2 look like?
- **O5. Cost and cache.** Note the build time and memory the HUD gives for each of the three meshes the first time the crosshair lands on it, and the pick time afterwards. Move the crosshair back and forth between meshes: is anything rebuilt? With the crosshair on the pile, press J (Lesson 08: surface nets pass 1 on the GPU or the CPU). What happens to the HUD, and do the counts change?

## 5. Tweak

Restore each change after the observation.

- **T1. Weld tolerance.** Select `Halfedges` in the scene and set **Weld Tolerance** to 0.005, then 0.02, then 0.05 (meters), before running (the cache does not see a change at run time). Read the climbing face's V, E, F and χ and the "degenerate faces dropped" count each time. The surface-nets mesh has edges as short as 0.06 mm. Predict how V, E and F change per merged pair, and whether χ changes.
- **T2. Small tori.** In `test_21_halfedge_mesh.gd`, `_check_closed_shapes()`, the line with `torus(5, 3)` builds a torus of 5 × 3 vertices. Change it to `torus(3, 3)`, `torus(2, 3)` and `torus(2, 2)` (and the expected counts, or read the failure messages) and run the test. Which of them is still a simplicial torus, and what does the build report for the others? Why?
- **T3. Pair regardless of direction.** In `_pair_twins()`, replace `if origin[h0] != origin[h1]:` by `if true:` and run `test_21_halfedge_mesh.gd`. Which checks fail? Does `validate()` notice? What has the build done with the Möbius band and with the two triangles of opposite orientation?
- **T4. Aim at the center.** Set **Aim** of `Halfedges` to (0.5, 0.5); the root moves the crosshair with it. What does the HUD report, and what is drawn?
- **T5. Turn the other way.** In `outgoing_halfedges()`, replace `h = next[twin[h]]` by `h = twin[prev(h)]`. Predict which test fails, what happens to the valences and links, and the order of the neighbors of a grid corner. Run `test_21_halfedge_mesh.gd`.

## 6. Exercises

- **E1 ★ Irregular vertices.** A vertex is regular when its valence is 6 (DDG p. 23). Count the irregular vertices of each mesh, draw them in the topology view in a new color, and list where they sit on the climbing face. Compare their number with the minimum of DDG Exercise 2.4 for genus 0. Section 8 holds reference measurements for the climbing face, folded.
- **E2 ★ A weld without gaps.** Write a test that places two points 0.2 × tolerance apart on either side of a rounding boundary and shows that `MeshWeld.weld()` keeps them apart. Then fix the weld (for example by looking in the neighboring cells for a representative within the tolerance), and measure the weld of the terrain before and after.
- **E3 ★★ Adjacency matrices.** Following DDG §2.4 and §2.7 Coding 1–4, build A0 (E × V) and A1 (F × E) from a `HalfedgeMesh`, unsigned and signed, as lists of (row, column, value) triples. Check the row sums (2 and 3), the column sums (the valences; one or two faces per edge), and that the signed product A1 A0 is zero on all three meshes of the scene. Lesson 23 builds its own sparse matrices and does not depend on this exercise.
- **E4 ★★ Star, closure, link of any subset.** With the matrices of E3, write `star`, `closure` and `link` for any set of vertices, edges and faces (DDG §2.7 Coding 5–7). Compare with `HalfedgeMesh.star()`, `closed_star()` and `link()` for every vertex of the torus and the grid. Add a mode to the inspector that selects all vertices within a radius r of the hit and draws the three sets of the selection.
- **E5 ★★ Boundary of a subcomplex.** Write `is_complex`, `is_pure` and `boundary` (DDG §2.7 Coding 8–9, Exercise 2.9) and check bd(bd(K′)) = ∅ (Exercise 2.15) on patches made of the closed stars of random vertex sets on the climbing face.
- **E6 ★★ Surfaces as permutations.** DDG p. 19: with η(h) = h + 1 for even h and h − 1 for odd h, a single permutation ρ describes a surface. Write a small class that holds ρ alone, counts the orbits of ρ, η and ρ ∘ η, and returns V, E, F and χ. Build the cone and the two-triangle torus with one vertex (p. 20), and the permutation of Exercise 2.11. Why can `HalfedgeMesh.build()` not produce either of the first two?
- **E7 ★★ Edge flip.** Write `flip(e)` for an interior edge of a `HalfedgeMesh`: the two triangles on e are replaced by the two on the other diagonal of their quadrilateral, by rewriting entries of the arrays. Keep `validate()` empty over 1000 random flips on the torus, check that χ stays 0, and find the case in which a flip must be refused (the new edge exists already).
- **E8 ★★★ Pair instead of cut.** At an edge in four triangles, the triangles can be ordered by their angle about the edge and paired two by two, as if the two halves of the split boulder were separated by a thin gap. Implement this as an option of the build, and compare the pile's components, χ, boundary loops and split vertices with the cut version. Which version would you give to Lesson 23 (Reflect R2)?
- **E9 ★★ Drill a handle.** Duplicate `climbing_face.tres`, subtract a capsule that tunnels through the slab (Lesson 07's `SdfSubtraction`), and assign the copy in a scratch copy of the scene. Predict χ and genus, and check them on the HUD at cell sizes 0.08 and 0.15 m. Below which tunnel radius does the mesh lose the handle, and how does the HUD show it?

## 7. Reflect

- **R1.** Lesson 22 computes the angle defect at each vertex from its one-ring, and DDG §5.5 states that the defects sum to 2πχ on a closed surface. Which queries of section 3.8 does the defect need? What sum do you expect on the climbing face, and what must be added on a surface with boundary such as the terrain?
- **R2.** Lesson 23's cotan Laplacian has one row per vertex and one off-diagonal entry per halfedge. How many nonzeros does it have on the climbing face? On the cut pile, the cuts are boundary: should a heat flow pass from one half of the split boulder to the other through the contacts inside the cleft? Compare cutting, pairing (E8) and the tufted cover of Sharp and Crane (2020).
- **R3.** Lesson 24 decomposes vector fields (DDG §8.1). On a surface with g handles and b boundary loops, the space of harmonic fields has dimension 2g for b = 0 and 2g + b − 1 for b > 0. What dimension do the climbing face, the terrain and the cut pile's components give? What would a field on the terrain that circulates around nothing look like?
- **R4.** Lesson 08 R4 asked which repair you would choose for the pile: separate meshes per stone, a smooth union, or a repair step. O4 places every cut inside one stone, in the split boulder's cleft. Which of the three options would remove those cuts, and which would you choose for Lesson 22's curvature, Lesson 23's flow and Lesson 15's climbing?
- **R5.** Lesson 15 finds holds at mesh vertices from the SDF's Hessian. The halfedge mesh gives each vertex its one-ring. What could a hold search learn from the ring that the field does not give, and what does the field give that the ring does not?

## 8. Answers

<details><summary>P1</summary>

(a) No. A simplicial complex contains every face of each of its simplices (DDG p. 10): the edges and vertices of the triangles must be included.

(b) Vertices {0}, {1}, {2}, {3}; edges {0,1}, {0,2}, {0,3}, {1,2}, {1,3}, {2,3}; triangles {0,1,2}, {0,1,3}, {0,2,3}, {1,2,3}. V − E + F = 4 − 6 + 4 = 2. (`MeshPrimitives.tetrahedron()` orients each triangle; the complex itself has no orientation.)

(c) 6 − 10 + 5 − 1 = 0.
</details>

<details><summary>P2</summary>

(a) Interior vertex of valence k: St(v) has 1 vertex, k edges, k faces. Lk(v) has k vertices and k edges (a loop). Cl(St(v)) has k + 1 vertices, 2k edges, k faces.

(b) Boundary vertex with k edges: k − 1 faces. St(v): 1, k, k − 1. Lk(v): k vertices, k − 1 edges (a path). Cl(St(v)): k + 1, 2k − 1, k − 1.

(c) Cl(St(v)) and Lk(v) are complexes. St(v) is not: it contains faces without their outer edges and edges without their outer vertices (DDG p. 11).
</details>

<details><summary>P3</summary>

(a) Two points for an interior edge, one for a boundary edge. Three or more: a non-manifold edge.

(b) Book: at an endpoint i of the shared edge {i, j}, the link contains j and three edges from j, one to each third vertex: a "Y", neither a path nor a loop. Bowtie: at the shared vertex the link is two disjoint edges (two paths). Two tetrahedra at a corner: two disjoint triangles of edges (two loops).

(c) Every vertex of that band lies on its boundary, and every link is a single path, so the band is a simplicial surface with boundary. What fails is orientation: no choice of orientations makes every pair of triangles across an edge agree (DDG pp. 15–16). The halfedge mesh, which needs an orientation, cannot represent it (DDG p. 18).
</details>

<details><summary>P4</summary>

(a) Each triangle has 3 halfedges and each edge 2: H = 3F = 2E, so E = 3F/2, which needs F even; χ = V − 3F/2 + F = V − F/2.

(b) Boundary edges have one face halfedge, interior edges two: 3F = 2E − E_b, so E_b = 2E − 3F. For the grid, 2(3mn + m + n) − 6mn = 2(m + n), the perimeter in edges.

(c) E = 3 · 576 / 2 = 864 and V = χ + F/2 = 0 + 288 = 288 (24 × 12).
</details>

<details><summary>P5</summary>

Counterclockwise. Let h run from v to a in face A. Its twin runs from a to v in face B, and next of that runs from v to some b. Face B lists a, v, b clockwise as seen from the front, so walking from a to v and on to b turns right; with a to the east of v, the walk from a to v heads west, a right turn heads north, and b lies north of v: the rotation went from east to north, counterclockwise. twin(prev(h)) undoes one step of next(twin(h)) and turns clockwise. The test measures it: the six neighbors of the center of a 2 × 2 grid sweep +2π, seen from above.
</details>

<details><summary>P6</summary>

(a) Tetrahedron 4 − 6 + 4 = 2; cube 8 − 18 + 12 = 2; torus grid mn − 3mn + 2mn = 0; grid (m + 1)(n + 1) − (3mn + m + n) + 2mn = 1; the 3 × 3 grid without its middle square has V 16, E 33 − 1 = 32 (the four sides of the middle square stay, its diagonal goes), F 16: χ 0.

(b) Glue a polygon into each of the b holes: χ grows by b and the surface becomes closed, of the same genus, so χ + b = 2 − 2g.

(c) χ = 4. χ adds over components; a single formula 2 − 2g would give g = −1. The formula holds per connected component, which is why the HUD lists components.
</details>

<details><summary>P7</summary>

(a) Closed: 3F = 2E, so F = 2E/3 and χ = V − E + 2E/3 = V − E/3, E = 3(V − χ), and 2E/V = 6 − 6χ/V.

(b) 6 − 12/8492 = 5.99859. Measured: 2 · 25 470 / 8492 = 5.99859.

(c) F = 2 · 128² = 32 768, E_b = 4 · 128 = 512, E = (3F + E_b)/2 = 49 408, mean 2E/V = 98 816 / 16 641 = 5.938. Boundary vertices have valence 4 (edges) or 2 and 3 (corners) on this grid, against 6 inside.
</details>

<details><summary>P8</summary>

(a) A0 is 6 × 4 with two 1s per row; each column sums to 3 (the valence). A1 is 4 × 6 with three 1s per row; each column sums to 2 (two faces per edge).

(b) 25 470 × 8492 = 216 291 240 entries, of which 2E = 50 940 are nonzero (0.024 %). Dense, at 8 bytes each: 1.73 GB, against 1.53 MB for the whole halfedge mesh (O5). A1 has 432 480 600 entries and 3F = 50 940 nonzeros.

(c) Zero. Row f of the product, column v, sums over the edges of f that contain v: there are two, and with relative orientations one enters v and one leaves it, so the signs cancel. "The boundary of a boundary is empty" (DDG Exercise 2.15; Lesson 23 P1(f): d1 d0 = 0).

(d) The cyclic order of the neighbors around the vertex (and of the edges around each face). The matrices record which simplices touch, not in which order; the halfedge mesh's `next` and `twin` give the rotation of P5 in one step each.
</details>

<details><summary>P9</summary>

(a) For 0 ≤ lo < hi < V, lo · V + hi is the two-digit number (lo, hi) in base V; two digits each below V determine the number and are determined by it.

(b) Keys are below V², so key · H + h < V² · 3F = 16 641² · 98 304 ≈ 2.72 × 10¹³.

(c) V² · 6V < 2⁶³ ≈ 9.22 × 10¹⁸ gives V < 1.15 × 10⁶. `_pair_twins()` checks the product in floating point and refuses larger meshes with an error.
</details>

<details><summary>P10</summary>

(a) One edge becomes four: E grows by 3, χ falls by 3.

(b) V grows by k − 1, χ grows by k − 1.

(c) −17 + 33 − 3 · 8 = −8. Measured: χ −8 with V 4258 (4225 + 33), E 12 766 (12 742 + 24), F 8500.

(d) From vertices where two sheets of the surface touch at a single point without sharing an edge: bowties. Measured on the pile: the 16 endpoints are split, and so are 17 vertices that lie on no cut edge. All 33 lie in the split boulder, inside its cleft (O4); the tor and the perched stone have none.
</details>

<details><summary>O1</summary>

Climbing face: V 8492, E 25 470, F 16 980, χ 2, one component, b 0, genus 0, built in 56 ms, 1.53 MB. H = 50 940 = 2E = 3F. Mean valence 5.99859 (P7). The vertex line reports valences 4, 6, 8 and 10: no odd valence and none below 4. Where the surface faces along one axis, surface nets produce a square grid of quads, each split along the same diagonal, and every vertex has valence 6, as on the terrain.
</details>

<details><summary>Reference measurements (irregular vertices of the climbing face, E1)</summary>

Measured, not to be read before E1. Normals are the mesh's vertex normals (`ARRAY_NORMAL` of the `ArrayMesh`); "within 18° of an axis" means a normal component of absolute value above cos 18° = 0.951.

| Valence | 4 | 6 | 8 | 10 |
|---|---|---|---|---|
| Vertices | 243 | 8022 | 217 | 10 |

470 vertices are irregular. 430 of them have no axis within 18° of their normal: they sit where the surface turns between axis directions, on the knobs and the rounded rim. Of the 1802 vertices whose normal lies within 18° of +z, 22 are irregular.
</details>

<details><summary>O2</summary>

For an interior vertex the number of orange triangles equals the valence, and the cyan band closes into a ring: Lk(v) is a loop. The orange region without its outer edges is St(v); orange and cyan together are Cl(St(v)), whose extra simplices are the k link edges and k link vertices, the cyan ring. At the start vertex the HUD reads "St: 1 v 6 e 6 f   Lk: 6 v 6 e   Cl(St): 7 v 12 e 6 f", P2(a) with k = 6. The drawing floats 4 mm (star) and 6 mm (link) above the faces (`lift`), so that the rock does not hide it.
</details>

<details><summary>O3</summary>

Terrain: V 16 641, E 49 408, F 32 768, χ 1, one component, b 1, genus 0. The first request costs about 0.14 s (surface arrays, weld, build 107–114 ms, buckets 17 ms), a pause of several frames. The yellow band marks the one boundary loop, 512 halfedges long (4 × 128). On the edge the vertex line reads "boundary, link a path": valence 4 along the sides, 2 or 3 at the corners (measured: 2 vertices of valence 2, 2 of valence 3, 508 of valence 4, 16 129 of valence 6).
</details>

<details><summary>O4</summary>

Input χ −17 (Lesson 08's number), 8 non-manifold edges, 0 inconsistent, 33 split vertices. After the cut: V 4258, E 12 766, F 8500, χ −8, three components: (V 2518, E 7548, F 5032, b 0, χ 2, genus 0), (951, 2852, 1896, b 7, χ −5, genus 0), (789, 2366, 1572, b 7, χ −5, genus 0). Component 0 spans x from −2.1 to 1.9 m and reaches 3.6 m high (shape space): the tor boulder with the small stone perched on it, fused into one closed surface without a cut. Components 1 and 2 both lie between x = 2.3 and 5.1 m: the two halves of the split boulder, each a sphere with 7 holes.

The red marks lie inside the split boulder's cleft, at heights of 0.3 to 1.5 m, six of the eight cut edges on its mid-plane. The cutter box of `split_boulder.tres` passes through the whole stone and leaves a gap of 0.20 m between the halves, but a cell of 0.15 m measures up to 0.26 m across the gap: cells that hold both walls give them one vertex, and the halves fuse there (Lesson 08 P5). The cleft walls hide the marks, and the x-ray material draws them through the rock. The input complex has two connected pieces (measured): the tor with the perched stone, and the split boulder. The split boulder's halves hung together through 6 of the 8 cut edges (two triangles of each half on each edge) and 29 of the 33 split vertices (copies in both halves); cutting and splitting separates them into a third component. At the other 2 cut edges, the two ends of the line of cuts, all four triangles belong to one half: that half touches itself there. The 14 boundary loops: 12 of length 2 and 2 of length 4. A loop of length 2 is one side of a cut edge between the halves: two boundary edges between the same two vertices, a "digon" hole; each of the 6 edges leaves one digon in each half. A loop of length 4 runs along both sides of a cut edge where one half touches itself, through two copies of each endpoint; these 4 endpoints are the split vertices whose copies stay in one half. Two edges with the same two vertices cannot occur in a simplicial complex; the halfedge mesh, which describes cell complexes (DDG p. 18), has no difficulty with it.
</details>

<details><summary>O5</summary>

Build times (Apple M1 Pro, windowed): pile 28–29 ms (8500 triangles), climbing face 56–57 ms (16 980), terrain 112–114 ms (32 768): about 3.3 µs per triangle, linear. Headless 28, 56 and 107 ms, within 7 %. Memory 0.77, 1.53 and 2.97 MB. A pick afterwards costs 0.04–0.05 ms. Moving back to a mesh already seen builds nothing: the cache holds one entry per mesh instance, and the HUD shows the build time that mesh took when it was built.

J re-meshes the pile, which makes a new `ArrayMesh`; the cache sees a different object and builds again (the HUD's build time refreshes). The counts are identical on the GPU and the CPU path (measured: V 4258, E 12 766, F 8500, the same components): the faces come from pass 2 of surface nets, which reads the signs of f alone and runs on the CPU in both cases (Lesson 08, decision 0009).
</details>

<details><summary>T1</summary>

Measured on the climbing face: tolerance 0.005 m gives V 8481, F 16 958, 22 degenerate triangles dropped; 0.02 m gives V 8466, F 16 928, 52 dropped; 0.05 m gives V 8346, E 25 032, F 16 688, 292 dropped. χ stays 2 in every case, and no non-manifold edge appears. Merging the two ends of an edge ab with opposite vertices c and d is an edge collapse: one vertex, three edges (ab, and one of each pair ac, bc and ad, bd, which become one edge each) and two triangles (abc, abd) disappear, so V − E + F does not change: 8492 − 8346 = 146, 25 470 − 25 032 = 438 = 3 · 146, 16 980 − 16 688 = 292 = 2 · 146. On the pile the same tolerances drop 2, 20 and 52 triangles and leave χ −8. The counts fit edge collapses alone. A collapse of edge ab changes the topology when a and b have a common neighbor other than the two vertices opposite ab (the link condition), and a weld can also merge two close vertices that share no edge; neither case occurred at these tolerances.
</details>

<details><summary>T2</summary>

`torus(3, 3)`: V 9, E 27, F 18, χ 0, genus 1, manifold: still a simplicial torus (each vertex has six distinct neighbors). `torus(2, 3)`: the input χ is 3, and the build reports 3 non-manifold edges and 6 split vertices; the result is three annuli (each χ 0, b 2). `torus(2, 2)`: 6 non-manifold edges, 4 split vertices, eight separate triangles. With two rings, the step "one ring forward" and "one ring back" reach the same vertex, so two different squares share an edge, and that edge carries more than two triangles. DDG p. 20 notes that a simplicial torus needs at least 7 vertices; the grid construction needs 3 × 3.
</details>

<details><summary>T3</summary>

Seven checks fail: the opposite orientation is no longer reported, `is_manifold_input()` turns true for it, the Möbius band reports no inconsistent edge, and the band's counts and topology come out as V 12, E 24, F 12, χ 0, one component with b 2. `validate()` stays empty. The pairing made two halfedges of the same direction twins; the fan walk of step 3 then rewrote their origins (it sets `origin` of every halfedge it visits to the fan's vertex) so that the local invariants hold again. The two triangles (0, 1, 2) and (0, 1, 3) now read (0, 1, 2) and (1, 0, 3): one face was turned over without a report. The Möbius band became an annulus, a surface with two boundary loops, which the input is not. Local invariants cannot detect a wrong global result; the tests compare with counts derived on paper.
</details>

<details><summary>T4</summary>

The HUD still reports a vertex: the ray passes the player (excluded) and lands on the rock or the ground behind the head. The drawing sits behind the player's head and is hidden by it, which is what the scene's aim of (0.5, 0.36) avoids.
</details>

<details><summary>T5</summary>

One check fails: the rotation test, which now sums −2π (clockwise seen from the front). Valences, links and stars have the same sizes; the order changes. At the corner (0, 0) of a 2 × 2 grid the neighbors come out as [3, 1, 4] instead of [3, 4, 1]: the rotation still starts at the boundary halfedge, but now steps across the gap at once, so the first two entries are the two ends of the link path and the order no longer sweeps the faces from one side of the gap to the other. A sum over the faces at a vertex, such as an angle sum, does not depend on the order; code that walks a boundary vertex's faces from one side of the gap to the other, such as drawing a fan, does.
</details>
