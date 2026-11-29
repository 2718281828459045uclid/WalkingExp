# 0020. Procedural detail normals by triplanar projection, analytic gradient, whiteout blend

Status: accepted, 2026-11-27 (Lesson 20).

## Context

Lesson 20 adds small-scale relief to the rocks of the Lesson 19 scene without changing their meshes. Constraints and measured facts:

- The rock meshes of Lessons 08, 09 and 15 (`SdfMesher`, `CurvatureMesher`, `ClimbableRock`) carry positions, normals, indices and `CUSTOM0`; they have no texture coordinates. `SurfaceTool.generate_tangents()` without UVs prints "UVs are required to generate tangents." and returns no tangents (Godot 4.6.2).
- Godot's `NORMAL_MAP` (measured with a float viewport and a `light()` that writes `NORMAL` as a color; the scene shader's source in the binary agrees): xy = 2 · rg − 1, z = √(1 − x² − y²) (blue is ignored), normal = normalize(mix(N, T x + B y + N z, depth)); `TANGENT` points where u grows, `BINORMAL` = (N × T) w points where v falls, the top of the image (the "OpenGL" or Y+ convention). `SurfaceTool.generate_tangents()` stores w = +1 for an unmirrored map and −1 for a mirrored one.
- Lesson 17's `ShadingSwitch` and `ShadingGallery` append `light()` to any material whose shader has none (`LitShader`); their lit copies keep every uniform of the base shader.
- Measured (README sections 3.3–3.6, Apple M1 Pro, Metal): on flat patches of random orientation the full triplanar result errs from the exact normal of the displaced patch by 0.57° on average with the whiteout blend, 0.67° with UDN, 1.09° with reoriented normal mapping, 23.8° with the plain swizzle. Central differences with a step of 2 mm err by 0.19° (median) from the analytic gradient on the GPU; the analytic gradient has no step to choose. Fading the octaves a pixel cannot resolve brings the frame-to-frame change of distant rock pixels under quarter-pixel camera steps to within 6 % of the rock without detail (2.4 times without the fade).

## Decision

1. **Triplanar projection, not texture coordinates.** The detail is a function of world position, projected along x, y and z with the frames (z, y, x), (x, z, y), (x, y, z) (Golus 2017). Weights are (|n_i| − 0.2)⁴ clamped at 0 and normalized; projections of weight 0 are skipped. The rock meshes stay as they are; parameterizing SDF meshes (DDG chapter 7) is left to later work.
2. **The height is procedural, its gradient analytic.** fBm of 2D gradient noise with a quintic blend and an integer hash (lowbias32) in `shaders/detail/detail_noise.gdshaderinc`; the gradient is carried through the octaves by the chain rule. Central differences remain as a switchable source for comparison. A baked map (`tools/bake_normal_map.py`, the same function with a lattice period) is the third source.
3. **Octaves fade by the pixel's footprint.** An octave whose wavelength covers fewer than 4 pixels is faded, and below 2 pixels it is not evaluated (`detail_octave_fade()`, uniforms `detail_fade_start_pixels`, `detail_fade_end_pixels`). This is the procedural counterpart of the baked map's mipmaps.
4. **Whiteout is the default blend.** UDN, whiteout, reoriented and swizzle are kept behind `detail_blend` for comparison (key ]).
5. **A new shader that repeats Lesson 09's color rules.** `shaders/detail/rock_detail.gdshader` declares Lesson 09's uniforms with identical declarations (tested) and adds the detail; it has no `light()`, so Lesson 17's models still apply (F5). `rock_weathering.gdshader` is not changed. The material `data/rocks/detail_rock_material.tres` replaces the weathered material on the boulders, the climbing face and the gallery rocks in the Lesson 20 scene only.
6. **CPU copies of the shader math.** `NormalDetail` (GDScript) and `tools/bake_normal_map.py` (Python, standard library) repeat the hash, the noise and the fBm; tests compare them with each other, with finite differences, and (in a window) with the GPU.
7. **The scene judges the detail under a grazing sun.** The Lesson 20 scene stops the day cycle at 17:30 on day 172, when the sun stands 18.8° high in the west-northwest and reaches the north-facing climbing face (N · L = 0.26); on day 274 of Lessons 18–19 the face never receives direct sun.

## Consequences

- No Lesson 00–19 script, shader or scene changes. `test_19_day_cycle_scene.gd` hands its `run/main_scene` check to `test_20_detail_scene.gd`.
- The bent normal changes shading only: silhouettes, collision and shadows (which use the geometric normal) are those of the mesh. Bumps do not cast shadows on themselves.
- The detail lives in world space: it has the same size on every rock, and a rock that moved would slide through its detail. Moving rocks would need object-space projection.
- Every rock pixel pays for one to three projections of six octaves close up (the climbing face: one projection at 76 % of its vertices; the boulder pile: 2.37 on average); the cost is measured in README section 3.6.
- The procedural detail has no level of detail other than the octave fade; at a distance the normal flattens (RMS tilt 5.9° at 39 m against 12.4° at 1.6 m), as with mipmaps. The lost slope variance is not moved into the roughness (Lesson 20 exercise).
- The baked map is a binary asset in `game/assets/textures/` with import settings committed in its `.import` file (lossless, mipmaps, normal map, 3D detection off).
