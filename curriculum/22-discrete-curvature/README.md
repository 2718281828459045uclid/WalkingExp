# Lesson 22. Discrete curvature

Lesson scene: `game/scenes/lessons/22_discrete_curvature.tscn`. Open it and press **Cmd+R** (Run Current Scene; F6 on Windows and Linux). **Cmd+B** (Run Project; F5 on Windows and Linux) runs the newest lesson's scene instead (`run/main_scene`). The scenes of Lessons 00–21 are unchanged.

## 1. Orientation

Lesson 09 measured the curvature of the rock from its field f: a gradient, a Hessian, and the formulas of Goldman. Lesson 21 built the connectivity of the rock's triangle mesh. This lesson measures curvature from the triangles alone, with no field: from angles, areas and cotangents. It treats six questions:

1. What replaces Gaussian curvature at a vertex where the surface is made of flat triangles? (The angle defect, DDG Exercise 5.9.)
2. Why does the sum of the defects depend on the topology alone? (The discrete Gauss–Bonnet theorem, DDG Exercise 5.10.)
3. In which direction does a vertex move to grow the area fastest, and what does the length of that gradient say? (The area gradient and the cotan formula, DDG §5.2; the mean curvature normal, DDG §5.2.1.)
4. How much of the surface belongs to one vertex? (Barycentric and mixed Voronoi vertex areas.)
5. How large are the errors? (DDG §5.6: a sphere of known curvature meshed at four cell sizes; the rock compared with Lesson 09 at the same vertices.)
6. How is one number per vertex shown? (Diverging and sequential colormaps, a range from quantiles.)

The method: a class `DiscreteCurvature` reads a Lesson 21 `HalfedgeMesh` and computes, in one pass over the faces and one over the vertices, the corner angles, the cotan weight of every edge, two kinds of vertex area, the angle defect, the area gradient, and from them K, H, k1 and k2 at each vertex. A node `CurvatureMap` in the Lesson 22 scene (the Lesson 21 scene plus three nodes) colors the boulders and the climbing face by one of the four quantities, and the HUD lists, for the vertex under the crosshair, the discrete number next to Lesson 09's implicit number, and the Gauss–Bonnet sum of each rock. A tool, `tools/curvature_convergence.sh`, runs the numerical tests of section 4 (O7).

Goal served (`plan.md`): "as much as possible I want to use (differential) geometry (see the DiscreteDifferentialGeometry pdf) to create surfaces and effects", and "walkthroughs of the technical (coding) that this project requires".

Files:

| File | Role |
|---|---|
| `game/src/mesh/discrete_curvature.gd` | `DiscreteCurvature`: `compute(halfedges, area_rule)`; per corner angles, per halfedge opposite cotangents, per edge cotan weights, per face areas and normals, per vertex angle sums, defects, barycentric and mixed areas, area gradients, normals, K, H, k1, k2; Gauss–Bonnet totals; counts of obtuse faces, negative weights, clamped vertices. |
| `game/src/mesh/curvature_shapes.gd` | `CurvatureShapes` (static): `icosphere(subdivisions, radius)`; `torus_angle(p, major)` for `MeshPrimitives.torus()`. Test shapes of known curvature. |
| `game/src/render/colormap.gd` | `Colormap` (static): `diverging(t)` (cool–warm), `sequential(t)` (viridis samples), both interpolated in CIELAB; `percentile()`, `robust_limit()`; sRGB ↔ CIELAB. |
| `game/src/mesh/curvature_map.gd` | `CurvatureMap` (Node3D): one overlay mesh per rock with vertex colors; the rock's own mesh instance hidden while the map is on; ranges; values for the HUD; `describe()`. |
| `game/src/lessons/discrete_curvature.gd` | Scene root. Extends `halfedge_mesh.gd` (Lesson 21); keys **`** and **F12**; `HUD/CurvatureLabel`, `HUD/CurvatureBar`; shows the crosshair while the map is on. |
| `game/scenes/lessons/22_discrete_curvature.tscn` | The Lesson 21 scene plus `Curvature`, `HUD/CurvatureLabel`, `HUD/CurvatureBar`; `Halfedges` starts with its view off. |
| `game/project.godot` | Input actions `cycle_curvature_map`, `cycle_curvature_source`; `run/main_scene`. |
| `tools/curvature_convergence.sh`, `tools/godot/curvature_convergence.gd` | Numerical tests (O7): sphere, icosphere, rocks; errors and observed orders. Headless. |
| `game/tests/test_22_discrete_curvature.gd`, `test_22_curvature_scene.gd` | Tests (section 3.10). |
| `docs/decisions/0022-discrete-curvature.md` | Why a separate class in 64-bit arithmetic, which conventions, mixed areas, an overlay mesh, colors on the CPU. |

Controls, in the running game: **`** (the key left of 1) steps the curvature map: K (the start value), H, k1, k2, off. **F12** steps the source of the colors: discrete (this lesson), implicit (Lesson 09's values at the same vertices, with the same color range), and |discrete − implicit| on a sequential map. **-** and **=** of Lesson 21 still turn on the star view and pin the selection; the pinned vertex stays the one the HUD reports. Every key of the Lesson 21 scene still works, but while the map is on, the overlay replaces the two rocks' own meshes: keys that act on the rock material (**U** and **I** of Lesson 09, **F5** and **F6** of Lesson 17, **[**, **]**, **'**, **\\** of Lesson 20) show their effect on the boulders and the climbing face only with the map off (**`** to off). No standard gamepad button is free; the two keys have none.

The HUD label `CurvatureLabel` (top right, below a color bar of the current map) is shown while the map is on and Lesson 17's label is shown (F7 swaps both out). It moves below `MeshLabel` when **-** shows that label. Its lines: the quantity and the source; the color range of each rock (the 95 % quantile of |value| on that rock); the vertex under the crosshair with its valence, interior or boundary, angle defect and vertex area; a table of K, H, k1, k2 with the discrete and the implicit number; for each rock, the sum of its angle defects next to 2πχ and the difference, and the share of obtuse faces and of negative cotan weights.

Reading:

- Keenan Crane, *Discrete Differential Geometry* (`discreteDifferentialGeometry.pdf`), chapter 5. §5.1, pp. 85–87: vector area (Exercises 5.1–5.2). §5.2, pp. 88–89: the area gradient of a triangle (Exercise 5.3, p. 88) and of a surface, the cotan formula (Exercise 5.4, p. 88). §5.2.1, pp. 89–90: the mean curvature vector Δf = 2HN and the cotan formula as a discrete Laplacian (Exercise 5.5, p. 90). §5.3, pp. 90–92: the volume gradient and the vector-area normal (Exercise 5.6, p. 92). §5.4, pp. 92–94: other vertex normals; Coding 10 (p. 94). §5.5, pp. 95–96: Exercises 5.7–5.10, the angle defect as the area of a spherical polygon and the discrete Gauss–Bonnet theorem. §5.6, pp. 96–100: total curvature (Coding 11–14, the vertex area as one third of the faces, p. 97), pointwise estimates, the quadratic fit, L² and L∞ errors, convergence on irregular and semi-regular meshes (Coding 15, p. 99).
- The same text, chapter 6: Exercise 6.9 (pp. 110–111), the circumcentric dual edge and the ratio |e⋆|/|e| = ½(cot α + cot β); Coding 18 (p. 114), the remark that the barycentric dual area does not change the order of convergence of the Poisson solve.
- Mark Meyer, Mathieu Desbrun, Peter Schröder, Alan H. Barr, "Discrete Differential-Geometry Operators for Triangulated 2-Manifolds", in *Visualization and Mathematics III*, Springer, 2003, pp. 35–57: the mixed Voronoi area, the mean curvature normal and the angle defect as averages over a vertex region.
- Ulrich Pinkall, Konrad Polthier, "Computing Discrete Minimal Surfaces and Their Conjugates", *Experimental Mathematics* 2(1), 1993, 15–36: the cotan formula as the gradient of the area.
- Vincent Borrelli, Frédéric Cazals, Jean-Marie Morvan, "On the angular defect of triangulations and the pointwise approximation of curvatures", *Computer Aided Geometric Design* 20(6), 2003, 319–341: when the angle defect over the area converges at a point and when it does not.
- Kenneth Moreland, "Diverging Color Maps for Scientific Visualization", *Advances in Visual Computing* (ISVC 2009), LNCS 5876, pp. 92–103: the cool–warm map.
- Stéfan van der Walt, Nathaniel Smith, "A Better Default Colormap for Matplotlib", SciPy 2015: viridis.

Full entries: `docs/references.md`.

No earlier exercise is solved here. Lesson 01 E5 (equal, area and angle weighted normals of the terrain), E6 (normal convergence of the height field) and E7 (the height field's curvature view), and Lesson 09 E6 (curvature at the crease) stay open: `DiscreteCurvature` computes the vector-area normal only to give H a sign, and touches neither the terrain nor the crease values of Lesson 09. No Lesson 00–21 script, shader or scene changes; `test_21_halfedge_scene.gd` hands its `run/main_scene` check to `test_22_curvature_scene.gd`, and the Lesson 21 README says so. Lesson 18 exercise E2 named F11 as the only unbound function key once this lesson bound F12; since Lessons 29 and 30 bind F11, keypad Enter and keypad +, E2 names the other keypad keys, Pause and modifier combinations.

Earlier questions that point here: Lesson 09 R3 (which estimate agrees with the field on smooth parts, which behaves at the crease), Lesson 15 R2 (holds from mesh curvature), Lesson 20 R1 (curvature of the mesh against the detail's curvature) and Lesson 21 R1 (what the angle defect needs and what it sums to). Reread them before section 4.

## 2. Predict

Notation: at a vertex i with neighbors j, Θ_i is the sum of the corner angles at i, d_i the angle defect, A_i the vertex area, α_ij and β_ij the two angles opposite the edge ij, w_ij = ½(cot α_ij + cot β_ij) its cotan weight. H is positive on a sphere with outward normals (Lesson 09's convention). Godot's front faces run clockwise as seen by the camera.

- **P1. Angle defects by hand.** Compute d = 2π − Θ at: (a) a corner of a cube whose squares are split into two triangles (does the choice of diagonal matter?); (b) a vertex of the regular icosahedron (five equilateral triangles); (c) a vertex with six equilateral triangles; (d) a vertex with seven equilateral triangles. In (d), can the seven triangles lie in a plane? What shape must the star take?
- **P2. Defect as an area.** DDG Exercise 5.9 states that d is the area of the spherical polygon whose corners are the unit normals of the faces around the vertex. Check it at the cube corner: which three normals, which part of the unit sphere do they bound, what is its area?
- **P3. Gauss–Bonnet by counting.** (a) On a closed triangle mesh, Σ_i Θ_i = πF (why?). With 3F = 2E, show Σ_i d_i = 2πχ. (b) With boundary, define d_i = π − Θ_i at boundary vertices. Use 3F = 2E − E_b and E_b = V_b (each boundary loop is a cycle) to show that the sum is still 2πχ. (c) What sums do you expect on the climbing face (χ 2), on the cut pile (χ −8, components 2, −5, −5) and on the terrain (χ 1)? (d) An isolated vertex has no faces and Θ = 0. What does it add to the sum, and to χ?
- **P4. Cotan weights by hand.** p0 = (0, 0, 0), p1 = (2, 0, 0), p2 = (1, 0, 1), p3 = (0.5, 0, −2); triangles (p0, p1, p2) and (p1, p0, p3). (a) Compute cot of the angles at p2 and p3 from u · w / |u × w|, and w01. (b) Move p2 to (1, 0, 0.25) and compute w01 again. (c) For which sum α + β is w negative? (d) The edge p1 p2 is a boundary edge: what is its weight?
- **P5. The area gradient.** (a) For one triangle, show that ∇_p A has length ½|e| (e the edge opposite p) and points perpendicular to e, toward p (DDG Exercise 5.3). (b) Write the same vector as ½(cot γ (p − q) + cot β (p − r)), with q and r the other two corners and β, γ their angles. (c) DDG Exercise 5.4 (p. 88) writes the sum over the faces at p_i with (p_j − p_i). At a convex vertex, which way does Σ_j (cot α_ij + cot β_ij)(p_j − p_i) point, outward or inward? Is it +∇A or −∇A? Which sign does `DiscreteCurvature` use?
- **P6. From the gradient to H.** On a sphere of radius r, A = 4πr². (a) Growing r by δ moves every point by δ along the normal. How much does the area grow per unit of area moved? (b) Conclude that ∇_{p_i}A ≈ 2 H N A_i, and that H_i = (∇_{p_i}A · N_i) / (2A_i). (c) On a flat mesh with irregular triangles, what must the cotan formula give at an interior vertex, and why?
- **P7. Vertex areas.** (a) A right isosceles triangle with legs of length 1: the barycentric share of each corner, and the Voronoi share (|ca|² cot(angle at b) + |cb|² cot(angle at a)) / 8 of each corner. Do the shares sum to the area? (b) The obtuse triangle p0 = (0, 0, 0), p1 = (2, 0, 0), p2 = (1, 0, 0.25) of P4(b): compute the Voronoi share of p0. What goes wrong? (c) The mixed rule gives A/2 to the obtuse corner and A/4 to the others. Why do all three rules sum to the area of the mesh?
- **P8. Precision.** Positions are 32-bit `Vector3`. (a) An angle computed with `Vector3` arithmetic carries a relative error near 6 × 10⁻⁸. The climbing face has 3F = 50 940 corners. Estimate the error of Σ d_i if the errors are independent. (b) The same angles from 64-bit differences of the same positions: estimate the error of the sum of 8492 defects of size up to 2π, with 64-bit round-off near 10⁻¹⁶ per operation.
- **P9. Principal curvatures.** k1, k2 = H ± √(H² − K). (a) Why is H² − K ≥ 0 on a smooth surface? (b) On a mesh, K and H come from different formulas. On a sphere mesh where K comes out a little above 1/r² and H close to 1/r, what does the clamp do? (c) Predict whether the clamp acts more often on an icosphere or on the climbing face.
- **P10. Orders of convergence.** Surface nets places a vertex within a distance of the surface that shrinks as h² (Lesson 08; on the unit sphere the largest |f| at a vertex is 0.0144 m at h = 0.2 and 0.0036 m at h = 0.1). (a) A curvature is a second derivative of position. If positions carry an error of order h² and the estimate divides by h², what order do you expect for pointwise K and H? (b) The sum of the defects over a patch of fixed size is a first integral of K. Divided by the patch's area, does the estimate still divide a position error by an area of order h²? Would you expect the patch average to converge? (c) On a log-log plot of error against h, what does the slope say?
- **P11. Colormaps.** (a) Why does a signed quantity need a map with a distinct middle, and a magnitude a map whose lightness rises? (b) The climbing face has a few vertices with |K| above 1000 /m². What would a range from −max to +max do to the image? (c) A triangle has K = +s at one corner and −s at the other two. The mesh interpolates the three colors. What color does the triangle show between the corners, and what value does that color mean?

## 3. Read

### 3.1 The quantities: the header of `discrete_curvature.gd`

Read the header's table first. Per vertex: Θ_i, d_i (2π − Θ_i inside, π − Θ_i on the boundary), ∇_i A by the cotan formula, A_i, then K_i = d_i / A_i and H_i = (∇_i A · N_i) / (2A_i), then k1 and k2. The header states the sign (H > 0 on a sphere, as in `ImplicitCurvature`) and the precision rule: positions are copied into 64-bit floats before any arithmetic.

`AreaRule` names the two vertex areas. The arrays below it are grouped by element: per face halfedge (`corner_angles`, indexed like the halfedges of Lesson 21, h = 3f + c), per halfedge (`opposite_cotans`), per edge (`edge_weights`), per face (`face_areas`, `face_normals`), per vertex (`angle_sums`, `angle_defects`, `barycentric_areas`, `mixed_areas`, `vertex_areas`, `area_gradients`, `vertex_normals`, `gaussian`, `mean`, `k1`, `k2`). Totals and counts follow: `total_angle_defect`, `total_area`, `obtuse_faces`, `negative_weights`, `degenerate_faces`, `clamped_vertices`.

### 3.2 One face at a time: `_add_face()`

`compute()` allocates the arrays (`_allocate()`, `_zeros()`), runs `_add_face()` on every face, then `_finish_edges()` and `_finish_vertices()`. `_add_face(f)`:

1. Copies the three corners into 64-bit arrays x, y, z.
2. For each corner c, forms the edges u and w to the next two corners, their dot product and cross product. Read the Q/A on why `atan2(|u × w|, u · w)` replaces `acos` and how the same two numbers give cot θ without a trigonometric call. The cross product of corner 0 also gives the face area (half its length) and the outward normal; read the Q/A on why the outward normal is −(u × w) under Godot's clockwise front faces (the same argument as `HalfedgeInspector._face_lift()` of Lesson 21).
3. Marks the face obtuse if one angle exceeds π/2.
4. For each corner: adds the angle to Θ, stores the cotangent at the halfedge opposite the corner (from corner c + 1 to c + 2), adds a third of the area to the barycentric share, and adds the mixed share. Read the Q/A on the mixed area: the Voronoi formula inside non-obtuse triangles, A/2 and A/4 in obtuse ones (P7).
5. Adds the face's part of the area gradient at each corner. Read the Q/A: DDG Exercise 5.3 written with cotangents (P5). Summed over the faces at a vertex, each edge collects its two opposite angles, and the sum becomes the cotan formula ½ Σ_j (cot α_ij + cot β_ij)(p_i − p_j).

The vector area Σ A_f N_f is accumulated beside it (DDG §5.3); it serves as the reference normal for the sign of H.

### 3.3 Edges: `_finish_edges()`

The weight of edge e is ½ the sum of the cotangents stored at its two halfedges; a boundary halfedge stores 0, so a boundary edge has one term (P4(d)). Interior edges with a negative weight are counted. Lesson 23 builds its Laplacian from `edge_weights`.

### 3.4 Vertices: `_finish_vertices()`

`vertex_areas` is set to the mixed or the barycentric array, by `area_rule`. Mixed areas are the default, for three reasons. Inside a non-obtuse triangle, the mixed share of a corner is its part of the circumcentric dual cell, the cell whose dual edge across the primal edge e has length ½(cot α + cot β)|e| (DDG Exercise 6.9): the ratio is the cotan weight of the area gradient, so that K, H and Lesson 23's Laplacian use one dual mesh. On obtuse faces, where the Voronoi formula gives negative shares, the mixed rule stays positive and still tiles the face (P7). On the icosphere, K with mixed areas converges at second order and with barycentric areas does not (T1, O7). For each vertex, the defect follows the boundary convention; read the Q/A on why π − Θ on the boundary makes the sum 2πχ on every mesh (P3). The vertex normal is the normalized vector area. Boundary vertices and vertices without area get NAN for K, H, k1 and k2: at a boundary vertex the defect is the turning of the boundary curve, not a Gaussian curvature. Read the Q/A on why H takes the dot product with the normal and not the length of the gradient (T5). `principal_curvatures()` clamps H² − K at zero; read its two Q/A, and compare it with `ImplicitCurvature.principal_curvatures()` of Lesson 09: the same formula, but that one returns a `Vector2`, which rounds k1 and k2 to 32 bits; this one returns a `PackedFloat64Array`.

### 3.5 Totals and queries

`gauss_bonnet_target()` is 2πχ of the whole mesh; `gauss_bonnet_error()` the difference to `total_angle_defect`. `component_angle_defect(c)` sums the defects of one connected component, for the per-component Gauss–Bonnet of the cut pile. `weight_between(a, b)` finds the edge from a to b by rotating around a (Lesson 21's `outgoing_halfedges()`) and returns its weight, or NAN. `interior_count()` counts vertices with a value.

### 3.6 Shapes of known curvature: `curvature_shapes.gd`

`icosphere(n, r)` subdivides the icosahedron n times and pushes every vertex out to the sphere. Read the Q/A on why it is used instead of latitude–longitude rings, the Q/A of `_midpoint()` on why the midpoints are shared, and the Q/A on the reversal to clockwise faces. The result has V = 10 · 4ⁿ + 2, 12 vertices of valence 5, all others of valence 6. `torus_angle(p, R)` returns the tube angle θ of a point of `MeshPrimitives.torus()` (Lesson 21), to compare with `ImplicitCurvature.torus_curvatures()` (Lesson 09).

### 3.7 Colors: `colormap.gd`

Read the header's two Q/A: diverging against sequential maps, and CIELAB against RGB interpolation. `COOL`, `NEUTRAL`, `WARM` are Moreland's end and middle colors; the code interpolates from `NEUTRAL` to each end in CIELAB, so that L* runs linear on each side. `VIRIDIS` holds five samples of matplotlib's map. Both maps are built once into 256-entry tables (`static var`) and looked up by rounding. The color-space functions follow the sRGB transfer curve (`_decode`, `_encode`; read the Q/A), the sRGB-to-XYZ matrix with a white point equal to the matrix row sums, and the CIE cube root (`_lab_f`; read the Q/A). `percentile()` sorts the finite values and interpolates between ranks; `robust_limit()` returns a quantile of |value|. Read its Q/A on why the largest value is not used (P11).

### 3.8 The map: `curvature_map.gd`

The header lists how the node, its targets, the Lesson 21 inspector and the two classes above relate. Per target the node keeps an `Entry`: the target's mesh instance and `Mesh`, the halfedge mesh, the `DiscreteCurvature`, the overlay `MeshInstance3D`, the ranges.

- `_process()`: with the map off, shows the rocks' own mesh instances and hides the overlays. With the map on, `_refresh()` recomputes each entry whose target shows a new `Mesh` object (a rebuild, such as J on the pile) or all of them after a change of `area_rule`, `range_quantile` or `shared_range`; a change of quantity, source or shading recolors the overlays (`_color()`).
- `_compute()` takes the halfedge mesh from `HalfedgeInspector.mesh_for()`, the cache of Lesson 21, so that no mesh is built twice. The overlay is an internal, top-level child of the map node; read the reason in decision 0022: the rocks' meshes, materials and `CUSTOM0` stay untouched.
- `_find_limits()`: a range per rock from the 95 % quantile of the discrete values, or one shared range (`shared_range`). Read the Q/A on why the range is per rock by default (T4).
- `_color()` builds an `ArrayMesh` from the rock's positions, normals and indices plus one color per vertex. Vertex v of the halfedge mesh is vertex v of the `ArrayMesh` (Lesson 21, section 3.8). `color_of()` divides by the range and looks up the map; read its Q/A. The material decodes the colors as sRGB; read the Q/A in `_ready()`.
- `_physics_process()`: read the Q/A on why this node asks the inspector to pick while the inspector's own view is off.
- `discrete_value()`, `implicit_value()` (Lesson 09's `mean_curvatures` and `gaussian_curvatures` of the `CurvatureMesher`, through `input_vertex` for the pile's split copies), `value()` for the three sources.
- `describe()` writes the HUD lines; `_number()` prints three significant digits.

### 3.9 The root and the scene

`src/lessons/discrete_curvature.gd` adds **`** and **F12**, writes `describe()` into `HUD/CurvatureLabel`, sets the color bar from `legend_image()` when the source changes, shows the crosshair while the map is on, and moves the label and the bar below `MeshLabel` when that label is shown. The scene is the Lesson 21 scene with the root renamed `DiscreteCurvatureLesson` and its script replaced, `Halfedges.start_view` 0 (Lesson 21: 1), and three new nodes: `Curvature` (inspector `../Halfedges`, targets `../Rocks/Boulders` and `../ClimbFace`, `start_quantity` 1), `HUD/CurvatureLabel` and `HUD/CurvatureBar`.

### 3.10 Tests, and the interface for Lessons 23–24

`test_22_discrete_curvature.gd` checks Gauss–Bonnet to 10⁻⁹ on the icosphere, the torus, the cube, flat grids, a hemisphere with a boundary and two shapes in one mesh (per component); K and H of the icosphere (mixed areas: K within 1 %, H within 0.1 %) and of the torus (against the closed form), the cube's corner defects (π/2), K = H = 0 and ∇A = 0 inside a regular and a jittered flat grid, the corner defects π/2 of a flat grid; the cotan weights of P4 against the hand computation, the mixed area of an obtuse triangle; the cotan formula against central differences of the total area on a bumpy sphere (direction outward); the clamp, and k1, k2 returned in 64-bit; the colormaps' ends, monotone lightness, round trip and percentiles.

`test_22_curvature_scene.gd` runs the scene: wiring, overlays and hidden rock meshes, the end, neutral and no-value colors, per-rock and shared ranges, Gauss–Bonnet on the climbing face (4π) and on the pile (−16π, and per component), the pick with the halfedge view off, the implicit number equal to the `CurvatureMesher`'s value, the HUD, the keys, a change of `area_rule`, the HUD placement with **-**, and the input map with the bindings of Lessons 15–21. (Its `run/main_scene` check moved to `test_23_flow_scene.gd` when Lesson 23 became the newest lesson.)

Lesson 23 reads `edge_weights` (w_ij) and `vertex_areas` (the mass of each vertex) of a `DiscreteCurvature`, and `area_gradients` as the integrated mean curvature normal; it adds its own classes, as this lesson did (decision 0022).

## 4. Run and observe

Open `scenes/lessons/22_discrete_curvature.tscn` and press Cmd+R. The map starts on K, the crosshair on the climbing face.

- **O1. Gauss–Bonnet.** Read the last four lines of the HUD. Compare each sum with your answer to P3(c) and note the difference to 2πχ. Why is it not zero to the last digit, and why is it so small? What would the sum of Lesson 09's implicit K times the vertex areas give on the same meshes?
- **O2. The face in K.** Look at the colors: the flat parts, the knobs, the ring around the base of each knob, the rounded edges and corners of the slab. Move the crosshair across one knob and read K. A knob is a bump on a plane: what should the total curvature of a disk around the knob be, from Gauss–Bonnet for a disk with a flat boundary? How do the red cap and the blue ring relate?
- **O3. H, k1, k2 on the face.** Press **`** three times, reading the face in each quantity. Where does H differ from K? Put the crosshair on a vertical rounded edge of the slab (the rounding radius of `climbing_face.tres` is 0.12 m) and read H discrete and implicit. Compare with 1/(2 · 0.12). Which of k1 and k2 shows the edge?
- **O4. Discrete against implicit.** Back on K (**`** twice), walk up to the face (about 1.5 m). Read both numbers at a vertex on a flat part, on a knob's cap and on its ring. Press **F12**: the implicit map, in the same range. Press **F12** again: the difference. Where is the difference large? Press **-** to see the star of a vertex where it is large, and read its valence on the HUD.
- **O5. The boulders.** Walk to the pile at (4, 30). Compare the K map and the H map. Which of the two shows the shape of the stones, and which a speckle? Read the color ranges on the HUD and compare them with the implicit map's appearance (**F12**). What do the speckled vertices have in common (**-** for the valence)?
- **O6. The cut.** On the pile, find the dark gray spots: vertices without a value. Press **-** twice (topology view, Lesson 21 O4). Where are they, and why does `DiscreteCurvature` give them no K or H, but a defect?
- **O7. Numerical tests (DDG §5.6).** Run `tools/curvature_convergence.sh` (about 30 s, no window). Read the sphere table: the median, RMS and largest error of K and H at four cell sizes, for both vertex areas; the error of the same mesh with its vertices projected onto the sphere; the error of Lesson 09's implicit curvature. Compute the observed order from two rows (the tool prints it for the median). Then read the icosphere table and the rock table. Which estimates converge, at which order, and which do not? Compare with P10.

## 5. Tweak

Restore each change after the observation.

- **T1. Barycentric areas.** Select `Curvature` in the scene and set **Area Rule** to Barycentric (or change it in the Remote inspector while the game runs; the map recomputes). Which HUD numbers change at a vertex, and which do not? Then run `test_22_discrete_curvature.gd` and read the icosphere lines: where does the barycentric rule fail on a mesh with valence-5 vertices?
- **T2. 32-bit angles.** In `_add_face()`, replace the line `angle[c] = atan2(sine, dot)` by `angle[c] = atan2((mesh.positions[corner[a]] - mesh.positions[corner[c]]).cross(mesh.positions[corner[b]] - mesh.positions[corner[c]]).length(), (mesh.positions[corner[a]] - mesh.positions[corner[c]]).dot(mesh.positions[corner[b]] - mesh.positions[corner[c]]))`, which computes the same angle with `Vector3` arithmetic. Read the Gauss–Bonnet lines of the HUD and compare with P8. Which test fails?
- **T3. The range quantile.** Set **Range Quantile** of `Curvature` to 0.75, then 1.0, and look at the boulders in K. What does each setting show, and what does it hide?
- **T4. One range for all rocks.** Turn on **Shared Range**. What happens to the boulders' K map and to their H map, and why does one change more than the other?
- **T5. Length instead of projection.** In `_finish_vertices()`, replace the line that computes `mean[v]` by `mean[v] = signf(_gx[v] * nx + _gy[v] * ny + _gz[v] * nz) * sqrt(_gx[v] * _gx[v] + _gy[v] * _gy[v] + _gz[v] * _gz[v]) / (2.0 * area)`. Predict in which direction |H| changes at every vertex, and where the change is largest. Run both tests.
- **T6. Shaded colors.** Turn on **Shaded**. Compare a knob's colors with the color bar. Why can a lit colormap no longer be read against its legend, and what does shading give in exchange?

## 6. Exercises

- **E1 ★ Total curvature of a patch.** Write a function that sums the defects of all vertices within a distance ρ of a point, and the turning angles π − (sum of the patch's corner angles) at the vertices of the patch's boundary. Check discrete Gauss–Bonnet for a disk (the two sums add to 2π) around several knobs of the climbing face, and plot the defect sum against ρ. Compare with the same sum of Lesson 09's K times the vertex areas.
- **E2 ★ Two more normals.** Following DDG §5.4.3 and Coding 10 (p. 94), compute the sphere-inscribed normal N_S and the mean curvature normal ∇A / |∇A| at every vertex of the climbing face, and the angle of each to Lesson 09's gradient normal (`CurvatureMesher.gradient_normals`). Where does the mean curvature normal fail, and why there?
- **E3 ★★ Averaging over a disk.** Define K̄_ρ(i) = Σ d_j / Σ A_j over the vertices j within a geodesic (or Euclidean) distance ρ of vertex i. On the surface-nets sphere of O7, measure the median error of K̄_ρ against 1/r² for ρ = h, 2h, 4h and for a fixed ρ = 0.2 m, at the four cell sizes. Which choice of ρ(h) converges, and at which order? Draw K̄_ρ on the boulders as a fifth quantity. Section 8 holds reference measurements, folded.
- **E4 ★★ Quadratic fit.** DDG §5.6.2 (pp. 98–99) fits h(x, y) = ax² + by² + cxy + dx + ey + f to six points around a triangle and evaluates K = (h_xx h_yy − h_xy²) / (1 + h_x² + h_y²)². Implement it per vertex with the two-ring (least squares over more than six points) in the plane of the vertex normal. Compare its error and its order with the angle defect on the sphere of O7 and on the icosphere.
- **E5 ★ Valence and weights.** Count, on both rocks, the vertices of each valence and the median |K − K_implicit| per valence. Draw the edges with negative weights in the Lesson 21 inspector in a new color. Where do they lie on the face, and what are the opposite angles of most of them?
- **E6 ★★ Weathering from the mesh.** Write a subclass of `CurvatureMesher` that writes the discrete (H, K, k1, k2) of this lesson into `CUSTOM0` instead of the field's values, assign it to a copy of the boulders in a scratch copy of the scene, and compare the weathered colors of Lesson 09 (`curvature_view` 0) on the two. Which looks closer to weathering, and where?
- **E7 ★★ Interpolate values, not colors.** Store the value of the current quantity in a custom channel (`CUSTOM1`, one float) instead of colors, pass the range as a uniform, and apply the colormap per pixel in a spatial shader from a 256 × 1 texture made from `Colormap`. Compare a triangle between a +s and a −s vertex with the vertex-color version (P11(c)). Add contour lines at fixed steps of the value with `fwidth()` (Lesson 03).
- **E8 ★★★ Shape operator per face.** Estimate a 2 × 2 shape operator per face from the differences of the vertex normals along its edges (Rusinkiewicz, "Estimating Curvatures and Their Derivatives on Triangle Meshes", 3DPVT 2004), average it to the vertices, and take its eigenvalues as k1 and k2. Compare with this lesson's k1, k2 and their clamp count on the sphere, the torus and the rocks. Which estimate gives the directions too?
- **E9 ★★ Holds from the mesh.** Lesson 15 finds holds where the field's H exceeds a threshold. Run the same criteria on the discrete H of the climbing face (and the vertex normal for the facing tests), and compare the set with `ClimbableRock.local_holds`: how many coincide within 0.1 m, which are new, which are missing (Lesson 15 R2)?

## 7. Reflect

- **R1.** Lesson 23 builds the cotan Laplacian from `edge_weights`: (Lu)_i = Σ_j w_ij (u_j − u_i). With all weights positive, a heat flow never creates a new maximum; on the climbing face 16 % of the weights are negative. What could go wrong, and which of the negative weights (the reference measurements of section 8: most are near zero) would matter?
- **R2.** Lesson 23's mean curvature flow moves each vertex against its area gradient, −∇A = −2HNA. Which way does a knob move, which way the ring at its base, and what happens to the climbing face's total curvature 4π during the flow?
- **R3.** Lesson 24 designs vector fields on surfaces. The Poincaré–Hopf theorem says that the indices of a field's zeros sum to χ, and DDG relates the angle defect to the rotation of a vector carried around a vertex. Where on the climbing face would a field with few zeros put them, and how many must there be?
- **R4.** Lesson 09 R3 asked which estimate agrees with the field on smooth parts and which behaves at the crease. Answer it with O4, O5 and the crease numbers of section 8. Which would you give to Lesson 15's hold search, and which to a weathering shader?
- **R5.** Lesson 20 R1 asked whether the weathering colors should see the detail's curvature. The detail lives in a shader and never moves a vertex. What would the angle defect of a mesh displaced by the detail height look like at 0.08 m cells, and at 0.005 m?
- **R6.** The pointwise defect over an area does not converge on the surface-nets meshes, yet its sum over the mesh is exact. Which uses of curvature in a game need pointwise values, and which only sums over regions (a hold's grip area, a puddle's catchment, a shadow term)?

## 8. Answers

<details><summary>P1</summary>

(a) Three squares meet at the corner. Each contributes π/2 at the corner whether the diagonal passes through the corner (two angles of π/4) or not (one right angle). Θ = 3π/2, d = π/2. `test_22_discrete_curvature.gd` checks all eight corners.

(b) Θ = 5 · π/3, d = π/3. Twelve vertices give 4π.

(c) Θ = 2π, d = 0: a flat vertex.

(d) Θ = 7π/3, d = −π/3. Seven triangles cannot lie in a plane: the angles exceed 2π. The star buckles into a saddle, up on some sides and down on the others, the discrete form of negative Gaussian curvature.
</details>

<details><summary>P2</summary>

The normals of the three faces at the corner (+s, +s, +s) of a cube are +x, +y, +z. On the unit sphere they bound one octant, a spherical triangle with three right angles. Its area is 4π/8 = π/2 (DDG Exercise 5.7: α1 + α2 + α3 − π = 3π/2 − π), the defect of P1(a).
</details>

<details><summary>P3</summary>

(a) The angles of each triangle sum to π, and each corner angle belongs to one vertex: Σ Θ_i = πF. Σ d_i = 2πV − πF; with E = 3F/2, 2πχ = 2πV − 2πE + 2πF = 2πV − 3πF + 2πF = 2πV − πF.

(b) Σ d_i = 2πV_i + πV_b − πF. With E = (3F + E_b)/2 and E_b = V_b: 2πχ = 2πV − (3F + V_b)π + 2πF = 2π(V_i + V_b) − πV_b − πF = 2πV_i + πV_b − πF.

(c) Climbing face 4π = 12.566 371; pile 2π · (−8) = −50.265 482, with 4π, −10π, −10π on the components; terrain 2π.

(d) It adds 2π (an interior vertex with Θ = 0) and adds 1 to V: both sides grow by 2π. The hemisphere of `test_22_discrete_curvature.gd` keeps the 305 unused vertices of the sphere it was cut from, and the sum still equals 2πχ.
</details>

<details><summary>P4</summary>

(a) At p2: u = p0 − p2 = (−1, 0, −1), w = p1 − p2 = (1, 0, −1); u · w = 0, cot = 0 (90°). At p3: u = (−0.5, 0, 2), w = (1.5, 0, 2); u · w = 3.25, |u × w| = 4, cot = 0.8125. w01 = (0 + 0.8125)/2 = 0.40625.

(b) At p2 = (1, 0, 0.25): u = (−1, 0, −0.25), w = (1, 0, −0.25); u · w = −0.9375, |u × w| = 0.5, cot = −1.875. w01 = (−1.875 + 0.8125)/2 = −0.53125.

(c) cot α + cot β = sin(α + β) / (sin α sin β). The sines of the angles are positive, so w < 0 when α + β > π.

(d) One term: the angle at p0 in (p0, p1, p2) is 45°, cot = 1, w12 = 0.5. The test checks all three numbers.
</details>

<details><summary>P5</summary>

(a) A = ½ |e| · height. Moving p parallel to e leaves the height and the area unchanged; moving it perpendicular to e, in the plane, changes the height at rate 1: the gradient is ½|e| along the in-plane perpendicular to e, toward p. A motion out of the plane changes the height only to second order.

(b) With the angles β at q and γ at r, ½ cot γ (p − q) + ½ cot β (p − r) has the right length and direction (DDG's u⊥ written in the triangle's own edges); `_add_face()` adds these two terms per corner.

(c) At a convex vertex the neighbors lie below the tangent plane, so p_j − p_i points inward, and the weighted sum points inward: it is −∇A, the direction in which the area decreases (the direction of Δf in DDG §5.2.1). The area gradient itself is ½ Σ (cot α_ij + cot β_ij)(p_i − p_j), which points outward at a convex vertex; `DiscreteCurvature` uses this sign, so that ∇A · N > 0 and H > 0 on a sphere with outward normals. `test_22_discrete_curvature.gd` compares `area_gradients` with central differences of the total area: relative error 1.9 × 10⁻⁵, pointing outward.
</details>

<details><summary>P6</summary>

(a) dA/dr = 8πr for an area 4πr² moved by dr: per unit area 8πr / 4πr² = 2/r = 2H.

(b) Moving vertex i by δ along N moves an area A_i of the surface: ΔA ≈ 2H A_i δ, so ∇_i A ≈ 2 H N A_i, and H_i = (∇_i A · N_i)/(2A_i).

(c) Zero. The area of a flat mesh does not change to first order when an interior vertex moves in the plane (the fan stays a tiling of the same polygon), and a motion out of the plane changes it only to second order. In formulas: the cotan Laplacian reproduces linear functions. The test measures |∇A| = 3.1 × 10⁻¹⁶ inside a jittered flat grid.
</details>

<details><summary>P7</summary>

(a) Area ½. Barycentric: 1/6 each. Voronoi, with the right angle at a = (0, 0), b = (1, 0), c = (0, 1): at a, (1 · cot 45° + 1 · cot 45°)/8 = 1/4; at b, (|ba|² cot(c) + |bc|² cot(a))/8 = (1 · 1 + 2 · 0)/8 = 1/8; at c, 1/8. Both rules sum to ½.

(b) cot at p0 = cot at p1 = 4 (u · w = 2, |u × w| = 0.5), cot at p2 = −1.875. The Voronoi share of p0: (|p0p1|² cot(p2) + |p0p2|² cot(p1))/8 = (4 · (−1.875) + 1.0625 · 4)/8 = −0.406, a negative area, against a face area of 0.25. The circumcenter lies outside the triangle, and the bisector cells reach outside it.

(c) In each face the three shares sum to the face's area under every rule (1/3 · 3, Voronoi cells of a non-obtuse triangle, 1/2 + 1/4 + 1/4), so the vertex areas sum to the total area. The test checks it on the flat grids; on the rocks, mixed and barycentric totals agree to the last printed digit (49.474 586 m² on the face, 64.014 299 m² on the pile).
</details>

<details><summary>P8</summary>

(a) √50 940 ≈ 226; 226 × 6 × 10⁻⁸ × (an angle near 1 rad) ≈ 1.4 × 10⁻⁵. Measured with `Vector3` angles: 6.0 × 10⁻⁵ on the face, 1.2 × 10⁻⁵ on the pile (T2): the estimate gives the order of magnitude.

(b) Each angle carries about 10⁻¹⁶; the sum of 8492 numbers of size up to 2π carries at most about 8492 × 10⁻¹⁶ × 6 ≈ 5 × 10⁻¹². Measured: 2.0 × 10⁻¹² on the face, 1.2 × 10⁻¹² on the pile, 2.1 × 10⁻¹³ on the icosphere of 642 vertices.
</details>

<details><summary>P9</summary>

(a) H² − K = ((k1 + k2)/2)² − k1k2 = ((k1 − k2)/2)².

(b) H² − K < 0, the square root is clamped, and k1 = k2 = H.

(c) The icosphere: there, H is accurate to 10⁻⁵ and K errs upward, so the clamp acts at 642 of 642 vertices (mixed areas, n = 3). On the climbing face it acts at 40 of 8492 vertices, on the pile at 95 of 4226 interior vertices: away from umbilic regions, H² − K is large compared with the errors.
</details>

<details><summary>P10</summary>

(a) Order 0: an error of order h² in positions, divided by h², leaves an error of order 1 that does not shrink. Measured in O7.

(b) No. The patch's total defect is exact for the polyhedral surface: by Gauss–Bonnet for a disk, it equals 2π minus the turning of the patch's boundary polygon. Its error comes from the boundary, and it is divided by the patch's area, which stays fixed as h shrinks, not by a vertex area of order h². The division of (a) is gone, which gives a reason to expect convergence. E3 measures whether it happens, and at which order.

(c) The order p of error ≈ C h^p. A slope of 2 quarters the error when h halves; a slope of 0 means no convergence.
</details>

<details><summary>P11</summary>

(a) The sign of K separates domes from saddles; the map must show zero as its own color, with the two signs as two hues. A magnitude has no sign; rising lightness reads as "more".

(b) A few vertices would set the range, and almost every other vertex would map to the neutral middle (the climbing face's largest |K| is 4800 /m², its 95 % quantile 34.3 /m²).

(c) The colors are blended, not the values. Between a red and a blue corner the blend runs through dark purples. For s at the end of the range: at the middle of the red–blue edge, sRGB (0.54, 0.21, 0.56) with L* 37.7 (the renderer decodes the vertex colors and blends in linear light); at the centroid, (0.46, 0.25, 0.63), L* 37.7; the gray middle of the map has L* 88. No such color appears on the color bar: a purple means no value. The green channel shows why: the neutral gray has green 0.865, the two ends 0.299 and 0.016, and no mixture of the two ends reaches more green than the larger of the two. The value 0, which lies between +s and −s on every red–blue edge, is not shown at all; a shader that interpolates the value and looks up the map per pixel shows gray where the interpolated value passes through 0 (E7).
</details>

<details><summary>O1</summary>

Climbing face: Σ defect 12.566 371 = 2πχ (χ 2) − 2.0 × 10⁻¹². Boulders: −50.265 482 = 2πχ (χ −8) − 9.7 × 10⁻¹³ in the windowed run (1.2 × 10⁻¹² headless; the GPU and CPU paths of surface nets place the vertices about 1 µm apart, Lesson 08). Per component (test): 4π, −10π, −10π, each to 10⁻¹². The identity holds for any positions; the residue is the round-off of P8(b). The implicit K times the mixed vertex areas sums to −4.79 on the face and 178 on the pile (crease vertices with |K| up to 5.6 × 10¹³ excluded at 10⁶): a point sample times an area is not an integral. The smooth surface obeys Gauss–Bonnet too: the face's level set is closed and of genus 0, so its ∫K dA is 4π. The vertex sum is a quadrature of that integral, and it fails where K changes within one cell. Split by region of the face (measured): the vertices within 0.25 m (per axis) of the eight rounded corners give 13.0 (4π = 12.57), the rest of the slab, rounded edges included, −0.03, and the 2104 front vertices within 0.3 m of the 42 knobs −17.8 instead of 0. At the foot of each knob the smooth union (blend 0.04 m, half a cell of 0.08 m) bends the surface into a narrow saddle, and single vertices there sample implicit K down to −450 /m². On the pile the crease adds its own error: the field's gradient vanishes there, and the level set is not smooth. The discrete defects are exact by construction.
</details>

<details><summary>O2</summary>

Flat parts light gray: on the 5165 face vertices where the implicit |K| < 0.01 and |H| < 0.05, the discrete |K| has median 0.0011 /m² and 95 % quantile 0.78 /m², against a range of ±34.3 /m². Knob caps red (K > 0), a blue ring at each base (K < 0): where the cap meets the plane, the surface bends up along the knob's profile and stays curved the other way around the knob: a saddle. The rounded vertical edges are gray (cylindrical, K = 0); the rounded corners of the slab are red (two directions of bending). Gauss–Bonnet for a disk with a flat circular boundary (total turning 2π) gives a total curvature of 0: the cap's positive K is balanced by the ring's negative K. Measured around the knob centered at (0, 1.30, 0.6) in the face's own coordinates (world (5.5, 1.86, 46.9)), over the front vertices, with distances taken in the plane of the slab: the defects within 0.3 m sum to −0.031, within 0.15 m to 0.359 (the cap and part of the ring). Over all 42 knobs the 0.3 m sums lie between −0.063 and 0.046 (median −0.031), the 0.15 m sums between 0.13 and 0.98. The implicit K times area in the 0.3 m disks ranges from −1.55 to 3.88 (median −0.69; −0.47 at the knob above): O1 gives the reason.
</details>

<details><summary>O3</summary>

H: knobs and rounded edges red, rings blue, flat parts gray. K and H differ on the edges: a cylinder has K = 0 and H = 1/(2r). On the 1232 face vertices whose implicit curvatures look cylindrical (k1 between 6 and 10 /m, |k2| < 0.5 /m), the discrete H has median 2.54 /m, the implicit H 4.31 /m, against 1/(2 · 0.12) = 4.17 /m; the discrete |K| has median 0.14 /m². The rounding radius is 1.5 cells: the mesh spreads the bend over a wider band of vertices with a lower peak, and the field reads the bend at a point. k1 shows the edges (red), k2 does not (gray). On the 484 face vertices where the implicit K exceeds 20 /m² with H > 0 (caps), 386 have a positive discrete K with k1 and k2 both positive; on the 543 vertices where the implicit K is below −5 /m² (rings), 509 have a negative discrete K, 527 a negative k2 and 525 a positive k1.
</details>

<details><summary>O4</summary>

On a flat part the discrete numbers scatter around zero: on the flat vertices of O2 (implicit |H| < 0.05 /m), the discrete |H| has median 0.028 /m and 95 % quantile 1.38 /m. At one flat start vertex of a windowed run: K −0.0244 / −0.0016 /m², H −0.137 / 0.0209 /m (discrete / implicit). On a cap both are large and of the same sign; on the ring both negative. The difference map is dark almost everywhere and bright at the knobs: the regular vertices of the face (valence 6) differ from Lesson 09 by a median 0.001 /m², the 470 irregular ones (valence 4, 8, 10) by 73 /m². The irregular vertices sit where the surface turns between axis directions (Lesson 21 E1 reference), which on the face is at the knobs and the rounded rim.
</details>

<details><summary>O5</summary>

H shows the stones: red domes and a blue band where the perched stone meets the tor (a saddle). K is gray at most vertices, with red and blue specks. Ranges (95 % quantile): discrete K ±26.8 /m² on the boulders against an implicit 95 % quantile of 2.38 /m², while the medians are 0.547 and 0.361 /m². The tail of the discrete values is the speckle: of the 212 boulder vertices beyond ±26.8, 194 are irregular, and the irregular vertices (1501 of 4226) have median |K − K_implicit| 1.83 /m² against 0.175 /m² at valence 6. H has a narrower tail: discrete ±3.97 /m against an implicit 95 % quantile of 1.63 /m, a ratio of 2.4 against 11 for K. The defect of a valence-4 vertex comes from four angles and its area from four triangles; on the sphere of O7 the median error of K is 340 % at valence 4, 31–35 % at valence 6, 130 % at valence 8.
</details>

<details><summary>O6</summary>

The pile has 32 boundary vertices after Lesson 21's cut, inside the split boulder's cleft, where the topology view draws its red cut edges. 16 of them are vertices of the `ArrayMesh` and are drawn dark gray; the other 16 are split copies with no vertex of their own in the overlay. 17 more split copies lie inside the surface at the crease (valence 4): they have values, which enter the color ranges, but no overlay vertex either. A boundary vertex has a half-disk of faces: its defect π − Θ is the turning of the boundary curve, which enters Gauss–Bonnet, but not a Gaussian curvature, and its cotan sum misses the faces across the cut.
</details>

<details><summary>O7</summary>

Measured (`tools/curvature_convergence.sh`, headless):

| cell (m) | V | K median, mixed | K RMS | K max | H median | H RMS | projected K median | implicit K RMS |
|---|---|---|---|---|---|---|---|---|
| 0.2 | 428 | 0.532 | 1.67 | 6.06 | 0.232 | 0.701 | 0.0201 | 9.4 × 10⁻⁴ |
| 0.1 | 1856 | 0.822 | 7.1 × 10³ | 3.1 × 10⁵ | 0.338 | 2.8 × 10³ | 0.0666 | 9.7 × 10⁻⁴ |
| 0.05 | 7508 | 0.780 | 1.5 × 10³ | 7.5 × 10⁴ | 0.385 | 601 | 0.0644 | 9.7 × 10⁻⁴ |
| 0.025 | 30 104 | 0.755 | 2.08 | 9.78 | 0.358 | 0.964 | 0.0643 | 9.3 × 10⁻⁴ |

Errors in /m² for K and /m for H against 1/r² and 1/r of the level set through each vertex (radius 1). Barycentric areas give medians within 3 % of these and larger RMS. Observed order of the median error of K: −0.63, 0.08, 0.05; of H: −0.54, −0.19, 0.11. Neither converges: an error of order one, as P10(a) predicts. The RMS and maximum at 0.1 and 0.05 m come from single vertices of area down to 1.7 × 10⁻⁸ m² (angles below 1°: 12 to 36 per mesh), where a defect divided by an area near 10⁻⁸ m² reaches 10⁵ /m². Projecting the vertices onto the sphere removes the position error and leaves the irregular connectivity: the median error of K falls to 6.4 % and still does not converge. Lesson 09's implicit curvature errs by 10⁻³, set by the step 0.01 m and 32-bit rounding (step 0.02 m: 2.7 × 10⁻⁴; 0.005 m: 3.9 × 10⁻³), and does not depend on the cell.

Icosphere: mixed K RMS 7.71 × 10⁻², 1.92 × 10⁻², 4.78 × 10⁻³, 1.19 × 10⁻³, 3.11 × 10⁻⁴ for n = 1 to 5, observed order 2.09, 2.02, 2.01, 1.94. Barycentric K: the largest error stays near 0.146 from n = 3 on (0.148 at n = 3, 0.146 at n = 4 and 5; the twelve valence-5 vertices), the RMS falls at order 1 as those twelve vertices become a smaller share. Mixed H: 1.1 × 10⁻⁷ at n = 1, then 7 × 10⁻⁵ to 1 × 10⁻⁵, rising to 4.5 × 10⁻⁵ at n = 5: the 32-bit positions, whose rounding is divided by an area that shrinks as h². The torus 24 × 12, 48 × 24, 96 × 48 gives mixed K RMS 0.052, 0.013, 0.0032 and H RMS 0.0082, 0.0021, 0.00053: order 2. On a regular (semi-regular) mesh with vertices on the surface, both converge at second order; on the irregular surface-nets mesh, neither does. This is DDG Coding 15's contrast of irregular and semi-regular sequences.

Rocks (difference to Lesson 09 at vertices with |∇f| ≥ 0.5): on the face the median of |ΔK| falls from 3.1 × 10⁻² to 3.4 × 10⁻³ to 1.6 × 10⁻⁴ (cells 0.16, 0.08, 0.04 m) because flat vertices, where both are near zero, form a growing majority; the 90 % quantile stays between 31 and 12 /m². On the pile the median falls from 0.59 to 0.43 to 0.29 /m² (cells 0.3, 0.15, 0.075 m), an observed order of 0.5. Gauss–Bonnet holds on every mesh to 10⁻¹¹; obtuse faces stay at 46–53 %, negative weights at 16–18 % at every cell size.
</details>

<details><summary>Reference measurements (E3, averaging over vertex rings)</summary>

Measured, not to be read before E3. Average over the vertex and its one-ring and two-ring, K̄ = Σ d_j / Σ A_j (mixed areas), on the sphere of O7: median error 0.177 and 0.075 at h = 0.2, 0.217 and 0.116 at 0.1, 0.203 and 0.102 at 0.05, 0.199 and 0.0997 at 0.025. A fixed number of rings does not converge either; E3 asks why, and which radius does.
</details>

<details><summary>Reference measurements (the scene's meshes; R1, R4, E5)</summary>

Climbing face (V 8492, F 16 980, E 25 470): 8586 obtuse faces (50.6 %), of which 7888 have their largest angle between 90° and 95°, 362 between 95° and 110°, 334 between 110° and 150°, 2 above 150°; 12 faces have an angle of exactly 90° (cotangent 0) and are not counted as obtuse. 4154 negative weights (16.3 % of the edges): 3744 of them have both opposite angles within 10° of 90° (the diagonals of the split quads of surface nets, Lesson 08, where a slight warp of the grid decides the sign), 3688 have |w| < 0.05; the most negative is −1.094.

Pile (V 4258, F 8500, E 12 766): 4029 obtuse faces (47.4 %; largest angle 90–95°: 1735, 95–110°: 987, 110–150°: 1307); 2232 negative weights (17.5 %), 927 of the diagonal kind, 734 with |w| < 0.05, the most negative −0.832.

Crease (Lesson 09 O4): the 21 pile vertices with |∇f| < 0.5 carry implicit |H| up to 9.15 × 10⁶ /m and |K| up to 5.6 × 10¹³ /m²; the discrete values at the same vertices stay below 13.3 /m and 320 /m².

Cost (headless, Apple M1 Pro): `DiscreteCurvature.compute()` 100 ms on the face, 50 ms on the pile, 336 ms on the terrain (32 768 triangles); the first frame of the scene adds them to the halfedge builds of Lesson 21.
</details>

<details><summary>T1</summary>

The defect and the valence stay; the area, K, H, k1, k2 change. On the face the two areas agree at most vertices (median ratio deviation 0.000, 95 % quantile 0.087). Almost no corner there receives a third of its face (618 of 50 940 corners get a share between 0.30 and 0.37): a right-angle corner receives 1/2 and a 45° corner 1/4 (P7(a)), and a near-right obtuse face gives A/2 and A/4 under the mixed rule. The shares cancel across the fan: a regular valence-6 vertex of the split-quad pattern collects two right-angle corners and four 45° corners, 2 · 1/2 + 4 · 1/4 = 2 face areas, the same as 6 · 1/3. The two areas differ where that pattern breaks: at irregular vertices (valence 4: 4 · 1/2 against 4 · 1/3; valence 8: 8 · 1/4 against 8 · 1/3) and at strongly obtuse faces. On the pile the median deviation is 4.5 %, the 95 % quantile 25 %. The test's barycentric icosphere line reports the worst K error 14.8 % at n = 3 (radius 2), at the twelve valence-5 vertices, against 0.55 % with mixed areas: a valence-5 vertex has five triangles, a third of which is less than its Voronoi cell.
</details>

<details><summary>T2</summary>

The Gauss–Bonnet error grows from 2.0 × 10⁻¹² to 6.0 × 10⁻⁵ on the face and from 1.2 × 10⁻¹² to 1.2 × 10⁻⁵ on the pile (measured with the angles alone computed in `Vector3`). Measured on a copy of `game/`: 7 checks of `test_22_discrete_curvature.gd` fail (Gauss–Bonnet of the icosphere, 1.6 × 10⁻⁶; of the torus, 4.2 × 10⁻⁷; of the hemisphere and of the two shapes in one mesh; the jittered grid's K, now 8.6 × 10⁻⁸, and its sum), and 3 of `test_22_curvature_scene.gd` (both rocks and the pile's components). The cube and the regular grid pass: their coordinates are small integers, which `Vector3` holds without rounding, and their angles are multiples of π/4.
</details>

<details><summary>T3</summary>

Measured quantiles of |K| on the boulders: 0.75 → 1.94 /m², 0.95 → 26.8 /m², largest 320 /m². At 0.75 (range ±1.94 /m²) the perched stone's dome turns red and its junction blue, the flanks show red and blue streaks that follow the lines of the surface-nets grid, and a quarter of the vertices saturate at the end colors. At 1.0 the largest value sets the range: every vertex but a few maps to the neutral gray.
</details>

<details><summary>T4</summary>

With one range (95 % quantile over both rocks: K ±32.1 /m², H ±6.36 /m), the boulders' range grows from ±26.8 to ±32.1 /m² for K, and their H range from ±3.97 to ±6.36 /m: the H map of the boulders fades toward gray, since the climbing face's knobs and rounded edges set the range. The K map changes little (20 % wider): the K ranges were close to begin with, because the boulders' irregular vertices set a wide K range of their own (O5). One color now means one number on both rocks, at the cost of the boulders' contrast.
</details>

<details><summary>T5</summary>

|H| grows or stays at every vertex: the length of the gradient includes its tangential part, |∇A| = |∇A · N| / √(1 − t²) with t the tangential fraction. Measured t: median 0.0011 and 90 % quantile 0.058 on the face, 0.022 and 0.212 on the pile; at t = 0.212, |H| grows by 2.3 %. On the flat grids the gradient is zero and nothing changes; on the icosphere the gradient is radial. Measured on a copy of `game/`: both tests pass. The change is largest where the triangulation is least symmetric: at irregular vertices of the pile.
</details>

<details><summary>T6</summary>

The light multiplies the colors: under the low evening sun of the scene (17:30; N · L 0.26 on the face, Lesson 20) the neutral gray of the flat parts turns into a darker, warm gray, and the knobs' reds into dark reds on their shaded sides; neither is on the color bar. The shading gives back the shape: knobs read as relief again. The colors and the relief can be separated by a light that follows the camera, which keeps the shading but makes it independent of the sun.
</details>
