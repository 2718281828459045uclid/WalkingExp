# 0024. Vector fields per face, a Hodge decomposition with vertex potentials, water by streamlines, a byte-encoded flow map

Status: accepted, 2026-11-28 (Lesson 24).

## Context

Lesson 24 computes tangent vector fields on the meshes of the DDG phase (DDG chapter 8): the downhill field −∇h of the terrain and of the rocks, the paths water takes, a decomposition of a field into exact, co-exact and harmonic parts (§8.1), and a designed field (§8.4). Lesson 25 needs a flow map of the terrain. Constraints and measured facts:

- `HalfedgeMesh` (decision 0021), `DiscreteCurvature` (0022) and `CotanLaplacian`, `SparseMatrix`, `ConjugateGradient` (0023) are read, not changed. Only conjugate gradients is available as a solver; it needs a symmetric positive (semi-)definite matrix.
- The gradient of a piecewise linear function is constant on each face. A function at vertices therefore has its gradient on faces.
- DDG §8.1.3 writes the decomposition in discrete exterior calculus: d0ᵀ ⋆1 d0 α = d0ᵀ ⋆1 ω for the exact part (= −L, positive semi-definite on every mesh) and d1 ⋆1⁻¹ d1ᵀ β̃ = d1 ω for the co-exact part. The second system needs ⋆1⁻¹ and is positive definite only when every cotan weight is positive.
- Measured cotan weights (Lesson 24 tool, `weights`): on the terrain mesh (129 × 129) 15.7 % of the 48 896 interior edges are negative and 559 have |w| < 10⁻³, the smallest 2.0 × 10⁻⁶; on a flat grid of the same layout the 16 384 diagonals have w = 0; on the rock meshes 16–18 % are negative (Lesson 22). ⋆1 has no inverse on the flat grid and is indefinite and ill-conditioned on the terrain and the rocks; aᵀ ⋆1 b is not an inner product on any of them.
- The terrain is a disk (boundary of 512 edges); the climbing face is a closed genus-0 surface; the pile has three components, two with boundary.
- The terrain has 80 interior local minima at 1 m spacing (the ripples of Lesson 01).
- GDScript costs: one streamline across the terrain about 70 µs (14 steps on average); one CG iteration on the 33 × 33 design grid about 1 ms.

## Decision

1. **Three storages with conversions** (`TangentField`): per face (piecewise constant, the gradient's own place), per vertex (continuous, for display and the flow map), per edge as a discrete 1-form (DDG §4.8.1). FACE → EDGE averages X_f · e over the edge's faces; EDGE → FACE evaluates the Whitney field at the barycenter; both return a gradient field unchanged.
2. **Per-face geometry with 64-bit hat gradients** (`FaceGeometry`): ∇φ_c = (c × e_c) / |c|², c = (p1 − p0) × (p2 − p0), independent of the corner order. Gradients, rotated gradients (J X = n × X), and the right-hand sides Σ A_f X_f · ∇φ_i and Σ A_f X_f · J∇φ_i.
3. **DEC operators as loops** (`DiscreteForms`): d0, d1, their transposes, the diagonal stars from `DiscreteCurvature`. No incidence matrix is formed (Lesson 21 exercise E3 stays open).
4. **The decomposition of a face field with two vertex potentials** (`HodgeDecomposition`): X = ∇α + J∇ψ + R, both potentials from (−L) x = b with Lesson 23's L and CG; ψ = 0 on the boundary, so that ∇α and J∇ψ are orthogonal on the terrain; orthogonality measured in Σ A_f X_f · Y_f (positive). R holds the harmonic part and a discretization remainder (2F numbers against 2V − 2 + 2g; Polthier and Preuss 2003). DDG's first system is also offered for 1-forms (`exact_potential_of_form`); the second (⋆1⁻¹) is not implemented.
5. **Water by streamlines of the face field** (`StreamlineTracer`): straight within a face, across an edge when the next face's field enters it, along the edge when both fields push onto it (a valley), to the steepest way out at a vertex, SINK where there is none. Rock paths stop below the terrain (GROUND) or on a face whose world normal has y < −0.2 (DETACH) and continue over the terrain.
6. **Critical points by sign changes around the link** (`CriticalPoints`, Banchoff 1967), ties broken by the vertex index; the same rule decides "lower" in `FlowAccumulation`, so the accumulation's sinks are the minima.
7. **A field design in a fixed frame** (`FieldDesign`): each component harmonic, fixed on disks of radius `wind_radius` (6 m) around the given points, then projected onto the tangent planes. On the terrain only; a design on the rocks needs connections (DDG §8.3–8.4), left to an exercise.
8. **The flow map as RGBA8 bytes** (`FlowMap`): R, G = 128 + round(127 · v / max_slope), v = −∇h (planar, interpolated from the vertices), byte 128 decodes to zero; B = log(1 + a / a_cell) / log(1 + a_max / a_cell), a the upstream area of D8-style accumulation on mesh edges; A = 255. Texel (i, j) covers terrain-local x from −64 + i·Δ and z from −64 + j·Δ. Generated at load; `baked_flow_map` takes a PNG written by `tools/bake_flow_map.sh` with the node's `max_slope` and the Terrain's size (imported lossless, no mipmaps, Detect 3D disabled: verified byte-identical). The PNG does not record `max_slope`; a map baked with another value decodes to scaled slopes.
9. **One computation on a `WorkerThreadPool` task** (`SurfaceFlow`), started once the rock meshes exist; arrows as `MultiMesh` instances of one flat arrow, paths as ribbons, census paths as a line list; built on the main thread afterwards.
10. **Space** cycles the views; **Shift+Space** (read from the event, as Shift+Return in Lesson 23) drops water at the crosshair through Lesson 21's `pick()`.

## Consequences

- No Lesson 00–23 script, shader or scene changes. `test_23_flow_scene.gd` hands its `run/main_scene` check to `test_24_flow_scene.gd`. In the Lesson 24 scene Lesson 23's `FlowLabel` is hidden by the root script (its place holds `WaterLabel`).
- The scene's computation takes about 1.2 s on the worker thread (terrain field 0.35 s, accumulation and map 0.15 s, census 0.08 s, rocks 0.17–0.19 s, springs 0.01 s, wind and Hodge 0.45 s), plus 22–24 ms on the main thread for the meshes.
- The mesh gradient of the terrain differs from Lesson 01's analytic gradient by 0.034 (mean) at 1 m spacing and halves with the spacing (first order).
- Water pools in the terrain's 80 ripple pits: 944 of 1024 seeds end in 79 of them, 80 leave the map. Lesson 25 can place ponds at `sink_counts` / `accumulation.sinks`.
- Sixteen to eighteen percent negative weights do not matter for any solve here: only −L appears in a matrix.
- The remainder R of a smooth field on a genus-0 surface is not zero but shrinks with the mesh (icosphere 2.7 × 10⁻⁵, 1.0 × 10⁻⁵, 3 × 10⁻⁶ of ‖X‖² at n = 2, 3, 4; wind on the terrain 0.38 %, 0.12 %, 0.038 % at 17, 33, 65 vertices per side). On the torus the sampled harmonic field is all remainder (shares of the other parts below 10⁻⁶).
- The design is smooth in a fixed frame, not on the surface: on the climbing face such a field would have zeros where the frame vector is normal to the surface. Single-vertex constraints lose their influence under refinement (Dirichlet energy 24.6, 21.0, 18.4 at 4, 2, 1 m on a flat square); disks keep it (45.9, 47.6, 48.3).
- Space is bound. Free keys left: F11 (macOS Show Desktop), Delete, Home, End, Page Up, Page Down, Insert, Pause, the keypad, modifier combinations. No standard gamepad button is free. (Lesson 25 later took Page Up and Page Down, decision 0025; Lesson 26 took Home, End and Insert, decision 0026; Lesson 27 took Delete, decision 0027; Lesson 29 took F11 and keypad Enter, decision 0029; Lesson 30 took keypad +, decision 0030.)
