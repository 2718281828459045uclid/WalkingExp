# 0022. Discrete curvature per vertex from a HalfedgeMesh, shown by an overlay mesh

Status: accepted, 2026-11-28 (Lesson 22).

## Context

Lesson 22 computes curvature on the rock meshes themselves (DDG chapter 5) and compares it with Lesson 09's implicit curvature at the same vertices. Constraints and measured facts:

- `HalfedgeMesh` (decision 0021) is the shared structure of Lessons 21–24; later lessons add classes that read it and do not edit it. Lesson 23 needs the cotan weights and vertex areas of this lesson for its Laplacian.
- Positions are `Vector3` (32-bit). Angles computed with `Vector3` arithmetic make the climbing face's angle defects sum to 4π with an error of 6.0 × 10⁻⁵; computed in 64-bit floats from the same positions, 2.0 × 10⁻¹².
- The surface-nets meshes are irregular: 50.6 % of the climbing face's triangles and 47.4 % of the pile's are obtuse, and 16.3 % and 17.5 % of their edges have a negative cotan weight.
- Measured on a sphere SDF meshed by surface nets (cells 0.2 to 0.025 m), the pointwise discrete K and H do not converge: the median error of K stays between 53 % and 82 %. On a subdivided icosahedron, K with mixed areas converges at second order, with barycentric areas its largest error stays near 14.6 % from three subdivisions on (14.8 % at three, 14.6 % at four and five; the valence-5 vertices).
- The rock materials (Lessons 09, 20) read `CUSTOM0` = (H, K, k1, k2) from the field; Lessons 15 (holds) and 20 (detail) depend on those values. The meshers rebuild their `ArrayMesh` on every change.

## Decision

1. **A separate class, `DiscreteCurvature`** (`src/mesh/discrete_curvature.gd`), computed by `DiscreteCurvature.compute(halfedges, area_rule)`. One pass over the faces (corner angles by `atan2(|u × w|, u · w)`, cotangents by `(u · w) / |u × w|`, areas, outward normals, mixed and barycentric area shares, area-gradient contributions), one pass over the vertices. Every intermediate array stays public: `corner_angles`, `opposite_cotans`, `edge_weights`, `face_areas`, `face_normals`, `angle_sums`, `angle_defects`, `barycentric_areas`, `mixed_areas`, `vertex_areas`, `area_gradients`, `vertex_normals`, `gaussian`, `mean`, `k1`, `k2`.
2. **64-bit arithmetic** from the 32-bit positions, so that Gauss–Bonnet holds to round-off of the sum.
3. **Conventions.** Angle defect 2π − Θ at interior vertices and π − Θ at boundary vertices (the defects then sum to 2πχ on every mesh, with or without boundary). K = defect / A. H = (∇A · N) / (2A) with ∇A the cotan formula and N the unit vector-area normal, so H > 0 on a sphere with outward normals, as in Lesson 09. k1, k2 = H ± √max(H² − K, 0). K, H, k1, k2 are NAN at boundary vertices and at vertices without area.
4. **Mixed Voronoi areas by default** (Meyer, Desbrun, Schröder and Barr 2003); barycentric areas as the alternative (`AreaRule`). Reasons: they equal the circumcentric dual cell, the area that matches the cotan weights (DDG Exercise 6.9), wherever the triangles are non-obtuse; they stay positive and tile the surface where triangles are obtuse; on the icosahedron they converge where barycentric areas do not. On the surface-nets sphere of README O7 the two give median errors within 3 % of each other.
5. **No change to the meshes or their materials.** `CurvatureMap` builds one overlay `ArrayMesh` per rock (positions, normals and indices of the rock's mesh plus `ARRAY_COLOR`), shows it in an internal top-level `MeshInstance3D`, and hides the rock's own mesh instance while the map is on. Collision, `CUSTOM0` and the materials of Lessons 09–20 stay as they are.
6. **Colors on the CPU, per vertex.** A diverging map (cool–warm after Moreland 2009, interpolated in CIELAB) for K, H, k1, k2 with a symmetric range set by the 95 % quantile of |value| on each rock; a sequential map (five viridis samples, interpolated in CIELAB) for |discrete − implicit|. NAN vertices take a dark gray.
7. **Halfedge meshes from the inspector's cache.** `CurvatureMap` asks `HalfedgeInspector.mesh_for()` and recomputes when the rock shows a new `Mesh` object.

## Consequences

- No Lesson 00–21 script, shader or scene changes. `test_21_halfedge_scene.gd` hands its `run/main_scene` check to `test_22_curvature_scene.gd`.
- First frame of the Lesson 22 scene: about 100 ms (climbing face) and 50 ms (pile) of curvature, after the halfedge builds of Lesson 21 (56 and 28 ms), headless on an Apple M1 Pro.
- Vertex colors are interpolated across triangles as colors, not as values: between a red and a blue vertex the colors blend through dark purples (L* about 31–38, against 88 for the neutral gray) that are not on the colormap, and the zero crossing between them is not shown. A custom attribute and a shader-side colormap would interpolate the values instead (exercise E7).
- Pointwise discrete K on surface-nets meshes carries an error of order one (README section 4, O5): the K map on the boulders is dominated by irregular vertices. H has a narrower tail (95 % quantile 2.4 times Lesson 09's on the boulders, against 11 times for K). Gauss–Bonnet holds to round-off on every mesh, cut pile included.
- Lesson 23 reads `edge_weights` and `vertex_areas` for the cotan Laplacian; negative weights (16–18 % of edges) must be expected there.
- Boundary vertices (the pile's 32 cut vertices) have no pointwise curvature.
