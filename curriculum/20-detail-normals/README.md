# Lesson 20. Detail normals

Lesson scene: `game/scenes/lessons/20_detail_normals.tscn`. Open it and press **Cmd+R** (Run Current Scene; F6 on Windows and Linux). **Cmd+B** (Run Project; F5 on Windows and Linux) runs the newest lesson's scene instead (`run/main_scene`). The scenes of Lessons 00–19 are unchanged; the Lesson 19 scene keeps the weathered rock material of Lesson 09.

## 1. Orientation

The boulders of Lesson 08 are meshed on a grid of 0.15 m cells, the climbing face of Lesson 15 on 0.08 m cells. Relief smaller than about two cells cannot exist in those meshes, and granite is rough at every scale down to its crystals. Lesson 01 O3 found that a renderer takes the normal as an input: lighting uses whatever vector it is given. This lesson gives the rock pixels normals of relief the mesh does not have, down to a wavelength of 2.5 cm, without changing a vertex. It answers five questions:

1. A normal written in a surface's own frame, "tilted 10° toward the first tangent", becomes a world vector how? (A change of basis: the TBN matrix.)
2. Where does that frame come from on a mesh with texture coordinates, and which conventions does Godot assume? (`TANGENT`, `BINORMAL`, `NORMAL_MAP`, the green channel.)
3. What can a mesh without texture coordinates use, such as the rocks of Lessons 08–15? (Triplanar projection, and the blending of three tangent-space normals onto the surface normal.)
4. Where does the detail come from? (A height function and its gradient: by the chain rule or by finite differences; or a texture baked from the same function.)
5. Why does detail shimmer at a distance, and what removes it? (Sampling; fading octaves by the pixel's footprint; mipmaps.)

The method: a new shader, `rock_detail.gdshader`, repeats Lesson 09's color rules and adds, per pixel, a bump: a height h made of six octaves of gradient noise, defined on three planes through the world axes. Each plane's height gives a tangent-space normal (−∇h, 1) in that plane's frame; the three are blended onto the mesh normal and written to `NORMAL`. The rocks of the Lesson 19 scene receive a material with this shader. GDScript copies of the shader's formulas (`NormalDetail`) and of a tangent-frame builder for meshes with texture coordinates (`TangentFrame`) are tested against Godot's own tangents, against finite differences and, in a window, against the GPU. A Python script bakes the same height function into a normal map, which the shader can use instead of the procedural detail, and three swatch spheres show a UV-mapped normal map, the same map with its green channel flipped, and the triplanar detail side by side.

Goal served (`plan.md`): "a natural environment with rocks ... all geometrically normal mapped to interact with the player", the "accurate normal maps on the terrain" of the Death Stranding reference, and "as much as possible I want to use (differential) geometry ... to create surfaces and effects".

Files:

| File | Role |
|---|---|
| `game/shaders/detail/rock_detail.gdshader` | The rock shader: Lesson 09's colors and uniforms (identical declarations), plus the detail written to `NORMAL`; seven debug views. |
| `game/shaders/detail/detail_noise.gdshaderinc` | The height function: hash, gradient noise with its gradient, fBm with the analytic gradient, fBm with central differences, octave fading. |
| `game/shaders/detail/triplanar_normals.gdshaderinc` | Triplanar weights, the bump's tangent normal, the texture's decoding, the four blends. |
| `game/shaders/detail/normal_map_swatch.gdshader` | A UV-mapped normal map through `NORMAL_MAP`, with a switch that flips green. |
| `game/src/render/tangent_frame.gd` | `TangentFrame` (static): per-triangle dP/du and dP/dv, Gram–Schmidt, the handedness sign, per-vertex tangents, the change of basis and its inverse. |
| `game/src/render/normal_detail.gd` | `NormalDetail` (static): the shader's hash, noise, fBm, weights and blends in GDScript (64-bit). |
| `game/src/render/detail_normal_switch.gd` | `DetailNormalSwitch` (Node): keys [ ] ' \\ write the detail settings to every copy of the material. |
| `game/src/lessons/detail_normals.gd` | Scene root. Extends `sky_and_time_of_day.gd` (Lesson 19); keys **[**, **]**, **'**, **\\**; one HUD line. |
| `game/scenes/lessons/20_detail_normals.tscn` | The Lesson 19 scene with the detail material on the rocks, the clock stopped at a grazing sun, the player at the climbing face, plus `Swatches` and `DetailSwitch`. |
| `game/data/rocks/detail_rock_material.tres`, `game/data/debug/swatch_normal_map_material.tres`, `swatch_normal_map_flipped_material.tres` | The materials. |
| `game/assets/textures/tex_granite_detail_normal.png`, `tex_dome_test_normal.png` (and their `.import` files) | Baked normal maps (section 3.8). |
| `tools/bake_normal_map.py` | Writes a normal map PNG from the height function; standard library only. |
| `game/project.godot` | Input actions `cycle_detail_source`, `cycle_detail_blend`, `cycle_detail_view`, `toggle_detail_filter`; `run/main_scene`. |
| `game/tests/test_20_tangent_frames.gd`, `test_20_normal_detail.gd`, `test_20_detail_scene.gd`, `test_20_normal_map_pixels.gd` | Tests (section 3.10). |
| `docs/decisions/0020-triplanar-detail-normals.md` | Why triplanar projection, an analytic gradient, the whiteout blend, a new shader beside Lesson 09's. |

Controls, in the running game: **[** steps the detail source: none (Lesson 09's look), procedural with the analytic gradient (the start value), procedural with finite differences, baked texture. **]** steps the blend: swizzle, UDN, whiteout (the start value), reoriented. **'** steps the debug view: lit, the detail normal as a color, the triplanar weights, the bump's height, the number of octaves evaluated, the tilt of the detail normal against the mesh normal, the angle between the finite-difference and the analytic normal. **\\** switches the octave fading (or, for the texture, its mipmaps) off and on. The keys act on the boulders, the climbing face, the gallery's five rocks and the triplanar swatch, in every shading mode of Lesson 17 (F5). Every key of the Lesson 19 scene still works: **,** and **.** held move the sun, **/** starts the clock. No standard gamepad button is free; the new keys have none.

The HUD label (bottom left) keeps the seven lines of Lessons 17–19 and adds one: the detail source, blend, view and filter.

Reading:

- Keenan Crane, *Discrete Differential Geometry* (`discreteDifferentialGeometry.pdf`): §3.1, p. 30, a normal is a vector perpendicular to df(X) for every tangent vector X; §3.1.1, p. 31, isometric and conformal coordinates (P2); §3.5, p. 42, the Jacobian of df; §3.5.1, pp. 42–44, change of basis, and why linear maps transform as A ↦ PAP⁻¹ while bilinear forms transform as B ↦ P⁻ᵀBP⁻¹ (P1, P3); §3.5.2, p. 44, the induced metric I = JᵀJ (P2). Chapter 7 (surface parameterization) is how one would give the SDF meshes texture coordinates; this lesson does without them.
- James F. Blinn, "Simulation of Wrinkled Surfaces", SIGGRAPH 1978: bump mapping, the normal bent by the gradient of a height.
- Ben Golus, "Normal Mapping for a Triplanar Shader", 2017: the projection frames, the swizzle and the blends used in `triplanar_normals.gdshaderinc`.
- Colin Barré-Brisebois, Stephen Hill, "Blending in Detail", 2012: UDN, whiteout and reoriented normal mapping as blends of two normal maps.
- Eric Lengyel, "Computing Tangent Space Basis Vectors for an Arbitrary Mesh", 2001: the per-triangle tangents of `TangentFrame`; MikkTSpace (mikktspace.com), the convention of `SurfaceTool.generate_tangents()`.
- Ken Perlin, "An Image Synthesizer", SIGGRAPH 1985, and "Improving Noise", SIGGRAPH 2002: gradient noise and the quintic blend. Inigo Quilez, "gradient noise derivatives". Chris Wellons, "Prospecting for Hash Functions", 2018: the hash.
- Tomas Akenine-Möller et al., *Real-Time Rendering*, 4th ed., chapter 6, "Texturing": mipmaps, bump and normal mapping.
- Godot documentation: "Spatial shaders" (`NORMAL_MAP`, `NORMAL_MAP_DEPTH`, `TANGENT`, `BINORMAL`), "Importing images"; class reference `SurfaceTool`.

Full entries: `docs/references.md`.

No earlier exercise is solved here. Lesson 10 exercise E6 (a 3D gradient noise for the SDF library, with its Lipschitz bound) stays open: this lesson's noise is two-dimensional and serves shading only. Exercise E5 below asks for the same noise in 3D, which is Lesson 10 E6 without its Lipschitz bound and its GDScript copy; a solution of one serves the other. No Lesson 00–19 shader, scene or starter script changes; `test_19_day_cycle_scene.gd` hands its `run/main_scene` check to `test_20_detail_scene.gd`, and the Lesson 19 README says so.

Several earlier Reflect questions point here: Lesson 01 R2, Lesson 03 R4, Lesson 10 R3, Lesson 15 R3, Lesson 17 R3, Lesson 18 R2, Lesson 19 R1. Reread them before section 4. For Lesson 10 R3: the detail of this lesson bends normals only and never enters an SDF, so it leaves the Lipschitz constant L of the raymarched formations unchanged; R3's question concerns displacements of f.

## 2. Predict

Notation: N the unit surface normal, T and B two tangent vectors, (u, v) texture coordinates, P(u, v) the surface point with those coordinates, h a height in meters, ∇h its gradient, "tilt" the angle between a bent normal and N. World axes as in every lesson: +y up, right-handed.

- **P1. Change of basis.** A frame (T, B, N) of unit, pairwise perpendicular vectors; M the 3 × 3 matrix with columns T, B, N. (a) Show that the world vector of the tangent-space coordinates (x, y, z) is M (x, y, z)ᵀ = xT + yB + zN. (b) Show that M⁻¹ = Mᵀ, and write the tangent-space coordinates of a world vector w as three dot products. (c) On a floor with T = (1, 0, 0), B = (0, 0, −1), N = (0, 1, 0), convert the tangent-space normals (0.5, 0, 0.866) and (0, 0.5, 0.866) to world vectors. (d) Is (T, B, N) of (c) right-handed?
- **P2. The frame from texture coordinates.** On one triangle with corners p₀, p₁, p₂ and coordinates (u₀, v₀), (u₁, v₁), (u₂, v₂), assume P is affine: P(u, v) = p₀ + (u − u₀) P_u + (v − v₀) P_v. (a) With e₁ = p₁ − p₀, e₂ = p₂ − p₀ and (s₁, t₁), (s₂, t₂) the uv differences, write e₁ and e₂ in terms of P_u and P_v, and solve for P_u and P_v. (b) J = [P_u P_v] is the Jacobian of the map from the uv plane to the triangle (DDG §3.5, p. 42). Show that JᵀJ is the matrix of the induced metric (DDG §3.5.2, p. 44). When is it the identity (an isometric map, DDG §3.1.1, p. 31)? When a multiple of the identity (conformal)? What do the unit vectors P̂_u = P_u / |P_u| and P̂_v = P_v / |P_v| look like in each case? (Godot's `BINORMAL`, section 3.2, is (N × T) w; it equals −P̂_v when P_u and P_v are perpendicular.) (c) What goes wrong in (a) when the three uv points lie on a line? (d) Why can no program compute tangents for a mesh that has no texture coordinates?
- **P3. Normals transform by a different rule.** (a) Take the sheared frame T = (2, 0, 0), B = (0.6, 0, −1), N = (0, 1, 0) and v = (0.3, −0.2, 0.9). Compute Mᵀ(Mv) and compare with v. (b) A plane has tangent vectors a, b and normal n (n · a = n · b = 0, DDG §3.1, p. 30). A linear map A moves every point x to Ax. Show that A⁻ᵀn is perpendicular to Aa and Ab, so it is the normal of the mapped plane. (c) DDG §3.5.1 (pp. 43–44) says linear maps transform as A ↦ PAP⁻¹ and bilinear forms as B ↦ P⁻ᵀBP⁻¹. Which rule does a normal follow? (Hint: a normal is used through the dot product n · X, which is 0 for every tangent vector X: it acts on vectors, as a bilinear form does in each of its arguments.) (d) `rock_detail.gdshader` turns its world normal into a view-space normal with `VIEW_MATRIX` alone, no inverse transpose. Why is that correct?
- **P4. The gradient of gradient noise.** In one cell, with f the position in the cell, corner values va = ga · f, vb = gb · (f − (1, 0)), vc = gc · (f − (0, 1)), vd = gd · (f − (1, 1)), blend weights u = u(f) componentwise, and n = va + uₓ(vb − va) + u_y(vc − va) + uₓu_y(va − vb − vc + vd). (a) Show that n = 0 at every corner and that its gradient there is the corner's g. (b) Derive ∂n/∂x. (c) Why does the blend u(t) = 6t⁵ − 15t⁴ + 10t³ give a gradient that is continuous across cell walls, and why does lighting need more than that (compare u(t) = 3t² − 2t³)?
- **P5. Slopes of fBm.** Octave k has amplitude a gᵏ and wavelength L / 2ᵏ (a = 0.05 m, L = 0.8 m, six octaves). (a) Its slope scales as amplitude / wavelength. By what factor does the slope grow from one octave to the next for g = 0.5 and for g = 0.6 (the default)? Which octave tilts the normal most? (b) The noise's gradient, in lattice units, has an RMS length of about 0.89 (section 3.4). Estimate the RMS slope of octave 0 and of octave 5. (c) What happens to the total slope as the number of octaves grows without limit, for g ≥ 0.5? (d) The camera has a vertical field of view of 65° over 720 rows. How many pixels does the finest octave's wavelength cover on a surface facing the camera at 2 m, at 6 m and at 39 m?
- **P6. Triplanar weights.** The shader's weights are w_i = max(|n_i| − 0.2, 0)⁴, divided by their sum. (a) Show that for every unit vector, max_i |n_i| ≥ 1/√3 ≈ 0.577, so that an offset below that never leaves all three weights 0. (b) Compute the weights for n = (0, sin 30°, cos 30°). By how many degrees must a surface tilt away from facing an axis before a second projection contributes at all? (c) The climbing face faces −z, with knobs. Predict the number of projections a typical pixel of the face pays for, and the same for the rounded boulders.
- **P7. Both sides of a plane.** The projection along x serves surfaces facing +x and facing −x. A bump displaces the surface by h(z, y) along its outward normal: x = x₀ + h on the +x side, x = x₀ − h on the −x side. (a) Compute the normal of each side. (b) Show that the parts along y and z are the same on both sides and only the x part changes sign. (c) What would a blend that ignored the sign of the surface normal's x component draw on the −x side?
- **P8. Reoriented normal mapping.** Let s be a unit vector with s_z > −1 and R the rotation by the smallest angle that takes z = (0, 0, 1) to s. (a) Without the formula: what is R applied to (0, 0, 1)? To a vector perpendicular to both z and s? (b) Barré-Brisebois and Hill write, with t = s + z and u = (−d_x, −d_y, d_z), R(d) = t (t · u) / t_z − u. Check it for s = z and for d = z. (c) The bump is defined on the projection plane. On a surface tilted by θ against that plane, moving a distance δ along the tilt moves the projected point by δ cos θ. What happens to the slope the surface sees along the tilt? Does a rotation of the plane's normal into the surface's normal know about this factor?
- **P9. Finite differences.** (a) A sinusoid of wavelength λ, h = A sin(2πx/λ). Show that the central difference (h(x + ε) − h(x − ε)) / 2ε equals the true derivative times sin(kε)/(kε), k = 2π/λ, so the relative error is about (kε)²/6. Compute it for ε = 2 mm on the finest octave (λ = 2.5 cm) and on the next (5 cm). (b) The climbing face faces −z, so the projection along z draws most of its pixels, with the plane coordinates q = (x, y): x between 4 and 7 m, y between −0.5 and 5 m. What is the spacing of 32-bit floats between 4 and 8? Which steps ε make the step taken differ from ε by more than 1 %? The knobs' ends are drawn by the projection along x, with q = (z, y) and z ≈ 47 m: what changes there? (c) Count noise evaluations per projection: the analytic fBm evaluates each octave once (with its gradient); the finite-difference fBm evaluates the whole sum at q and at four neighbors. Predict the ratio of their costs, and why the measured ratio may be smaller.
- **P10. Sampling at a distance.** (a) MSAA (the project uses 2×) takes several coverage samples per pixel but runs the fragment shader once per pixel and triangle. Does it remove aliasing that arises inside a triangle? (b) A mipmapped texture is read at the level where one texel covers about one pixel. At 39 m, where one pixel covers 69 mm, which level of the 6.25 mm-per-texel map is read? (c) Averaging unit normals gives a vector shorter than 1, and renormalizing it gives a normal of smaller tilt. What does this do to the look of a rough rock far away, and which material property could carry the lost roughness?

## 3. Read

### 3.1 Where the detail enters: `rock_detail.gdshader`

Read the header first: it lists the files that drive the shader and what changes against Lesson 09. Lesson 09's uniforms and color rules follow, line for line, with the interpolated `world_normal` as Lesson 09 uses it (the detail renormalizes its own copy, `n`); the test of section 3.10 compares the twelve declarations with `rock_weathering.gdshader`, so that Lesson 09's U key and Lesson 17's lit copies (F5) behave as before.

`fragment()` computes the color as in Lesson 09, with the geometric normal (read why dust ignores the detail), then, unless `detail_source` is 0:

1. The world position from `VERTEX` and `INV_VIEW_MATRIX`, and the pixel's footprint: the longer of `dFdx(p)` and `dFdy(p)`, the distance in meters to the neighboring pixels. Read the question on `dFdx`.
2. The triplanar weights of the geometric normal (section 3.3). A projection of weight 0 is skipped.
3. `projection_detail()` for each remaining projection, with the plane coordinates (z, y), (x, z) or (x, y): the procedural height with its gradient (section 3.4), or a texel of the baked map. It returns a tangent-space normal in that plane's frame.
4. `triplanar_blend()` turns the three into one world normal.
5. `NORMAL = normalize((VIEW_MATRIX * vec4(detail_n, 0.0)).xyz)`: Godot's `NORMAL` in `fragment()` is in view space. Read the question there and compare with P3 d.

The debug views (the ' key) write `EMISSION` with `ALBEDO` 0; view 6 computes both gradients and shows the angle between their normals.

What the bent normal does not change: the mesh, its silhouette, its collision, and its shadows. Lesson 18 section 3.1 showed the shadow lookup in Godot's scene shader: the sample point is offset along `geo_normal`, the interpolated mesh normal, and the depths compared are those of the real triangles. A bump therefore never shadows its neighbor, and a bump that faces the sun inside the shadow of a knob stays dark.

### 3.2 The conventions, measured

Godot's scene shader is stored as text in the executable (`strings /Applications/Godot.app/Contents/MacOS/Godot`, as in Lessons 18 and 19). The vertex stage builds the binormal from the stored tangent (T, w) as `binormal = normalize(cross(normal, tangent) * binormal_sign)`. After `fragment()` it applies `NORMAL_MAP`:

```
normal_map.xy = normal_map.xy * 2.0 - 1.0;
normal_map.z = sqrt(max(0.0, 1.0 - dot(normal_map.xy, normal_map.xy))); //always ignore Z ...
normal = normalize(mix(normal, tangent * normal_map.x + binormal * normal_map.y + normal * normal_map.z, normal_map_depth));
```

with a comment that the transformation uses the unnormalized interpolated T and B, "per MikkTSpace". The source shows the formula; a render shows the directions. `test_20_normal_map_pixels.gd` draws a `PlaneMesh` (u along +x, v along +z, normal +y, tangents supplied by the mesh) into a 16-bit float viewport with linear tonemapping and no ambient light, and gives it a `light()` that writes the final `NORMAL`, rotated to world space, as the pixel's color. Measured:

| `NORMAL_MAP` | world normal read back | meaning |
|---|---|---|
| (0.5, 0.5, 1) | (0.000, 1.000, −0.000) | flat |
| (0.75, 0.5, 1) | (0.500, 0.865, −0.000) | red tilts toward +x: `TANGENT`, increasing u |
| (0.5, 0.75, 1) | (−0.000, 0.865, −0.500) | green tilts toward −z: `BINORMAL`, decreasing v |
| (0.5, 0.25, 1) | (0.000, 0.865, 0.499) | |
| (0.75, 0.5, 0) | (0.500, 0.865, −0.000) | blue is ignored |

`TANGENT` and `BINORMAL` read in `fragment()` are +x and −z. Texture v grows down the image in Godot, so −z, the direction of decreasing v, is "up the image": green points up. This is the convention called OpenGL or Y+; a map made for the DirectX convention (green pointing down) shows every bump tilted the wrong way along v (O3).

`SurfaceTool.generate_tangents()`, on a floor quad with u along +x and v along +z, stores T = (1, 0, 0) and w = +1; with u mirrored (along −x) it stores T = (−1, 0, 0) and w = −1; in both cases (N × T) w = (0, 0, −1), toward decreasing v. `TangentFrame.orthonormal_tangent()` reproduces both signs. Without texture coordinates, `generate_tangents()` prints "UVs are required to generate tangents." and leaves the tangent array empty: the rock meshes of Lessons 08, 09 and 15 (positions, normals, indices; `CUSTOM0` from Lesson 09) cannot have tangents (P2 d).

On the 2210 vertices of a default `SphereMesh` (UVs and tangents built in), `TangentFrame.mesh_tangents()` agrees in w at all 2080 vertices off the poles with the mesh's own tangents and with `generate_tangents()`; the directions differ by a median of 0.066° (largest 2.80°) from the mesh's own and by a median of 0.051° (largest 0.93°) from `generate_tangents()` (test output). The largest differences sit next to the poles, where the triangles are thinnest.

### 3.3 `triplanar_normals.gdshaderinc`

Read the header's three questions: what a tangent-space normal is, where the frame comes from on a mesh with texture coordinates, and where it comes from here. Then the functions:

- `triplanar_weights(n, sharpness, offset)`: Lesson 03's weights with an offset subtracted before the power (P6). Read why the offset saves work. On the scene's meshes (vertex normals, measured): with offset 0 every vertex of the boulders and of the face needs all three projections; with offset 0.2 the boulders need 2.37 on average (5.0 % one, 53.2 % two, 41.7 % three) and the climbing face 1.30 (75.6 % one, 19.0 % two, 5.5 % three).
- `height_normal(gradient)`: (−∇h, 1), normalized; Lesson 01 P3 with the axes renamed.
- `unpack_normal(texel)`: the inverse of the baker's encoding. Read why green is negated: the plane's b axis runs along texture v, and green points along −v.
- `reoriented_blend(base, d)`: P8.
- `blend_one(base, d, blend)`: one projection. Read the question on the sign of `base.z` and compare with P7.
- `triplanar_blend()`: the three projections, each written in its frame (`n.zyx`, `n.xzy`, `n`), blended, and read back with the same swizzle. Read why `.zyx` is its own inverse.

Which blend is right? The test compares each against the exact normal of a displaced surface. For one projection on a plane tilted by θ against it (a CPU harness: the plane displaced by the projected fBm along its normal, the exact normal from central differences of the displaced surface in 64-bit floats, 500 points per row), the mean error in degrees, with the worst case in parentheses:

| tilt θ | mean exact tilt of the bump | swizzle | UDN | whiteout | RNM |
|---|---|---|---|---|---|
| 0° | 11.8° | 0.00 | 0.40 (2.7) | 0.00 | 0.00 |
| 15° | 11.7° | 14.8 (15.7) | 0.54 (6.1) | 0.39 (2.0) | 0.25 (0.8) |
| 30° | 10.7° | 29.6 (32.8) | 0.74 (6.5) | 0.64 (3.9) | 0.90 (2.8) |
| 45° | 9.8° | 44.7 (52.5) | 0.98 (6.2) | 0.84 (4.0) | 2.05 (7.6) |
| 60° | 9.4° | 59.0 (71.5) | 1.19 (6.5) | 1.05 (5.6) | 3.83 (11.8) |

For the whole shader (three weighted projections) on 3000 flat patches of random orientation, against the exact normal of the patch displaced by the blended height: swizzle 23.8° mean (95th percentile 35.5°), UDN 0.67° (2.23°), whiteout 0.57° (1.64°), RNM 1.09° (3.02°). The mean tilt of the detail is about 12°, so whiteout's error is about 5 % of the effect it draws.

Three findings. The swizzle replaces the surface normal by the projection's axis, so its error equals the tilt θ itself. UDN flattens the detail even on an aligned plane: it keeps the base's z where whiteout multiplies by the detail's (0.40° mean at θ = 0). RNM is exact on aligned planes and worst at large tilts, which P8 c explains: it rotates the detail as if it had been laid out in the surface's own coordinates, while here it was laid out in the projection plane and is foreshortened by cos θ along the tilt. RNM is the exact answer to the problem of "Blending in Detail" (a detail normal map laid on a base normal map, both in the same texture coordinates); whether Lesson 25's scrolling water normals are that problem is R2. For triplanar projection, whiteout errs least; it is the default (decision 0020).

### 3.4 `detail_noise.gdshaderinc`

Read the header's three questions (gradient noise, fBm, hashes), then:

- `detail_lowbias32()` and `detail_hash()`: the hash, and the wrap into a period. Read why the wrap uses `floor()` and not `%`, and why `uint()` of a negative corner works.
- `detail_gradient_noise()`: P4 in code. Read the derivation in the comment and check it against your answer.
- `detail_octave_fade()`: section 3.5.
- `detail_fbm()`: the octave loop with the chain rule. Read the questions on the division by the wavelength and on `break`.
- `detail_fbm_value()`, `detail_fbm_finite()`: the same sum without the gradient, and the gradient by central differences.

Measured on the CPU (`NormalDetail`, 64-bit, the test of section 3.10 and a scratch harness): the noise is 0 at the corners with the corner's gradient as slope; the analytic gradient matches central differences to 1.2 × 10⁻⁹ (noise) and 3.6 × 10⁻⁹ (fBm); value and gradient jump by at most 7.3 × 10⁻⁹ across cell walls. One octave reaches |n| = 0.685 and |∇n| = 1.973 (100 000 points); the RMS of |∇n| is 0.89 (4000 points per octave). With the defaults, the RMS slope of octave k grows from 0.055 (k = 0) by about 1.2 per octave to 0.138 (k = 5), and the bump's normal tilts by 13.0° RMS, 35.0° at most (20 000 points).

Finite differences against the analytic gradient, angle between the two normals, on the CPU in 64-bit (2000 plane points 3–8 m from the origin: truncation error alone) and on the GPU in 32-bit (view 6, 43 248 sampled pixels of the climbing face at 1.6 m; most are drawn by the projection along z, whose plane coordinates are x ≈ 4–7 m and y ≈ 0–5 m):

| step ε | CPU median | CPU 95th | GPU median | GPU 95th |
|---|---|---|---|---|
| 20 mm | 7.40° | 12.7° | 6.76° | 12.2° |
| 5 mm | 1.10° | 1.91° | 1.03° | 1.87° |
| 2 mm (default) | 0.20° | 0.36° | 0.19° | 0.35° |
| 1 mm | 0.051° | 0.096° | 0.049° | 0.093° |
| 0.2 mm | 0.0021° | 0.0041° | below 0.03° | 0.028° |
| 0.02 mm | 0.0000° | 0.0000° | 0.020° | 0.16° |

The error falls with ε² down to 1 mm on both. Below that the GPU's 32-bit rounding of q ± ε takes over (P9 b) while the 64-bit CPU keeps improving: at 0.02 mm the step taken on the front of the face is off by up to about 1 % from the rounding of q ± ε alone, about 2 % with the rounding of q / λ. The GPU column cannot show angles below about 0.02°: `acos()` of a 32-bit dot product near 1 has that resolution. The GPU and CPU fBm agree at 4096 plane points to 1.0 × 10⁻⁴ m in height and 2.0 × 10⁻³ in gradient, the precision of the 16-bit readback, with and without a period and with negative coordinates (`test_20_normal_map_pixels.gd`): the hash is bit-identical in GLSL, GDScript and Python.

### 3.5 Distance: the octave fade, mipmaps, MSAA

Read `detail_octave_fade()` and its question. An octave is evaluated while its wavelength covers more than `detail_fade_start_pixels` (2) pixels and has full weight above `detail_fade_end_pixels` (4); the loop stops at the first octave of weight 0. Octaves evaluated, measured with view 4 on the rock pixels of four views (distance of the surface at the image center; one pixel covers 2.84, 10.8, 69 and 129 mm):

| view | distance | 6 octaves | 5 | 4 | 3 | 2 | 1 | 0 |
|---|---|---|---|---|---|---|---|---|
| face, close | 1.6 m | 99.7 % | 0.2 % | | | | | |
| face | 6.1 m | 84.7 % | 14.0 % | 0.3 % | 0.8 % | | 0.1 % | |
| boulders, far | 39 m | | | 4.8 % | 86.3 % | 6.6 % | 1.3 % | 1.0 % |
| boulders, farther | 73 m | 2.5 % | | | | 80.8 % | 12.5 % | 4.2 % |

(The 2.5 % with six octaves at 73 m are 3 of the 120 sampled pixels; their cause was not established.)

The fade flattens the normal at a distance, as averaging does: the RMS tilt of the rock pixels is 12.4° at 1.6 m and 5.9° at 39 m with the fade, 12.5° at 39 m without it. The baked map with mipmaps does the same (11.7° close up, 6.4° at 39 m; 11.9° at 39 m when level 0 is forced).

The fade trades tilt at a distance for stability. To measure shimmer, a harness moves the camera sideways by a quarter of a pixel eight times and records the mean change of the tonemapped rock pixels from one step to the next (0–255, 1280 × 720, MSAA 2×, the scene's lighting):

| configuration | face, 6.1 m | boulders, 39 m | boulders, 73 m |
|---|---|---|---|
| no detail | 0.86 | 1.03 | 1.80 |
| procedural, faded (default) | 1.72 | 1.09 | 1.81 |
| procedural, no fade | 3.02 | 2.46 | 3.10 |
| finite differences, faded | 1.71 | 1.09 | 1.81 |
| texture, mipmaps | 2.10 | 1.19 | 1.83 |
| texture, level 0 only | 2.70 | 2.32 | 3.12 |

Without the fade, the procedural detail raises the frame-to-frame change against the rock without detail 2.4 times at 39 m and 1.7 times at 73 m: the octaves the pixels cannot resolve fold back as noise that changes with every sub-pixel camera move. With the fade it stays within 6 % of the rock without detail; the mipmaps reach 15 %. At 6.1 m some change is expected, since the detail is resolved there and moves with the image. MSAA 2× is on in every row: it multiplies the coverage samples at triangle edges, not the shading inside a triangle (P10 a).

### 3.6 What it costs

Frame time at 3840 × 2160 (offscreen, vsync off, scene scripts stopped, the method of Lesson 18's `light_perf.sh`; Apple M1 Pro, Metal, where the GPU timers read 0), median over three rounds of 200 frames, and the difference to "no detail" in the same view:

| configuration | face at 1.6 m (rock fills the image) | start view | boulders at 39 m |
|---|---|---|---|
| no detail | 14.75 | 15.41 | 17.58 |
| procedural, analytic (default) | 27.01 (+12.26) | 17.82 (+2.41) | 18.16 (+0.58) |
| procedural, finite differences | 59.94 (+45.19) | 24.80 (+9.39) | 19.86 (+2.28) |
| baked texture | 18.39 (+3.64) | 16.17 (+0.76) | 17.78 (+0.20) |
| analytic, swizzle | 26.98 | 17.81 | 18.16 |
| analytic, UDN | 26.98 | 17.81 | 18.15 |
| analytic, RNM | 27.05 | 17.82 | 18.15 |
| analytic, weight offset 0 | 36.55 (+21.80) | 19.32 (+3.91) | 18.42 (+0.84) |
| analytic, no fade | 27.04 | 17.81 | 18.25 (+0.67) |
| finite differences, weight offset 0 | 108.03 (+93.28) | 31.85 (+16.44) | 20.92 (+3.34) |

The 5th and 95th percentiles lie within 0.3 ms of every median. Read the table against P6 and P9:

- The blend costs nothing measurable: the four differ by at most 0.07 ms. The choice between them is a choice of accuracy (section 3.3).
- The weight offset of 0.2 saves 44 % of the procedural detail's cost where the rock fills the image (12.3 ms against 21.8 ms), since the face needs 1.30 projections instead of 3.
- Finite differences cost 3.7 times the analytic gradient at the face (P9 c), and 4.3 times without the offset (+93.28 against +21.80 ms).
- The baked texture costs 30 % of the procedural detail at the face: three texture reads against three loops of six octaves.
- The cost follows the rock's share of the screen and the octaves its pixels need: +12.3 ms when the face fills the 3840 × 2160 image, +0.58 ms at 39 m. Without the fade the distant view costs 0.09 ms more, within the spread.

At the player's 1280 × 720 (a ninth of the pixels) the default detail in the start view costs about 0.3 ms by proportion; the harness did not measure that resolution, for the reason given in Lesson 18 section 3.8 (frame times at low resolutions spread far from their medians).

### 3.7 The GDScript side: `tangent_frame.gd`, `normal_detail.gd`, `detail_normal_switch.gd`

`TangentFrame` is the CPU half of section 3.2. `triangle_derivatives()` solves P2 a (read the question on det = 0); `orthonormal_tangent()` applies Gram–Schmidt and picks w in Godot's convention; `mesh_tangents()` sums the per-triangle derivatives at each vertex (Lengyel's method; read whether larger triangles count more, and how it differs from MikkTSpace); `tbn()`, `to_world()` and `to_tangent()` are P1. Read why `to_tangent()` uses the inverse and not the transpose.

`NormalDetail` repeats the shader functions in GDScript. Read the header's question on 32- and 64-bit numbers, and `multiply_32()`: GDScript's integers are signed 64-bit, so a product of two 32-bit numbers can overflow; splitting one factor into 16-bit halves keeps every partial product below 2⁴⁸. `world_normal()` is the shader's analytic path for one point and normal; the tests and the measurements of section 3.3 call it.

`DetailNormalSwitch` writes four uniforms to every material that draws with `rock_detail.gdshader`: the shared material, Lesson 17's lit copy of it, and the gallery's five copies (read the header's question). `apply()` runs once deferred in `_ready()`: Lesson 17's nodes build their copies in their own `_ready()`.

### 3.8 `tools/bake_normal_map.py`

Read the docstring and follow the numbered steps: the hash with 32-bit masks, the gradient, the noise, the fBm, a pixel's plane coordinates, the encoding, the PNG chunks. The default call writes `game/assets/textures/tex_granite_detail_normal.png`: 512 × 512 pixels, period 4 cells of 0.8 m, so one tile is 3.2 m and one pixel 6.25 mm; the finest octave (2.5 cm) spans 4 pixels; largest tilt 36.4°; 10.8 s. The test of section 3.10 decodes 400 pixels and finds them within 0.33° of `NormalDetail` (median 0.18°): the 8-bit rounding. `--pattern domes` writes the swatches' test pattern (rims tilted 45.3° after pixel sampling).

The two PNGs are imported lossless, with mipmaps, **Normal Map** enabled and **Detect 3D** off (their `.import` files). After a rebake Godot must reimport the file before the game shows it: the editor does so when its window regains focus, a headless run needs `godot --headless --path game --import` (`tools/check.sh` does it first). A game started without the reimport draws the previous map from Godot's import cache.

### 3.9 The scene and `detail_normals.gd`

`20_detail_normals.tscn` is the Lesson 19 scene with the root script `detail_normals.gd` and the name `DetailNormals`, `detail_rock_material.tres` in place of the weathered material on `Rocks/Boulders`, `ClimbFace` and the `Gallery`'s rocks, the player moved to (5.5, 44.6) in the hollow, `start_pitch_degrees` −5, and two nodes: `Swatches` (three spheres of radius 0.4 m) and `DetailSwitch`.

The `DayCycle` is stopped (time scale 0) at 17:30 on day 172, 21 June. Lesson 19 R1 asked under which sun detail shows: a low one, since Lambert's N · L changes fastest with the normal where N · L is small. The climbing face faces north (−z). On day 274, the day of Lessons 18 and 19, the sun stays south of the east–west line and never reaches it (N · L between −0.62 at noon and −0.09 near sunrise and sunset, `SolarPosition`). On 21 June it ranges from −0.18 at noon to +0.48 at sunset. On 21 June at 17:30 the sun stands 18.8° high at azimuth 286° and lights the face at N · L = 0.26 (`test_20_detail_scene.gd`).

The root script places each swatch one radius above the terrain under it and turns the camera from the gallery (Lesson 17's `_ready()`) to the climbing face. Its `_unhandled_input()` maps the four keys to `DetailNormalSwitch`; `_update_hud()` appends one line.

### 3.10 The tests

`test_20_tangent_frames.gd` checks P1 and P2 without a renderer: the derivatives of 200 affine maps, 500 random orthonormal frames, the signs w against `generate_tangents()`, `mesh_tangents()` on the `SphereMesh` (section 3.2), the change of basis round trip, transpose = inverse for orthonormal frames but not for a sheared one (P3 a), and the `PlaneMesh` frame against the rendered normals.

`test_20_normal_detail.gd` checks the hash, the noise and its gradient, the fBm (gradient, period, octave count by footprint), the weights (10 000 normals, sum 1, zeros, Lesson 03 at offset 0), the blends (RNM against `Quaternion(z, base) * d`, flat detail, exactness on axis-facing surfaces, UDN's flattening), the baked PNG against the CPU, and the shaders (compile, Lesson 09's declarations, `LitShader`).

`test_20_detail_scene.gd` runs the scene: wiring, the light on the face, the swatches on the ground, the four keys on every material (also after F5), the HUD line, the input map with the bindings of Lessons 15–19. (Its `run/main_scene` check moved to `test_21_halfedge_scene.gd` when Lesson 21 became the newest lesson.)

`test_20_normal_map_pixels.gd` needs a window (in `tools/check.sh` it prints "skipped"): the table of section 3.2 and the GPU fBm against the CPU. Run it with `Godot --path game -s res://tests/test_20_normal_map_pixels.gd`.

## 4. Run and observe

Open `scenes/lessons/20_detail_normals.tscn` and press Cmd+R. The numbers in the answers come from the scratch harnesses of section 3 and from screenshots at 1280 × 720.

- **O1. Detail on and off.** Walk up to the climbing face until it fills the view. Press [ until the HUD reads "none", then once more. Which parts of the face change, and which stay as they were: the knobs' outlines, their shadows, the dark rims around them? Walk back to the start and compare again.
- **O2. The sun's angle.** Hold , or . to move the sun to 12:00, then 07:00, then back to 17:30. At which hours does the face's detail read, and why does it vanish at noon? Look at the boulders at the same hours.
- **O3. The swatches.** The three spheres stand to the left of the start view, labelled. Seen from the start, the right one carries the dome map with green as stored, the middle one the same map with green flipped, the left one the triplanar detail. At 17:30, compare the right and the middle sphere. Then move the sun to 12:00 and compare again. Which sphere shows domes and which shows dents, and why does the difference depend on the hour?
- **O4. Four blends.** At 12:00, look at the triplanar swatch (the left sphere) and press ] through the four blends. Which blend makes the sphere lose its roundness? Between the other three, look at the band where the sphere faces 45° between two axes.
- **O5. The debug views.** Press ' through the views at the boulders: the weights (red, green, blue for the x, y, z projections), the height, the octaves, the tilt. Walk away from the boulders while the octave view is on. Where do the bands of the weights view meet on the climbing face?
- **O6. Shimmer.** Walk about 40 m away from the boulders and turn the camera in small steps with the stick or the mouse. Press \ to switch the fade off and on. Repeat with the texture source ([ to "baked texture").
- **O7. Finite differences.** Press [ to "procedural, finite differences" and compare with the analytic source at the face. Then press ' to the last view (finite-difference error) and look at where it is brightest.
- **O8. What the normal cannot do.** At 17:30, look at the face from the side, close to the wall. Do the bumps cast shadows? Do they change the face's silhouette? Then press F5 (Lesson 17) through the shading models and watch how much of the detail each model shows.
- **O9. Texture and procedure up close.** Stand with the camera about half a meter from the face (crouch with key 4 and walk in). Compare the procedural and the baked source.

## 5. Tweak

Restore each change after the observation. Changes in the Remote inspector last until the game quits; changes to `.tres` files affect every scene that uses them (`detail_rock_material.tres` is used only by the Lesson 20 scene). The detail uniforms are on `data/rocks/detail_rock_material.tres`; while F5 shows a lit copy, edit the copy on the rock in the Remote tree.

- **T1.** Set **Detail Height Meters** to 0.02, then 0.1. Read the tilt view (') at the face for each. Is the tilt proportional to the height, and where does that stop?
- **T2.** Set **Detail Gain** to 0.5, then 0.75, with the filter off (**\\**), and look at the boulders from 40 m. Which gain shimmers most, and why (P5)?
- **T3.** Set **Detail Octaves** to 10. Look at the face from 1.6 m in the octave view, then switch the filter off. How many octaves does a pixel evaluate in each case, and what does the face look like without the filter?
- **T4.** Set **Detail Weight Offset** to 0, then 0.55, and look at the weights view on the boulders. Compare the frame time on the HUD with 0.2. How many projections does a vertex need at each offset, and where does a second projection survive at 0.55?
- **T5.** With the finite-difference source and the last debug view, set **Detail Fd Step Meters** to 0.02, then 0.0002, then 0.00002. Which step gives the smallest error, and why is it not the smallest step (P9)?
- **T6.** Set **Detail Period Cells** to 4 with the analytic source, then switch to the baked texture. Compare in the detail-normal view. Do the two sources draw the same features, and by how much do their tilts differ?
- **T7.** Set **Detail Fade Start Pixels** to 0.5 and **Detail Fade End Pixels** to 1, and look at the boulders from 40 m while turning the camera. Then 4 and 8. Which range sparkles, and what does the wider range cost?
- **T8.** On `swatch_normal_map_material.tres`, set **Normal Depth** to 0, then 2. Read the `mix()` line of section 3.2 and predict before looking.
- **T9.** Set **Detail Sharpness** to 1, then 16, in the weights view and in the lit view at the boulders. Do the seams between projections show in the lit view at either setting, and why?

## 6. Exercises

- **E1 ★ Detail that follows weathering.** Worn edges (Lesson 09: high H) are smoother than sheltered hollows. Scale the bump height by a function of `curvature.x` in `rock_detail.gdshader`, with exported limits. Decide which way the scale should go and justify it with Lesson 09's reasoning.
- **E2 ★ A DirectX map.** Bake a second map with `--convention directx`, assign it to the texture source, and look at the face at 17:30 and at 12:00. `normal_map_swatch.gdshader` corrects such a map before `NORMAL_MAP` (`flip_green`); add the same kind of correction to the texture branch of `rock_detail.gdshader` without changing the include. Then find a second correction that flips no channel: read the DirectX map at (u, −v) instead of (u, v). Show on paper why it gives normals consistent with a height field, and say what it changes in the pattern.
- **E3 ★★ Roughness from lost slope.** The fade removes the slope variance of the faded octaves (section 3.5). Sum, per pixel, the variance of the slopes the fade removed (each octave's RMS slope is known from section 3.4), and add it to `ROUGHNESS` in the spirit of Toksvig's "Mipmapping Normal Maps" (2005). Compare the boulders' brightness at 39 m and 73 m with and without it, under the GGX model of Lesson 17 (F5).
- **E4 ★★ A UV-mapped rock.** Build a mesh with texture coordinates (a `SphereMesh` displaced by the fBm of this lesson along its normals, through `SurfaceTool`), give it tangents with `TangentFrame.mesh_tangents()` and with `generate_tangents()`, and draw the baked map on it through `NORMAL_MAP`. Find the seam where u wraps from 1 to 0: what happens to the tangents there in each method, and is the seam visible?
- **E5 ★★ The surface gradient.** Write a 3D gradient noise (the 2D noise of this lesson extended to eight corners) and its gradient in a copy of the shader. This is the noise of Lesson 10 E6 without its Lipschitz bound and its GDScript copy: a solution of either exercise can serve the other. Bend the normal by the surface gradient: n′ = normalize(n − (∇h − (∇h · n) n)) (Mikkelsen, "Surface Gradient–Based Bump Mapping Framework", 2020). Compare its error with the table of section 3.3 (the exact normal now displaces along n by the 3D height) and its cost with section 3.6.
- **E6 ★★★ Bumps that shade themselves.** The bumps cast no shadows (O8). For each pixel, march a few steps along the sun's direction projected onto the dominant projection plane, compare the height there with the ray's height, and darken the pixel when the ray passes below the bump ("horizon" or contact shadows in the height field). Measure the cost and decide at which distance to stop.
- **E7 ★★ Detail that moves with the rock.** Project in the rock node's local frame instead of world space, so that a rotated or moved rock keeps its detail. Check the result on the gallery rocks with the gallery's node rotated in the Remote inspector. What must change if a rock's node were scaled?
- **E8 ★★★ Detail the hand feels.** Lesson 15 R3 asked whether a hold should follow the detail. When a hand plants on a hold, sample the detail height and slope at the contact (with `NormalDetail`) and send them over OSC with the limb event (Lesson 04 encoding; append arguments at the end). Write a SuperCollider grip sound whose grain follows the slope.
- **E9 ★ Seamless or not.** Bake the map with `--period 3 --size 500` and with a period that leaves the tile a non-integer number of cells (change the script so that the tile is 3.3 cells). Measure the largest jump in the decoded normal across the tile's edge in each case, and explain the result with the lattice wrap of `corner_gradient()`.

## 7. Reflect

- **R1.** Lesson 22 computes curvature on the mesh itself (on Lesson 21's halfedge mesh). The detail bends the normal but not the mesh. Should the weathering colors (Lesson 09) see the detail's curvature? What would that require from the height function?
- **R2.** Lesson 25's water scrolls two normal maps across each other. Which blend of section 3.3 fits that problem, and why does the finding of section 3.3 not transfer?
- **R3.** Lesson 18 R2 asked what would happen if the shadow lookup used the bent normal. Having seen O8, which would be worse: acne from bent normals, or bumps that never cast shadows? What does E6 cost in comparison?
- **R4.** Lesson 26 places thousands of plants. Their geometry may come with texture coordinates from an L-system. Would you still use triplanar mapping on them? Consider what moves (wind, Lesson 27) and what P7 says.
- **R5.** DDG chapter 7 builds conformal parameterizations of surfaces. If the SDF rocks had conformal texture coordinates, which parts of this lesson would they replace, and what would seams and the conformal factor (P2 b) cost?
- **R6.** The detail is a function, evaluated where a pixel needs it, with its resolution chosen by the pixel. The baked map is a sample of the same function, made in advance. Where else in the project has that choice appeared (SDF field against mesh, raymarching against meshing, Lesson 19's sky against a table)? What decided it each time?

## 8. Answers

Numbers marked "measured" come from scratch harnesses: CPU calls of `NormalDetail` and `TangentFrame` (headless), float readbacks of the debug views and screenshots of the running scene at 1280 × 720 (windowed), and the frame-time harness of section 3.6.

<details><summary>P1</summary>

(a) The matrix–vector product is the combination of the columns weighted by the coordinates: M (x, y, z)ᵀ = xT + yB + zN.

(b) The entries of MᵀM are the dot products of the columns: T · T = 1, T · B = 0, and so on, so MᵀM = I and M⁻¹ = Mᵀ. The coordinates of w are Mᵀw = (T · w, B · w, N · w).

(c) 0.5 T + 0.866 N = (0.5, 0.866, 0) and 0.5 B + 0.866 N = (0, 0.866, −0.5). These are the normals of the table of section 3.2: the floor there has these T, B and N.

(d) T × B = (1, 0, 0) × (0, 0, −1) = (0, 1, 0) = N: right-handed. With w = −1 (mirrored coordinates) B flips and the frame becomes left-handed.
</details>

<details><summary>P2</summary>

(a) e₁ = s₁ P_u + t₁ P_v and e₂ = s₂ P_u + t₂ P_v. With det = s₁t₂ − s₂t₁:

P_u = (t₂ e₁ − t₁ e₂) / det, P_v = (s₁ e₂ − s₂ e₁) / det.

This is `TangentFrame.triangle_derivatives()`.

(b) For uv vectors X, Y, the surface vectors are JX and JY, and their dot product is (JX)ᵀ(JY) = Xᵀ(JᵀJ)Y: JᵀJ is the induced metric I (DDG §3.5.2). Its entries are P_u · P_u, P_u · P_v, P_v · P_v. It is the identity when P_u and P_v are unit and perpendicular: the map preserves lengths (isometric, DDG §3.1.1). It is a multiple of the identity, with the factor a = |P_u|² = |P_v|², when they are perpendicular and of equal length: the map preserves angles (conformal). (DDG §3.1.1 writes a = e^u, with its own u, a function on the surface, not the texture coordinate of this question.) In both cases P̂_u and P̂_v are perpendicular and form an orthonormal frame with N; Godot's T and B are then P̂_u and −P̂_v. In the general case they are not perpendicular, and the frame (P̂_u, P̂_v, N) is sheared.

(c) det = 0: the two uv edges are parallel, the 2 × 2 system has no unique solution, and the triangle's coordinates do not tell its points apart in one direction. `triangle_derivatives()` returns zero vectors and the triangle contributes nothing.

(d) T and B are defined as the directions in which u and v grow. Without u and v there is nothing whose directions to take; any other choice is a convention that a normal map would have to have been baked against. Godot measured: "UVs are required to generate tangents."
</details>

<details><summary>P3</summary>

(a) Mv = 0.3 (2, 0, 0) − 0.2 (0.6, 0, −1) + 0.9 (0, 1, 0) = (0.48, 0.9, 0.2). Mᵀ(Mv) = (T · Mv, B · Mv, N · Mv) = (0.96, 0.088, 0.9), not v; the difference has length 0.72 (`test_20_tangent_frames.gd`). The inverse returns v.

(b) (Aa) · (A⁻ᵀn) = aᵀAᵀA⁻ᵀn = aᵀn = 0, and the same for b. So A⁻ᵀn is perpendicular to both mapped tangents.

(c) A normal is the covector n · (−): it takes tangent vectors to 0. Under a change of coordinates x̃ = Px it transforms with P⁻ᵀ, as the bilinear forms of DDG §3.5.1 do in each argument, not with P like a vector. Normals carried like vectors through a shear or a non-uniform scale end up tilted.

(d) `mat3(VIEW_MATRIX)` is a rotation (the camera has no scale or shear). For a rotation R, R⁻ᵀ = R, so normals and vectors transform alike.
</details>

<details><summary>P4</summary>

(a) At the corner f = (0, 0): u = (0, 0), va = 0, so n = 0; at (1, 0): u = (1, 0) and n = vb = gb · (0, 0) = 0; likewise at the others. At (0, 0), u′ = 0 and the gradient formula of (b) reduces to ga.

(b) With d(va)/dx = ga.x and so on, and d(uₓ)/dx = u′(fₓ):

∂n/∂x = ga.x + uₓ(gb.x − ga.x) + u_y(gc.x − ga.x) + uₓu_y(ga.x − gb.x − gc.x + gd.x) + u′(fₓ) (u_y k + vb − va), with k = va − vb − vc + vd,

and the same for y with the roles of x and y exchanged (the comment of `detail_gradient_noise()`).

(c) u′(0) = u′(1) = 0 for both blends, so the term with u′ vanishes at the walls and the gradient there is a blend of corner gradients shared by both cells: continuous. Lighting sees the normal, and the eye sees how the normal changes, the second derivative of h. The cubic has u″(0) = 6, u″(1) = −6: the second derivative jumps at every wall, and the shading creases along the lattice lines. The quintic has u″ = 0 at both ends (Perlin 2002).
</details>

<details><summary>P5</summary>

(a) Amplitude × g, wavelength × 1/2: the slope grows by 2g per octave. 1.0 for g = 0.5 (every octave has the same slope), 1.2 for g = 0.6: octave 5 is 1.2⁵ ≈ 2.49 times steeper than octave 0 and tilts the normal most.

(b) a/L × 0.89 = 0.0625 × 0.89 ≈ 0.056 for octave 0 and 2.49 times that, about 0.138, for octave 5. Measured: 0.055 and 0.138.

(c) For g ≥ 0.5 each new octave adds a slope at least as large as the last; the variances add, so the total slope grows without limit. The sum has no normal in the limit: the octaves must be cut off, by the pixel or by a fixed count.

(d) One pixel covers 2 d tan(32.5°) / 720 = 1.77 × 10⁻³ d: 3.5 mm at 2 m, 10.6 mm at 6 m, 69 mm at 39 m. The 25 mm wavelength covers 7.1, 2.4 and 0.36 pixels. At 6 m it is at the edge of what the pixels can show; at 39 m it is far below.
</details>

<details><summary>P6</summary>

(a) n_x² + n_y² + n_z² = 1, so the largest of the three squares is at least 1/3.

(b) |n| = (0, 0.5, 0.866): (0.5 − 0.2)⁴ = 0.0081, (0.866 − 0.2)⁴ = 0.197; weights (0, 0.040, 0.960). A projection contributes once its |n_i| exceeds 0.2, that is once the surface normal tilts asin(0.2) = 11.5° toward its axis.

(c) Measured on vertex normals: the face pays for 1.30 projections on average (75.6 % of its vertices one), since most of it faces −z within 11.5°; the rounded boulders pay for 2.37. Without the offset, every vertex of both pays for three.
</details>

<details><summary>P7</summary>

(a) +x side: F = x − h(z, y), ∇F = (1, −h_y, −h_z). −x side: F = −x − h(z, y) (outward is −x), ∇F = (−1, −h_y, −h_z).

(b) The y and z parts are −h_y, −h_z on both sides; only the x part follows the side. In the projection's frame (z, y, x) the detail normal (−h_z, −h_y, 1) keeps its first two components and its third takes the sign of the surface normal's x: `blend_one()` does this with `side`.

(c) It would draw the +x normal (1, ...) on a surface that faces −x: the light would be computed for the opposite side of the rock, and those faces would light as if the sun stood behind them.
</details>

<details><summary>P8</summary>

(a) R(z) = s. A vector perpendicular to z and s lies on the rotation axis and is left as it is.

(b) s = z: t = (0, 0, 2), u = (−d_x, −d_y, d_z), t · u = 2d_z, R(d) = (0, 0, 2) · 2d_z / 2 − u = (d_x, d_y, d_z). d = z: u = (0, 0, 1), t · u = s_z + 1 = t_z, R(z) = t − (0, 0, 1) = s. The test checks the formula against `Quaternion(Vector3(0, 0, 1), base) * d` for 1000 random pairs (worst difference 5.1 × 10⁻⁷).

(c) The surface sees the projected bump stretched along the tilt: its slope there is the plane's slope times cos θ. A rotation of the plane's frame onto the surface's frame carries the plane's slopes over unchanged, so RNM overstates the slope along the tilt by 1/cos θ, which is the growth of its error with θ in the table of section 3.3. UDN and whiteout add the slope as a vector in the projection plane; its component along the tilted surface is foreshortened by cos θ as the true slope is.
</details>

<details><summary>P9</summary>

(a) (A sin(k(x + ε)) − A sin(k(x − ε))) / 2ε = A cos(kx) sin(kε) / ε = Ak cos(kx) · sin(kε)/(kε). sin(z)/z ≈ 1 − z²/6. ε = 2 mm: kε = 0.503 at λ = 2.5 cm, error 4.2 %; kε = 0.251 at 5 cm, 1.05 %. Since the finest octave has the largest slope (P5), its 4 % sets the error: about 0.04 × 0.138 in slope, 0.3° in angle. Measured median 0.19°, 95th percentile 0.35°.

(b) Floats between 4 and 8 are 2² × 2⁻²³ = 4.8 × 10⁻⁷ apart. The step taken is q + ε rounded, minus q: off by up to half a spacing, 2.4 × 10⁻⁷ m. For a 1 % error from this rounding, ε must exceed 0.024 mm. Each octave rounds once more when it divides q by its wavelength: q / λ is 6.9 in octave 0 and 220 in octave 5 at x = 5.5 m, and the float spacing there times λ is 3.8 × 10⁻⁷ m in both, so the division adds up to 1.9 × 10⁻⁷ m and the worst case of the two, 4.3 × 10⁻⁷ m, sets the 1 % threshold at about 0.04 mm. At ε = 0.02 mm the step is off by up to 1.2 % from q ± ε alone and 2.2 % with the division. On the knobs' ends q contains z ≈ 47 m, where floats are 2⁵ × 2⁻²³ = 3.8 × 10⁻⁶ apart, eight times coarser: there the 1 % threshold from q alone is 0.19 mm. Measured on the face at 1.6 m (section 3.4): the GPU error follows the truncation error down to 1 mm, reaches the readback's floor at 0.2 mm (median below 0.03°), and rises at 0.02 mm (median 0.020°, 95th percentile 0.16°). A CPU model that rounds q ± ε and q / λ to 32 bits and evaluates the noise in 64 bits (400 points, six octaves) gives, at 0.02 mm, a median of 0.021° and a 95th percentile of 0.13° for x ≈ 5.5 m, and 0.12° and 1.1° for x ≈ 47.5 m: the measured column fits the front of the face.

(c) Analytic: six evaluations per projection, each with its gradient. Finite differences: five sums of six values, thirty evaluations. If the gradient cost nothing extra the ratio would be five; it costs some, so less. Measured at the face: the finite differences add 45.2 ms, the analytic gradient 12.3 ms, a ratio of 3.7 (section 3.6).
</details>

<details><summary>P10</summary>

(a) No. MSAA smooths the edges of triangles. The detail varies inside a triangle, where every pixel is shaded once; the measurements of section 3.5 were taken with MSAA 2× on.

(b) 69 / 6.25 ≈ 11 texels per pixel along each axis: level log₂ 11 ≈ 3.5, between the 64 × 64 and the 32 × 32 copies.

(c) The rock looks smoother and shinier with distance than it is: the variation of the normal within the pixel, which would scatter the light, is gone. That lost variation is what `ROUGHNESS` describes at the microfacet scale (Lesson 17); exercise E3 puts it there.
</details>

<details><summary>O1</summary>

The face's surface between the knobs and the knobs' tops gain mottled relief at several scales; lit sides of bumps face the sun in the west-northwest (the right side of the image from the start). The knobs' outlines, the cast shadows of the knobs (blocky, from the shadow map of Lesson 18), and the dark rims around them (Lesson 09's cavity color) are unchanged: the first two belong to the mesh, the third to the color rules. At the start view (about 7.8 m from the face's origin) the relief is still visible but finer octaves are already faded (section 3.5).
</details>

<details><summary>O2</summary>

At 17:30 the sun meets the face at N · L = 0.26 and the relief shows. At 07:00 the sun stands in the east-northeast (azimuth 77°, 24.8° high, N · L 0.20 on the face; `SolarPosition`) and lights the face from the other side: the bumps' lit flanks move to the left. At 12:00 the sun stands at 79° in the south and the face lies in its own shadow (N · L = −0.18): it is lit by the sky alone, and the relief almost vanishes, since the sky's light comes from all directions and changes little with the normal. The boulders show their detail at all three hours, most where the light grazes their surface: at noon on their steep sides, at the low suns on the flanks turned toward the sun (Lesson 19 R1: N · L changes fastest with the normal where it is small).
</details>

<details><summary>O3</summary>

At 17:30 the sun comes from the side (the right of the image) and only 19° high. The right and the middle swatch both show domes lit on their right flanks: flipping green changes the tilt along v (up and down on the sphere), and a light from the side shows little of it. At 12:00 the light comes from above: the right swatch (green up) shows domes lit on top and dark below; the middle swatch shows them dark on top and lit below, which the eye reads as dents. Measured in screenshots at both hours. A map of the wrong convention shows its error under a light from above or below and hides it under a light from the side; check a new map with a light from above and from the side.
</details>

<details><summary>O4</summary>

The swizzle makes the sphere look like a rounded cube: each region takes the normal of the axis it faces most, and the light changes in steps where the weights change (measured CPU error on random orientations: 23.8° mean). UDN, whiteout and RNM keep the sphere round; their differences are small at the scale of the swatch (0.57°–1.09° mean, section 3.3). UDN draws the detail flatter than whiteout on the faces that look along an axis.
</details>

<details><summary>O5</summary>

On the boulders the weights view shows broad blue (z), red (x) and green (y) regions with narrow blends between them; the boulders face all directions, so all three appear. On the climbing face almost everything is blue (−z), with green on the knobs' tops and undersides and red on their left and right ends. The height view is a gray noise in which each projection's pattern is visible in its region and the blends cross-fade. The octave view is white near the camera and turns gray with distance: 6 octaves at 1.6 m, 3 in most pixels at 39 m, 2 in most pixels at 73 m (section 3.5). The tilt view is brightest close up and darkens with distance, as the fade removes the steepest octaves.
</details>

<details><summary>O6</summary>

With the fade off, the distant boulders sparkle: pixels change brightness as the camera turns, and the pattern crawls. With the fade on, they look as stable as without detail. Measured at 39 m: a mean change per quarter-pixel step of 2.46 (no fade) against 1.09 (fade) and 1.03 (no detail). The texture without mipmaps sparkles in the same way (2.32); with mipmaps 1.19.
</details>

<details><summary>O7</summary>

With the default step of 2 mm the two sources look the same. The error view (white = 30°) is almost black with a faint fine hatching at the scale of the finest octave, whose truncation error dominates (P9 a): median 0.19°, 95th percentile 0.35° on the face at 1.6 m.
</details>

<details><summary>O8</summary>

The bumps cast no shadows: the knobs cast the only shadows on the face, and their outlines are those of the mesh. Seen along the wall, the silhouette of the face is the smooth mesh edge with its knobs; the relief stops at the outline. Of Lesson 17's models, wrap lighting shows the detail least, since its response to N · L is flatter (slope 1/(1 + w), Lesson 17 R3). Measured on the face's pixels at 1.6 m as the spread the detail adds to the luminance, √(σ²_detail − σ²_none) in 0–255: built-in 10.8, Lambert 10.1, wrap 5.5, Oren–Nayar 8.6, GGX 10.8.
</details>

<details><summary>O9</summary>

Close up, the baked texture is softer: one texel is 6.25 mm, and at half a meter a pixel covers about 0.9 mm, so each texel spans several pixels and the bilinear filter blurs it. The procedural detail stays sharp, since it is evaluated per pixel. Measured at 1.6 m: RMS tilt 11.7° for the texture against 12.4° for the procedure.
</details>

<details><summary>T1</summary>

The tilt scales with the height: RMS tilt on the face at 1.6 m 5.1° at 0.02 m, 12.4° at 0.05 m (the default), 23.0° at 0.1 m (measured with view 5); about proportional until the tangent of the tilt saturates. At 0.02 m the face reads as smooth stone with faint mottling; at 0.1 m as coarse, pitted rock, and the bumps' dark flanks begin to dominate.
</details>

<details><summary>T2</summary>

RMS tilt at 1.6 m: 7.3° at gain 0.5, 12.4° at 0.6, 26.6° at 0.75: the gain sets the share of the short, steep octaves (P5). Frame-to-frame change at 39 m with the fade off: 1.60 (gain 0.5), 2.47 (0.6), 4.97 (0.75), against 1.03 without detail; with the fade on, gain 0.75 gives 1.13. With the filter off, gain 0.75 shimmers most: its finest octaves carry the largest slopes (P5 a), and those are the ones the pixels at 40 m cannot resolve.
</details>

<details><summary>T3</summary>

With the fade on, the octave view at 1.6 m reads 7 or 8 octaves (47.7 % and 50.5 % of the face's pixels): the eighth octave (6.25 mm) covers 2.2 pixels and is evaluated at a small weight, the ninth (3.1 mm) and tenth (1.6 mm) are not. With the fade off, all ten are evaluated everywhere: the tenth octave's wavelength covers 0.55 pixels at 1.6 m, so the face shimmers even close up, and every pixel pays for ten octaves per projection.
</details>

<details><summary>T4</summary>

At offset 0 every weight is positive: the weights view loses its pure colors, and every vertex of the boulders and the face needs three projections (measured on vertex normals). The frame time at 3840 × 2160 rises from 27.0 to 36.6 ms with the face filling the image and from 17.8 to 19.3 ms in the start view (section 3.6); on the HUD at 1280 × 720 the difference is smaller in proportion. At 0.55 a second projection survives only where two components of the normal exceed 0.55, within ±11.6° of the 45° directions between two axes: the boulders need 1.40 projections on average (60.1 % of their vertices one), the face 1.09, and the blends shrink to narrow bands.
</details>

<details><summary>T5</summary>

At 20 mm the finite-difference normals are smoothed (median error 6.8°, the finest octaves almost vanish from the lit image). At 0.2 mm the error view is black (below 0.03°). At 0.02 mm speckles appear again (95th percentile 0.16°): 32-bit rounding of the plane coordinates, x ≈ 5.5 m on the front of the face, where the step taken is off by up to about 1 % from the rounding of q ± ε alone, about 2 % with the rounding of q / λ (P9 b, section 3.4). The smallest error lies at the step where the truncation error, which falls with ε², meets the rounding error, which grows as ε shrinks.
</details>

<details><summary>T6</summary>

The analytic source with period 4 draws the same pattern as the baked map: the same function, sampled in advance. Measured with the tilt view at 1.6 m, the two images show the same features at the same places; the texture's tilts are lower by about 6 % (RMS 11.7° against 12.4° for the non-periodic analytic source), the 8-bit rounding and the bilinear smoothing between texels.
</details>

<details><summary>T7</summary>

Frame-to-frame change at 39 m (no detail: 1.03): fade from 0.5 to 1 pixel 1.47, from 2 to 4 (the default) 1.09, from 4 to 8 1.05. At 0.5–1 the octaves between 1 and 2 pixels per wavelength stay, which is below the sampling limit of P5 d and Lesson 01 T2, and they sparkle. At 4–8 the image is as stable as without detail, and one more octave is removed at every distance: the rock looks smoother.
</details>

<details><summary>T8</summary>

At depth 0, `mix()` returns the mesh normal: the domes vanish and the sphere is smooth. At depth 2 it extrapolates beyond the map's normal, twice the tangent offset from the mesh normal before normalizing: the domes look deeper, and their rims, already tilted 45°, turn darker. `NORMAL_MAP_DEPTH` is a strength control, not a physical depth.
</details>

<details><summary>T9</summary>

At sharpness 1 the weights blend over wide bands: the weights view turns pastel, and in the lit view the three projections' patterns overlap and wash each other out where they mix. At 16 the weights view shows broad regions of pure color with narrow transitions. In the lit view at 7 m the seams do not show, since the three projections draw noise of the same statistics; they would show with a texture that has recognizable features, such as the dome map.
</details>
