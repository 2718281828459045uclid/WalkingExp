# References

Grouped by subject. The lesson numbers refer to `ROADMAP.md`.

## Discrete differential geometry

Keenan Crane, *Discrete Differential Geometry: An Applied Introduction* (revision of 29 January 2025). File: `discreteDifferentialGeometry.pdf` in the repository root. Course page: https://www.cs.cmu.edu/~kmcrane/Projects/DDG/

| Chapter | Subject | Lessons |
|---|---|---|
| 2 | Combinatorial surfaces, halfedge mesh; §2.2.1 oriented complexes, §2.3 manifold and nonmanifold, Exercise 2.1 and the Euler–L'Huilier formula V − E + F = 2 − 2g | 08 (orientation, nonmanifold edges, Euler characteristic of meshes), 21 (§2.1, pp. 8–10: abstract simplicial complexes; §2.2, pp. 10–12: star, closure, link; §2.3, pp. 14–16: vertex links as loops or paths, the Möbius band; §2.4, pp. 16–17: adjacency matrices; §2.5, pp. 18–21: twin and next, orbits, boundary loops as polygons; Exercises 2.1–2.15, pp. 22–27; §2.7 Coding 1–9, pp. 27–28: exercises E3–E5) |
| 3.1–3.2 | Surfaces, derivatives, tangent vectors; §3.2.2 directional derivatives | 01, 02, 16 (the normal of a graph surface, P7), 17 (§3.1, p. 30: the Gauss map, P4), 20 (§3.1, p. 30: a normal is perpendicular to every df(X); §3.1.1, p. 31: isometric and conformal coordinates, P2) |
| 3.4 | Curvature of surfaces; §3.4.1 principal, mean (H = (κ₁ + κ₂)/2) and Gaussian (K = κ₁κ₂) curvature, normal curvature κₙ(Y) = κ₁cos²θ + κ₂sin²θ; §3.4.2 fundamental forms | 01 (exercise 7), 09, 10 (mean curvature per pixel), 15 (hold tests; knob or edge from κ₂/κ₁; developable edges K = 0) |
| 3.5 | Geometry in coordinates: the Jacobian of df (p. 42); §3.5.1, pp. 42–44, change of basis, linear maps (A ↦ PAP⁻¹) against bilinear forms (B ↦ P⁻ᵀBP⁻¹); §3.5.2, p. 44, the induced metric I = JᵀJ | 20 (the TBN matrix, P1–P3) |
| 4 | Exterior calculus; §4.5.2 volume form; §4.6.1 gradient as steepest ascent; §4.6.3 directional derivative df(u) = u · ∇f; §4.7.1 integration on surfaces | 02 (§4.6.3), 03 (§4.6.1, §4.6.3: contour lines), 07 (§4.6.1, §4.6.3: the gradient of a distance field, the Lipschitz bound), 10 (§4.6.3: the safe step of sphere tracing), 15 (§4.6.1, p. 68: the outward normal of a hold), 16 (§4.6.1: the scramble faces up the gradient), 18 (§4.5.2, pp. 66–67, §4.7.1, p. 75: the solid angle element of the sphere, P4), 19 (the same sections: phase functions integrated over the sphere, P6); background for 23; 24 (§4.8, pp. 78–84: discrete forms (4.8.1), orientation (4.8.2), d (4.8.3), the diagonal Hodge star (4.8.4), P2, P4); 25 (§4.6.1, p. 68, §4.6.5, pp. 71–72, §4.7.3, pp. 75–76: the divergence of the stream's velocity as flux through a small boundary) |
| 5 | Curvature of discrete surfaces; §5.1 vector area; §5.4 vertex normal definitions; Exercise 5.7 spherical triangle area; §5.6 convergence tests | 01 (exercises 5–6), 17 (§5.1, p. 87: projected microfacet area, P4), 18 (Exercise 5.7, p. 95: solid angle as area on the unit sphere, P4), 19 (Exercise 5.7, p. 95: the spherical triangle zenith–pole–sun, P2), 22 (§5.2, pp. 88–89, Exercises 5.3–5.4: the area gradient and the cotan formula; §5.2.1, pp. 89–90: Δf = 2HN; §5.3, pp. 90–92: the vector-area normal; §5.4.3 and Coding 10, p. 94: exercise E2; Exercises 5.7–5.10, pp. 95–96: the angle defect and discrete Gauss–Bonnet; §5.6, pp. 96–100: vertex area one third of the faces (p. 97), the quadratic fit (exercise E4), L² and L∞ errors on irregular and semi-regular meshes (Coding 15, p. 99)) |
| 6 | The Laplacian, Poisson equation, mean curvature flow | 22 (Exercise 6.9, pp. 110–111: the circumcentric dual edge, whose length over the primal edge length is ½(cot α + cot β), the reason for mixed Voronoi areas; Coding 18, p. 114: barycentric dual areas do not change the order of convergence), 23 (§6.1, pp. 101–103: harmonic functions, solvability, Exercise 6.4 semi-definiteness; §6.2, pp. 104–108: Galerkin projection with hat functions, Exercises 6.5–6.8; §6.2, p. 106: the right-hand side b_i = ⟨f, φ_i⟩, with §6.5, p. 113 (the mass matrix M) and Coding 18, p. 114 (barycentric dual areas): the mass matrix and its lumped form, P1(d); §6.3, pp. 108–111: d ⋆ d and Exercise 6.9, the circumcentric dual edge, P1(e)–(f); §6.4, pp. 111–113: sparse matrices as lists of triples; §6.5, pp. 113–114: L u = Mρ, Coding 16–20; §6.6, pp. 114–116: forward and backward Euler, Coding 21–22, and Δf = 2HN on p. 115, whose sign differs from the lesson's Δf = −2HN (section 2); §6.7, pp. 116–120: Dirichlet and Neumann conditions) |
| 7 | Surface parameterization | texture coordinates for SDF rock meshes (unscheduled; Lesson 20 uses triplanar projection instead, R5) |
| 8 | Vector field decomposition and design | 24 (§8.1, pp. 139–146: adjoints, image, kernel, cokernel (Exercises 8.1–8.3), the de Rham complex, exact, co-exact and harmonic forms (Exercises 8.4–8.7), Algorithm 3 and the two discrete systems d0ᵀ ⋆1 d0 α = d0ᵀ ⋆1 ω and d1 ⋆1⁻¹ d1ᵀ β̃ = d1 ω (§8.1.3, pp. 144–146), P4–P5; §8.2, pp. 146–151: tree-cotree, harmonic bases (exercise E6 background); §8.3, pp. 151–157: connections, holonomy, singularities, Gauss–Bonnet for connections (P8); §8.4, pp. 158–161: trivial connections, exercise E8), 25 |

## Signed distance fields and procedural shape

- Inigo Quilez, articles: https://iquilezles.org/articles/ — in particular "distance functions" (3D primitives), "smooth minimum", "normals for an SDF", "raymarching SDFs", "value noise derivatives", "gradient noise derivatives", "fBM". Lessons 07–10, 01 (exercise on noise), 20 (the analytic gradient of gradient noise and of fBm).
- Inigo Quilez, articles "distance functions" (sphere, box, rounded box, capsule, ellipsoid, opRepLim), "smooth minimum" (quadratic polynomial smin and its k/4 bound), "ellipsoid SDF" (the k0(k0 − 1)/k1 estimate), "domain warping". Lesson 07.
- John C. Hart, "Sphere tracing: a geometric method for the antialiased ray tracing of implicit surfaces", *The Visual Computer* 12(10), 1996. Lipschitz bounds of distance functions and of their combinations. Lessons 07, 10 (the march loop, the step f / L, the hit tolerance).
- Sarah F. F. Gibson, "Constrained elastic surface nets: generating smooth surfaces from binary segmented data", MICCAI 1998. Origin of surface nets. Lesson 08.
- Mikola Lysenko, "Smooth voxel terrain (part 2)", 0fps.net, 2012. Marching cubes and naive surface nets compared. Lesson 08.
- William E. Lorensen and Harvey E. Cline, "Marching cubes: a high resolution 3D surface construction algorithm", SIGGRAPH 1987. Lesson 08 (exercise E1).
- Tao Ju, Frank Losasso, Scott Schaefer, Joe Warren, "Dual contouring of Hermite data", SIGGRAPH 2002. Lesson 08 (exercise E2).
- Godot documentation, "Spatial shaders" (tutorials/shaders/shader_reference/spatial_shader): fragment built-ins `DEPTH`, `LIGHT_VERTEX`, `NORMAL`, `CAMERA_POSITION_WORLD`, `render_mode cull_front`; "Shader preprocessor" (`#include` of `.gdshaderinc` files). Lesson 10.
- Godot documentation, "Using compute shaders" (tutorials/shaders/compute_shaders) and the `RenderingDevice` class reference. Lesson 08.
- Ron Goldman, "Curvature formulas for implicit curves and surfaces", *Computer Aided Geometric Design* 22(7), 2005, 632–658. Eq. (4.1) Gaussian curvature g·adj(H)g/|g|⁴, Eq. (4.2) mean curvature (g·Hg − |g|² tr H)/(2|g|³), Eq. (4.3) principal curvatures, Example 4.1 (sphere: K_M = −1/R with N = ∇F/|∇F|). Goldman's mean curvature has the opposite sign of the convention used in Lesson 09. Lesson 09.
- Inigo Quilez, "normals for an SDF" (central differences and the tetrahedron technique). Lesson 09 (exercise E3).
- Ken Perlin, "An Image Synthesizer", SIGGRAPH 1985. Gradient noise: random gradients at lattice corners, blended. Lesson 20.
- Ken Perlin, "Improving Noise", SIGGRAPH 2002. The quintic blend 6t⁵ − 15t⁴ + 10t³, whose first and second derivatives vanish at the cell walls. Lesson 20 (P4).
- Chris Wellons, "Prospecting for Hash Functions", blog post, nullprogram.com, 2018. The 32-bit integer hash "lowbias32" (two multiply–xorshift rounds). Lesson 20 (`detail_lowbias32()`).
- Amit Patel, Red Blob Games: https://www.redblobgames.com — noise-based terrain, grids.

## Rendering

- Tomas Akenine-Möller et al., *Real-Time Rendering*, 4th ed., CRC Press, 2018. Lessons 17–20.
- Matt Pharr, Wenzel Jakob, Greg Humphreys, *Physically Based Rendering*, 4th ed. Free online: https://pbr-book.org. Lessons 17–19.
- Godot documentation: https://docs.godotengine.org/en/stable/ — "Shading language", "Spatial shaders", "Procedural geometry", "Using compute shaders".
- Godot documentation, "Environment and post-processing" (tonemap modes, white point, exponential fog) and class reference `Environment`, `NoiseTexture2D`, `FastNoiseLite`. Lesson 03.
- IEC 61966-2-1:1999, *Default RGB colour space — sRGB*. The piecewise encoding and decoding curves. Lesson 03.
- Erik Reinhard, Michael Stark, Peter Shirley, James Ferwerda, "Photographic Tone Reproduction for Digital Images", SIGGRAPH 2002. The x / (1 + x) operator and its white-point extension. Lesson 03.
- Ben Golus, "Normal Mapping for a Triplanar Shader" (blog post, 2017): https://bgolus.medium.com/normal-mapping-for-a-triplanar-shader-10bf39dca05a — triplanar weights and blending; for normals: the projection frames (z, y), (x, z), (x, y), the basic swizzle, and the UDN, whiteout and reoriented blends applied with the surface normal as the base. Lesson 03; Lesson 20 (`triplanar_normals.gdshaderinc`).
- Colin Barré-Brisebois, Stephen Hill, "Blending in Detail", blog post, 2012: https://blog.selfshadow.com/publications/blending-in-detail/ — blends of two tangent-space normal maps (linear, overlay, partial derivative, whiteout, UDN, reoriented normal mapping); RNM as the shortest-arc rotation of the detail normal. Lesson 20 (section 3.3, P8).
- James F. Blinn, "Simulation of Wrinkled Surfaces", SIGGRAPH 1978. Bump mapping: the shading normal perturbed by the gradient of a height function, the geometry unchanged. Lesson 20.
- Eric Lengyel, "Computing Tangent Space Basis Vectors for an Arbitrary Mesh", 2001 (terathon.com; also in his book *Mathematics for 3D Game Programming and Computer Graphics*). Tangents from the edge and uv differences of each triangle, summed per vertex, Gram–Schmidt, a handedness sign. Lesson 20 (`TangentFrame.mesh_tangents()`).
- Morten S. Mikkelsen, MikkTSpace (http://www.mikktspace.com/): the tangent-space convention behind `SurfaceTool.generate_tangents()`; Godot's scene shader cites it for using the interpolated, unnormalized T and B in the `NORMAL_MAP` transformation. Lesson 20 (section 3.2).
- Morten S. Mikkelsen, "Surface Gradient–Based Bump Mapping Framework", *Journal of Computer Graphics Techniques*, 2020. Bump mapping as the surface gradient of a height, projected onto the tangent plane; triplanar and procedural detail in one framework. Lesson 20 (exercise E5).
- Michael Toksvig, "Mipmapping Normal Maps", *Journal of Graphics Tools*, 2005. The shortening of averaged normals as a measure of the lost slope variance, moved into the specular exponent. Lesson 20 (exercise E3).
- Tomas Akenine-Möller et al., *Real-Time Rendering*, 4th ed., chapter 6, "Texturing": mipmaps and anisotropic filtering, bump mapping, normal maps, tangent frames, parallax mapping. Lesson 20.
- Godot documentation, "Spatial shaders" (fragment built-ins `NORMAL_MAP`, `NORMAL_MAP_DEPTH`, `TANGENT`, `BINORMAL`, `NORMAL`), "Importing images" (normal map, mipmaps, Detect 3D); class references `SurfaceTool` (`generate_tangents()`), `Mesh` (`ARRAY_TANGENT`), `SphereMesh`, `PlaneMesh`. Godot 4.6.2 scene shader source in the executable (`strings`): the `NORMAL_MAP` lines and the binormal (N × T) · sign. Lesson 20 (section 3.2).
- Johann Heinrich Lambert, *Photometria, sive de mensura et gradibus luminis, colorum et umbrae*, 1760. The cosine law of diffuse reflection. Lesson 17.
- Tomas Akenine-Möller et al., *Real-Time Rendering*, 4th ed., chapter 9, "Physically Based Shading": radiometry, the BRDF, Fresnel, microfacet theory, masking-shadowing. Lesson 17.
- Michael Oren, Shree K. Nayar, "Generalization of Lambert's Reflectance Model", SIGGRAPH 1994. Rough diffuse surfaces as V-cavities; the qualitative model with A = 1 − 0.5 σ²/(σ² + 0.33), B = 0.45 σ²/(σ² + 0.09) (`oren_nayar_cosine()`). Lesson 17 (exercise E7 for the fuller model).
- T. S. Trowbridge, K. P. Reitz, "Average irregularity representation of a rough surface for ray reflection", *Journal of the Optical Society of America* 65(5), 1975. The distribution later named GGX. Lesson 17.
- Bruce Walter, Stephen R. Marschner, Hongsong Li, Kenneth E. Torrance, "Microfacet Models for Refraction through Rough Surfaces", Eurographics Symposium on Rendering 2007. The GGX distribution, its Smith G1, the microfacet BRDF and the Jacobian of reflection. Lesson 17 (P4, P5).
- Robert L. Cook, Kenneth E. Torrance, "A Reflectance Model for Computer Graphics", *ACM Transactions on Graphics* 1(1), 1982. The D G F / (4 (n·l)(n·v)) form. Lesson 17.
- Eric Heitz, "Understanding the Masking-Shadowing Function in Microfacet-Based BRDFs", *Journal of Computer Graphics Techniques* 3(2), 2014. Λ, the projected-area constraint, separable and height-correlated G2 (`smith_g2()`, `Brdf.projected_facet_area()`). Lesson 17 (P5, E3).
- Christophe Schlick, "An Inexpensive BRDF Model for Physically-based Rendering", *Computer Graphics Forum* 13(3), 1994. The Fresnel approximation f0 + (1 − f0)(1 − cos)⁵. Lesson 17 (P6).
- Brent Burley, "Physically-Based Shading at Disney", SIGGRAPH 2012 course "Practical Physically Based Shading in Film and Game Production". The Burley diffuse model (Godot's `diffuse_burley`), perceptual roughness. Lesson 17.
- Brian Karis, "Real Shading in Unreal Engine 4", SIGGRAPH 2013 course "Physically Based Shading in Theory and Practice". α = roughness², the split between D, G, F. Lesson 17.
- Earl Hammon, Jr., "PBR Diffuse Lighting for GGX+Smith Microsurfaces", GDC 2017. The approximation of the height-correlated G that Godot's built-in GGX uses (cited in Godot's scene shader source). Lesson 17 (O5).
- Steve McAuley, "Energy-conserving wrapped diffuse", blog post, 2011, cited in Godot's scene shader source for `diffuse_lambert_wrap`. Lesson 17 (exercise E1; read after the exercise).
- Simon Green, "Real-Time Approximations to Subsurface Scattering", *GPU Gems*, chapter 16, Addison-Wesley, 2004. Wrap lighting. Lesson 17.
- Jason Mitchell, Gary McTaggart, Chris Green, "Shading in Valve's Source Engine", SIGGRAPH 2006 course "Advanced Real-Time Rendering in 3D Graphics and Games". Half-Lambert. Lesson 17 (exercise E2).
- Christopher Kulla, Alejandro Conty, "Revisiting Physically Based Shading at Imageworks", SIGGRAPH 2017 course "Physically Based Shading in Theory and Practice". Energy compensation for multiple scattering. Lesson 17 (exercise E8).
- Godot documentation, "Spatial shaders" (tutorials/shaders/shader_reference/spatial_shader), section on light built-ins: `LIGHT`, `LIGHT_COLOR`, `ATTENUATION`, `LIGHT_IS_DIRECTIONAL`, `SPECULAR_AMOUNT`, `DIFFUSE_LIGHT`, `SPECULAR_LIGHT`; render modes `diffuse_lambert`, `diffuse_burley`, `diffuse_lambert_wrap`. Lesson 17 measures the conventions (section 3.2). Class reference `ShaderInclude`. Lesson 17.
- DDG text (`discreteDifferentialGeometry.pdf`), §3.1, p. 30 (the Gauss map N : M → S²: the facet normals as points on the sphere, where D is a density) and §5.1, p. 87 (the vector area ∫ N dA depends only on the boundary: the projected microfacet area equals the macro area). Lesson 17 (P4).
- James T. Kajiya, "The Rendering Equation", SIGGRAPH 1986. Outgoing radiance as emission plus the integral of BRDF × incoming radiance × cosine. Lesson 18 (P4, section 3.7).
- Tomas Akenine-Möller et al., *Real-Time Rendering*, 4th ed., chapter 7, "Shadows" (shadow maps, cascaded and parallel-split maps, bias, percentage-closer filtering, PCSS), and chapter 11, "Global Illumination" (the rendering equation, ambient occlusion, screen-space and voxel methods). Lesson 18.
- Lance Williams, "Casting Curved Shadows on Curved Surfaces", SIGGRAPH 1978. The shadow map. Lesson 18.
- William T. Reeves, David H. Salesin, Robert L. Cook, "Rendering Antialiased Shadows with Depth Maps", SIGGRAPH 1987. Percentage-closer filtering. Lesson 18.
- Randima Fernando, "Percentage-Closer Soft Shadows", SIGGRAPH 2005 sketches. Blocker search and penumbra estimate; Godot's `light_angular_distance`. Lesson 18 (P6, E5).
- Fan Zhang, Hanqiu Sun, Leilei Xu, Lee Kit Lun, "Parallel-Split Shadow Maps for Large-scale Virtual Environments", ACM VRCIA 2006. The split scheme behind Godot's PSSM modes. Lesson 18.
- Cyril Crassin, Fabrice Neyret, Miguel Sainz, Simon Green, Elmar Eisemann, "Interactive Indirect Illumination Using Voxel Cone Tracing", *Computer Graphics Forum* 30(7), 2011 (Pacific Graphics). Voxel cone tracing, the family of Godot's VoxelGI. Lesson 18.
- Godot documentation, "3D lights and shadows" (tutorials/3d/lights_and_shadows); "Introduction to global illumination", "Using SDFGI", "Using VoxelGI", "Using Lightmap global illumination" (tutorials/3d/global_illumination); "Environment and post-processing" (SSAO, SSIL); class references `DirectionalLight3D`, `Environment`, `VoxelGI`, `LightmapGI`, `RenderingServer` (`viewport_get_render_info()`, `viewport_set_measure_render_time()`, `directional_shadow_atlas_set_size()`, `directional_soft_shadow_filter_set_quality()`), `Viewport.DEBUG_DRAW_PSSM_SPLITS`. Lesson 18.
- Godot 4.6.2 scene shader source, stored as text in the Godot executable (`strings` prints it): the directional shadow lookup (bias, normal bias, `blur_factor`, PCSS blocker search) and the composition of ambient light with the GI buffers, SSAO and SSIL. Lesson 18 (sections 3.1, 3.3).
- DDG text (`discreteDifferentialGeometry.pdf`), §4.5.2, pp. 66–67 (the volume form √det g) and §4.7.1, p. 75 (integration on surfaces): the solid angle element dω = sin θ dθ dφ; Exercise 5.7, p. 95 (area of a spherical triangle): solid angle as area on the unit sphere. Lesson 18 (P4); Lesson 19 (P2, P6).
- Tomas Akenine-Möller et al., *Real-Time Rendering*, 4th ed., chapter 14, "Volumetric and Translucency Rendering": participating media, extinction and transmittance, phase functions (Rayleigh, Henyey–Greenstein), sky and atmosphere rendering, fog. Lesson 19.
- Tomoyuki Nishita, Takao Sirai, Katsumi Tadamura, Eihachiro Nakamae, "Display of the Earth Taking into Account Atmospheric Scattering", SIGGRAPH 1993. Single scattering in an exponential atmosphere, ray marching along view and light rays. Lesson 19.
- A. J. Preetham, Peter Shirley, Brian Smits, "A Practical Analytic Model for Daylight", SIGGRAPH 1999. The analytic sky model behind Godot's `PhysicalSkyMaterial`. Lesson 19.
- Sean O'Neil, "Accurate Atmospheric Scattering", *GPU Gems 2*, chapter 16, Addison-Wesley, 2005. Real-time single scattering in a shader, the optical depth as the cost to remove. Lesson 19.
- Eric Bruneton, Fabrice Neyret, "Precomputed Atmospheric Scattering", *Computer Graphics Forum* 27(4), 2008 (EGSR 2008). The (r, μ) parameterization, transmittance and scattering tables, multiple scattering; the Earth values (radius 6360 km, top 6420 km, Rayleigh (5.8, 13.5, 33.1) × 10⁻⁶ /m, scale heights 8 and 1.2 km, Mie extinction = scattering / 0.9). Lesson 19 (and exercises E6, E7).
- Sébastien Hillaire, "A Scalable and Production Ready Sky and Atmosphere Rendering Technique", *Computer Graphics Forum* 39(4), 2020 (EGSR 2020). Transmittance and multiple-scattering tables at low cost; clear-air Mie scattering 3.996 × 10⁻⁶ /m. Lesson 19 (exercise E7).
- L. G. Henyey, J. L. Greenstein, "Diffuse radiation in the Galaxy", *Astrophysical Journal* 93, 70–83, 1941. The Henyey–Greenstein phase function. Lesson 19.
- William M. Cornette, Joseph G. Shanks, "Physically reasonable analytic expression for the single-scattering phase function", *Applied Optics* 31(16), 3152–3160, 1992. Lesson 19.
- Sydney Chapman, "The absorption and ionising effect of monochromatic radiation in an atmosphere on a rotating earth", *Proceedings of the Physical Society* 43(1), 26–45, 1931. The grazing-incidence optical depth of a spherical exponential atmosphere (the Chapman function). Lesson 19 (P5).
- Godot documentation, "Sky shaders" (tutorials/shaders/shader_reference/sky_shader: `EYEDIR`, `AT_CUBEMAP_PASS`, `AT_HALF_RES_PASS`, `HALF_RES_COLOR`, `LIGHT0_*`, `use_half_res_pass`), "Fog shaders" (tutorials/shaders/shader_reference/fog_shader: `WORLD_POSITION`, `UVW`, `SDF`, `DENSITY`, `ALBEDO`), "Volumetric fog and fog volumes" (tutorials/3d/volumetric_fog), "Environment and post-processing" (depth, height and volumetric fog); class references `Sky` (process modes), `PhysicalSkyMaterial`, `ProceduralSkyMaterial`, `FogVolume`, `FogMaterial`, `Environment`. Lesson 19.
- Godot 4.6.2 executable, text of the `PhysicalSkyMaterial` shader and of the scene shader's `fog_process()` (aerial perspective, depth and height fog), printed by `strings`. Lesson 19, sections 3.4 and 3.7.

## Animation, balance, physics

- David Rosen, "An Indie Approach to Procedural Animation", GDC 2014. Lessons 11–14.
- Andreas Aristidou, Joan Lasenby, "FABRIK: A fast, iterative solver for the Inverse Kinematics problem", *Graphical Models* 73(5), 2011. Lesson 15 (`Fabrik`: backward and forward passes, reachability, warm start).
- L. M. Bregman, "The method of successive projection for finding a common point of convex sets", *Soviet Mathematics Doklady* 6, 1965. Convergence of cyclic projections onto convex sets. Lesson 15 (`ReachSolver`).
- Stephen Boyd, Jon Dattorro, "Alternating Projections", lecture notes, EE392o, Stanford University, 2003. Alternating projections between convex sets and their convergence. Lesson 15 (`ReachSolver`, Predict P6).
- Richard L. Dykstra, "An algorithm for restricted least squares regression", *Journal of the American Statistical Association* 78(384), 1983; James P. Boyle, Richard L. Dykstra, "A method for finding projections onto the intersection of convex sets in Hilbert spaces", *Advances in Order Restricted Statistical Inference*, Lecture Notes in Statistics 37, Springer, 1986. Cyclic projections with a correction term that converge to the point of the intersection nearest the start (Dykstra's algorithm). Lesson 15 (Predict P6).
- David A. Winter, *Biomechanics and Motor Control of Human Movement*, 4th ed., Wiley, 2009. Chapter 4, Table 4.1: segment mass fractions and center-of-mass ratios (`data/body/winter_segment_masses.tres`); center of mass, base of support. Lesson 13.
- A. M. Andrew, "Another efficient algorithm for convex hulls in two dimensions", *Information Processing Letters* 9(5), 1979: the monotone chain (`SupportPolygon.convex_hull()`). Lesson 13.
- Mark de Berg, Otfried Cheong, Marc van Kreveld, Mark Overmars, *Computational Geometry: Algorithms and Applications*, 3rd ed., Springer, 2008. Chapter 1: convex hulls, the left-turn test, degenerate cases. Lesson 13.
- Jerry Pratt, John Carff, Sergey Drakunov, Ambarish Goswami, "Capture Point: A Step toward Humanoid Push Recovery", IEEE-RAS Humanoids 2006. Lesson 13 exercise E5; Lesson 14 exercise E7.
- DDG text (`discreteDifferentialGeometry.pdf`), section 5.1 "Vector Area", pp. 85–87: signed polygon area ½ Σ pᵢ × pᵢ₊₁, positive for counterclockwise vertices (Exercise 5.1). Lesson 13 (`SupportPolygon.area()`).
- R. B. McGhee, A. A. Frank, "On the stability properties of quadruped creeping gaits", *Mathematical Biosciences* 3, 1968, 331–351. Creeping gaits (one leg lifted at a time) and their static stability margin, the distance from the ground point of the center of mass to the edge of the support polygon. Lesson 16 (the lift test, the gait schedule).
- Milton Hildebrand, "Symmetrical gaits of horses", *Science* 150(3697), 1965, 701–708; "The quadrupedal gaits of vertebrates", *BioScience* 39(11), 1989, 766–775. Footfall sequences (lateral and diagonal), duty factor. Lesson 16 (`CrawlController.SWING_START`, exercise E5).
- Godot documentation, class references `PhysicsDirectSpaceState3D` (`intersect_shape()`, `cast_motion()`), `PhysicsShapeQueryParameters3D`, `CapsuleShape3D`, `CharacterBody3D` (`floor_max_angle`). Lesson 16 (`CrawlingPlayer.fits()`, `headroom()`, the scramble's walking limit).
- DDG text (`discreteDifferentialGeometry.pdf`), §5.1 "Vector Area", pp. 85–87 (the area of the four-contact polygon), §4.6.1, p. 68 (up the slab is along the gradient). Lesson 16 (Predict P3, P7).
- Erin Catto, publications on game physics: https://box2d.org/publications/ — constraints, solvers.

## Audio

- Andy Farnell, *Designing Sound*, MIT Press, 2010. Procedural models of footsteps, wind, water, and fire, written in Pure Data; the models translate to SuperCollider. Lessons 05–06, 27.
- Perry Cook, *Real Sound Synthesis for Interactive Applications*, A K Peters, 2002. Modal and physical models. Lesson 05.
- Kees van den Doel, Paul Kry, Dinesh Pai, "FoleyAutomatic: Physically-based Sound Effects for Interactive Simulation and Animation", SIGGRAPH 2001. Contact sound from modal synthesis. Lesson 05.
- Open Sound Control 1.0 specification: https://opensoundcontrol.stanford.edu/spec-1_0.html. Message layout, type tags, padding, address patterns. Lesson 04.
- Godot documentation, class reference `PacketPeerUDP`, `StreamPeerBuffer`; manual page "Singletons (Autoload)". Lesson 04.
- SuperCollider help: "OSC Communication", `OSCdef`, `OSCFunc`, `NetAddr`. Lesson 04.
- J. Postel, RFC 768, *User Datagram Protocol*, 1980. Lesson 04.
- IEEE 754-2019, *Standard for Floating-Point Arithmetic*. The binary32 format. Lesson 04.
- OSC 1.0 specification, sections "OSC Bundles" and "Temporal Semantics and OSC Time Tags". Lesson 05.
- D. Mills et al., RFC 5905, *Network Time Protocol Version 4*, 2010. Section 6: the 64-bit timestamp format (seconds since 1900, 32-bit fraction). Lesson 05.
- A. Farnell, *Designing Sound*, MIT Press, 2010. Chapter "Footsteps" (practical series "Human"): heel and ball phases, surface textures as granular processes. Lesson 05.
- K. van den Doel, P. G. Kry, D. K. Pai, "FoleyAutomatic: Physically-based Sound Effects for Interactive Simulation and Animation", *SIGGRAPH 2001*. Modal synthesis of impacts; contact sounds driven by simulation. Lesson 05.
- P. R. Cook, *Real Sound Synthesis for Interactive Applications*, A K Peters, 2002. Modal synthesis; PhISEM particle models for gravel and shakers. Lesson 05 (exercise E5).
- ITU-R Recommendation BT.1359-1, *Relative timing of sound and vision for broadcasting*, 1998. Detectability thresholds of audio–video offset (sound early about 45 ms, sound late about 125 ms). Lesson 05.
- SuperCollider help: `Server` (`makeBundle`, `latency`), `Score` (`recordNRT`), `Klank`, `Dust2`. Lesson 05.
- Ambisonic Toolkit for SuperCollider: https://www.ambisonictoolkit.net. Binaural and higher-order decoders; its UGens are installed with sc3-plugins, its class library (the `atk-sc3` quark) is not, and Lesson 06 does not use it (decision 0007, exercise E4). Lesson 06.
- V. Pulkki, "Virtual Sound Source Positioning Using Vector Base Amplitude Panning", *Journal of the Audio Engineering Society* 45(6), 1997. Pairwise and triplet amplitude panning; the constant-power condition. Lesson 06.
- D. G. Malham, A. Myatt, "3-D Sound Spatialization using Ambisonic Techniques", *Computer Music Journal* 19(4), 1995. First-order B-format (W, X, Y, Z), encoding and decoding. Lesson 06.
- ISO 9613-1:1993, *Acoustics — Attenuation of sound during propagation outdoors — Part 1: Calculation of the absorption of sound by the atmosphere*. Absorption coefficients by frequency, temperature, humidity. Lesson 06 (exercise E6).
- A. Farnell, *Designing Sound*, MIT Press, 2010. Practical "Wind": noise sources, gusts, whistling edges. Lesson 06.
- R. S. Woodworth, *Experimental Psychology*, Holt, 1938. The interaural time difference of a spherical head, (a/c)(θ + sin θ). Lesson 06 (exercise E4).
- SuperCollider help: `PanAz`, `PanB`, `DecodeB2`, `Lag`. Lesson 06.
- M. Minnaert, "On musical air-bubbles and the sounds of running water", *Philosophical Magazine* 16, 1933, 235–248. The resonance of an air bubble in water, f0 r ≈ 3 m/s. Lesson 25.
- Kees van den Doel, "Physically based models for liquid sounds", *ACM Transactions on Applied Perception* 2(4), 2005, 534–546. Bubble sounds as decaying sines with a rising pitch; liquid sounds as populations of bubbles; ξ ≈ 0.1 from a listening test. Lesson 25.
- William Moss, Hengchin Yeh, Jeong-Mo Hong, Ming C. Lin, Dinesh Manocha, "Sounding Liquids: Automatic Sound Synthesis from Fluid Simulation", author's copy dated 2009 (https://gamma.cs.unc.edu/SoundingLiquids/). Section 3.1 restates Minnaert's frequency, the decay p(t) = A0 sin(2π f(t) t) e^(−β0 t) with β0 = π f0 δ, and f(t) = f0 (1 + ξ β0 t). Lesson 25.
- SuperCollider help: `Dust`, `TExpRand`, `Sweep`, `Score` (`recordNRT`). Lesson 25.

## Character movement and input

- Godot documentation, class reference `CharacterBody3D` (`floor_max_angle`, `floor_snap_length`, `floor_constant_speed`, `floor_block_on_wall`, `move_and_slide()`), and the tutorial "Using CharacterBody2D/3D". Lesson 02.
- Glenn Fiedler, "Fix Your Timestep!", Gaffer On Games, 2004: https://gafferongames.com/post/fix_your_timestep/ — fixed physics ticks and their relation to rendering frames. Lesson 02.
- Josh Sutphin, "Doing Thumbstick Dead Zones Right", Third Helix (blog), 2013 — axial versus radial deadzones, rescaling after the deadzone. Lessons 02, 14.

## Software architecture

- Robert Nystrom, *Game Programming Patterns*: https://gameprogrammingpatterns.com — game loop, update method, event queue, component. Lessons 02, 05, 30.

## Mesh data structures and topology

- Allen Hatcher, *Algebraic Topology*, Cambridge University Press, 2002. Chapter 0: CW complexes (the cell structure a halfedge mesh encodes; cited by DDG §2.5, p. 18). Chapter 2: homology and the Euler characteristic. Lesson 21.
- Mario Botsch, Leif Kobbelt, Mark Pauly, Pierre Alliez, Bruno Lévy, *Polygon Mesh Processing*, A K Peters, 2010. Chapter 2, "Data Structures": face-based, edge-based and halfedge structures, their memory and traversal. Lesson 21.
- Lutz Kettner, "Using generic programming for designing a data structure for polyhedral surfaces", *Computational Geometry: Theory and Applications* 13(1), 1999, 65–90. The halfedge data structure of CGAL. Lesson 21.
- Bruce G. Baumgart, "A polyhedron representation for computer vision", AFIPS National Computer Conference, 1975. The winged-edge structure, from which the halfedge descends. Lesson 21.
- Nicholas Sharp, Keenan Crane, "A Laplacian for Nonmanifold Triangle Meshes", *Computer Graphics Forum* 39(5) (Symposium on Geometry Processing), 2020. The tufted cover: a Laplacian on nonmanifold meshes without cutting them. Lesson 21 (R2), Lesson 23.

## Curvature of meshes and color maps

- Mark Meyer, Mathieu Desbrun, Peter Schröder, Alan H. Barr, "Discrete Differential-Geometry Operators for Triangulated 2-Manifolds", in H.-C. Hege, K. Polthier (eds.), *Visualization and Mathematics III*, Springer, 2003, pp. 35–57. The mixed Voronoi vertex area, the mean curvature normal, the angle defect as an average over a vertex region. Lesson 22 (`DiscreteCurvature`, `AreaRule.MIXED`).
- Ulrich Pinkall, Konrad Polthier, "Computing Discrete Minimal Surfaces and Their Conjugates", *Experimental Mathematics* 2(1), 1993, 15–36. The cotan formula as the gradient of the area of a triangle mesh. Lesson 22; Lesson 23 (the cotan Laplacian).
- Vincent Borrelli, Frédéric Cazals, Jean-Marie Morvan, "On the angular defect of triangulations and the pointwise approximation of curvatures", *Computer Aided Geometric Design* 20(6), 2003, 319–341. When the angle defect over an area converges at a vertex. Lesson 22 (O7).
- Szymon Rusinkiewicz, "Estimating Curvatures and Their Derivatives on Triangle Meshes", Symposium on 3D Data Processing, Visualization and Transmission (3DPVT), 2004. A per-face shape operator from vertex normals. Lesson 22 (exercise E8).
- Kenneth Moreland, "Diverging Color Maps for Scientific Visualization", *Advances in Visual Computing* (ISVC 2009), LNCS 5876, Springer, 2009, pp. 92–103. The cool–warm diverging map; `Colormap.COOL`, `NEUTRAL`, `WARM` are its end and middle colors. Lesson 22.
- Stéfan van der Walt, Nathaniel Smith, "A Better Default Colormap for Matplotlib", talk at SciPy 2015. The viridis map; `Colormap.VIRIDIS` holds five of its samples. Lesson 22.

## Sparse matrices, iterative solvers, mesh flows

- Magnus R. Hestenes, Eduard Stiefel, "Methods of Conjugate Gradients for Solving Linear Systems", *Journal of Research of the National Bureau of Standards* 49(6), 1952, 409–436. The conjugate gradient method. Lesson 23 (`ConjugateGradient`).
- Jonathan R. Shewchuk, "An Introduction to the Conjugate Gradient Method Without the Agonizing Pain", technical report CMU-CS-94-125, Carnegie Mellon University, 1994. The quadratic form, steepest descent, conjugate directions, the convergence bound with √κ, preconditioning. Lesson 23 (P6, the comments of `conjugate_gradient.gd`).
- Yousef Saad, *Iterative Methods for Sparse Linear Systems*, 2nd edition, SIAM, 2003. Sparse storage formats (chapter 3: compressed sparse rows), Krylov methods, Jacobi and incomplete Cholesky preconditioners. Lesson 23 (`SparseMatrix`, exercise E7).
- Mathieu Desbrun, Mark Meyer, Peter Schröder, Alan H. Barr, "Implicit Fairing of Irregular Meshes using Diffusion and Curvature Flow", SIGGRAPH 1999, pp. 317–324. Implicit integration of mesh flows, the cotan curvature normal, the rescaling that keeps the enclosed volume. Lesson 23 (`MeanCurvatureFlow`, decision 0023).
- Michael Kazhdan, Jake Solomon, Mirela Ben-Chen, "Can Mean-Curvature Flow Be Modified to Be Non-singular?", *Computer Graphics Forum* 31(5) (Symposium on Geometry Processing), 2012. Conformalized mean curvature flow: the stiffness matrix of the first step kept, the mass matrix updated. Lesson 23 (exercise E5).

## Vector fields, flow and drainage

- Konrad Polthier, Eike Preuss, "Identifying Vector Field Singularities Using a Discrete Hodge Decomposition", in H.-C. Hege, K. Polthier (eds.), *Visualization and Mathematics III*, Springer, 2003. The Hodge decomposition of piecewise constant fields with one conforming (vertex) and one nonconforming (edge-midpoint) potential. Lesson 24 (`HodgeDecomposition`, P5(d), exercise E6).
- Keenan Crane, Clarisse Weischedel, Max Wardetzky, "Geodesics in Heat: A New Approach to Computing Distance Based on Heat Flow", *ACM Transactions on Graphics* 32(5), 2013. The gradient of a piecewise linear function per face and the integrated divergence at vertices. Lesson 24 (`FaceGeometry`).
- Keenan Crane, Mathieu Desbrun, Peter Schröder, "Trivial Connections on Discrete Surfaces", *Computer Graphics Forum* 29(5) (Symposium on Geometry Processing), 2010, 1525–1533. Direction fields with prescribed singularities, the method of DDG §8.4. Lesson 24 (exercise E8).
- Yiying Tong, Pierre Alliez, David Cohen-Steiner, Mathieu Desbrun, "Designing Quadrangulations with Discrete Harmonic Forms", Symposium on Geometry Processing, 2006. Harmonic bases from homology generators (DDG §8.2). Lesson 24 (exercise E6 background).
- Thomas Banchoff, "Critical points and curvature for embedded polyhedra", *Journal of Differential Geometry* 1, 1967, 245–256. Critical points of a height function on a polyhedral surface, their indices, and the sum χ. Lesson 24 (`CriticalPoints`, P8).
- John F. O'Callaghan, David M. Mark, "The Extraction of Drainage Networks from Digital Elevation Data", *Computer Vision, Graphics, and Image Processing* 28(3), 1984, 323–344. Flow to the steepest of the eight grid neighbors and accumulated drainage area ("D8"). Lesson 24 (`FlowAccumulation`, on mesh edges instead of grid neighbors).
- Alex Vlachos, "Water Flow in Portal 2", SIGGRAPH 2010 course *Advances in Real-Time Rendering in 3D Graphics and Games*. Flow maps: a texture of flow directions that scrolls normal maps along the water. Lesson 24 (`FlowMap`), Lesson 25.
- Jos Stam, "Stable Fluids", *SIGGRAPH 1999*, 121–128. The semi-Lagrangian step: trace each grid node back along the velocity and interpolate the old field there; stable for any time step. Lesson 25 (`Advection`).
- Luna B. Leopold, Thomas Maddock Jr., *The Hydraulic Geometry of Stream Channels and Some Physiographic Implications*, U.S. Geological Survey Professional Paper 252, 1953. Width, depth and velocity of streams as powers of the discharge, downstream and at a station. Lesson 25 (`StreamChannel` depth exponent 0.4).
- Ven Te Chow, *Open-Channel Hydraulics*, McGraw-Hill, 1959. Uniform flow, Manning's formula, tables of the roughness coefficient n. Lesson 25.

## Rotations, skeletons and kinematics

- Ken Shoemake, "Animating rotation with quaternion curves", SIGGRAPH 1985. Unit quaternions as rotations, the product as composition, slerp. Lesson 11.
- John J. Craig, *Introduction to Robotics: Mechanics and Control*, 3rd ed., Pearson, 2005. Chapter 2 (spatial descriptions: rotation matrices, homogeneous transforms, composition and inversion) and chapter 3 (forward kinematics of a chain). Lesson 11; chapter 4 (inverse kinematics) for Lesson 12.
- Godot documentation: "Using 3D transforms" (tutorials/3d/using_transforms), class references `Skeleton3D` (bone rest, bone pose, `get_bone_global_pose`), `BoneAttachment3D`, `Quaternion`. Lesson 11.
- The DDG text (`discreteDifferentialGeometry.pdf`) does not treat rotation groups or quaternions; Lesson 11 cites no section of it.
- Samuel R. Buss, "Introduction to Inverse Kinematics with Jacobian Transpose, Pseudoinverse and Damped Least Squares methods", University of California, San Diego, 2004 (revised 2009). Section 1 (the IK problem, reachability); the iterative methods are the background of the engine's `JacobianIK3D`. Lesson 12.
- Godot documentation, class references `TwoBoneIK3D`, `IKModifier3D`, `SkeletonModifier3D` (modifier order, `skeleton_updated`), `PhysicsDirectSpaceState3D.intersect_ray()`, `PhysicsRayQueryParameters3D`. Lesson 12.
- The DDG text does not treat inverse kinematics; Lesson 12 cites no section of it.

## Input shaping and filters

- Josh Sutphin, "Doing Thumbstick Dead Zones Right" (radial, axial and hybrid deadzones). Lessons 02 and 14.
- Godot documentation, "Controllers, gamepads, and joysticks" (tutorials/inputs/controllers_gamepads_joysticks): action deadzones, `Input.get_action_raw_strength()`, trigger axes; class reference `Curve`. Lesson 14.
- Julius O. Smith III, *Introduction to Digital Filters with Audio Applications*, W3K Publishing, 2007, chapter "Elementary Filter Sections": the one-pole filter. Lesson 14 (`OnePoleFilter`).
- DDG text (`discreteDifferentialGeometry.pdf`), section 6.6 "Implicit Mean Curvature Flow", pp. 114–116: forward Euler (stable only for small steps) against backward Euler. Lesson 14 (Predict P6, `CriticalSpring.step_euler()`).

## Astronomy

- Jean Meeus, *Astronomical Algorithms*, 2nd ed., Willmann-Bell, 1998. Coordinate systems of spherical astronomy (horizontal, equatorial), the hour angle, the sun's position. Lesson 19.
- P. I. Cooper, "The absorption of radiation in solar stills", *Solar Energy* 12(3), 333–346, 1969. The declination formula δ = 23.45° sin(360° (284 + n) / 365); `SolarPosition.declination()` uses −23.44° cos(360° (n + 10) / 365), which differs from it by at most 0.1° over the year. Lesson 19.
