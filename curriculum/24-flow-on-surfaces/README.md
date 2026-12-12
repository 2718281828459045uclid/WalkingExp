# Lesson 24. Flow on surfaces

Lesson scene: `game/scenes/lessons/24_flow_on_surfaces.tscn`. Open it and press **Cmd+R** (Run Current Scene; F6 on Windows and Linux). **Cmd+B** (Run Project; F5 on Windows and Linux) runs the newest lesson's scene instead (`run/main_scene`). The scenes of Lessons 00–23 are unchanged.

## 1. Orientation

Lessons 21–23 stored a mesh, measured its curvature and built its Laplacian. All three dealt with scalars: one number per vertex. Water, wind and the hair of a brush stroke are vectors: one arrow per point, lying in the surface. This lesson puts vector fields on the meshes of the scene and asks seven questions:

1. A function given at the vertices is piecewise linear on the triangles. What is its gradient, and where does it live? (DDG §6.2's hat functions; P1.)
2. A field can be stored per face, per vertex, or as one number per edge (a discrete 1-form, DDG §4.8.1). What does each storage hold, and how is one turned into another?
3. How close is the gradient of the terrain mesh to Lesson 01's analytic gradient?
4. Where does water run? A path that crosses triangles, slides along valleys and stops in pits; how many pits does the terrain have, and how do they relate to the topology of the surface (Poincaré–Hopf)?
5. How is a field split into a curl-free part, a divergence-free part and a harmonic part (the Hodge decomposition, DDG §8.1), and why are both potentials Poisson problems with Lesson 23's matrix?
6. How is a smooth field made from a few arrows (vector field design, DDG §8.4, at an introductory level)?
7. How is the water handed to Lesson 25 as a texture?

The method: `FaceGeometry` computes the gradients of the three hat functions of every face; `TangentField` stores a field in one of three ways and converts between them; `DiscreteForms` applies d0, d1 and the Hodge stars of discrete exterior calculus; `HeightFieldMesh` samples Lesson 01's height field into a `HalfedgeMesh`; `StreamlineTracer` follows a face field across the triangles; `CriticalPoints` finds minima, maxima and saddles; `HodgeDecomposition` splits a face field with two Poisson solves; `FieldDesign` makes the smoothest field through given arrows; `FlowAccumulation` and `FlowMap` write the flow map. In the scene, a node `SurfaceFlow` computes −∇h on the terrain and the rocks, water paths from thirteen springs, a census of 1024 seeds, the flow map, and a wind field with its decomposition, on a worker thread, once. **Space** cycles six views; **Shift+Space** drops water at the crosshair. Two tools measure (`tools/surface_flow.sh`) and bake the flow map to a file (`tools/bake_flow_map.sh`).

Goal served (`plan.md`): "a natural environment with rocks, vegetation, flowing water ...", "as much as possible I want to use (differential) geometry (see the DiscreteDifferentialGeometry pdf) to create surfaces and effects", and "walkthroughs of the technical (coding) that this project requires".

Files:

| File | Role |
|---|---|
| `game/src/mesh/face_geometry.gd` | `FaceGeometry`: per face area, outward normal, centroid, the three hat gradients (64-bit); `gradient()`, `rotated()`, `gradient_rhs()`, `rotated_rhs()`, `divergence()`, `curl()`, `inner_product()`, `barycentric()`, `point()`. |
| `game/src/mesh/tangent_field.gd` | `TangentField`: storage FACE, VERTEX or EDGE; `to_faces()`, `to_vertices()`, `to_edges()`, `sample()`; `downhill()` (−∇u per face). |
| `game/src/mesh/discrete_forms.gd` | `DiscreteForms`: `d0`, `d1`, `d0_transpose`, `d1_transpose`, `edge_sign`, `star0/1/2`, `weighted_product`, `multiply`. |
| `game/src/mesh/height_field_mesh.gd` | `HeightFieldMesh`: Lesson 01's height field on a grid as a `HalfedgeMesh`; `locate(x, z)`, `nearest_vertex()`, `planar_gradients()`, `vertex_average()`, `analytic_error()`. |
| `game/src/mesh/streamline_tracer.gd` | `StreamlineTracer`: `from_point()`, `from_vertex()` → `Streamline` (points, normals, reason, end vertex, length, steps); enum `Reason`; a stop callable. |
| `game/src/mesh/critical_points.gd` | `CriticalPoints.classify(mesh, h)` → `Census` (index per vertex, minima, maxima, saddles, Σ index); `is_lower()`. |
| `game/src/mesh/hodge_decomposition.gd` | `HodgeDecomposition.decompose()`: exact, co-exact, remainder, the potentials α and ψ, norms, overlaps; `exact_potential_of_form()` (DDG's first system); `solve_stiffness()`. |
| `game/src/mesh/field_design.gd` | `FieldDesign.smoothest()`: componentwise harmonic interpolation from disks around given points, projected onto the tangent planes. |
| `game/src/mesh/field_display.gd` | `FieldDisplay`: `arrow_mesh()`, `arrows()` (MultiMesh), `ribbons()`, `polylines()`, `markers()`, `material()`. |
| `game/src/water/flow_accumulation.gd` | `FlowAccumulation.compute()`: each vertex drains to its steepest lower neighbor; upstream area, sinks, outlets. |
| `game/src/water/flow_map.gd` | `FlowMap`: the byte encoding (`encode_velocity`, `decode_velocity`, `velocity_at`) and `build()`. |
| `game/src/water/surface_flow.gd` | `SurfaceFlow` (Node3D): runs everything above on a worker thread, draws it, `cycle_view()`, `drop_water()`, `describe()`; `flow_map`, `flow_map_texture` for Lesson 25. |
| `game/src/lessons/flow_on_surfaces.gd` | Scene root. Extends `laplacian_and_flow.gd` (Lesson 23); **Space**, **Shift+Space**; writes `HUD/WaterLabel`; hides Lesson 23's `FlowLabel`. |
| `game/scenes/lessons/24_flow_on_surfaces.tscn` | The Lesson 23 scene plus `SurfaceFlow` and `HUD/WaterLabel`; the player on top of the mound. |
| `game/project.godot` | Input action `cycle_flow_view` (Space); `run/main_scene`. |
| `tools/surface_flow.sh`, `tools/godot/surface_flow.gd` | Measurements (O6–O8). Headless. |
| `tools/bake_flow_map.sh`, `tools/godot/bake_flow_map.gd` | Writes the flow map to a PNG (exercise E9). |
| `game/tests/test_24_surface_fields.gd`, `test_24_flow_scene.gd` | Tests (section 3.10). |
| `docs/decisions/0024-vector-fields-and-flow.md` | Why face fields, vertex potentials, streamlines, the byte encoding. |

Controls, in the running game: **Space** cycles the views: water paths; −∇h arrows on the terrain and the rocks, with the paths; the seed census (every seed's path, colored by the sink it reaches, and a marker per sink, larger for more seeds); the designed wind field (white markers on the fixed vertices); the wind's exact part (blue) and co-exact part (orange); off. **Shift+Space** traces water from the vertex under the crosshair (Lesson 21's pick, on the terrain, the boulders or the climbing face) and keeps the last eight such paths. Every key of the Lesson 23 scene still works. No standard gamepad button is free; the key has none.

The HUD label `WaterLabel` (top left, in the place of the labels of Lessons 01–16 and of Lesson 23's `FlowLabel`, which this scene hides; F7 swaps) lists: the view; the terrain grid and the difference between its gradient and Lesson 01's; the critical points of the terrain's height; the census (seeds, sinks, boundary exits, the sink that collects most); the critical points of the height on each rock and the sum of their indices against χ; the water paths and how the last one ended; the wind's constraints and the three shares of its decomposition; the flow map and the computation time.

Reading:

- Keenan Crane, *Discrete Differential Geometry* (`discreteDifferentialGeometry.pdf`). §4.8, pp. 78–84: discrete differential forms (4.8.1), orientation (4.8.2), the discrete exterior derivative (4.8.3), the diagonal Hodge star (4.8.4). §6.2, pp. 104–108: hat functions and their gradients. Chapter 8, pp. 138–161: §8.1 Hodge decomposition (Exercises 8.1–8.9, Algorithm 3 "Helmholtz-Hodge Decomposition", the two discrete systems of §8.1.3, pp. 144–146); §8.2 homology generators and harmonic bases (pp. 146–151); §8.3 connections, holonomy, singularities, Gauss–Bonnet for connections (pp. 151–157); §8.4 vector field design (pp. 158–161). Printed page numbers; the PDF page index is one higher.
- Konrad Polthier, Eike Preuss, "Identifying Vector Field Singularities Using a Discrete Hodge Decomposition", in H.-C. Hege, K. Polthier (eds.), *Visualization and Mathematics III*, Springer, 2003: the decomposition of piecewise constant fields, exact with one potential on edge midpoints (exercise E6).
- Yiying Tong, Pierre Alliez, David Cohen-Steiner, Mathieu Desbrun, "Designing Quadrangulations with Discrete Harmonic Forms", Symposium on Geometry Processing, 2006: harmonic bases from homology generators (DDG §8.2), background for the torus in exercise E6.
- Keenan Crane, Clarisse Weischedel, Max Wardetzky, "Geodesics in Heat: A New Approach to Computing Distance Based on Heat Flow", *ACM Transactions on Graphics* 32(5), 2013: the per-face gradient and the vertex divergence in the form used here.
- Keenan Crane, Mathieu Desbrun, Peter Schröder, "Trivial Connections on Discrete Surfaces", *Computer Graphics Forum* 29(5), 2010: the design method of DDG §8.4 (exercise E8).
- Thomas Banchoff, "Critical points and curvature for embedded polyhedra", *Journal of Differential Geometry* 1, 1967: critical points of a function on a polyhedral surface and their indices.
- John F. O'Callaghan, David M. Mark, "The Extraction of Drainage Networks from Digital Elevation Data", *Computer Vision, Graphics, and Image Processing* 28(3), 1984: flow to the steepest neighbor and accumulated area ("D8").
- Alex Vlachos, "Water Flow in Portal 2", SIGGRAPH 2010 course *Advances in Real-Time Rendering in 3D Graphics and Games*: flow maps in a game (Lesson 25).

Full entries: `docs/references.md`.

No earlier exercise is solved here. Lesson 01 E1 (gradient check with a finite-difference step), E4 (uphill effort in `player.gd`), E6 (convergence of normals) and E7 (curvature view) stay open: section 4 compares the mesh's gradient with the analytic one, which measures sampling by the grid, not a difference quotient, and touches neither the normals nor the player. Lesson 21 E3 stays open: `DiscreteForms` applies d0 and d1 edge by edge and face by face and never forms the incidence matrices as triples. Lesson 22 E1 (Gauss–Bonnet of a patch) stays open; Lesson 23 E2 (heat on the rock) and E8 (Poisson on the rock with sources on two knobs) stay open: the Poisson problems here have the divergence and curl of a field on the right-hand side, on the terrain grid. No Lesson 00–23 script, shader or scene changes; `test_23_flow_scene.gd` hands its `run/main_scene` check to `test_24_flow_scene.gd`, and the Lesson 23 README says so.

Earlier questions that point here: Lesson 23 R1 (which matrices the decomposition needs, and what the boundary conditions become on the terrain and on the closed climbing face) and Lesson 23 R4 (which scalar makes water run along a rock). Reread them before section 4.

## 2. Predict

Notation: a triangle with corners p0, p1, p2, area A, unit normal n̂; e_c the edge opposite corner c, from p_{c+1} to p_{c+2}; φ_c the hat function of corner c (1 at p_c, 0 at the other two corners, linear); h a height, u any function given at the vertices. J X = n̂ × X turns a tangent vector a quarter turn counterclockwise, seen from outside. L, M, w_ij as in Lesson 23 ((L u)_i = Σ_j w_ij (u_j − u_i)). Godot's front faces run clockwise as seen by the camera, so (p1 − p0) × (p2 − p0) points into the rock.

- **P1. The gradient of a piecewise linear function.** (a) On the triangle (0, 0), (1, 0), (0, 1) write φ0, φ1, φ2 and their gradients (Lesson 23 P1(a)). (b) In general, φ_c is 0 along e_c and 1 at p_c. Show that ∇φ_c is perpendicular to e_c, points toward p_c and has length |e_c| / (2A). Conclude ∇φ_c = (n̂ × e_c) / (2A) when the corners run counterclockwise about n̂. Why does `FaceGeometry` compute (c × e_c) / |c|² with c = (p1 − p0) × (p2 − p0), and why does the corner order then not matter? (c) Show that ∇φ0 + ∇φ1 + ∇φ2 = 0. (d) Show that the gradient of u = Σ u_c φ_c is exact for a linear function u(p) = g · p + k: on every face it equals the part of g in the face's plane. (e) In the xz plane with corners q_c, write ∇φ_c with the scalar D = (q1 − q0) × (q2 − q0).
- **P2. Three storages.** (a) The terrain mesh has V 16 641, E 49 408, F 32 768. How many bytes does a field take per face (one `Vector3`, three 32-bit floats), per vertex, and per edge (one 64-bit float)? (b) Show that FACE → EDGE (the mean of X_f · (p_j − p_i) over the edge's faces) gives d0 u for X = ∇u. (c) The Whitney field of edge ij is W_ij = φ_i ∇φ_j − φ_j ∇φ_i. Show that its circulation ∫ W_ij · t ds along ij is 1, and along the other two edges of the face 0. What does the field Σ ω_ij W_ij then reproduce? (d) Why does the flow map interpolate a field per vertex rather than read the field per face?
- **P3. The mesh's gradient against Lesson 01.** (a) The planar gradient of the terrain mesh on a face is the gradient of the plane through three samples of h. At the face's centroid, how should its difference to `HeightField.gradient()` scale with the spacing s? (b) Estimate its size at s = 1 m from the second derivatives of the ripples, R k² with R = 1.4 m and k = 2π/17 m⁻¹ and 2π/23 m⁻¹. (c) `FaceGeometry.gradient()` gives the surface gradient g = ∇_S y, a 3D vector in the face's plane; `HeightFieldMesh.planar_gradients()` gives ∇h = (∂h/∂x, ∂h/∂z). With n = (−h_x, 1, −h_z) / s, s² = 1 + |∇h|², show g = up − (up · n) n, that its horizontal part is ∇h / s², that |g|² = |∇h|² / s², and so ∇h = (g.x, g.z) / (1 − |g|²). (d) Where would you expect the largest error in the direction of the gradient?
- **P4. Discrete exterior calculus (DDG §4.8, §8.1.3).** (a) Why is d1 d0 = 0 (Lesson 23 P1(f))? (b) DDG solves d0ᵀ ⋆1 d0 α = d0ᵀ ⋆1 ω for the exact part and d1 ⋆1⁻¹ d1ᵀ β̃ = d1 ω for the co-exact part, ⋆1 = diag(w_e). On a flat grid split along one diagonal per square (Lesson 23 P1(c)), what is ⋆1 on a diagonal, and what happens to the second system? On the terrain, predict whether some weights are negative. (c) Why does the first system not suffer from negative or zero weights? (Lesson 23 P3(d).) (d) aᵀ ⋆1 b is DDG's inner product of 1-forms. Is it an inner product when some w_e < 0?
- **P5. A decomposition of face fields.** (a) Minimize ‖X − ∇α‖² = Σ_f A_f |X_f − ∇α|_f|² over the vertex values α. Show that the minimizer solves (−L) α = b with b_i = Σ_f A_f X_f · ∇φ_i (−L is the stiffness matrix, Lesson 23 P1(f)). Write the same for J∇ψ. (b) Show that Σ_i b_i = 0 on every component. Why does that let CG solve a system whose matrix has the constants in its kernel? Does the argument survive Lesson 23's Jacobi preconditioner, and does the solution then have mean 0? (c) Show ⟨∇u, J∇v⟩ = Σ_f A_f ∇u · (n̂ × ∇v) = −∮_∂M u dv, the boundary taken counterclockwise about n̂. Conclude that the two parts are orthogonal on a closed mesh, and on the terrain if ψ = 0 on the boundary. (d) Count: a face field holds 2F numbers; the parts ∇α and J∇ψ (α, ψ up to constants) and the harmonic part (dimension 2g) hold (V − 1) + (V − 1) + 2g. For a closed mesh, F = 2V − 4 + 4g. Which is larger, and what must the remainder R = X − ∇α − J∇ψ contain besides the harmonic part? (e) Predict the three shares of ‖X‖² for X = −∇h on the terrain.
- **P6. Streamlines across triangles.** (a) Inside a face the field is one vector d. In barycentric coordinates b (b_c = φ_c at the point), at which rate does b_c change along p + t d? Where does the segment leave the face? (b) At the exit edge, the next face's field can point into that face, back, or along the edge. Show that for d = −∇h the speed along the edge is the same in both faces, and say where water goes when both fields push onto the edge. (c) At a vertex v, water leaves into a face whose field points into the corner wedge, or along a valley edge. Show that for −∇h a vertex has no way out if and only if all its neighbors are higher. (d) On a cone h = r meshed as a grid with the apex at a vertex, does every path reach the apex in finitely many steps?
- **P7. The smoothest field through given arrows (DDG §8.4).** Write the field in a fixed frame, Y = (Y_x, Y_y, Y_z), and minimize Σ_c ∫|∇Y_c|² with Y fixed at chosen vertices. (a) Show that each free vertex satisfies ((−L) Y_c)_i = 0. (b) If every fixed vertex has the same vector, what is the result? (c) In the plane, the harmonic function that is 1 at the origin and 0 at distance R is log(r/R) / log(ρ/R) outside a small circle of radius ρ. Compute its Dirichlet energy and let ρ (the grid spacing) go to 0. What happens to a constraint at a single vertex as the mesh is refined, and what to a constraint on a disk of fixed radius? (d) On a sphere, project a constant vector field onto the tangent planes. Where is it zero, how many zeros, and what are their indices?
- **P8. Critical points and Poincaré–Hopf.** (a) At an interior vertex, walk around the neighbors and mark each lower (−) or higher (+). Show that 0 sign changes mean a minimum or a maximum, 2 a regular point, 4 a saddle. The index is 1 − (changes)/2. (b) On a closed surface the indices of a function add up to χ (DDG §8.3.7 states the same for connections). Predict the sum on the climbing face. (c) The terrain is a disk (χ = 1). Is the sum over its interior vertices 1? When would it be?
- **P9. Accumulation.** (a) Every vertex sends its area and everything it received to its steepest lower neighbor. In which order can the sums be formed in one pass without sorting the vertices by height? (b) What do the upstream areas of all sinks and outlets add up to?
- **P10. The flow map's bytes.** (a) The common encoding 0.5 + 0.5 x in 8 bits puts x = 0 at byte 127.5. What does that do to still water? Propose an 8-bit encoding in which still water is exact. (b) With `max_slope` 1, what is the step between two representable slopes? At a slope of 0.05, about how many degrees separate two representable directions? (c) Why a logarithm in the blue channel?

## 3. Read

### 3.1 Geometry of a face: `face_geometry.gd`

Read the header: the hat function, ∇u = Σ u_c ∇φ_c, and the formula of P1(b). `_compute()` works in 64-bit copies of the corners: c = (p1 − p0) × (p2 − p0), |c| = 2A, the outward normal −c / |c| (Godot's clockwise order; Lesson 22's Q/A), and per corner (c × e_c) / |c|². Read the Q/A on why the orientation does not matter. The vertex normals and barycentric vertex areas are summed in the same loop.

Then the operators: `gradient(u)` (one vector per face); `rotated(X)` (n̂ × X); `gradient_rhs(X)`, the b of P5(a); `rotated_rhs(X)` (read the Q/A: one rotation of X instead of three of the hat gradients); `divergence()` and `curl()` with their signs (outflow and counterclockwise circulation positive; for X = ∇u, div X = L u); `inner_product()` (Σ A_f X_f · Y_f); `barycentric()` and `point()`.

### 3.2 Storage: `tangent_field.gd`

The header lists the three storages and the five conversions. Read `_faces_to_edges()` (the orientation of an edge is that of `edge_halfedge`), `_whitney()` (read the Q/A of `_edges_to_faces()`; P2(c)), `_faces_to_vertices()` (area-weighted, then projected onto the vertex's tangent plane: the mean of vectors in different planes has a normal part), `_vertices_to_faces()` and `_vertices_to_edges()`. `sample(f, b)` evaluates any storage at a point of a face. `downhill(geo, u)` is the field of this lesson: −∇u per face.

### 3.3 Forms: `discrete_forms.gd`

The header is DDG §4.8.3–4.8.4 in five lines. `d0`, `d1`, their transposes, and `edge_sign(h)` (+1 where halfedge h runs along its edge's orientation). `star1()` returns Lesson 22's cotan weights; read its Q/A (P4(b)). `weighted_product()` and `multiply()` are the two array operations the 1-form route of §3.6 needs.

### 3.4 The terrain as a mesh: `height_field_mesh.gd`

`build()` samples `HeightField.height()` on the Terrain's grid with the Terrain's triangles (the same vertex order, the same diagonal; Lesson 01 section 3.2), and builds a `HalfedgeMesh` without a weld. `locate(x, z)` finds the triangle and the barycentric coordinates by division (read the Q/A). `planar_gradients()` is P1(e) in code; read the Q/A on the surface gradient (P3(c)). `vertex_average()` and `analytic_error()` (mean and largest |difference|, mean and largest angle) complete it.

### 3.5 Paths: `streamline_tracer.gd` and `critical_points.gd`

Read the header's three cases at an edge and the rule at a vertex. `_run()` is a loop over two states, "in face f at b" and "at vertex v". In a face: the rates ∇φ_c · d, the exit corner (read the Q/A), the new point, the arrival at a corner, the twin edge, and then either the next face (its field points into it) or the valley slide to one end of the edge. At a vertex: `_way_out()` (read its two Q/A: the corner wedge, and why a boundary vertex stops). The stop callable is how `SurfaceFlow` ends a path on a rock (section 3.9). `Streamline` records the points, the normals for drawing, the reason and the length.

`critical_points.gd` is P8 in thirty lines: the sign changes around the link, the index, the census. Read the header's tie rule: equal heights are ordered by the vertex index, so that "lower" is a total order. `FlowAccumulation` uses the same `is_lower()`.

### 3.6 The decomposition: `hodge_decomposition.gd`

Read the header's three lines (the two Poisson solves and the rest), the paragraph on least squares and orthogonality (P5(a), (c)), and the paragraph on what R is (P5(d)). `_decompose()`: step 1 solves for α with natural boundary conditions and removes its mean (read the Q/A of `_without_mean()`: a packed array passed to a function is shared with the caller); step 2 solves for ψ with ψ = 0 on the boundary (read the Q/A: why from X and not from X − ∇α); step 3 forms R and the norms and inner products. `largest_overlap()` measures orthogonality against ‖X‖² (read the Q/A). `recomposition_error()` recomputes ∇α and J∇ψ from the stored potentials and checks X = ∇α + J∇ψ + R.

`exact_potential_of_form()` is DDG's first system for a 1-form: d0ᵀ ⋆1 d0 α = d0ᵀ ⋆1 ω, with d0ᵀ ⋆1 d0 = −L. `solve_stiffness()` is the one solver of the lesson: (−L) x = b with optional fixed vertices, in the symmetric form of Lesson 23's Dirichlet solve; read its Q/A on singular systems (P5(b)).

### 3.7 Design: `field_design.gd`

Read the header and its two Q/A: when "smooth in a fixed frame" is smooth on the surface, and why disks (P7(c)). `smoothest()` marks the vertices within `radius` of each point (the nearest point wins where disks overlap; a disk smaller than the spacing still pins its nearest vertex), solves three Dirichlet problems with `solve_stiffness()` (an axis whose values are all zero needs no iteration), and projects. `Result.disk_sizes` reports how many vertices each disk caught.

### 3.8 Accumulation and the flow map: `flow_accumulation.gd`, `flow_map.gd`

`FlowAccumulation` follows its header's three steps; read the Q/A of step 3 (P9(a)). `FlowMap`'s header is the contract with Lesson 25: the layout (which texel covers which (x, z)), the encoding of R, G, B, A, and the decoding in a shader. `build()` locates the triangle under each texel center, interpolates the per-vertex −∇h and the upstream area, and writes bytes with `Image.create_from_data()`, so that no rounding of `set_pixel()` intervenes.

### 3.9 Display and the node: `field_display.gd`, `surface_flow.gd`

`FieldDisplay`: read the Q/A on `MultiMesh` and the Q/A of `arrows()` (one transform per arrow: direction, normal, their cross product, times the length). `ribbons()` offsets each point along its normal (`path_lift`) and sideways by half the width.

`SurfaceFlow`'s header lists how it relates to the other nodes. `_process()` waits until every rock shows a mesh, then `_start()` collects on the main thread what the task needs (the height field, the transforms, the rock meshes from Lesson 21's cache, the rocks' names) and starts `_work()` (read its Q/A). `_work()` runs the stages whose times the `timings` dictionary keeps: the terrain field and its comparison with Lesson 01, accumulation and the flow map, the seed census (`_census()`), the rock fields (`_prepare_rock()`: the height is each vertex's world y), the springs, the wind (`_design_wind()`). Read `_rock_stop()` and its Q/A, and `trace_rock()`: a path that stops on a rock goes on over the terrain from the point where it stopped. `_finish()` builds the meshes on the main thread. `drop_water()` uses `HalfedgeInspector.pick()` (Lesson 21). `_exit_tree()` waits for the task and breaks a reference cycle (read the Q/A).

### 3.10 The root, the scene, the tests, the tools

`src/lessons/flow_on_surfaces.gd` turns the camera south from the top of the mound, maps **Space** to `cycle_view()` and **Shift+Space** to `drop_water()` (read the Q/A), hides `FlowLabel` (read the Q/A) and writes `describe()` into `HUD/WaterLabel`. The scene is the Lesson 23 scene with the root renamed `FlowOnSurfacesLesson` and its script replaced, `start_pitch_degrees` −28 (Lesson 23: 8), the player at (0.5, ·, 4), and two new nodes: `SurfaceFlow` (terrain `../Terrain`, rocks `[../Rocks/Boulders, ../ClimbFace]`, inspector `../Halfedges`, ten terrain springs between z = 9 and z = 23 south of the summit, three rock springs above the perched stone, the split boulder and the climbing face, five wind arrows) and `HUD/WaterLabel`.

`test_24_surface_fields.gd` checks: the hat gradients (sum 0, a unit step along each altitude); the gradient of a linear function on a jittered flat grid and on the icosphere (the tangential part); d1 d0 = 0; d0ᵀ ⋆1 d0 = −L and the two right-hand sides equal to −L u; FACE → EDGE → FACE of a gradient; a constant field through the vertex storage; on a torus a known field ∇α0 + J∇ψ0 + ½h0 decomposed back into its parts, orthogonal, and DDG's 1-form system returning α0; −∇h of a disk all exact; a smooth field on the icosphere with a small remainder; cone, bowl, tilted plane, flat plane and V-shaped valley paths; the critical points of the icosphere and a tilted torus; the bowl's accumulation; the flow map encoding (round trip, zero, clamping, a tilted plane, the blue channel); the design (constant, kept constraints, tangent).

`test_24_flow_scene.gd` runs the scene: the wiring, the worker thread, the terrain mesh against the Terrain's vertices and Lesson 01's gradient, the census against the minima and the accumulation, the paths on the terrain and from the rocks, χ of the closed rock components, the flow map against Lesson 01's −∇h, the wind's decomposition, the views, Shift+Space, the HUD, the input map with the bindings of Lessons 15–23, and that the Lesson 23 scene has no `SurfaceFlow`. Its `run/main_scene` check moved to `test_25_water_scene.gd` when Lesson 25 became the newest lesson.

`tools/surface_flow.sh [gradient|weights|census|rocks|hodge|design|all]` prints the measurements of O6–O8 (about 40 s for all). `tools/bake_flow_map.sh <out.png> [size] [vertices] [field.tres] [max_slope] [meters]` writes the flow map to a file (E9); the PNG does not record `max_slope` or the terrain size, so the bake must use the node's `max_slope` and the Terrain's `size_meters`.

Lesson 25 reads `SurfaceFlow.flow_map` (an `Image`) or `flow_map_texture`, with the encoding of `flow_map.gd`'s header, and the sinks (`sink_counts`, `accumulation.sinks`) for ponds.

## 4. Run and observe

Open `scenes/lessons/24_flow_on_surfaces.tscn` and press Cmd+R. The player stands on top of the mound; the camera looks south, down the slope, toward the two piles.

The crosshair of Lesson 21 is shown only while **-** (Lesson 21's view) or **`** (Lesson 22's map) is on; **Shift+Space** aims at its place above the screen center either way. The labels of those two keys, `MeshLabel` and `CurvatureLabel`, sit at the top right and overlap `WaterLabel` (by up to 425 × 165 px). The later label's text is drawn over theirs, and neither can be read: turn the view off before reading `WaterLabel`.

- **O1. The start.** Watch `WaterLabel` until the computation ends. How long after the scene starts? Does the frame time on `LightLabel` jump while the task runs? Read the line with the difference to Lesson 01 and compare with P3(b). Read the census line and the line of minima: how many seeds end in a sink, how many leave the map, how many sinks do they reach?
- **O2. Arrows.** Press **Space** once. Follow a few arrows from a ridge to the pit below. Where are the arrows longest (yellow)? On the rocks, where are the arrows dark, where bright? Compare the arrows near a pit with P6(c).
- **O3. The census.** Press **Space** again. Every seed's path ends in a colored marker or at the edge of the map. Do several sinks lie in a lattice, and what in Lesson 01's height field makes it? Compare the number of sinks on the HUD with the number of minima: why can a minimum receive no seed?
- **O4. Your own water.** Return to the first view (**Space** four more times). Press **-** to show the crosshair, aim it at the terrain and press **Shift+Space**; then at the top of the boulders and of the climbing face (walk there). Press **-** twice more to turn the view off, and read the "last" line: where does the water leave a rock, and why? Compare with P8(b): how many minima has the climbing face, and what lies at each?
- **O5. Wind.** Press **Space** to the wind view and once more to its parts. Where are the five arrows, and how far do the white markers reach around each? Where does the blue (exact) part point away from a region, where toward it? Where does the orange part circle? Read the shares on the HUD and compare with P5(d).
- **O6. The gradient, measured.** Run `tools/surface_flow.sh gradient`. Compare the mean and largest difference at 17 to 257 vertices per side with P3(a); read the line on the relation of P3(c) and the line on large angle errors (P3(d)).
- **O7. Weights and decompositions.** Run `tools/surface_flow.sh weights` and `tools/surface_flow.sh hodge`. Check P4(b) against the weights. For the torus, the icosphere, the terrain and the wind, compare the shares with P5(e) and with what you expect of a harmonic field on a torus and on a sphere. How does the remainder change from 17 to 65 vertices per side? Read the divergence and curl of R at interior vertices.
- **O8. Rocks and design.** Run `tools/surface_flow.sh rocks` and `tools/surface_flow.sh design`. Check P8(b) per component of the pile and on the climbing face; compare the two detach thresholds. In the design lines, compare the Dirichlet energy of single-vertex and disk constraints at 4, 2 and 1 m with P7(c).

## 5. Tweak

Restore each change after the observation. `SurfaceFlow` computes once, at the start: change its exports in the Inspector of the scene and run again (Cmd+R).

- **T1. No dripping.** Set **Detach Normal Y** to −1. Where does rock water go now? Is that more or less plausible on the overhangs of the boulders?
- **T2. More seeds.** Set **Seed Spacing** to 2. How many seeds, sinks, boundary exits? Does every minimum receive water now?
- **T3. A coarser mesh.** Set **Vertices Per Side** to 65. How do the difference to Lesson 01, the number of minima and the census change? Look at the ribbons where the terrain is curved: why do they now cut into the drawn ground in places?
- **T4. Point constraints.** Set **Wind Radius** to 0 (each arrow pins one vertex). Compare the wind view and the shares with the default. Then try 12.
- **T5. A smaller encoding range.** Set **Max Slope** to 0.25. How many texels of the flow map are clamped? What does Lesson 25 lose by that, and what does it gain at small slopes?
- **T6. A finer design grid.** Set **Design Vertices Per Side** to 65. How do the shares, the computation time on the HUD and the remainder change?
- **T7. A terrain without ripples.** In `data/terrain/sandbox_height_field.tres`, set **Ripple Amplitude** to 0 (every scene shares this file; restore it). How many minima, maxima and saddles remain, and where does the water go? Compute the sum of indices.

## 6. Exercises

- **E1 ★ Arrows per vertex.** Add a view that draws `terrain_field.to_vertices()` at the vertices of a coarse sub-grid next to the face arrows. Where do the two differ most, and why there?
- **E2 ★ Travel time.** Water on a slope runs at a speed that grows with the slope; take v = c |∇h| with c = 2 m/s. Integrate the travel time along each spring's path (`Streamline.points` and the face of each segment) and print it on the HUD. Which spring's water arrives first?
- **E3 ★ Streamlines of the wind.** Trace the wind field and its two parts from the census seeds. Which part has closed orbits (reasons STEPS or CYCLE), and which has sinks and sources? Relate to Exercise 8.6 of DDG.
- **E4 ★★ DDG's co-exact system.** Implement d1 ⋆1⁻¹ d1ᵀ β̃ = d1 ω (DDG §8.1.3) with `SparseMatrix.Triplets` on a mesh with only positive weights (an icosphere; check), solve it with `ConjugateGradient`, and compare δβ with this lesson's J∇ψ for a field sampled on the icosphere. Then try it on the terrain mesh, and report what CG does.
- **E5 ★★ Fill the pits.** Water that reaches a sink fills the pit until it overflows at the lowest saddle around it. Implement a priority-flood fill of the terrain's vertex heights (a priority queue keyed by height, started from the boundary), trace again on the filled surface, and write the fill depth into the alpha channel of the flow map as a pond mask for Lesson 25. How many seeds reach the boundary now?
- **E6 ★★★ An exact discrete decomposition.** Following Polthier and Preuss (2003), replace the vertex potential ψ by a potential on edge midpoints (Crouzeix–Raviart functions: linear on each face, continuous only at edge midpoints), assemble its stiffness matrix with `SparseMatrix.Triplets`, and decompose the wind field again. Is the remainder now zero on the terrain (a disk) up to the solver's tolerance? On the torus, is it the harmonic field?
- **E7 ★★ Biharmonic design.** Replace the Dirichlet energy of `FieldDesign` by ∫|ΔY_c|² (the matrix L M⁻¹ L), so that single-vertex constraints keep their influence under refinement. Compare the energy table of O8 for both energies.
- **E8 ★★★ Trivial connections.** Implement DDG §8.4 on the climbing face (genus 0): the angle defects K from Lesson 22, singularity indices k summing to χ = 2, the coexact potential from Δβ̃ = −K + 2πk, and a unit direction field per face transported across edges by the resulting connection. Place the two singularities at the top and the bottom of the face, and compare with the projected constant field of P7(d).
- **E9 ★ A baked flow map.** Run `tools/bake_flow_map.sh game/assets/textures/tex_flow_map.png`, set its import to Lossless, no mipmaps, Detect 3D disabled, and assign it to **Baked Flow Map** in a scratch copy of the scene. Check, in a script, that `flow_map` equals the generated image byte for byte, and measure what the node saves at load.

## 7. Reflect

- **R1.** Lesson 25 makes water flow along −∇h with a flow-map shader. Which channels of the map does it need for scrolling normals, and which for foam? Where should ponds go, and what does the census say about how many there will be on this terrain?
- **R2.** Lesson 27 drives plants and audio by one wind field. Would you design that field as here (arrows and harmonic interpolation), take only its co-exact part (divergence-free: air neither appears nor vanishes), or animate it? What would the decomposition tell a listener?
- **R3.** Lesson 26 places plants. Which quantities of this lesson (accumulated flow, slope, distance to a path, sinks) would decide where grass, scrub and bare rock go?
- **R4.** The rocks' water drips from overhangs. Lesson 15 climbs those rocks. Which holds would be wet, and how would you find them from the paths?
- **R5.** Lesson 28 maps game state to music. The census gives 80 basins of different sizes; a seed's path is a sequence of descending heights. How would you hear a path, and how a basin?
- **R6.** Lesson 31 builds editor tools. What would an editor for the wind arrows or the springs look like, and which parts of `SurfaceFlow` would then run in the editor (`@tool`)?

## 8. Answers

<details><summary>P1</summary>

(a) φ0 = 1 − x − y, φ1 = x, φ2 = y; gradients (−1, −1), (1, 0), (0, 1).

(b) φ_c is constant (0) along e_c, so its gradient has no component along e_c; within the face's plane it is perpendicular to e_c. φ_c grows from 0 to 1 over the altitude from e_c to p_c, of length 2A / |e_c|, so |∇φ_c| = |e_c| / (2A), pointing toward p_c. n̂ × e_c is perpendicular to e_c, in the plane, of length |e_c|; with the corners counterclockwise about n̂ it points into the face, toward p_c. With c = (p1 − p0) × (p2 − p0) = 2A n̂ for counterclockwise corners, (c × e_c) / |c|² = (2A n̂ × e_c) / (4A²) = (n̂ × e_c) / (2A). If the corners are listed in the other order, c flips sign and so does each e_c; the product is unchanged.

(c) Σ (n̂ × e_c) / (2A) = n̂ × (e0 + e1 + e2) / (2A) = 0, since the three edges of a closed triangle add up to zero.

(d) Σ_c φ_c = 1 and Σ_c φ_c p_c = p on the face (the interpolation reproduces linear functions). Then Σ_c (g · p_c + k) φ_c = g · p + k, whose gradient in the plane is the tangential part of g. Measured: largest error 1.4 × 10⁻⁶ on a jittered flat grid and 7.4 × 10⁻⁷ on the icosphere n = 2 (test), the rounding of the 32-bit positions.

(e) ∇φ_c = (q_{c+1}.y − q_{c+2}.y, q_{c+2}.x − q_{c+1}.x) / D (y of a `Vector2` holding z). For (0, 0), (1, 0), (0, 1): D = 1 and the three vectors of (a).
</details>

<details><summary>P2</summary>

(a) 12 · 32 768 = 393 216 bytes per face; 12 · 16 641 = 199 692 bytes per vertex; 8 · 49 408 = 395 264 bytes per edge.

(b) Along the edge from p_i to p_j, the function Σ u_c φ_c of either face is linear with end values u_i and u_j, so ∇u_f · (p_j − p_i) = u_j − u_i on both sides; their mean is the same. Measured: largest difference 6.2 × 10⁻⁸ on the icosphere (test).

(c) On edge ij, φ_i = 1 − s and φ_j = s; ∇φ_j · (p_j − p_i) = 1 and ∇φ_i · (p_j − p_i) = −1, so the circulation is ∫₀¹ ((1 − s) + s) ds = 1. On edge jk, φ_i = 0 and ∇φ_i · (p_k − p_j) = 0 (φ_i is constant along jk): 0. On edge ki, φ_j = 0 and ∇φ_j · (p_i − p_k) = 0: 0. So Σ ω_ij W_ij has circulation ω on every edge: it reproduces the 1-form. For ω = d0 u it is ∇u (measured 4.8 × 10⁻⁷, test).

(d) A face field jumps across every edge; a texel-sized sample then shows the triangles as patches of different direction, and the shader of Lesson 25 would draw seams along the grid's diagonals. The vertex field interpolated in each triangle is continuous.
</details>

<details><summary>P3</summary>

(a) First order. Expand h to second order about a corner: h = ½ a x² + b x z + ½ c z² plus a linear part, with a = h_xx, b = h_xz, c = h_zz. The linear part is reproduced (P1(d)), so only the quadratic part makes a difference. On the Terrain's triangle (0, 0), (s, 0), (s, s) the samples are 0, ½ a s² and ½ (a + 2b + c) s², so the plane through them has slope a s / 2 along x and (b + c/2) s along z. The true gradient at the centroid (2s/3, s/3) is (2as/3 + bs/3, 2bs/3 + cs/3). The difference is s (−a/6 − b/3, b/3 + c/6); on the other triangle (0, 0), (s, s), (0, s), with centroid (s/3, 2s/3), it is s (a/6 + b/3, −b/3 − c/6). Halving s halves it. Measured (O6): mean 0.249, 0.138, 0.068, 0.034, 0.017 at s = 8, 4, 2, 1, 0.5 m; largest 0.395, 0.261, 0.141, 0.072, 0.036.

(b) The ripples R sin(k_x x) cos(k_z z), with k_x = 2π/23 m⁻¹ and k_z = 2π/17 m⁻¹, have |h_xx| ≤ R k_x² = 0.104 m⁻¹, |h_xz| ≤ R k_x k_z = 0.141 m⁻¹ and |h_zz| ≤ R k_z² = 0.191 m⁻¹ (the mound adds about 12/22² = 0.025 m⁻¹). At s = 1 m the two components of the difference are at most 0.104/6 + 0.141/3 = 0.064 and 0.141/3 + 0.191/6 = 0.079: about 0.08 for the largest error. The formula of (a) with the analytic second derivatives at every centroid gives a mean of 0.034 and a largest value of 0.072 over the 32 768 faces. Measured: mean 0.034, largest 0.072.

(c) up · n = 1 / s, so g = up − n / s = (h_x / s², 1 − 1/s², h_z / s²). Its horizontal part is ∇h / s². |g|² = |∇h|² / s⁴ + (|∇h|² / s²)² = |∇h|² (1 + |∇h|²) / s⁴ = |∇h|² / s², so 1 − |g|² = 1 / s² and ∇h = (g.x, g.z) s² = (g.x, g.z) / (1 − |g|²). Measured on all 32 768 faces of the terrain: largest difference 1.1 × 10⁻⁶ (O6).

(d) Where |∇h| is small: near the minima, maxima and saddles, the same absolute error turns the direction by a large angle. Measured at 1 m: mean angle 5.2°, largest 179°, 526 faces with |∇h| > 0.02 off by more than 30°. The largest absolute difference sits at (−0.3, 4.3) on the summit's southern shoulder, where ripples and mound curve most.
</details>

<details><summary>P4</summary>

(a) (d1 d0 u)_f sums u_tip − u_origin around the face; each vertex enters once as a tip and once as an origin.

(b) A diagonal lies opposite two right angles: w = ½(cot 90° + cot 90°) = 0. ⋆1⁻¹ divides by zero; the second system is not defined. Measured (O7): on a flat grid of the terrain's layout, 16 384 of 48 896 interior weights are 0 (all diagonals). On the terrain the diagonals tilt with the ground: 7684 weights (15.7 %) are negative, 559 have |w| < 10⁻³, the smallest |w| is 2.0 × 10⁻⁶. On the rocks 16–18 % are negative (Lesson 22).

(c) d0ᵀ ⋆1 d0 = −L, and −uᵀLu = ∫|∇u|² ≥ 0 for the piecewise linear u, whatever the signs of single weights (Lesson 23 P3(d)).

(d) No: for a 1-form that is nonzero only on an edge with w < 0, aᵀ ⋆1 a < 0. "Orthogonal" in this product means nothing there. `HodgeDecomposition` measures orthogonality in Σ A_f X_f · Y_f, which is positive.
</details>

<details><summary>P5</summary>

(a) d/dα_i Σ_f A_f |X_f − Σ_j α_j ∇φ_j|² = −2 Σ_f A_f (X_f − ∇α) · ∇φ_i = 0, so Σ_j (Σ_f A_f ∇φ_j · ∇φ_i) α_j = Σ_f A_f X_f · ∇φ_i. The matrix is the stiffness matrix ⟨∇φ_i, ∇φ_j⟩ = −L. For J∇ψ the matrix is ⟨J∇φ_i, J∇φ_j⟩ = −L (J is a rotation in each face) and the right-hand side c_i = Σ_f A_f X_f · J∇φ_i. Measured: Σ A_f J∇w · J∇φ_i = −(L w)_i to 1.9 × 10⁻⁷ (test).

(b) Σ_i b_i = Σ_f A_f X_f · (Σ_c ∇φ_c) = 0 per face. The kernel of A = −L is the constants on each component; b is orthogonal to it, so b lies in the range of the symmetric matrix, and A x = b has solutions, unique up to a constant per component. Plain CG started from x = 0 builds its iterates from b, Ab, A²b, …, all in the range, and converges as on a positive definite matrix. `solve_stiffness()` runs Lesson 23's Jacobi-preconditioned CG, whose iterates are built from D⁻¹b, (D⁻¹A) D⁻¹b, … (D the diagonal of A); these are not orthogonal to the constants. The same argument holds after a change of variables: preconditioned CG is plain CG on Â = D^(−1/2) A D^(−1/2) with right-hand side b̂ = D^(−1/2) b and unknown x̂ = D^(1/2) x. The kernel of Â is spanned by D^(1/2) 1, and b̂ · D^(1/2) 1 = Σ_i b_i = 0, so b̂ lies in the range of Â and CG converges. Translated back, the iterates satisfy Σ_i D_ii x_i = 0, not Σ_i x_i = 0: the computed x is a solution plus a constant, which `_without_mean()` replaces by the area-weighted mean 0. Measured for X = −∇h on the terrain at 33 vertices per side (`tools/surface_flow.sh hodge`, line "preconditioned CG"): after 1, 2, 5 and 20 iterations Σ x_i = 2.1, 3.2, 28.9, 140.7, while |Σ D_ii x_i| ≤ 2 × 10⁻¹².

(c) In each face, ∇u · (n̂ × ∇v) = n̂ · (∇v × ∇u) = −n̂ · (∇u × ∇v) (the scalar triple product), and n̂ · (∇u × ∇v) is du ∧ dv evaluated on an oriented basis e1, e2 of the face (e1 × e2 = n̂). So A_f ∇u · (n̂ × ∇v) = −∫_f du ∧ dv = −∫_f d(u dv), which by Stokes is −∮ u dv around the face, counterclockwise about n̂. Summed over faces, each interior edge appears twice with opposite directions and the same values of u and v along it: those terms cancel, and −∮_∂M u dv over the boundary is left. Check in the plane with n̂ = +y, u = x, v = z: J∇z = ŷ × ẑ = x̂, so ⟨∇x, J∇z⟩ = +area, while ∮ x dz counterclockwise about +y is −area. On a closed mesh the boundary term is 0; with ψ = 0 at every boundary vertex, dψ = 0 along every boundary edge, and it is 0 again. Measured overlap |⟨a, b⟩| / ‖X‖²: 7.9 × 10⁻¹⁰ on the torus, 1.5 × 10⁻¹⁰ on a disk (test), 1.6 × 10⁻¹⁰ for the scene's wind.

(d) 2F = 4V − 8 + 8g against 2V − 2 + 2g: the face fields have 2V − 6 + 6g more dimensions. R holds the harmonic part and, besides it, a part that no vertex potential can produce: R is orthogonal to every ∇α and every J∇ψ (divergence- and curl-free in the weak sense: measured |div R| ≤ 1.3 × 10⁻⁶ and |curl R| ≤ 3.3 × 10⁻⁶ at interior vertices of the 33 grid, O7) without being harmonic in the smooth sense. For a smooth field it shrinks with the mesh: icosphere 2.7 × 10⁻⁵, 1.0 × 10⁻⁵, 3 × 10⁻⁶ of ‖X‖² at n = 2, 3, 4; wind on the terrain 0.38 %, 0.12 %, 0.038 % at 17, 33, 65 vertices per side, a factor of about 3 per halving.

(e) −∇h is a gradient: exact share 1, co-exact and remainder 0 up to round-off. Measured: 1.000000, 0.000000, 0.000000 on the terrain at 33 and 65 vertices per side (O7), 6.6 × 10⁻¹⁶ and 7.4 × 10⁻¹⁶ for the parts on a test disk.
</details>

<details><summary>P6</summary>

(a) b_c changes at the rate ∇φ_c · d. The segment leaves where the first decreasing coordinate reaches 0: t = min over c with ∇φ_c · d < 0 of b_c / (−∇φ_c · d), on the edge opposite that corner.

(b) Along the edge, the piecewise linear h has the same end values in both faces, so ∇h_f · u = ∇h_g · u = (h_end − h_start) / |e|. When both fields push onto the edge, the water cannot enter either face; it moves along the edge at that common speed to the lower end. Measured: a V-shaped valley h = |x| + 0.2z: the path reaches the floor x = 0 and slides to (0, −6), the low end (test).

(c) If all neighbors are higher, h is larger on every edge out of v and, being linear on each face, on every direction into each face: no field points out of v and no edge descends. If some neighbor w is lower, consider the faces at v: on each, −∇h points into the wedge, or across one of its edges; going around v, the descending directions form a nonempty set, bounded by edges or contained in a wedge, and the rule finds the steepest. Measured: in the scene every sink reached is one of the 80 minima (test).

(d) Yes, on the test's grid: of 115 seeds on a 20 × 20 grid, all end in the SINK at the center vertex, as on a bowl h = 0.1 r² (test). A path that reaches the corner of a face (two barycentric coordinates zero) passes to the vertex rule; a path that slides along a valley edge reaches its end vertex in one step. A path that crossed the edges around a sink ever closer without reaching it would need infinitely many steps; `max_steps` (5000) bounds that case, and the census of the scene has none (no reason STEPS).
</details>

<details><summary>P7</summary>

(a) Σ_c ∫|∇Y_c|² = −Σ_c Y_cᵀ L Y_c, a quadratic in the free values with the gradient −2 (L Y_c)_i at free vertex i. Setting it to zero gives ((−L) Y_c)_i = 0: each component is discrete harmonic.

(b) The constant field: it satisfies the constraints and has energy 0, the least possible. Measured: largest deviation 0 (test).

(c) |∇u| = 1 / (r |log(ρ/R)|), so ∫|∇u|² = 2π ∫_ρ^R dr / (r log²(ρ/R)) = 2π / log(R/ρ). As ρ → 0 this goes to 0: the cheapest field takes the pinned value only at the point and is almost the far value everywhere else. A disk of fixed radius has a fixed energy. Measured on a flat 128 m square, two arrows (O8): single vertices 24.6, 21.0, 18.4 at 4, 2, 1 m (falling as 1 / log(R/ρ), with R of the order of the domain: the ratios 24.6/21.0 and 21.0/18.4 both give R ≈ 240 m); the field 8 m from an arrow (2.74, 1.26), (2.62, 1.38), (2.54, 1.46) drifts toward the middle value (2, 2). Disks of 6 m: 45.9, 47.6, 48.3, and the field there settles at (3.53, 0.47).

(d) At the two points where the vector is normal to the sphere. Both have index +1 (a source and a sink of the projected field), Σ = 2 = χ: a tangent field on a sphere without zeros does not exist (the hairy ball theorem).
</details>

<details><summary>P8</summary>

(a) No change: all neighbors on one side, a minimum (all higher) or a maximum (all lower). Two changes: one lower arc and one higher arc, the surface passes through v like a slope. Four: two lower and two higher arcs alternate, a saddle. Index 1 − k/2: +1, 0, −1, and −2 for a monkey saddle.

(b) 2. Measured: the climbing face has 3 minima (at its buried bottom, O4), 3 maxima and 4 saddles: 3 + 3 − 4 = 2. On the pile, the closed component (the tor with its perched stone) has 1 minimum and 1 maximum (Σ 2); the two halves of the split boulder, with seven boundary loops each, give Σ 2 and 1 over their interior vertices (O8).

(c) No. Measured: 80 minima, 83 maxima, 160 saddles at 129 vertices per side, Σ 3; at 65: 74, 78, 150, Σ 2. Poincaré–Hopf for a surface with boundary needs the field to point outward (or inward) along the whole boundary. Here water enters and leaves the square across its edges. A dome (Lesson 01's mound alone) gives one maximum and Σ 1 = χ; without the ripples the terrain keeps one maximum and one saddle, Σ 0 (T7), because the tilt makes water cross the boundary inward on one side.
</details>

<details><summary>P9</summary>

(a) A vertex's sum is final once every vertex draining into it is done. Counting incoming links and starting from the vertices with none (ridges, peaks), each finished vertex hands its sum on and lowers the count of its downstream neighbor; when that count reaches 0, the neighbor is ready. The links never form a cycle (each goes to a lower vertex in the order of `is_lower()`), so every vertex becomes ready once.

(b) The total area: each vertex's area travels down a chain that ends at a sink or an outlet. Measured: 80 sinks hold 16 398 m², 8 outlets 1021 m², together 17 419 m², the surface area (larger than 128² = 16 384 m² because the ground slopes). The largest basin, 395 m², drains to (−31, −18), the sink that also collects the most seeds.
</details>

<details><summary>P10</summary>

(a) Byte 127 decodes to −0.0039 and 128 to +0.0039 (times the range): still water drifts in one direction. An encoding with an odd number of steps puts zero on a byte: `FlowMap` uses 128 + round(127 x), so byte 128 decodes to 0, the range is ±127 steps, and byte 0 is never written (1 to 255).

(b) max_slope / 127 = 0.0079 m per m. At a slope of 0.05 two neighboring representable vectors are about 0.0079 / 0.05 = 0.16 rad = 9° apart. The round trip of 1000 random vectors stays within half a step, 0.0039 (test). Against Lesson 01's −∇h the decoded map differs by 0.021 on average, 0.042 at most (O6, census lines): the mesh's own error (P3), not the bytes.

(c) The upstream area spans from one vertex cell (1 m²) to a basin of 395 m², and along a path it grows by addition. In 8 linear bits, every hillside vertex would read 0 or 1; the logarithm spreads small and large areas over the 256 steps.
</details>

<details><summary>O1</summary>

Headless, the computation ends about 5.5 s after the scene starts: the earlier lessons' meshes take the first 4 s, then the task runs 1.2 s (terrain field 0.35 s, accumulation and flow map 0.15 s, census 0.08 s, rock fields 0.17–0.19 s, springs 0.01 s, wind and Hodge 0.45 s; `timings`), and the meshes for drawing take 22–24 ms on the main thread. The longest frame meanwhile is 47 ms headless.

HUD: difference to Lesson 01 mean 0.0339, max 0.0718, angle mean 5.18°, max 179.1° (P3); 80 minima, 83 maxima, 160 saddles, Σ index 3 (P8(c)); 1024 seeds, 944 in 79 sinks, 80 off the map, most 24 at (−31, −18). The springs' paths are 1 to 16 m long and all end in a sink: the ripples' pits lie a few meters apart.
</details>

<details><summary>O2</summary>

The longest arrows lie where a ripple's flank and the mound's slope add: the steepest face, |∇h| = 0.85 (40°), is at (5.7, 21.3), on the slope in front of the camera, north of the piles. Short dark arrows sit in the pits and on the ridges. Near a pit the arrows of the faces around it point toward the pit's vertex (P6(c)). On the rocks every arrow has the same length; the color is |∇_S h|, the sine of the slope: dark on the tops, bright on the walls.
</details>

<details><summary>O3</summary>

The sinks form a lattice: the ripples are sin(kx x) cos(kz z) with wavelengths 23 and 17 m, and their troughs lie on a grid tilted and shifted by the mound and the tilt. With seeds every 4 m, 79 of the 80 minima receive water; the basin of the remaining one contains no point of the 4 m seed grid. With seeds every 2 m all 80 receive water (T2). The census counts seeds, not area; one of the two sinks with 24 seeds, at (−31, −18), is also the largest basin of `FlowAccumulation` (395 m²).
</details>

<details><summary>O4</summary>

On the terrain the drop ends in the nearest pit downhill (the test's drop: "Terrain → sink"). On the rocks most water drips: measured from 496 starting vertices of the boulders above the ground, 477 drip, 14 reach the ground, 4 end in a pit of the rock, 1 at the cut boundary; on the climbing face 294 of 852 drip and 558 reach the ground (O8). The three rock springs of the scene all drip and continue over the terrain into a pit. The climbing face has 3 minima, at (4.2, 47.9), (6.8, 47.1) and (4.7, 47.1), all at y ≈ −0.45 m: the bottom of the rock, buried under the terrain. No water on the visible face ends in a pit of its own; it reaches the ground or drips.
</details>

<details><summary>O5</summary>

The arrows are at (−45, −20), (45, −20), (0, 45), (−40, 40) and (25, 20); the disks of 6 m catch 7, 7, 7, 9 and 7 vertices of the 4 m grid (37 in all). The exact part is ∇α: it runs uphill in α, from α's lowest value at the northwest corner (−64, −64) toward its highest at (64, −24), a broad west-to-east flow like the two western arrows. The co-exact part J∇ψ circles around the maximum of ψ at (8, 12), close to the player's start; ψ is 0 on the boundary, so the orange arrows run along the edges of the map, not across them. Shares: exact 74.9 %, co-exact 25.0 %, remainder 0.12 %, overlap 1.6 × 10⁻¹⁰.
</details>

<details><summary>O6</summary>

See P3(a)–(d): first order, 0.034 at 1 m; the relation of P3(c) to 1.1 × 10⁻⁶; 526 faces with a large angle error, all where the gradient is small. The build of the mesh and its geometry take 117 ms and 98 ms at 129 vertices per side, 470 ms and 414 ms at 257 (about 3.5 µs and 3 µs per triangle).
</details>

<details><summary>O7</summary>

Weights: P4(b). Torus 24 × 12, 48 × 24, 96 × 48, field e_θ/ρ: remainder 0.999999, 1.000000, 1.000000; it is closed and co-closed (it circles the axis with speed 1/ρ: a Killing field divided by ρ²), a harmonic field of the torus, which no potential produces. Icosphere: the remainder of a smooth field is 2.7 × 10⁻⁵, 1.0 × 10⁻⁵, 3 × 10⁻⁶ of ‖X‖² (no harmonic field on a sphere: what is left is the discretization remainder of P5(d)). Terrain: −∇h all exact (P5(e)); the solves take 176 and 123 iterations at 33 vertices per side, 356 and 242 at 65 (178 ms and 1.35 s). Wind: exact 0.761, 0.749, 0.743; co-exact 0.235, 0.250, 0.257; remainder 0.38 %, 0.12 %, 0.038 % at 17, 33, 65 vertices per side. At interior vertices the remainder of the wind has |div R| ≤ 2.0, 1.3, 1.2 × 10⁻⁶ and |curl R| ≤ 3.9, 3.3, 1.5 × 10⁻⁶ at 17, 33, 65 vertices per side, against |div X| up to 10.3, 3.8, 1.3.
</details>

<details><summary>O8</summary>

Rocks: P8(b) and O4. With the detach threshold at −1 (no dripping), all 852 starts of the climbing face reach the ground, and 486 of 496 on the boulders (4 end in a pit, 6 at the cut). Design: P7(c).
</details>

<details><summary>T1</summary>

Almost every path runs down the rock to the terrain line, along the underside of the bulges: 486 of 496 starts on the boulders (4 end in a pit of the rock, 6 at the cut) and all 852 on the climbing face (O8). Water that wets a ceiling of rock is held by surface tension only for small overhangs; on the boulders the bulges face down by up to 90°, and the threshold −0.2 (12° past vertical) lets the water fall there, which is closer to what rain does on a boulder.
</details>

<details><summary>T2</summary>

4096 seeds: 3782 in sinks, 314 off the map, all 80 minima reached, the largest counts 91, 91, 84 (tool: 279 ms for the census, 68 µs per seed).
</details>

<details><summary>T3</summary>

At 2 m spacing: difference to Lesson 01 mean 0.068, largest 0.141 (twice the default: first order); 74 minima, 78 maxima, 150 saddles; 926 seeds in 74 sinks, 98 off the map. The ribbons follow the 2 m mesh, while the Terrain draws the 1 m mesh; where the ground curves, the coarse triangles lie up to about s² |∇²h| / 8 ≈ 0.1 m below or above the drawn ones, more than the 0.12 m lift in places.
</details>

<details><summary>T4</summary>

Radius 0: 5 fixed vertices, mean |wind| 2.25 m/s, shares 0.827, 0.172, 0.0009; each arrow holds at one vertex only, and the field returns to its surroundings within one spacing of it (P7(c)). Radius 6 (default): 37 vertices, 2.59 m/s, 0.749, 0.250, 0.0012. Radius 12: 129 vertices, 2.85 m/s, 0.705, 0.293, 0.0014. Larger disks impose more of each arrow, and more of the turning between them, which the co-exact part carries.
</details>

<details><summary>T5</summary>

At 0.25, 11 272 of 16 384 texels (69 %) are clamped to length 1 with their direction kept; at 0.5, 1675 (10 %); at 1, none (the largest interpolated |v| is 0.82, the steepest face 0.85). Lesson 01's analytic |∇h| at the texel centers exceeds 0.25 at 11 913 texels and 0.5 at 2083: the map clamps the interpolated vertex field, which is smoother than h (`tools/surface_flow.sh census`, line "flow map 128²" at 129 vertices per side). Lesson 25 would lose the speed differences on the slopes and gain four times the resolution at small slopes: 0.002 per step, about 2° at a slope of 0.05.
</details>

<details><summary>T6</summary>

Shares 0.743, 0.257, remainder 0.038 % (O7); the design and the decomposition take about 1.5 s each instead of 0.2 s, so the HUD's computation time rises by about 2.6 s. The CG iterations double with each halving of the spacing (172 → 341 for the design), and each costs four times as much.
</details>

<details><summary>T7</summary>

No minimum is left: one maximum (the mound) and one saddle, Σ 0. All 1024 seeds leave the map, after 51.5 m on average. The 80 pits of the default terrain are the ripples' doing, not the mound's.
</details>
