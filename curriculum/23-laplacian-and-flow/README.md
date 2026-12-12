# Lesson 23. Laplacian smoothing and flow

Lesson scene: `game/scenes/lessons/23_laplacian_and_flow.tscn`. Open it and press **Cmd+R** (Run Current Scene; F6 on Windows and Linux). **Cmd+B** (Run Project; F5 on Windows and Linux) runs the newest lesson's scene instead (`run/main_scene`). The scenes of Lessons 00–22 are unchanged.

## 1. Orientation

Lesson 22 measured the mean curvature of the rock mesh with the cotan formula: at each vertex, a weighted sum of the edges to its neighbors. This lesson treats the same sum as an operator, the discrete Laplacian, writes it as a matrix, and uses it to move the surface. It treats seven questions:

1. Why do two different discretizations of Δ, by test functions (the finite element method) and by dual cells (discrete exterior calculus), give the same matrix? (DDG §6.2, §6.3.)
2. What are the properties of that matrix, and which of them survive the negative weights of the rock meshes? (DDG §6.1, Exercise 6.4.)
3. How is a matrix with 59 432 nonzeros among 72 million entries stored and multiplied? (DDG §6.4.)
4. How is L x = b solved without forming an inverse? (Conjugate gradients, with a diagonal preconditioner.)
5. How do boundary conditions enter? (DDG §6.5, §6.7: the Poisson equation with Dirichlet and Neumann conditions.)
6. Why does the explicit step of the heat flow need a time step below a bound, and why does the implicit step not? (DDG §6.6.)
7. What does mean curvature flow do to a rock, and how can its shrinking be undone? (Backward Euler, volume restoration.)

The method: a class `SparseMatrix` stores a matrix in compressed rows and multiplies it with a vector; `ConjugateGradient` solves symmetric positive definite systems with it; `CotanLaplacian` assembles L from Lesson 22's cotan weights and takes Lesson 22's vertex areas as the mass matrix M; `MeanCurvatureFlow` takes steps of f_t = Δf on a copy of a Lesson 21 `HalfedgeMesh`. In the scene, a node `WeatheredRock` places a copy of the boulder pile beside the original and rounds it by five implicit steps, on a worker thread; **Return** takes one more step, **Shift+Return** one explicit step, **Backspace** resets. The copy's collision is a trimesh of the flowed triangles. A tool, `tools/laplacian_flow.sh`, runs the measurements of section 4 (O5–O7).

Goal served (`plan.md`): "as much as possible I want to use (differential) geometry (see the DiscreteDifferentialGeometry pdf) to create surfaces and effects, rather than having to model by hand", and "walkthroughs of the technical (coding) that this project requires".

Files:

| File | Role |
|---|---|
| `game/src/mesh/sparse_matrix.gd` | `SparseMatrix`: compressed sparse rows (CSR) with 64-bit values; `Triplets` and `from_triplets()`; `multiply()`, `get_entry()`, `diagonal()`, `row_sum()`, `asymmetry()`, `quadratic_form()`, `scaled_plus_diagonal()`, `memory_bytes()`. |
| `game/src/mesh/conjugate_gradient.gd` | `ConjugateGradient.solve(A, b, x0, tolerance, max_iterations, preconditioned)` → `Result` (`x`, `iterations`, `residual`, `converged`, `history`, `milliseconds`). |
| `game/src/mesh/cotan_laplacian.gd` | `CotanLaplacian`: `build(curvature)`, `from_mesh()`; `matrix` (L), `masses` (M), `on_boundary`; `apply()`, `pointwise()`, `solve_poisson()` (Neumann or Dirichlet), `largest_eigenvalue()`. |
| `game/src/mesh/mean_curvature_flow.gd` | `MeanCurvatureFlow`: `step(h, scheme)` (implicit or explicit), volume restoration, `reset()`; `StepReport`; enclosed volume, area, centroid, lowest vertex, normals. |
| `game/src/mesh/weathered_rock.gd` | `WeatheredRock` (Node3D): the flowed copy of a source rock, its trimesh collision, steps on a `WorkerThreadPool` task, `describe()` for the HUD. |
| `game/src/lessons/laplacian_and_flow.gd` | Scene root. Extends `discrete_curvature.gd` (Lesson 22); keys **Return**, **Shift+Return**, **Backspace**; places `Weathered` on the terrain; writes `HUD/FlowLabel`. |
| `game/scenes/lessons/23_laplacian_and_flow.tscn` | The Lesson 22 scene plus `Weathered` and `HUD/FlowLabel`; `Curvature` starts off; the player starts north of the two piles. |
| `game/project.godot` | Input actions `step_flow`, `reset_flow`; `run/main_scene`. |
| `tools/laplacian_flow.sh`, `tools/godot/laplacian_flow.gd` | Measurements (O5–O7): sphere, rocks, explicit. Headless. |
| `game/tests/test_23_laplacian_flow.gd`, `test_23_flow_scene.gd` | Tests (section 3.7). |
| `docs/decisions/0023-laplacian-and-flow.md` | Why CSR and conjugate gradients in GDScript, which sign, which time step, which restoration, why a worker thread. |

Controls, in the running game: **Return** queues one implicit step of length h = 0.01 m² (the `step_size` of `Weathered`). **Shift+Return** queues one explicit step of the same length. **Backspace** returns the copy to the unflowed mesh. Every key of the Lesson 22 scene still works; **`** (Lesson 22) colors the original pile and the climbing face, not the copy. The detail keys of Lesson 20 (**[ ] ' \**) change the copy with the original, since both use `detail_rock_material.tres`; **F5** (Lesson 17) changes the shading of the original only. No standard gamepad button is free; the keys have none.

The HUD label `FlowLabel` (top left, in the place of the Lesson 01–16 label, and shown while Lesson 17's label is shown; F7 swaps them) lists: the number of steps and the flow time t; whether a step is running on the worker thread; the boundary condition and the restoration; the explicit bound 2/λmax of the unflowed pile; for the last step its time (weights, solve, mesh, collision), the conjugate gradient iterations of x, y and z and the largest of their residuals, the largest and mean distance a vertex moved, and the enclosed volume before and after the restoration; the area before the flow and now.

Reading:

- Keenan Crane, *Discrete Differential Geometry* (`discreteDifferentialGeometry.pdf`), chapter 6. §6.1, pp. 101–103: harmonic functions, the solvability of Δφ = ρ on a closed surface (Exercises 6.1–6.2), Green's first identity (Exercise 6.3), semi-definiteness (Exercise 6.4). §6.2, pp. 104–108: Galerkin projection with hat functions, Exercises 6.5–6.8, the cotan formula. §6.3, pp. 108–111: d ⋆ d, the symmetric system with the cell areas on the right-hand side, Exercise 6.9. §6.4, pp. 111–113: matrices of mesh operators, sparse matrices as lists of triples. §6.5, pp. 113–114: L u = Mρ, stiffness and mass matrices, Coding 16–20. §6.6, pp. 114–116: the heat equation, forward and backward Euler, (I − hΔ) f_h = f_0, Coding 21–22. §6.7, pp. 116–120: Dirichlet conditions in block form (§6.7.1), Neumann conditions and the one-sided cotan weight at boundary edges (§6.7.2). Printed page numbers; the PDF page index is one higher.
- Mathieu Desbrun, Mark Meyer, Peter Schröder, Alan H. Barr, "Implicit Fairing of Irregular Meshes using Diffusion and Curvature Flow", SIGGRAPH 1999: implicit integration of the flow, the cotan curvature normal, the rescaling that keeps the volume.
- Jonathan R. Shewchuk, "An Introduction to the Conjugate Gradient Method Without the Agonizing Pain", Carnegie Mellon University, technical report CMU-CS-94-125, 1994: the quadratic form, steepest descent, conjugate directions, preconditioning.
- Magnus R. Hestenes, Eduard Stiefel, "Methods of Conjugate Gradients for Solving Linear Systems", *Journal of Research of the National Bureau of Standards* 49(6), 1952, 409–436: the method.
- Yousef Saad, *Iterative Methods for Sparse Linear Systems*, 2nd edition, SIAM, 2003: sparse storage formats (chapter 3), Krylov methods and preconditioners.
- Michael Kazhdan, Jake Solomon, Mirela Ben-Chen, "Can Mean-Curvature Flow Be Modified to Be Non-singular?", *Computer Graphics Forum* 31(5), 2012 (SGP): a flow that keeps the stiffness matrix of the first step (exercise E5).
- Nicholas Sharp, Keenan Crane, "A Laplacian for Nonmanifold Triangle Meshes", *Computer Graphics Forum* 39(5), 2020 (SGP): a Laplacian on nonmanifold meshes without cutting them, by which heat would cross the contacts inside the cleft that Lesson 21 cuts (P9(c), Lesson 21 R2).

Full entries: `docs/references.md`.

No earlier exercise is solved here. Lesson 21 E3 (adjacency matrices as triples) stays open: `SparseMatrix` assembles L from Lesson 22's weights, not from incidence matrices. Lesson 22 E6 (discrete curvature in `CUSTOM0`) stays open: the copy carries the source's `CUSTOM0` unchanged, so its weathering colors are those of the unflowed rock. Lesson 01 E5 stays open: `MeanCurvatureFlow.normals()` computes one area-weighted normal per vertex of the rock copy for drawing, and touches neither the terrain nor the comparison of definitions that E5 asks for. No Lesson 00–22 script, shader or scene changes; `test_22_curvature_scene.gd` hands its `run/main_scene` check to `test_23_flow_scene.gd`, and the Lesson 22 README says so.

Earlier questions that point here: Lesson 21 R2 (nonzeros of L; should heat pass through the pile's cuts?), Lesson 22 R1 (negative weights and the maximum principle) and Lesson 22 R2 (which way a knob and its ring move under the flow). Reread them before section 4.

## 2. Predict

Notation: vertices i, j; w_ij = ½(cot α_ij + cot β_ij) the cotan weight of edge ij (Lesson 22); A_i the vertex area (mixed Voronoi); L the cotan matrix, M = diag(A_i); h the time step. **Sign convention of this lesson** (DDG §6.3 and Exercise 6.4): (L u)_i = Σ_j w_ij (u_j − u_i), so L_ij = w_ij, L_ii = −Σ_j w_ij, and Δ ≈ M⁻¹L is negative semi-definite. H is the mean of the principal curvatures, positive on a sphere with outward normals (Lessons 09 and 22), so that Δf = −2HN (P7). DDG §6.6 (p. 115) writes Δf = 2HN: on a sphere Δf points inward, so in DDG's formula either N points inward or H is negative there. The two formulas describe the same vector; only the convention for N and H differs. Godot's front faces run clockwise as seen by the camera.

- **P1. The cotan formula from hat functions and from dual cells; the mass matrix.** Take the triangle a = (0, 0), b = (1, 0), c = (0, 1) and the hat functions φ_a, φ_b, φ_c (linear, 1 at their vertex, 0 at the other two). (a) Write each φ as a function of (x, y) and its gradient. (b) Compute ⟨∇φ_b, ∇φ_b⟩ and ⟨∇φ_a, ∇φ_b⟩ over the triangle and compare with DDG Exercises 6.7 and 6.8. (c) A square grid of spacing s is split into such triangles along one diagonal of every square. Show that the weight of every diagonal edge is 0 and that of every axis edge is 1, so that row i of L is u_E + u_W + u_N + u_S − 4u_i. What is A_i at an interior vertex, and what is (M⁻¹L u)_i? (d) The Galerkin method also puts the test functions on the right-hand side: ∫ ρ φ_i dA with ρ = Σ_j ρ_j φ_j gives the FEM mass matrix ⟨φ_i, φ_j⟩ = ∫ φ_i φ_j dA. On the triangle of (a), compute ∫ φ_b² dA and ∫ φ_b φ_c dA, and write both as fractions of the triangle's area A. Sum one row of the 3 × 3 block. Replacing every row of the mass matrix by its sum on the diagonal is called lumping: which vertex area does it give? Compare with the mixed Voronoi area of Lesson 22, which `CotanLaplacian` uses. (e) The route of discrete exterior calculus (DDG §6.3): (du)_ij = u_j − u_i on edge ij; the Hodge star turns it into the flux through the dual edge, (⋆du)_ij = (|e*_ij| / |e_ij|)(u_j − u_i); d sums the fluxes around the dual cell C_i. Place the dual vertices at the circumcenters of the triangles. Show that the dual edge e* lies on the perpendicular bisector of e, and that |e*| / |e| = ½(cot α + cot β), α and β the angles opposite e (DDG Exercise 6.9; Lesson 22 used the result). Hint: the angle at the circumcenter over a side is twice the inscribed angle opposite it. What changes when α is obtuse? (f) Conclude that (d⋆du)_i is entry i of L u. Write the same with matrices: d0 is the E × V signed incidence matrix (Lesson 21's signed A0, −1 at the tail of each edge, +1 at its head), ⋆1 = diag(|e*| / |e|). Compute d0ᵀ ⋆1 d0 and compare with L. With Lesson 21's signed face–edge matrix d1, what is d1 d0?
- **P2. Sparse storage.** (a) A row of L holds one entry per neighbor and the diagonal. On a closed triangle mesh E ≈ 3V (why?). How many nonzeros does L of the climbing face have (V 8492, E 25 470)? How many bytes do CSR arrays need with 4-byte column indices, 4-byte row starts and 8-byte values, and how many a dense 64-bit matrix? (b) The pile has V 4258, E 12 766. V + 2E = 29 790; the measured count is 29 766. What do the 24 missing entries say about the pile's mesh (Lesson 21's cut)?
- **P3. Properties of L.** (a) Why is L symmetric? (b) Why do its rows sum to zero, and what does that say about constant functions? (c) Show uᵀLu = −Σ_edges w_ij (u_i − u_j)². (d) With all w_ij > 0 this is ≤ 0. On the rocks, 16–18 % of the weights are negative (Lesson 22). Is L still negative semi-definite? Hint: DDG §6.2 builds L as the stiffness matrix ⟨∇φ_i, ∇φ_j⟩ (with the sign of this lesson, its negative); what is uᵀ(−L)u in terms of the piecewise linear function u? (e) On the cut pile (three components), what is the kernel of L?
- **P4. Linear functions.** Let u be linear on a flat mesh: u(p) = g · p + c. (a) With the FEM view, (L u)_i = −∫ ∇u · ∇φ_i dA. Show that this is 0 at an interior vertex. Hint: ∇u is constant; what is ∫ ∇φ_i dA over the star of i? (b) Why does the argument fail at a boundary vertex? (c) Lesson 22 P6(c) asked the same of the area gradient. Show that L applied to the x coordinates of the vertices gives −∂A/∂x_i, Lesson 22's area gradient with its sign flipped.
- **P5. The explicit step.** Write the heat flow u_t = M⁻¹L u. Let (−λ, e) be an eigenpair of M⁻¹L, λ ≥ 0. (a) One forward Euler step multiplies the component along e by 1 − hλ. For which h does no component grow? (b) One backward Euler step, (M − hL) u' = M u, multiplies it by what? For which h is that stable? (c) For the grid of P1(c), the fastest mode alternates in sign like a checkerboard. Show that λ_max = 8/s² and h* = 2/λ_max = s²/4. (d) The pile's mean edge length is 0.141 m. Predict h* from (c). The measured λ_max is 1.23 × 10⁵ /m². What could make it so much larger?
- **P6. Conjugate gradients.** (a) For a symmetric positive definite matrix with condition number κ, the error falls at least by (√κ − 1)/(√κ + 1) per iteration. If κ of M − hL grows in proportion to h for large h, how should the number of iterations grow from h = 10⁻⁴ to 3 × 10⁻²? (b) In exact arithmetic CG ends after at most n iterations. Predict the count for the 50 × 50 matrix with 2 on the diagonal and −1 beside it. (c) The Jacobi preconditioner divides each row by its diagonal. For which h does that change the iteration count the most, small or large? (Hint: which matrix dominates M − hL in each case, and how much do the masses vary?)
- **P7. A shrinking sphere.** (a) On a sphere of radius r, Δf = −2HN = −(2/r)N. Solve r' = −2/r with r(0) = r0. When does the sphere vanish? (b) If H were defined as k1 + k2 and the flow written f_t = −HN, would the law change? (c) The implicit step of `MeanCurvatureFlow` builds L from the positions at the start of the step and applies it to the new positions. On a sphere, M⁻¹L scales as 1/r² (the weights in L do not change, the masses grow as r²). Derive r' = r³/(r² + 2h) for one step. Does it lag behind or run ahead of the exact solution? Compute r² after 20 steps of h = 0.01 from r0 = 1 and compare with 1 − 4t.
- **P8. Volume.** (a) A surface moving with normal speed v_n changes its volume at the rate ∫ v_n dA. For f_t = −2HN, write dV/dt. (b) On the pile, Σ_i ∇_i A · N_i = 2∫H dA measures 102.6 m (Lesson 22's arrays; ∇_i A is in meters). Predict the volume lost in one step of h = 0.01 m², and the restoring scale s = ∛(V0 / V) with V0 = 24.48 m³. (c) The scale acts about the centroid. What does it do to the lowest vertex, and why does the flow shift the copy up or down afterward?
- **P9. Boundary conditions.** (a) The Neumann problem Δφ = ρ with zero flux has a solution only if ∫ρ dA = 0 (DDG §6.7.2). Why? What does `solve_poisson()` do to ρ, and what to φ? (b) The Dirichlet problem for u = x² + z² with Δu = 4 on the grid of P1(c): why does the discrete solution equal x² + z² at every vertex? (c) On the pile, Lesson 21's cut leaves 32 boundary vertices inside the split boulder's cleft. Under the flow with Neumann conditions, does anything pass between the two halves? What happens to the boundary vertices under Dirichlet conditions, and what does the volume restoration then do to them?
- **P10. A Poisson problem on the sphere.** The function z on the unit sphere satisfies Δz = −2z (a first spherical harmonic). What is the solution of Δφ = z with mean 0? Would you expect the discrete solution to converge, and at which order, on the icosphere (a regular mesh, Lesson 22 O7)?
- **P11. The maximum principle** (Lesson 22 R1). (a) If every w_ij ≥ 0, M − hL has a positive diagonal and non-positive off-diagonal entries, and is diagonally dominant. Such a matrix has an inverse with no negative entry. Conclude that one implicit heat step from a temperature that is 1 at one vertex and 0 elsewhere gives no negative temperature. (b) With negative weights some off-diagonal entries −h w_ij are positive. Predict whether negative temperatures appear for a small step and for a large one.

## 3. Read

### 3.1 Storage: `sparse_matrix.gd`

Read the header: the 3 × 3 example shows the three arrays of compressed sparse rows. Row i's entries are `columns[k]`, `values[k]` for k from `row_starts[i]` to `row_starts[i + 1] − 1`. `Triplets` collects (row, column, value) in any order, duplicates allowed: DDG §6.4's "list of triples".

`from_triplets(n, triplets)` turns the list into CSR in four steps. Read them in order: (1) count the entries of each row, one diagonal included; (2) prefix sums give each row's first slot; (3) a counting sort by row drops each triplet into its row's block, the diagonal first; (4) in each row, an insertion sort by column (read the Q/A on why insertion sort) and a merge that adds equal columns. Every diagonal is stored, so that `scaled_plus_diagonal()` can form D + sA with the same pattern.

`multiply(x)` is the loop the whole lesson runs on: one multiply-add per stored entry. Read the other queries: `get_entry()` (a linear search in one row), `diagonal()`, `row_sum()`, `asymmetry()` (the largest |A_ij − A_ji|), `quadratic_form()` (xᵀAx), `memory_bytes()`. `scaled_plus_diagonal(s, d)` shares `row_starts` and `columns` with the original (a packed array assigned to a second object is the same array, not a copy; the method writes only its own new `values` array, and its callers change only `values`).

### 3.2 Solving: `conjugate_gradient.gd`

Read the header's two paragraphs: the quadratic φ(x) = ½xᵀAx − bᵀx, whose minimum solves Ax = b, and why A-orthogonal directions take fewer steps than steepest descent. Then `solve()`:

1. The inverse diagonal of A (all ones without preconditioning). Read the Q/A.
2. r = b − Ax0, z = D⁻¹r, p = z. With b = 0 the solution is 0 and the loop is skipped.
3. The loop: the product Ap, the step α = (rᵀz) / (pᵀAp) (read the Q/A on why this α, and the Q/A on pᵀAp ≤ 0), the updates of x and r, the relative residual ‖r‖ / ‖b‖ recorded in `history`, the new z, β = (r_newᵀz_new) / (rᵀz) and the new direction p = z + βp. Read the Q/A on why one correction makes p A-orthogonal to all earlier directions.

The residual r is updated by r ← r − αAp, not recomputed as b − Ax. In exact arithmetic the two agree; `test_23_laplacian_flow.gd` compares them at the end.

### 3.3 The Laplacian: `cotan_laplacian.gd`

Read the header's sign convention and its last paragraph on the boundary. `_build()` loops over the edges, not over vertex pairs; read the Q/A (the pile's length-2 boundary loops). Each edge adds four triplets: w at (i, j) and (j, i), −w at (i, i) and (j, j). The masses are Lesson 22's `vertex_areas`, a lumped (diagonal) mass matrix (P1(d)). `apply()` is L u (the Laplacian integrated over each dual cell), `pointwise()` is M⁻¹L u.

`solve_poisson()` solves L φ = Mρ (DDG §6.5, equation 1). Read its two Q/A: why it solves with −L and −Mρ, and why it shifts φ to mean zero. With Neumann conditions it first removes the mass-weighted mean of ρ (P9(a)). `_solve_dirichlet()` follows DDG §6.7.1 in its symmetric form: known values move to the right-hand side, boundary rows and columns become those of the identity, so that CG still sees a symmetric matrix.

`largest_eigenvalue()` estimates λ_max of −M⁻¹L by power iteration with a Rayleigh quotient in the M inner product. Read the two Q/A: the iteration matrix is not symmetric, but it is similar to one that is; and the start vector is pseudo-random, because a start with a pattern can miss the top mode (O6).

### 3.4 The flow: `mean_curvature_flow.gd`

Read the header's table: Δf = −2HN, f_t = Δf, the explicit and implicit steps, the restoration. Then:

- `_init()` and `reset()`: 64-bit copies x, y, z of the source positions, and `mesh`, a copy made by `_with_positions()`. Read its Q/A: why the copy shares the source's connectivity arrays instead of building a new `HalfedgeMesh` from the triangles. The source, cached by Lesson 21's inspector and drawn by Lesson 22's map, keeps its positions.
- `step(h, scheme)`, step 1: `DiscreteCurvature.compute()` and `CotanLaplacian.build()` on the current positions. Read the Q/A on fixed vertices (Dirichlet boundary, vertices without area).
- Implicit: `_implicit_system()` forms M − hL and replaces the rows and columns of fixed vertices by the identity (read its Q/A). For each coordinate, the right-hand side h L f and one CG solve. Read the Q/A on why the unknown is the change d = f' − f.
- Explicit: d = h M⁻¹ L f.
- Step 2: the largest and mean displacement; a step that moves a vertex farther than `divergence_limit` is undone (`finite` false).
- Step 3: `_restore_volume()` (s = ∛(V0 / V) about the centroid; read why it skips a collapsed mesh), then `keep_base`, then the new positions written into `mesh` at once (read the Q/A).
- Measurements: `enclosed_volume()` (read the Q/A on the minus sign and on the pile's small holes), `centroid()`, `lowest()`, `surface_area()`, `mean_radius()`, `positions()`, `normals()` (read the Q/A on why not Lesson 22's normals).

### 3.5 The copy: `weathered_rock.gd`

The header lists how the node, its source, the inspector and the flow relate, and what the flow does not change: Lesson 15's holds, which `ClimbableRock` finds in the climbing face's SDF, and the weathering colors, which come from the source's `CUSTOM0`.

- `_process()` drives everything on the main thread: it collects a finished task (`WorkerThreadPool.is_task_completed()`, then `wait_for_task_completion()`), restarts when the source shows a new `Mesh` object, applies a pending reset, and starts the next queued step when no task runs (read the Q/A: one task at a time, so that no step writes positions that the λ_max estimate is reading).
- `_start()`: the halfedge mesh from `HalfedgeInspector.mesh_for()` (Lesson 21's cache), a new flow, the source's `CUSTOM0` array, the material, the queue of `start_steps` implicit steps and, first, the λ_max estimate.
- `_run()` copies the exports into the flow (read the Q/A on why here) and starts `_work()` as a task, or calls it in place when `threaded` is off. Read the Q/A of `_work()`: what a function on a worker thread may touch. `_finish_step()` takes the result over on the main thread.
- `_apply()` builds the `ArrayMesh` from the flow's faces (indices in Lesson 21's face order, so the winding stays clockwise), the flow's positions and normals, and `CUSTOM0` looked up through `input_vertex` (read the Q/A: the pile's split copies). Then the collision: read the Q/A. `create_trimesh_shape()` makes a `ConcavePolygonShape3D` of the flowed triangles after every step.
- `_exit_tree()`: read the Q/A on waiting for a running task.
- `_ready()` adds the node to the group `computes_after_start` (read the Q/A), and `is_ready()` returns `is_idle()`: `tools/render_check.sh` waits for the start steps before its screenshot, as it waits for Lesson 24's `SurfaceFlow`.
- `describe()` writes the HUD lines.

### 3.6 The root and the scene

`src/lessons/laplacian_and_flow.gd` sets the copy's height from the terrain under its origin (read the Q/A), turns the camera toward a point between the two piles, maps **Return** and **Backspace** to `step()` and `reset()` (read the Q/A on Shift+Return), and writes `describe()` into `HUD/FlowLabel`. The scene is the Lesson 22 scene with the root renamed `LaplacianAndFlowLesson` and its script replaced, `Curvature.start_quantity` 0 = OFF (the Lesson 22 scene starts on 1 = K), the player at (5, ·, 20.5), north of the two piles, and two new nodes: `Weathered` at (14, ·, 23) with source `../Rocks/Boulders`, inspector `../Halfedges` and the material of the boulders, and `HUD/FlowLabel`.

### 3.7 Tests, the tool, and the interface for Lesson 24

`test_23_laplacian_flow.gd` checks: the CSR layout and the summing of duplicates; L symmetric with rows summing to zero on the icosphere, the torus and a grid; uᵀLu < 0 for random u; L applied to the x coordinates equals −Lesson 22's area gradient; L of a linear function is zero at the interior vertices of a jittered flat grid and not at its boundary vertices; CG on the 50 × 50 matrix of P6(b) and on M − 0.01 L of the icosphere against known solutions; the Dirichlet problem of P9(b) and the Neumann problem of P10; the sphere's radius against the recursion of P7(c) and against r0² − 4t, first order in h; λ_max of the icosphere n = 1 against a dense eigensolver (O6); explicit steps roughen a jittered sphere at 3h*, implicit steps smooth it; at 10h*, three implicit steps (t = 0.19, before the sphere vanishes at 0.25) follow the recursion of P7(c) to 5 × 10⁻⁴, and three explicit steps throw a vertex out to 1.87 r0; the volume restoration, `keep_base`, an untouched source, `reset()`, fixed Dirichlet vertices.

`test_23_flow_scene.gd` runs the scene: the wiring, the copy on the terrain, the start steps on the worker thread while frames go on, one task at a time, the copy's vertices, `CUSTOM0`, restored volume and base, the untouched Boulders mesh, the trimesh against the flowed corners, a ray onto the copy's top, the group `computes_after_start` and `is_ready()`, the climbing face's holds, the three keys, and the input map with the bindings of Lessons 15–22. The `run/main_scene` check moved to `test_24_flow_scene.gd` (Lesson 24).

`tools/laplacian_flow.sh [sphere|rocks|explicit|all]` prints the measurements of O5–O7 (about 40 s for all).

Lesson 24 solves Poisson problems on the same meshes (DDG §8.1): it can build a `CotanLaplacian` from a `DiscreteCurvature` and call `solve_poisson()`, or assemble its own matrices with `SparseMatrix.Triplets` and solve them with `ConjugateGradient` (decision 0023).

## 4. Run and observe

Open `scenes/lessons/23_laplacian_and_flow.tscn` and press Cmd+R. The player stands north of the two piles, facing south: the copy on the left (east), the original on the right.

- **O1. The start.** Read `FlowLabel` while the five start steps run. Watch the frame time on `LightLabel` (Lesson 18's "frame" entry): does the game stall while a step runs? When the label reads "idle", compare the two piles: the joint between the perched stone and the tor, the rims of the cleft in the split boulder, the outline of each stone. Which features changed, which did not? Read the area before and after, and the volume line.
- **O2. More steps.** Press **Return** five times, one at a time, and note the CG iterations and the time of each step. Do they stay constant? Look at the joint under the perched stone after each step. Then press **Backspace**.
- **O3. An explicit step.** Press **Return** until five steps show again (or restart the scene), then **Shift+Return** once. Compare the HUD's largest and mean move with the implicit step's. Where on the copy did something change? Press **Shift+Return** again and read the HUD. Compare the step length h with the bound on the HUD's fourth line.
- **O4. Standing on the result.** Walk onto the copy and onto the original (Lesson 02's walker climbs slopes up to 45°). Does the copy's surface carry the player where it is drawn? Then walk to the climbing face (Lesson 15, key **0** in front of it). Which surface does climbing use?
- **O5. The bound, measured (DDG §6.6).** Run `tools/laplacian_flow.sh explicit` (about 15 s, no window). Read the heat flow lines: a random function on the pile, L held fixed, 200 explicit steps at 0.5 to 1.1 times h*. Where is the boundary between decay and growth, and how sharp is it? Then read the flow lines, where the weights are recomputed at each step: does the same bound appear? Compare with P5.
- **O6. The sphere.** Run `tools/laplacian_flow.sh sphere`. Compare the λ_max column with P5(c) (the icosphere's edge length halves with each n). Read the Poisson column against P10, and the flow table against P7.
- **O7. The rocks.** Run `tools/laplacian_flow.sh rocks`. Check P2 against the size lines, P5(d) against λ_max and the Gershgorin bound, P6 against the CG lines, and P8 against the ten-step table. From the time lines, compute how long one implicit step of the pile and of the climbing face takes, and decide whether either fits in a 16.7 ms frame.

## 5. Tweak

Restore each change after the observation. The exports of `Weathered` can be changed in the Remote scene tree while the game runs; the next step uses them. Press **Backspace** and then **Return** five times to compare with the start.

- **T1. No restoration.** Set **Restore** to None and **Keep Base** off. What happens to the volume, the area and the lowest vertex after five steps? Which way does the copy move?
- **T2. Restoration without the base.** Restore on, **Keep Base** off. How far does the base move, and in which direction?
- **T3. Dirichlet.** Set **Boundary** to Dirichlet. Where are the boundary vertices of the pile (Lesson 21 O4)? After five steps, did they stay in place? Then set **Restore** to None as well and repeat; then turn **Keep Base** off too. Explain the three results with P9(c) and P8(c).
- **T4. Without Jacobi.** Turn **Preconditioned** off. Compare the iterations of five steps with the start, and the shape.
- **T5. A loose tolerance.** Set **Tolerance** to 0.0001. How many iterations does each step save, and how far do the vertices end up from the default run? Then try 1e-12.
- **T6. One long step.** In the scene, set **Step Size** to 0.05 and **Start Steps** to 1, and run. Compare with five steps of 0.01: which is rounder, and why (P7(c))?
- **T7. Barycentric areas.** Set **Area Rule** to Barycentric. Does the explicit bound change? Does the shape?
- **T8. On the main thread.** Turn **Threaded** off and press **Return**. Watch the frame time and the camera while the step runs.

## 6. Exercises

- **E1 ★ Two other solvers.** Write a Jacobi iteration (x ← x + D⁻¹(b − Ax)) and a Gauss–Seidel iteration for M − hL. Plot the relative residual against the iteration count for h = 10⁻³ and 10⁻² on the pile next to `ConjugateGradient`'s `history`. How many iterations does each need for 10⁻⁸?
- **E2 ★ Heat on the rock.** Put a unit of heat at the vertex under the crosshair (Lesson 21's inspector) and run implicit heat steps (M − hL) u' = M u, u a scalar, showing u on an overlay mesh with Lesson 22's `Colormap.sequential()`. Check that Σ A_i u_i stays constant. Where on the pile does heat stop (P9(c))?
- **E3 ★★ The bound by bisection.** For the scalar heat flow of O5, find the largest stable h by bisection (growth or decay of max |u| over 200 steps) to three digits, and compare with 2/λ_max from `largest_eigenvalue()`. Then find the two vertices that carry the fastest mode, and print the angles of their triangles.
- **E4 ★★ Volume per stone.** Restore the volume of each connected component on its own, about that component's centroid. Compare the copy with the default after ten steps: the perched stone's joint, the halves of the split boulder. Which choice would you call weathering?
- **E5 ★★ Conformalized flow.** Following Kazhdan, Solomon and Ben-Chen (2012), keep L of the first step and recompute only M at each step. Compare the CG iterations, λ_max after ten steps, and the shape near the perched stone with this lesson's flow.
- **E6 ★★ Colors that follow the flow.** The implicit step's change d is about h Δf = −2hHN. Estimate H at each vertex from the last step's d and the vertex normal, and write it into the copy's `CUSTOM0` in place of the source's values. Compare the weathering colors of the copy with those of the original.
- **E7 ★★ An incomplete Cholesky preconditioner.** Implement an incomplete Cholesky factorization with the sparsity of A (IC(0)) and use it in `ConjugateGradient` in place of D⁻¹. Compare iterations and time per solve with Jacobi on the pile and the climbing face for h = 10⁻⁴ … 3 × 10⁻².
- **E8 ★ Poisson on the rock.** Solve Δφ = ρ on the climbing face with ρ = +1 on the vertices of one knob and −1 on another (DDG Coding 20), and show φ with `Colormap.diverging()`. Check that ∫ρ = 0 is needed, and what `solve_poisson()` does when it is not.
- **E9 ★★★ Remove the slivers.** The explicit bound and the CG iterations depend on a few triangles with angles below 1° (O5). Write an edge flip for the halfedge mesh of the flow's copy (it changes the copy's connectivity, so the copy needs its own arrays), and flip every interior edge whose weight is negative (the intrinsic Delaunay condition). Measure λ_max, the bound and the iterations before and after.

## 7. Reflect

- **R1.** Lesson 24 decomposes a vector field into a gradient, a divergence-free part and a harmonic part (DDG §8.1); each of the first two comes from a Poisson solve. Which matrices of this lesson does it need, and what do the boundary conditions of P9 become for a field on the terrain (a disk) and on the closed climbing face?
- **R2.** The implicit step multiplies a mode of frequency λ by 1/(1 + hλ), the explicit step by 1 − hλ. Compare with Lesson 14's one-pole filter and its semi-implicit Euler spring, unstable above ω dt = 0.828. What plays the role of the sample rate, and what of the cutoff frequency?
- **R3.** The flow rounds the rock but cannot run for long: the triangles degenerate (O2). Lesson 31 builds editor tools. Would you weather rocks in the editor and save the meshes, or at load, or at run time? What would each cost, and what would each allow?
- **R4.** Lesson 25 makes water flow along −∇h. On the rock, a gradient of a scalar on vertices is a field on faces. Which scalar would make water run along the weathered copy, and which Poisson problem would give it?
- **R5.** Lesson 15's holds come from the SDF; the copy's collision from its triangles. If climbing were to use the weathered copy, which of Lesson 15's tests would need values from the mesh, and which estimates of Lesson 22 could supply them?
- **R6.** Lesson 28 maps game state to music. The eigenfunctions of L are the surface's vibration modes, and the flow damps each by its own factor. Which rock features would you map to which partials if the rock were an instrument?

## 8. Answers

<details><summary>P1</summary>

(a) φ_b = x, φ_c = y, φ_a = 1 − x − y; gradients (1, 0), (0, 1), (−1, −1).

(b) The area is ½. ⟨∇φ_b, ∇φ_b⟩ = ½ · 1 = ½. The angles opposite b's two edges are at a (90°, cot 0) and at c (45°, cot 1): ½(0 + 1) = ½ (Exercise 6.7). ⟨∇φ_a, ∇φ_b⟩ = ½ · (−1) = −½; the angle opposite edge ab is at c, 45°: −½ cot 45° = −½ (Exercise 6.8). ⟨∇φ_b, ∇φ_c⟩ = 0 = −½ cot 90°.

(c) A diagonal edge lies opposite two right angles: ½(0 + 0) = 0. An axis edge lies opposite two 45° angles: ½(1 + 1) = 1. Row i: Σ over the four axis neighbors of (u_j − u_i). The mixed area of an interior vertex is s² (its Voronoi cell is the square of side s around it), so (M⁻¹L u)_i = (u_E + u_W + u_N + u_S − 4u_i)/s², the five-point Laplacian. `test_23_laplacian_flow.gd` uses this grid for the Dirichlet test (P9(b)).

(d) A = ½. ∫ φ_b² dA = ∫₀¹ x²(1 − x) dx = 1/3 − 1/4 = 1/12 = A/6. ∫ φ_b φ_c dA = ∫₀¹ x (1 − x)²/2 dx = ½(1/2 − 2/3 + 1/4) = 1/24 = A/12. The block is (A/12) times the matrix with 2 on the diagonal and 1 off it. A row sums to 4A/12 = A/3; in general a row sums to ∫ φ_i dA, since Σ_j φ_j = 1 on the triangle. Lumped, M_ii = Σ over the triangles at i of A_T/3: the barycentric vertex area (DDG Coding 18; Lesson 22's barycentric rule, T7). `CotanLaplacian` takes Lesson 22's mixed Voronoi area instead, the area of the circumcentric dual cell C_i of (e) wherever the triangles are not obtuse. Both are diagonal and both add up to the total area. The unlumped (consistent) mass matrix has the pattern of L, and M − hL would keep that pattern; but the consistent matrix has a dense inverse, so the explicit step and `pointwise()` would need a solve in place of a division.

(e) The circumcenter o of triangle ijk is as far from i as from j, so it lies on the perpendicular bisector of e = ij; so does the circumcenter o′ of the triangle on the other side. The dual edge oo′ lies on that line: it meets e at its midpoint m, at a right angle. In triangle ijk the angle at o over e is 2α (the inscribed angle opposite e is α), so the right triangle i m o has the angle α at o, and |om| = (|e|/2) / tan α = (|e|/2) cot α. Likewise |mo′| = (|e|/2) cot β. With both angles at most 90°, o and o′ lie on opposite sides of e (or on it), and |e*| = |om| + |mo′| = (|e|/2)(cot α + cot β). When α is obtuse, o lies beyond e, on the side of o′: with signed lengths the formula still holds, and |e*| can be negative. That is the source of the negative weights of Lesson 22 and of P3(d) and P11.

(f) Summing the fluxes over the edges of C_i: (d⋆du)_i = Σ_j ½(cot α_ij + cot β_ij)(u_j − u_i) = Σ_j w_ij (u_j − u_i) = (L u)_i. The FEM route of (b) gives ⟨∇φ_i, ∇φ_j⟩ = −w_ij for i ≠ j, a stiffness matrix equal to −L (the sign of P3(d)); the two routes give the same matrix (DDG p. 111). With matrices: (d0 u)_e = u_head − u_tail, (⋆1 d0 u)_e = w_e (u_head − u_tail), and d0ᵀ adds the value of each edge at its head and subtracts it at its tail. For e = (i → j), row i of d0ᵀ ⋆1 d0 u receives −w_e (u_j − u_i); for e = (j → i) it receives +w_e (u_i − u_j), the same amount. So d0ᵀ ⋆1 d0 = −L, and uᵀ(−L)u = (d0 u)ᵀ ⋆1 (d0 u) = Σ_e w_e (u_head − u_tail)², P3(c) in factored form. The minus sign is the orientation of d0ᵀ: the flux out of C_i along e = (i → j) is +w_e (u_j − u_i), while d0ᵀ counts it at the tail with −1. d1 d0 = 0 (Lesson 21 P8(c)): the circulation of du around every face is zero. DDG §8.1, the subject of Lesson 24, builds the Hodge decomposition on this condition.
</details>

<details><summary>P2</summary>

(a) 3F = 2E and χ = V − E + F = 2 give E = 3V − 6. Nonzeros V + 2E = 8492 + 50 940 = 59 432, 7.00 per row; measured 59 432 (O7). CSR: 4 · 8493 + 12 · 59 432 = 747 156 bytes (729 KiB, `memory_bytes()`); dense: 8 · 8492² = 577 MB.

(b) 24 entries merged: 12 vertex pairs are joined by two edges each. They are the 12 boundary loops of length 2 that Lesson 21's cut leaves inside the cleft (six cut edges, one loop in each half; Lesson 21's handoff). `from_triplets()` adds the two weights of each pair into one entry. Measured: 12 duplicate vertex pairs on the pile, none on the face.
</details>

<details><summary>P3</summary>

(a) Each edge adds w_ij at (i, j) and at (j, i).

(b) Each edge adds +w and −w to row i. L·1 = 0: constants are in the kernel; the flow does not move a mesh translated by a constant.

(c) uᵀLu = Σ_edges w_ij (2u_iu_j − u_i² − u_j²) = −Σ w_ij (u_i − u_j)².

(d) Yes. The cotan matrix is the stiffness matrix of piecewise linear hat functions with the sign flipped: uᵀ(−L)u = ∫ |∇u|² dA ≥ 0 for the piecewise linear u with vertex values u_i, whatever the signs of single weights (each triangle contributes ∫_T |∇u|² ≥ 0). The sum over edges hides the per-triangle structure; a negative weight is compensated inside its triangles. Measured: uᵀLu < 0 for five random u on the icosphere, the torus and a grid (test), and on both rocks (largest −1.53 × 10³ on the pile, −2.98 × 10³ on the face). Negative weights break something else: P11.

(e) The functions constant on each component: three dimensions. ∫|∇u|² = 0 forces ∇u = 0 on every triangle.
</details>

<details><summary>P4</summary>

(a) ∫ ∇u · ∇φ_i dA = ∇u · ∫ ∇φ_i dA. By the divergence theorem ∫_star ∇φ_i dA = ∮_∂star φ_i n ds = 0, since φ_i = 0 on the boundary of its star. Measured on a jittered flat grid: |L u| ≤ 4.4 × 10⁻¹⁵ at interior vertices (test).

(b) A boundary vertex lies on the boundary of its own star, where φ_i = 1: the line integral is not zero. The test measures up to 1.5 at boundary vertices of the same grid: the natural Neumann rows of DDG §6.7.2 miss the flux through the boundary.

(c) (L x)_i = Σ_j w_ij (x_j − x_i) = −½ Σ_j (cot α + cot β)(x_i − x_j), the x component of −∇_i A of Lesson 22. Measured: agreement to 7 × 10⁻⁹ (Lesson 22 stores `area_gradients` as 32-bit `Vector3`).
</details>

<details><summary>P5</summary>

(a) |1 − hλ| ≤ 1 for all λ up to λ_max: h ≤ 2/λ_max.

(b) 1/(1 + hλ), between 0 and 1 for every h > 0 and λ ≥ 0: unconditionally stable. Large h damps the fast modes to near zero in one step instead of flipping their sign.

(c) u_i = (−1)^(i+j): each neighbor differs by −2u_i, (Lu)_i = −8u_i, A_i = s², λ = 8/s², h* = s²/4.

(d) s = 0.141 m gives h* ≈ 5.0 × 10⁻³ m². Measured: 1.63 × 10⁻⁵ m², 307 times smaller (climbing face: 1.9 × 10⁻³ predicted, 7.35 × 10⁻⁷ measured). The fastest mode of the pile (the vector u of `largest_eigenvalue()` after 300 iterations) carries 99.9999 % of its energy Σ A_i u_i² on 2 vertices, joined through a sliver triangle with a corner of 0.19°; the weight of their edge is 275 (on the face: 99.99998 %, a corner of 0.05°, weight 1128). The pile has 2 corners below 1° and 12 below 5° among 25 500. One sliver triangle sets the bound for the whole mesh.
</details>

<details><summary>P6</summary>

(a) √300 ≈ 17 times more iterations. Measured on the pile with Jacobi: 15, 32, 57, 74 for h = 10⁻⁴, 10⁻³, 10⁻², 3 × 10⁻² (5 times more); on the face 37, 66, 103, 126. The bound with √κ is a worst case. κ here is large because of a few sliver modes (P5(d)); CG removes an isolated large eigenvalue in about one iteration, so the count follows the bulk of the spectrum, not its extreme.

(b) 50, with a final error of 2 × 10⁻¹⁴ (test). The diagonal is constant, so Jacobi changes nothing there.

(c) Small h: then M − hL ≈ M, a diagonal whose entries vary by a factor 14 on the pile (1.99 × 10⁻³ to 2.72 × 10⁻² m²), and D⁻¹ removes that spread. Measured at h = 10⁻⁴: 15 iterations with Jacobi, 28 without; at 10⁻³ and 10⁻², 32 against 30 and 57 against 52 (Jacobi takes 2 and 5 more); at 3 × 10⁻², 74 against 82.
</details>

<details><summary>P7</summary>

(a) r dr = −2 dt, r² = r0² − 4t; the sphere vanishes at t = r0²/4.

(b) No. Both write the same velocity, Δf, which is −(2/r)N on the sphere. The convention changes how the velocity is written in H, not the flow. The law r² = r0² − 4t belongs to f_t = Δf; a flow f_t = −HN with H the mean curvature would be half as fast (r² = r0² − 2t).

(c) L at radius r applied to the sphere of radius r': (M⁻¹L f')_i = −(2r'/r²)N, so r' = r − 2hr'/r², r' = r³/(r² + 2h). It lags: the speed is computed with the larger radius of the start. From r0 = 1, 20 steps of 0.01: r² = 0.24124 against 1 − 4t = 0.2. The mesh gives 0.24124 (O6); its radius follows the recursion to 4 × 10⁻⁶. The gap 0.04124 halves with h (0.02215 at h = 0.005, 0.01154 at 0.0025): first order in time.
</details>

<details><summary>P8</summary>

(a) dV/dt = −∫ 2H dA.

(b) ΔV ≈ −102.6 · 0.01 = −1.03 m³; s = ∛(24.48 / 23.45) ≈ 1.0144. Measured: 24.475 → 23.572 m³ (−0.904 m³) and s = 1.0126 in the first step. The backward step evaluates the speed at the end of the step, after the sharpest bends have relaxed, so less volume goes than the start's ∫2H predicts.

(c) The lowest vertex lies 2 m or more from the centroid and below it: a scale above 1 moves it down. With restoration and without `keep_base`, the base sinks 2.0 cm in five steps (T2); the flow itself lifts it, since the base is convex and moves inward (T1). `keep_base` shifts the whole copy so that the lowest vertex returns to −0.178 m (shape space), the height of the source's lowest vertex.
</details>

<details><summary>P9</summary>

(a) Integrate Δφ = ρ over the surface: the left side is the flux through the boundary (zero), so ∫ρ must be zero. `solve_poisson()` subtracts the mass-weighted mean of ρ and returns φ with mean zero (L kills constants).

(b) On the grid of P1(c), M⁻¹L is the five-point Laplacian, which is exact for quadratics: ((x+s)² + (x−s)² − 2x²)/s² = 2 in each direction. Measured error 4.7 × 10⁻¹⁰ (the CG tolerance).

(c) Nothing passes: the cut vertices of one half are not neighbors of those of the other, so no row of L couples them; Neumann conditions let the boundary vertices move with zero flux. With Dirichlet conditions they stay during the solve, and the volume restoration then scales them about the centroid with everything else: measured 0.193 m of motion after five steps (T3).
</details>

<details><summary>P10</summary>

φ = −z/2 (Δφ = −½ · (−2z) = z). On the icosphere the largest error is 3.1 × 10⁻⁴, 8.3 × 10⁻⁵, 2.1 × 10⁻⁵ for n = 2, 3, 4: second order, like Lesson 22's K and H on this mesh. At n = 1 the error is 1.1 × 10⁻⁸, the CG tolerance: there z is an eigenvector of the discrete M⁻¹L with eigenvalue −2, as in the smooth case. Measured: (M⁻¹L z)_i / z_i lies between −2.0000003 and −1.9999997 at every vertex (the spread is the rounding of the 32-bit positions); at n = 2 it spans −2.07 to −1.83. The reason: every vertex of the n = 1 mesh lies on a rotation axis of the icosahedron, so its area gradient is radial, ∇_i A = c_i p_i. With |p_i| = 1, p_i · (p_i − p_j) = ½|e_ij|², so p_i · ∇_i A = ¼ Σ_j (cot α + cot β)|e_ij|² = 2A_i, the Voronoi area (equal to the mixed area on these acute triangles). Then c_i = 2A_i and (M⁻¹L p)_i = −∇_i A / A_i = −2p_i: an eigenvector, and φ = −z/2 solves the discrete problem.
</details>

<details><summary>P11</summary>

(a) An M-matrix has a non-negative inverse; u' = (M − hL)⁻¹M u has no negative entry when u ≥ 0.

(b) Measured with 203 unit heat sources spread over each rock, one implicit step: at h = 10⁻⁴, 201 of 203 sources on the pile and 87 of 203 on the face give a negative temperature somewhere, down to −0.0041 and −0.0128 (peak 1 before the step). At h = 10⁻², none (smallest −2 × 10⁻¹⁴, round-off). A small step spreads heat to the neighbors only, where a negative weight pulls one of them below zero; a large step spreads it over many rings, and the positive bulk of the weights fills the dip. Lesson 22's R1 asked what could go wrong: a heat flow on these meshes can create small new minima in short steps.
</details>

<details><summary>O1</summary>

The estimate and the five steps take about 4 s after the copy appears (λ_max estimate 0.73 s, then 0.54 to 0.71 s per step, one task at a time); the frame time stays at 16.4 to 16.7 ms (vsync) in the windowed run. Headless, the longest frame while a step runs on the worker thread is about 21 ms (the 10 ms mesh and 8 ms collision rebuild on the main thread at the end of the step); with `threaded` off it is 753 ms (T8).

The joint between the perched stone and the tor fills in: the saddle there has H < 0 and moves outward, so the two stones merge into one rounded form. The rims of the cleft round off. The broad outline stays: the granite noise of the SDF has a wavelength of about 3 m (frequency 0.35), and a mode of wavelength ℓ decays as exp(−(2π/ℓ)² t), by 20 % at t = 0.05 for ℓ = 3 m, but by 86 % for ℓ = 1 m. HUD after the start: area 64.0 → 58.8 m², volume 24.5 m³ (flowed 23.6, scale 1.0125), last step 82/84/84 iterations, residual 8.5 × 10⁻⁹, largest move 0.052 m, mean 0.018 m.
</details>

<details><summary>O2</summary>

They grow. Measured over ten steps of 0.01 (O7 table): 57, 67, 75, 79, 82, 87, 91, 92, 104, 131 iterations for x, and 510 to 1030 ms per step. λ_max of the flowed copy: 1.23 × 10⁵ at the start, 8.7 × 10⁵ after five steps, 1.6 × 10⁷ after ten. The flow moves vertices along the normal and pays no attention to the shape of the triangles: where the surface contracts (the joint, the cleft rims), triangles flatten into slivers, which raise λ_max and the condition number. Continued long enough, the mesh degenerates; a remeshing step (E9) or a flow that keeps L fixed (E5) is needed.
</details>

<details><summary>O3</summary>

Measured after the five start steps: the explicit step of 0.01 m² moves one vertex 0.283 m, the mean vertex 0.019 m (the implicit step: 0.052 and 0.018). h is 613 times the bound 1.6 × 10⁻⁵ m². Most vertices move as in an implicit step; the few vertices of the sliver modes overshoot. The area falls from 58.84 to 58.48 m². The second explicit step would move a vertex 3.17 m: more than `divergence_limit` (1 m), so it is undone, and the HUD says so. The change of the first step is small on screen: look in the cleft, where the cut and the slivers lie.
</details>

<details><summary>O4</summary>

Yes. The trimesh is built from the flowed triangles after each step; its corners agree with the drawn corners to 8.5 × 10⁻⁵ m (Jolt keeps its own copy of the faces, measured), and a ray down at the copy's highest vertex stops at 9.933 m against 9.933 m drawn and 9.893 m unflowed (test). Climbing uses the climbing face, whose holds `ClimbableRock` finds in its SDF (Lesson 15: 67 holds in the shape's coordinates); no flow touches it.
</details>

<details><summary>O5</summary>

Heat flow with L fixed (max |u|, start 0.5, after 50, 100, 200 steps): 0.5 h*: 0.475, 0.457, 0.428; 0.9 h*: 0.460, 0.433, 0.394; 0.99 h*: 0.457, 0.428, 0.387; 1.01 h*: 0.733, 2.05, 15.0; 1.1 h*: 2.6 × 10³, 2.4 × 10⁷, 2.0 × 10¹⁵. The boundary lies between 0.99 and 1.01 h*, where P5(a) puts it, and the growth factor at 1.1 h* is |1 − 2.2| = 1.2 per step (1.2²⁰⁰ ≈ 7 × 10¹⁵).

Mean curvature flow with the weights recomputed (largest move in steps 1, 2, 3, 5, 10): 0.5 h*: 3.7 × 10⁻⁴ throughout; 1.1 h*: 8.2 × 10⁻⁴ rising to 1.4 × 10⁻³; 3 h*: 2.2 × 10⁻³ to 4.0 × 10⁻³; 30 h*: 2.2 × 10⁻² to 3.8 × 10⁻²; 613 h* (h = 0.01): 0.46, 0.44, 0.45, 1.11, 0.87. No exponential growth: the unstable mode lives on two vertices, and when they jump, their sliver triangle opens, its cotangent falls, and λ_max with it. The nonlinear flow tangles in one place instead of growing without bound. The implicit step of 30 h* moves at most 1.3 × 10⁻² m in 294 ms; of 613 h*, 9.3 × 10⁻² m in 506 ms. One explicit step costs 107 to 113 ms (the weights, no solve); reaching t = 0.05 with explicit steps at 0.9 h* would take about 3400 steps, 6 minutes.
</details>

<details><summary>O6</summary>

λ_max 18.2, 73.8, 308, 1262 /m² for n = 1 to 4: a factor of about 4 per subdivision, as 8/s² predicts when s halves; h* 0.110, 0.0271, 0.0065, 0.00158 m². At n = 1 the top eigenvalue is single (18.18; a dense eigensolver on the same L and M gives the next ones as 17.70 three times and 17.69 five times), and a start vector of alternating signs, u_i = (−1)^i, has no component along its eigenvector: power iteration from that start returns 17.69, and the bound 0.113 would be 3 % above the true one. Read the Q/A of `largest_eigenvalue()`. Poisson: P10. Flow to t = 0.2 (n = 3): h = 0.02, 0.01, 0.005, 0.0025 give r² = 0.27334, 0.24124, 0.22215, 0.21154, equal to the recursion of P7(c) in all printed digits; gaps 0.0733, 0.0412, 0.0222, 0.0115; 29–34 ms per step; 13, 12, 10, 8 CG iterations.
</details>

<details><summary>O7</summary>

Times are headless on an Apple M1 Pro and vary by about 5 % between runs.

Pile: V 4258, E 12 766, 29 766 nonzeros (6.99 per row), CSR 365 KiB, dense 145 MB (10⁶ bytes), 32 boundary vertices. Curvature 50.8 ms, Laplacian assembly 41.3 ms, one product 1.31 ms, about 2.3 ms per CG iteration. Masses 1.99 × 10⁻³ to 2.72 × 10⁻² m². λ_max 1.23 × 10⁵ (Gershgorin bound max_i Σ_j |L_ij| / A_i: 1.34 × 10⁵), h* 1.63 × 10⁻⁵ m².

Face: V 8492, E 25 470, 59 432 nonzeros, CSR 729 KiB, dense 577 MB. Curvature 101 ms, assembly 82 ms, product 2.61 ms, about 4.5 ms per iteration. Masses 8.96 × 10⁻⁵ to 6.92 × 10⁻³ m². λ_max 2.72 × 10⁶ (Gershgorin 3.43 × 10⁶), h* 7.35 × 10⁻⁷ m².

CG iterations at tolerance 10⁻⁸ (Jacobi / plain): pile 15/28, 32/30, 57/52, 74/82; face 37/36, 66/59, 103/108, 126/172 for h = 10⁻⁴, 10⁻³, 10⁻², 3 × 10⁻².

Ten implicit steps of the pile (h = 0.01, volume restored, base kept): flowed volume 23.57–23.62 m³ each step (from 24.48), scale 1.0120–1.0127, area 64.01 → 61.96 → 58.84 (5) → 56.25 m² (10); 510 to 1030 ms per step in two runs, of which about 95 ms weights, 6 ms assembly of M − hL, 9 ms restoration, the rest the three solves.

One step of the pile, 0.5 to 1 s, is 30 to 60 frames; one step of the face (h = 0.01, measured in a scratch run) takes 1.7 to 1.8 s, of which 190 ms are the weights and 1.5 to 1.6 s the solves (103 to 120 iterations per coordinate). Neither fits in a frame: the scene runs the steps on a `WorkerThreadPool` task (decision 0023).
</details>

<details><summary>T1</summary>

After five steps: volume 20.08 m³ instead of 24.48 (−18 %), area 51.45 m² instead of 58.84, the lowest vertex 6.7 cm higher (−0.111 m against −0.178 m). The copy shrinks toward its centroid and lifts off the ground on its convex base; the largest distance to the default result is 0.24 m, the mean 0.15 m.
</details>

<details><summary>T2</summary>

The base sinks 2.0 cm (lowest vertex −0.198 m against −0.178 m): the scale about the centroid moves the low vertices down. Every vertex differs from the default by the same 0.020 m: `keep_base` is a uniform vertical shift.
</details>

<details><summary>T3</summary>

The boundary vertices lie inside the split boulder's cleft, along Lesson 21's red cut edges. With restoration on they move 0.193 m in five steps: the solve holds them, then the scale and the base shift move them with everything else (in the Neumann run they move 0.336 m). The surface near them is held back: the largest difference to the Neumann run is 0.28 m, the mean 0.012 m, concentrated around the 32 pinned vertices.

With **Restore** None and **Keep Base** on, they move 0.067 m, straight down: the flow lifts the lowest vertex (−0.178 m to −0.111 m, as in T1), and the base shift lowers the whole copy, pinned vertices included, by that amount. With **Keep Base** off as well they do not move (measured 0 m; the test checks the same on a grid).
</details>

<details><summary>T4</summary>

Iterations of five steps for x: 52, 68, 80, 87, 96 without Jacobi against 57, 67, 75, 79, 82 with it; 2.68 s against 2.55 s of solving. The shape is the same to the printed digits (largest difference below 10⁻⁵ m): both solve to the same tolerance.
</details>

<details><summary>T5</summary>

At 10⁻⁴: 40, 50, 52, 56, 58 iterations, 1.82 s of solving instead of 2.55 s; the vertices end within 4 × 10⁻⁵ m of the default run. At 10⁻¹²: 74 to 109 iterations, 3.21 s, no visible change. The tolerance stops CG when ‖r‖ ≤ 10⁻⁴ ‖h L f‖: the residual is measured against the right-hand side h L f, the step's motion weighted by the masses (Q/A in `step()`), not against the motion d itself. The relative error in d can exceed the relative residual by up to the condition number κ of M − hL. Measured: 4 × 10⁻⁵ m after five steps, about 8 µm per step if the errors add, against a largest motion of 5 cm per step.
</details>

<details><summary>T6</summary>

One step of 0.05 (86 iterations, 589 ms of solving) gives an area of 59.96 m² against 58.84 m² for five steps of 0.01: less round. The largest vertex difference is 0.106 m, the mean 0.022 m. The linearized backward step uses the curvature of the start for the whole step and lags (P7(c)), more for a longer step. Fifty steps of 0.001 give 58.28 m², rounder still, but their CG iterations climb from 32 to 568 as slivers form, and the solves take 77 s.
</details>

<details><summary>T7</summary>

λ_max 1.40 × 10⁵ against 1.23 × 10⁵ with mixed areas: the bound changes by 12 %, set by the same sliver. The shape after five steps differs by at most 3.2 mm (mean 0.5 mm).
</details>

<details><summary>T8</summary>

The game stops for the length of the step: measured headless, one frame of 753 ms (the step takes 729 ms, plus the mesh and collision). The camera and the HUD freeze and jump. With the worker thread the longest frame is about 21 ms.
</details>
