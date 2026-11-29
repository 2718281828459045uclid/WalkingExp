# 0023. Cotan Laplacian in compressed sparse rows, conjugate gradients, implicit flow on a worker thread

Status: accepted, 2026-11-28 (Lesson 23).

## Context

Lesson 23 builds the cotan Laplacian of the rock meshes (DDG chapter 6), solves Poisson problems with it, and rounds a copy of the boulder pile by mean curvature flow. Constraints and measured facts:

- `HalfedgeMesh` (decision 0021) and `DiscreteCurvature` (decision 0022) are read, not changed. `DiscreteCurvature` supplies the cotan weights `edge_weights` and the vertex areas `vertex_areas`; 16–18 % of the weights are negative on the rock meshes.
- Godot has no sparse matrix type and no linear solver in GDScript. GDScript has packed arrays: `PackedInt32Array`, `PackedFloat64Array` (64-bit). `Vector3` holds 32-bit floats.
- Sizes: the pile has V 4258 and 29 766 nonzeros in L; the climbing face V 8492 and 59 432 nonzeros. Dense 64-bit storage would take 145 MB and 577 MB.
- The pile has 32 boundary vertices (Lesson 21's cut) and 12 vertex pairs joined by two edges (boundary loops of length 2).
- Measured headless on an Apple M1 Pro: one product L x takes 1.3 ms on the pile and 2.7 ms on the face; one implicit flow step of h = 0.01 m² on the pile takes 0.5 to 1.0 s (57 to 131 CG iterations per coordinate), on the face 1.7 to 1.8 s.
- The explicit step bound 2/λ_max is 1.63 × 10⁻⁵ m² on the pile and 7.35 × 10⁻⁷ m² on the face; a few sliver triangles (corners down to 0.19° and 0.05°) set it.
- Lesson 15's holds come from the climbing face's SDF; Lesson 09's colors come from `CUSTOM0` of the mesher's vertices.

## Decision

1. **Compressed sparse rows with 64-bit values** (`SparseMatrix`, `src/mesh/sparse_matrix.gd`): `row_starts` and `columns` as `PackedInt32Array`, `values` as `PackedFloat64Array`. Assembly from a list of (row, column, value) triplets with duplicates summed (DDG §6.4), by a counting sort on rows and an insertion sort within each row. Every diagonal entry is stored, so that M − hL keeps the pattern of L.
2. **Conjugate gradients with an optional Jacobi preconditioner** (`ConjugateGradient`), stopping on the relative residual ‖b − Ax‖ / ‖b‖, recording the residual of every iteration. No direct factorization: a sparse Cholesky factorization in GDScript would need a fill-reducing ordering and is left to an exercise of a later lesson or a GDExtension.
3. **Sign convention** of DDG §6.3 and Exercise 6.4: (L u)_i = Σ_j w_ij (u_j − u_i), L negative semi-definite; M = diag(A_i) with Lesson 22's vertex areas (mixed Voronoi by default). The solvers pass −L to CG.
4. **Assembly per edge, not per vertex pair** (`CotanLaplacian`), so that the two edges between one vertex pair add their weights. Neumann conditions are the natural ones of the matrix; Dirichlet conditions are imposed in the symmetric block form of DDG §6.7.1.
5. **Implicit flow by linearized backward Euler** (`MeanCurvatureFlow`): L and M from the positions at the start of each step, (M − hL) d = h L f for the change d, one solve per coordinate. The flow works on a copy of the `HalfedgeMesh` that shares the connectivity arrays and owns its positions, in 64-bit arrays x, y, z.
6. **Volume restoration by one uniform scale** s = ∛(V0 / V) about the vertex centroid after each step (Desbrun, Meyer, Schröder and Barr 1999), then a vertical shift that returns the lowest vertex to its first height (`keep_base`).
7. **Steps on a `WorkerThreadPool` task** (`WeatheredRock`), one at a time; the main thread polls `is_task_completed()` and then builds the `ArrayMesh` and a trimesh `ConcavePolygonShape3D` from the flowed triangles (about 10 ms and 8 ms on the pile). `threaded` false runs the step inside `_process` for comparison.
8. **The scene weathers the pile, not the climbing face.** The copy stands beside the original; the climbing face and its holds stay as they are.

## Consequences

- No Lesson 00–22 script, shader or scene changes. `test_22_curvature_scene.gd` hands its `run/main_scene` check to `test_23_flow_scene.gd`.
- The start of the Lesson 23 scene runs a λ_max estimate (about 0.73 s) and five implicit steps (about 3.3 s) on the worker thread, one task after the other; the longest frame meanwhile is about 21 ms headless (the mesh and collision rebuild at the end of each step). With `threaded` off a step stalls one frame for about 0.75 s.
- CG iterations grow as the flow proceeds (57 to 131 over ten steps on the pile) because the flow flattens triangles into slivers, and λ_max of the flowed mesh rises from 1.23 × 10⁵ to 1.6 × 10⁷ /m² in ten steps. The flow cannot run for long without remeshing (Lesson 23 exercise E9) or a fixed stiffness matrix (exercise E5).
- The copy's weathering colors are those of the unflowed rock: `CUSTOM0` is copied per source vertex (Lesson 22 exercise E6 would recompute them).
- Climbing stays on the unflowed climbing face: Lesson 15 reads its holds from the SDF. The copy's collision is a trimesh of the flowed triangles, rebuilt after every step.
- Volume is restored for the whole pile at once: the three components (tor with perched stone, two halves of the split boulder) exchange volume through the common scale (exercise E4 restores each component).
- Lesson 24 can solve its Poisson problems with `CotanLaplacian.solve_poisson()` or assemble other operators with `SparseMatrix.Triplets` and solve them with `ConjugateGradient`.
