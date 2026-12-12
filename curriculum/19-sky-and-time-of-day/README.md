# Lesson 19. Sky, atmosphere, time of day

Lesson scene: `game/scenes/lessons/19_sky_and_time_of_day.tscn`. Open it and press **Cmd+R** (Run Current Scene; F6 on Windows and Linux). **Cmd+B** (Run Project; F5 on Windows and Linux) runs the newest lesson's scene instead (`run/main_scene`). The scenes of Lessons 00–18 are unchanged; the Lesson 18 scene keeps its `ProceduralSkyMaterial` and its fixed sun.

## 1. Orientation

Until now the sun stood still, 27° above the horizon, and the sky was a gradient between two colors that knew nothing of the sun. This lesson sets both in motion. It answers four questions:

1. Where is the sun, for a given place, date and hour? (Spherical trigonometry: the sun's daily circle about the celestial pole.)
2. What color is sunlight after it has crossed the air, and why does it redden near the horizon? (Transmittance, the Beer–Lambert law, an exponential atmosphere on a round planet.)
3. Why is the sky blue, and the sky near a low sun orange, and how does a shader compute either? (Single scattering by molecules and aerosols: the 1/λ⁴ law, phase functions.)
4. What does fog add to the picture, and what does each kind cost? (Distance fog, height fog, volumetric fog.)

The method: a static class, `SolarPosition`, turns latitude, day of the year and solar hour into a direction. A Resource, `Atmosphere`, holds the planet and the scattering coefficients, and computes the transmittance toward the sun on the CPU. A node, `DayCycle`, runs a clock, turns the scene's `DirectionalLight3D` toward the sun (or, at night, toward a full moon), colors it with the transmittance, and writes the sun's direction into a sky shader. The sky shader, `atmosphere.gdshader`, integrates the scattered light along each view ray. A `FogVolume` with a fog shader fills the hollow in front of the climbing face with ground fog. A windowed tool, `tools/sky_perf.sh`, measures what the skies and the fogs cost.

Goal served (`plan.md`): "beautiful lighting that remains performant ... I want to play with various lighting methods, equations, pipelines, and tradeoffs to get something striking", and "a sense of place and space": the light of a desert day from dawn to night.

Files:

| File | Role |
|---|---|
| `game/src/sky/solar_position.gd` | `SolarPosition` (static): declination, hour angle, the sun's direction, elevation, azimuth, noon elevation, sunrise and sunset. |
| `game/src/sky/atmosphere.gd` | `Atmosphere` (Resource): the planet's radius, the atmosphere's thickness, Rayleigh and Mie coefficients and scale heights; phase functions, ray–sphere distances, transmittance, and a CPU copy of the sky shader's single scattering. |
| `game/src/sky/day_cycle.gd` | `DayCycle` (Node): the clock; moves and colors the key light; writes the sky shader's uniforms. |
| `game/shaders/sky/atmosphere.gdshader` | The sky: single scattering of sunlight and moonlight, the ground below the horizon, the discs. |
| `game/shaders/sky/hollow_fog.gdshader` | A fog shader: density that pools in a hollow and drifts. |
| `game/data/sky/*.tres` | The atmosphere, the sky material, Godot's `PhysicalSkyMaterial` for comparison, the fog material. |
| `game/src/lessons/sky_and_time_of_day.gd` | Scene root. Extends `shadows_and_gi.gd` (Lesson 18); keys **/**, **,**, **.**, **F10**, **;**; two HUD lines. |
| `game/scenes/lessons/19_sky_and_time_of_day.tscn` | The Lesson 18 scene with a new sky and fog settings, plus `DayCycle` and `HollowFog`. |
| `game/project.godot` | Input actions `cycle_time_scale`, `scrub_time_back`, `scrub_time_forward`, `cycle_sky_model`, `toggle_volumetric_fog`; `run/main_scene`. |
| `game/tests/test_19_solar_position.gd`, `test_19_scattering.gd`, `test_19_day_cycle_scene.gd` | Headless tests (section 3.9). |
| `tools/sky_perf.sh`, `tools/godot/sky_perf.gd` | The cost measurement (section 3.6). |
| `docs/decisions/0019-sky-and-day-cycle.md` | Why the sky is a shader of our own, why one light shows sun and moon, why the clock is not a `@tool` script. |

Controls, in the running game: **/** steps the time scale: stopped, ×60 (a day in 24 minutes, the start value), ×600, ×3600 (a day in 24 seconds). **,** and **.** held run the clock backward and forward at 2 hours per second, whatever the time scale. **F10** steps the sky: the atmosphere shader of this lesson, Godot's `PhysicalSkyMaterial`, and the `ProceduralSkyMaterial` of Lessons 03–18. **;** switches volumetric fog off and on. **F7** (Lesson 17) switches between `HUD/LightLabel` and the labels of earlier lessons; **F** (Lesson 03) switches the distance and height fog. Every key of the Lesson 18 scene still works; F8 and F9 apply Lesson 18's presets to the moving light. No standard gamepad button is free; the new keys have none.

The HUD label (bottom left) keeps the five lines of Lessons 17 and 18 and adds two: the time, the day, the latitude, today's sunrise and sunset, the time scale; the sun's elevation and azimuth, which body the light shows with its linear color and energy, the sky in use, and the volumetric fog. Line 2 (Lesson 17) reads the elevation from the `Sun` light's +z axis: under the day cycle it is the elevation of the body the light shows, the moon's at night. At 00:00 line 2 reads "sun 60° above the horizon" while line 7 reads "sun −60.1°" and "light: moon".

Reading:

- Tomas Akenine-Möller et al., *Real-Time Rendering*, 4th ed., chapter 14, "Volumetric and Translucency Rendering": extinction, transmittance, phase functions, sky rendering, fog.
- Tomoyuki Nishita et al., "Display of the Earth Taking into Account Atmospheric Scattering", SIGGRAPH 1993: the method of this lesson's shader.
- Sean O'Neil, "Accurate Atmospheric Scattering", *GPU Gems 2*, chapter 16, 2005: the same in a real-time shader.
- Eric Bruneton, Fabrice Neyret, "Precomputed Atmospheric Scattering", EGSR 2008: the (r, μ) parameterization (P5) and the Earth values used here; tables instead of loops (E6).
- Sébastien Hillaire, "A Scalable and Production Ready Sky and Atmosphere Rendering Technique", EGSR 2020: multiple scattering at low cost (E7).
- A. J. Preetham, Peter Shirley, Brian Smits, "A Practical Analytic Model for Daylight", SIGGRAPH 1999: the model behind `PhysicalSkyMaterial`.
- L. G. Henyey, J. L. Greenstein, "Diffuse radiation in the Galaxy", 1941; W. M. Cornette, J. G. Shanks, "Physically reasonable analytic expression for the single-scattering phase function", 1992.
- Sydney Chapman, "The absorption and dissociative or ionizing effect of monochromatic radiation in an atmosphere on a rotating earth. Part II. Grazing incidence", 1931: the optical depth at the horizon (P5).
- Jean Meeus, *Astronomical Algorithms*, 2nd ed., 1998: horizontal and equatorial coordinates, the hour angle.
- Keenan Crane, *Discrete Differential Geometry* (`discreteDifferentialGeometry.pdf`): §4.5.2, pp. 66–67, the volume form √det g, and §4.7.1, p. 75, integration with it (P6: a phase function integrated over the sphere); Exercise 5.7, p. 95, the area of a spherical triangle (P2: the triangle zenith–pole–sun).
- Godot documentation: "Sky shaders", "Fog shaders", "Volumetric fog and fog volumes", "Environment and post-processing"; class references `Sky`, `PhysicalSkyMaterial`, `FogVolume`, `Environment`.

Full entries: `docs/references.md`.

No earlier exercise is solved here. No Lesson 00–18 shader, scene or starter script changes; `test_18_light_presets.gd` hands its `run/main_scene` check to `test_19_day_cycle_scene.gd`. Lesson 18 exercise E2 no longer lists F10 among the unbound function keys, since this lesson binds F10 (Lesson 22 later binds F12, Lesson 29 F11 and keypad Enter, and Lesson 30 keypad +; E2 now names the other keypad keys, Pause and modifier combinations).

## 2. Predict

Notation: φ the latitude, δ the sun's declination, H the hour angle, e the sun's elevation above the horizon, A its azimuth. World axes as in every lesson: +y up; this lesson fixes +x east and −z north (so +z is south). For the atmosphere: R the planet's radius (6360 km), h the height above the ground, H_R = 8 km and H_M = 1.2 km the scale heights, β the scattering or extinction coefficient per km, τ the optical depth, T = e^(−τ) the transmittance, P(θ) a phase function.

- **P1. The sun's circle.** Seen from the ground, the sky turns once a day about the celestial pole, which stands φ above the northern horizon. Define three unit vectors: the pole p = cos φ · north + sin φ · up; m = cos φ · up − sin φ · north; w = west. (a) Show that p, m, w are pairwise perpendicular. (b) The sun lies at angle δ north of the celestial equator (the great circle perpendicular to p) and turns about p. Write its direction s(H) as a combination of p, m and w, with H = 0 at local noon and H growing by 15° per hour. (c) Show |s| = 1 for every H. (d) Where is the sun at H = 0, and on which side of the meridian at H = +45°?
- **P2. Elevation.** (a) From P1, show sin e = sin φ sin δ + cos φ cos δ cos H. (b) Show that this is the spherical law of cosines in the triangle zenith–pole–sun on the unit sphere: its sides are 90° − φ, 90° − δ and 90° − e, and its angle at the pole is H (DDG Exercise 5.7, p. 95, works with the same kind of triangle). (c) Derive the noon elevation 90° − |φ − δ|. (d) Joshua Tree lies at φ = 34°. Compute the noon elevation on 21 June (δ = 23.44°), 21 December (δ = −23.44°), and on day 274 (1 October, δ = −4.11° from the formula of `SolarPosition.declination()`).
- **P3. Sunrise.** (a) Show that the sun crosses the horizon at hour angles ±H₀ with cos H₀ = −tan φ tan δ. Compute sunrise, sunset and the length of the day at φ = 34° on the three days of P2 d. (b) When has the equation no solution, and what does that mean? Express the condition in φ and δ. (c) Show that at sunrise the azimuth satisfies cos A = sin δ / cos φ, and compute it on the three days. (d) Differentiate sin e with respect to time at e = 0 and show that the setting rate is |de/dt| = 15° h⁻¹ · cos φ cos δ sin H₀. Which sign does de/dt have at sunrise (H = −H₀) and at sunset (H = +H₀)? How long does a disc 0.53° across take to set on day 274?
- **P4. The exponential atmosphere.** The density of molecules falls as e^(−h/H_R), that of aerosols as e^(−h/H_M). (a) Integrate the extinction β_R e^(−h/H_R) + β_M e^(−h/H_M) straight up from the ground to the top at 60 km. With β_R = (0.005778, 0.0135, 0.032959) per km for red, green, blue and Mie extinction β_M = 0.004444 per km, compute τ and T at the zenith. (b) On a flat Earth a ray at elevation e crosses 1/sin e times the vertical column (the "air mass"). Compute T at e = 27° and at e = 2°. (c) What does the flat model predict at e = 0°, and why must the round planet give something else?
- **P5. The horizon.** (a) A ray leaves the ground along the horizontal. Show that at distance t its height is h ≈ t²/(2R) for t ≪ R. (b) Show that, in the approximation of (a), the optical depth of one constituent along the whole ray is β H √(πR/(2H)), that is √(πR/(2H)) vertical columns. (Hint: ∫₀^∞ e^(−t²/(2RH)) dt = √(πRH/2).) Compute the factor for molecules and for aerosols, and T at the horizon in red, green and blue. (c) Explain why, on a round planet whose density depends on height alone, a ray is described by two numbers: its starting radius r and the cosine μ of its angle with the local vertical.
- **P6. Phase functions.** (a) Using the area element sin θ dθ dφ of the unit sphere (DDG §4.5.2, pp. 66–67, §4.7.1, p. 75; Lesson 18 P4 a), show that P_R(θ) = 3/(16π) (1 + cos²θ) integrates to 1 over the sphere. (b) Henyey–Greenstein: P_HG(θ) = (1 − g²) / (4π (1 + g² − 2g cos θ)^(3/2)). Compute P_HG(0°)/P_HG(180°) for g = 0.8 in closed form. Compare with P_R(0°)/P_R(90°). (c) What does g = 0 give? (d) Why can a phase function not be negative, and why must it integrate to 1?
- **P7. Units.** Lesson 17 measured that a `DirectionalLight3D` of energy e and color c lights a white Lambertian surface facing it to the pixel value e c. Here c is the linear color: Godot decodes `light_color` from sRGB before lighting (section 3.5). Lesson 17 measured with a white light, where the two agree. (a) Show that the light's irradiance, in the units in which pixels are radiances, is E = π e c. (b) The sky shader computes radiance as E times an integral with units 1/sr. What must the shader multiply `sun_energy` by? (c) A disc of angular radius 0.265° delivers the irradiance E. Compute its solid angle (Lesson 18 P4 b) and its radiance for e = 1. What does the tonemapper do with it?
- **P8. Colors.** (a) Rayleigh scattering goes as 1/λ⁴. Compute the coefficients of red (680 nm) and blue (440 nm) relative to green (550 nm). (b) Using P4 and P5, explain the color of the sun at e = 2° and at e = 0°. (c) The sky at the zenith at noon is the light scattered once; its color is about β_R times the transmittance. Which channel wins?
- **P9. Twilight.** The sky shader skips the sun's scattering when the sun is far enough below the horizon. (a) A point 60 km above the ground sees the horizon at a dip angle below its own horizontal. Compute it. (b) When does the column straight above the observer leave the sunlight? (c) The view ray along the horizon toward the sun leaves the atmosphere about 876 km away. Show that the local vertical there is tilted by the dip angle of (a), and find the sun's elevation (at the observer) below which no point the view ray can reach is lit. (d) Find, with `SolarPosition`, the hours on day 274 at which the sun stands at −7.8° and at −15.7°.
- **P10. Fog.** (a) Lesson 03 measured Godot's distance fog as 1 − e^(−ρd). With ρ = 0.004 per m, what fraction of a hill 100 m away is fog? (b) Godot's height fog (section 3.7) computes 1 − e^((y − y_f) ρ_h) for a pixel whose surface point lies at height y below y_f, and uses the larger of the two fog amounts. With y_f = −1 m and ρ_h = 0.15 per m, compute it at the terrain's low points y = −1.86 m and y = −4.46 m. Does it depend on how far away the point is? Is that physical? (c) The hollow's fog has density 1.5 e^(−(y + 0.3)/0.8) per meter (section 3.7). What fraction of the light crosses 4 m of it along a horizontal path at y = 0.5 m?
- **P11. Cost.** For each pixel and each light, the sky shader takes `view_samples` steps along the view ray and, at each, `light_samples` steps toward the light. (a) Count the evaluations of the extinction (each holds two exponentials) per pixel for 8/4, 16/8 and 32/16. Predict the ratios of their costs. (b) Godot can run the sky at half resolution (section 3.4). What fraction of the work remains? (c) The sky covers most of the screen in the "sky" view of the measurement and a strip of it in the start view. In which view should the shader's cost show? (d) Why might the sky's cost grow when the sun moves?
- **P12. Float precision.** An eye stands h = 2 m above a planet of radius R = 6360 km, at r = R + h from its center. (a) In 32-bit floats (24 significant bits), find the spacing of neighboring floats near r² and near r, with lengths in kilometers and in meters. (b) Compare the spacing near r² with c = r² − R² in both units. Does the unit change the precision of `r * r - R * R`? (c) Find the 32-bit float nearest to 6360.002 and the height r − R it gives. Does the rewrite c = (r − R)(r + R) of section 3.3 recover the 2 m? How should a small height enter the formulas?

## 3. Read

### 3.1 `solar_position.gd`

Read the class comment first: the world convention (+x east, −z north, azimuth clockwise from north) and the three simplifications (solar time, a smooth declination, no refraction). Then `direction()`: its comment is P1's construction. `elevation()` returns the same angle by the law of cosines, in 64-bit floats; `direction()` returns a `Vector3`, whose components are 32-bit floats (the note in `CLAUDE.md`). `test_19_solar_position.gd` compares the two derivations on 2000 random cases; the largest difference is 9.3 × 10⁻⁷ rad.

`declination()` is a cosine over the year with its minimum at the December solstice. It differs from P. I. Cooper's formula (1969), δ = 23.45° sin(360° (284 + n)/365), by at most 0.1° (measured over the 365 days). `sunset_hour_angle()` answers P3: its two early returns are the polar night (0) and the polar day (π).

`azimuth()` uses `atan2(x, −z)`: the angle from −z (north) toward +x (east). Check it against the convention with the noon sun of Joshua Tree, which stands south (+z).

### 3.2 `atmosphere.gd`

The class comment names the four files that use the class and explains why it repeats the shader's formulas: the light's color is needed on the CPU, and the questions of this lesson are sums over many directions. Read it in five groups.

- **Exports.** The planet (radius, thickness), Rayleigh (three wavelengths, one coefficient for green, the scale height), Mie (scattering, single-scattering albedo, scale height, g, the choice of phase function), the ground's albedo and the eye's altitude. Every setter emits `changed`: the `DayCycle` listens and copies the new values into the sky material, so an edit in the Remote inspector changes the running sky and the light.
- **Coefficients.** `rayleigh_scattering()` builds red and blue from green by the 1/λ⁴ law (P8 a). The defaults reproduce the Earth values of Bruneton and Neyret (5.8, 13.5, 33.1) × 10⁻⁶ per m, in per km. `mie_extinction()` is scattering divided by albedo: an aerosol particle absorbs a tenth of what it removes from the beam. The Mie scattering, 0.004 per km, is Hillaire's clear-air value; Bruneton and Neyret's 0.021 per km gives a hazier sky (Tweak T3).
- **Phase functions.** Three static functions; their comment block states the normalization that the test checks (P6).
- **Ray geometry.** `distance_to_exit()`, `distance_to_ground()` and `height_along()`. Each comment derives its formula from the law of cosines; section 3.3 explains why they are written in this form.
- **Transmittance and scattering.** `optical_depth_to_space()` sums the extinction with the midpoint rule; a ray that meets the ground returns `INF`, which `transmittance_to_space()` turns into 0. `transmittance_toward(elevation)` is the light's color for a body at that elevation. `sky_radiance()` is the CPU copy of the shader's `single_scattering()`; read its comment and compare it step by step with the shader (section 3.4).

Measured, with a scratch harness (2000 midpoint steps against the closed form of P4 a): the zenith transmittance (0.94978, 0.89291, 0.76425) equals the closed form to 10⁻⁶. With 64 steps (the `DayCycle`'s count) the error is at most 2.2 × 10⁻⁴ (blue: 0.764468 against 0.764251). Toward the horizon the midpoint rule with few steps overestimates the transmittance, because the density is concentrated near the start of the ray:

| Elevation | Reference (4000 steps) | 4 steps | 8 steps | 16 steps | 64 steps |
|---|---|---|---|---|---|
| 27° | (0.8931, 0.7801, 0.5546) | (0.9153, 0.8136, 0.6045) | (0.9038, 0.7931, 0.5706) | (0.8972, 0.7845, 0.5595) | (0.8934, 0.7804, 0.5550) |
| 10° | (0.7505, 0.5328, 0.2246) | (0.7951, 0.5862, 0.2719) | (0.7714, 0.5531, 0.2391) | (0.7580, 0.5394, 0.2289) | (0.7511, 0.5332, 0.2249) |
| 2° | (0.3686, 0.1164, 0.0064) | (0.4188, 0.1380, 0.0084) | (0.3847, 0.1228, 0.0069) | (0.3728, 0.1181, 0.0065) | (0.3689, 0.1165, 0.0064) |

One call with 64 steps takes 55 µs in GDScript (mean of 100 calls). The `DayCycle` makes two calls per frame, one per body, but only the call for the body above the horizon runs the loop: the other body's ray points below the horizon, meets the ground, and `optical_depth_to_space()` returns `INF` before its loop.

### 3.3 Float precision near the ground

The planet's radius enters every formula squared: r² ≈ 4 × 10⁷ km². A 32-bit float holds about seven significant digits, so near r² its spacing is 4 km². The quantity that matters for an eye 2 m above the ground is c = r² − R² = 2R · 0.002 ≈ 25 km²: computed as `r * r - R * R`, it lands on a grid of steps of 4 km², 16 % of c, and keeps about one significant digit. This is the same trap as Lesson 01's finite differences (O4): subtracting two numbers that agree in most of their digits. The code avoids it twice:

1. c is computed as (r − R)(r + R): the small difference r − R first.
2. Of the two roots −b ± √(b² − c), the one that subtracts two close numbers is rewritten with the product of the roots, t₁ t₂ = c: t = c / (−b + √(b² − c)) for the ground hit, t = −c / (b + √(b² − c)) for the exit when looking up.

`height_along()` applies the same idea to the height of a point on the ray: ρ − R = (ρ² − R²)/(ρ + R), with ρ² − R² = c + t (t + 2b).

The unit does not change any of this. A float carries a fixed number of significant digits, so its precision is relative: in meters r², the spacing near it and c are all 10⁶ times larger, and the spacing is again 16 % of c (P12). Lengths are in kilometers because the numbers then have a readable size (6360, 8, 0.0135), not for precision.

The rewrites assume that r itself is exact. Near 6360 km neighboring 32-bit floats lie 0.49 m apart (0.5 m in meters), so r = R + h rounds a small height h before any rewrite sees it: in kilometers an eye 2 m up becomes 1.95 m (P12 c). A small height should enter as c = h (2R + h), computed from h. The shader receives r = R + `observer_altitude_km`, which is exact for the scene's altitude 0 and rounded by up to 0.24 m for any other. The test checks the ground hit of an eye 2 m up looking 30° down in GDScript, in 64-bit floats: 0.004000 km, as the exact formula gives.

### 3.4 `atmosphere.gdshader`

Read the header comment: it states the single-scattering integral and the meaning of each factor, the two kinds of particles, the units, and the light units of P7. Then read the file from the top.

- **Uniforms.** The planet's group (written once by `DayCycle` from the `Atmosphere`), the sun and the moon (written by `DayCycle` whenever a value changes, section 3.5), and the quality group: `view_samples`, `light_samples`, `use_half_res`, `night_radiance` and `sky_energy`. `sun_color` and `moon_color` are linear colors above the atmosphere and carry no `source_color` hint, so the shader reads them as written. The `DirectionalLight3D` receives the same color times the transmittance, encoded as sRGB (section 3.5).
- **Phase functions, ray and sphere.** The GLSL copies of section 3.2, in the same order.
- **`optical_depth_to_space()`** returns 10⁹ for a ray that meets the ground: the planet's shadow.
- **`single_scattering()`.** One loop along the view ray. At each sample: the height (by `height_along()`), the two densities, the extinction, the optical depth from the eye to the middle of the step, a second ray toward the light from the sample's position in a frame centered on the planet, and the sum. The ground term follows the loop.
- **`disc()`** delivers a given irradiance through a disc of a given angular radius: radiance = irradiance / solid angle (P7 c).
- **`scattered_light()`** adds the night floor and the scattering of each light that is not too far below the horizon (P9). Read its two questions: the floor fades in as the sun sets (section 3.5), and the test on the light's height is on a uniform, so all pixels take the same branch.
- **`sky()`** and the render mode `use_half_res_pass`. Read the question above the render mode and the one inside `sky()`: Godot calls `sky()` for a half-resolution image, for the full-resolution background, and for the radiance cubemap that lights the scene (Lesson 18 section 3.3). The scattering is computed at half resolution and filtered up; the discs are added at full resolution and left out of the cubemap.

Measured (scratch harness: the shader rendered into a float `SubViewport` with Linear tonemapping, `sky_energy` 1, no night floor, 512 × 512 pixels, the pixel at the center compared with `Atmosphere.sky_radiance()` × π for the same direction; 12 directions, the direction of the sun's disc excluded, sun at 60°, 27° and 2°): with `use_half_res` off the largest relative difference is 0.09 % (the half-float precision of the image); with it on, 0.14 % at 60° and 27° and 0.57 % at 2°, where the sky's color changes fastest near the horizon and the filtered half-resolution image smooths it.

The sample counts decide the error that remains against the integral itself. Measured with the CPU copy against 512 view and 128 light samples, as the relative error of the luminance (0.2126 R + 0.7152 G + 0.0722 B) over 30 directions (azimuth 0°–180° from the sun, elevation 1°–89°):

| Sun | 4/2 mean / worst | 8/4 | 16/8 (default) | 32/16 | 16/2 | 64/8 |
|---|---|---|---|---|---|---|
| 60° | 10.7 % / 60.2 % | 5.1 % / 42.4 % | 2.0 % / 18.0 % | 0.6 % / 5.3 % | 2.7 % / 15.6 % | 0.3 % / 1.0 % |
| 27° | 8.8 % / 56.7 % | 4.2 % / 39.7 % | 1.5 % / 16.6 % | 0.4 % / 4.8 % | 5.1 % / 12.0 % | 0.6 % / 0.9 % |
| 5° | 17.8 % / 44.7 % | 6.6 % / 26.2 % | 2.1 % / 9.0 % | 0.6 % / 2.3 % | 16.9 % / 26.4 % | 1.6 % / 3.1 % |
| 2° | 21.5 % / 36.6 % | 6.5 % / 13.5 % | 1.9 % / 3.9 % | 0.5 % / 0.8 % | 15.7 % / 29.0 % | 1.2 % / 3.0 % |

The worst errors with a high sun lie in the views 1° above the horizon, where the view ray is 600–900 km long and its equal steps are too coarse for an aerosol layer 1.2 km thick near the eye: 64 view samples with only 8 light samples remove most of them. With a low sun the light ray becomes long too, and the light samples matter (16/2 against 16/8). Exercise E4 places the view samples at unequal spacing.

**Comparison with `PhysicalSkyMaterial`.** Godot generates the shader of a `PhysicalSkyMaterial` from a template stored as text in the executable (`strings` prints it, as in Lessons 17 and 18). Its model differs from this lesson's in four places:

1. No integration: the optical depth is a fixed zenith size (8.4 km for molecules, 1.25 km for aerosols) times an "optical mass" formula of the zenith angle, and the in-scattered light is `(1 − extinction)` times the ratio of the phase-weighted coefficients.
2. The Rayleigh phase is written `(3 / (16π)) (1 + ((cos θ + 1)/2)²)`, not 1 + cos²θ.
3. Two exponents adjust the result (`pow(..., 1.5)`, and a final `pow(color, 1 / (1.2 + 1.2 sun_fade))`), and a blend toward the extinguished color near sunset; the comment in the template credits the three.js `Sky` example for it.
4. When its light is disabled it shows only a night-sky texture (black by default).

It reads the sun from `LIGHT0_DIRECTION` and `LIGHT0_ENERGY`, that is, from the scene's `Sun` light: when the light shows the moon, it draws its sky for the moon. It uses the light's color (`LIGHT0_COLOR`) only for its disc, so the table below does not depend on it. Measured (same harness, linear pixel values, light energy 1):

| Sun | Sky | zenith | 10° high, away from the sun | 10° high, toward the sun | 30° high, 90° from the sun |
|---|---|---|---|---|---|
| 60° | atmosphere, `sky_energy` 1 | (0.016, 0.033, 0.067) | (0.046, 0.088, 0.132) | (0.061, 0.113, 0.169) | (0.019, 0.041, 0.078) |
| 60° | atmosphere, `sky_energy` 2 (the scene) | (0.033, 0.067, 0.133) | (0.092, 0.175, 0.265) | (0.122, 0.226, 0.338) | (0.039, 0.081, 0.155) |
| 60° | `PhysicalSkyMaterial` | (0.067, 0.086, 0.128) | (0.075, 0.097, 0.125) | (0.112, 0.139, 0.170) | (0.059, 0.081, 0.124) |
| 27° | atmosphere, `sky_energy` 2 | (0.020, 0.041, 0.079) | (0.131, 0.241, 0.332) | (0.239, 0.355, 0.437) | (0.033, 0.068, 0.120) |
| 27° | `PhysicalSkyMaterial` | (0.027, 0.037, 0.063) | (0.046, 0.059, 0.077) | (0.186, 0.197, 0.198) | (0.036, 0.049, 0.076) |
| 5° | atmosphere, `sky_energy` 2 | (0.014, 0.024, 0.029) | (0.127, 0.183, 0.135) | (0.379, 0.338, 0.188) | (0.027, 0.044, 0.049) |
| 5° | `PhysicalSkyMaterial` | (0.007, 0.007, 0.015) | (0.012, 0.013, 0.020) | (0.105, 0.101, 0.090) | (0.009, 0.010, 0.019) |

The single-scattering sky at `sky_energy` 1 has a zenith half as bright in blue and a quarter as bright in red as `PhysicalSkyMaterial` at 60°: more saturated and darker. The light that scatters twice or more, which single scattering leaves out, brightens and whitens the real sky. The scene's material sets `sky_energy` 2 as an aesthetic stand-in for it (an assumption, not a measurement of multiple scattering; E7 replaces it). Near the horizon the atmosphere shader is brighter than `PhysicalSkyMaterial`, and at 5° it keeps the orange glow toward the sun, where the other model gives a dim gray (0.105, 0.101, 0.090).

### 3.5 `day_cycle.gd`

Start with the class comment's chain "hour → declination, hour angle → sun direction → key light → sky material", and its question on one light for sun and moon (decision 0019). Then:

- **The clock.** `advance()` is called from `_process()` with the frame's real duration; `scrub()` moves the clock at 2 hours per second whatever the scale; both go through `set_hour()`, which wraps into [0, 24) and calls `update()`. The scale is in game seconds per real second: ×60 turns one real second into one game minute.
- **`update()`.** The directions (the moon is the negated sun: a full moon, opposite), the elevations in 64-bit floats, the transmittance toward each body times the visible fraction of its disc (`disc_fraction()`, a smoothstep across the disc's diameter), and the choice of body: the sun while any of its disc is above the horizon. At the switch the sun's light has faded to 0 and the moon's light, at the horizon, is a few thousandths: `test_19_day_cycle_scene.gd` bisects each switch to 10⁻⁷ h and measures a jump of 0.0043 in luminance.
- **`_write_light()`.** Read its two questions. The first, on `Basis.looking_at()`: a `DirectionalLight3D` shines along its −z axis, so its +z must point toward the body. The second, on the color: Godot reads `light_color` as an sRGB color and decodes it to linear before lighting. Measured (scratch harness: a white Lambertian plane facing the light, Linear tonemapping, a float `SubViewport`): `light_color` 1.0, 0.5 and 0.25 give the pixels 1.0, 0.214 and 0.0509, which is srgb_to_linear(c). `light_color()` is linear (a transmittance times a linear color), so `_write_light()` encodes it with `linear_to_srgb()`, and the renderer's decoding returns it. Unencoded, the 17:30 transmittance (0.526, 0.246, 0.036) would light the scene as (0.239, 0.049, 0.0028): darker and redder than the transmittance of section 3.2, and no longer in the units of the sky (P7). The HUD prints the linear value.
- **`_write_sky()` and `_write_atmosphere()`.** The atmosphere's parameters are written once and again when the Resource emits `changed`. The sun and the moon go through `_set_uniform()`, which writes a value only when it differs from the stored one. Read its question: each write makes Godot render the radiance cubemap again, even when the value is unchanged. Measured with a variant of `tools/sky_perf.sh` (sky view, 3840 × 2160, 200 frames × 2 rounds): 14.55 ms with the clock stopped, 14.55 ms with `update()` called every frame at the same hour, 15.28 ms with the clock moving. The same harness measured 15.15 ms for the same-hour case when every uniform was written every frame.

The node is not a `@tool` script: in the editor it does not run, and the editor never writes a moved `Sun` into the scene file. The editor's viewport shows the sky with the uniforms stored in the material (a sun at the zenith).

Measured: `update()` takes 63–205 µs in the running scene (`update_microseconds`, printed by the scene test and by `tools/sky_perf.sh`), almost all of it in the one transmittance that runs its loop (section 3.2).

The defaults were chosen to continue Lesson 18: latitude 34° (Joshua Tree), day 274 and 15.56 h put the sun 0.10° from the Lesson 18 `Sun` (elevation 26.93°, azimuth 243.9°). The scene test prints 0.12°, because its clock has run for 5 frames at ×60 before it measures. Lesson 17's fixed `light_color` (1, 0.94, 0.85) is an sRGB value, which Godot decodes to (1, 0.869, 0.692). The Lesson 19 light at the start, (0.893, 0.780, 0.554) linear, is about 10 % weaker in red and green and 20 % weaker in blue: the scene starts a little more orange and darker than the Lesson 18 scene.

**Night and twilight.** The moon stands opposite the sun, so it is low when the sun's light has just gone. At 18:20 the sun is at −6.4° and the moon at +6.4°: its light, (0.457, 0.315, 0.110) × 0.12, meets flat ground at N·L = sin 6.4° = 0.11. The scattered sunlight leaves the zenith at 18:27 and the horizon toward the sun at 19:05 (P9). Without a floor in the sky, the start view's mean pixel (sRGB, 1280 × 720, HUD hidden) is (7, 7, 7) at 18:20 against (27, 27, 24) at midnight: the darkest time of the day falls in twilight, not at midnight. The sky material's `night_radiance`, (0.024, 0.036, 0.072), fills the gap. `scattered_light()` fades it in while the sun goes from +5.7° (17:21 on day 274) to −5.7° (18:17), so that it does not tint the day sky. With it the start view reads (14, 15, 16) at 18:00, the darkest time, (15, 17, 19) at 18:20, (19, 21, 23) at 19:00 and (32, 34, 34) at midnight; noon reads (115, 106, 83) with and without it. Before sunrise the same happens in reverse: (14, 16, 18) at 05:50. The value is an aesthetic choice, as `sky_energy` is: it was raised until the start view at 18:20 reached about half the brightness of midnight. Judge the readability of the night at 18:00–18:20 and 05:40–06:00, not only at midnight.

### 3.6 Measuring the cost: `tools/sky_perf.sh`

The tool uses Lesson 18's method (section 3.8 there; read the questions at the top of `tools/godot/light_perf.gd`): the scene's scripts and physics stop once it is built, fixed views are drawn into an offscreen 3840 × 2160 image with vsync off, and the frame time measures the GPU's work. Read the question at the top of `sky_perf.gd` on "moving": with the scene stopped, the sky's uniforms stop changing and Godot stops re-rendering the radiance cubemap; the moving configurations advance the clock by 2 game minutes per frame. The running game behaves the same way: with its clock stopped (time scale 0) `DayCycle` writes no uniform (section 3.5), and the static rows apply; while its clock runs, the moving rows apply.

Three views: "sky" (5 m above the ground at (20, 46), looking west and 19° up: sky over most of the image), "hollow" (toward the fog in the hollow), "start" (the player's start view toward the gallery).

Measured on an Apple M1 Pro (Metal), 3840 × 2160 offscreen, 300 frames × 3 rounds per cell, the scene at 15.56 h (`tools/sky_perf.sh 300 3`). Median frame time in ms, and in parentheses the difference to the first row of the same view. "Scene fog" is the scene's setting: distance and height fog plus volumetric fog with the `HollowFog` volume.

| # | Configuration | sky | hollow | start |
|---|---|---|---|---|
| 0 | procedural sky, scene fog | 8.88 | 16.59 | 17.70 |
| 1 | physical sky | 9.01 (+0.13) | 16.60 (+0.01) | 17.70 (+0.00) |
| 2 | atmosphere 16/8, half resolution (the scene) | 14.56 (+5.68) | 22.31 (+5.73) | 23.47 (+5.78) |
| 3 | atmosphere 16/8, full resolution | 27.86 (+18.99) | 19.79 (+3.20) | 18.42 (+0.72) |
| 4 | atmosphere 8/4 | 10.92 (+2.04) | 18.64 (+2.06) | 19.78 (+2.08) |
| 5 | atmosphere 32/16 | 27.26 (+18.38) | 35.13 (+18.55) | 36.34 (+18.64) |
| 6 | atmosphere 16/8, moving | 15.23 (+6.36) | 22.98 (+6.39) | 24.13 (+6.43) |
| 7 | physical sky, moving | 9.61 (+0.73) | 17.16 (+0.57) | 18.25 (+0.55) |
| 8 | atmosphere 16/8, no fog | 13.95 (+5.07) | 21.07 (+4.48) | 22.03 (+4.34) |
| 9 | + distance and height fog | 14.12 (+5.25) | 21.64 (+5.05) | 22.73 (+5.03) |
| 10 | + volumetric fog with `HollowFog` (the scene) | 14.55 (+5.68) | 22.31 (+5.73) | 23.46 (+5.76) |
| 11 | + global volumetric density 0.02 per m | 14.61 (+5.73) | 22.37 (+5.78) | 23.52 (+5.82) |

The spread between the 5th and 95th percentile is 0.2–0.6 ms in every static row; in the moving rows the 95th percentile rises to 18.73 ms (sky view), 24.85 and 25.19 ms. `DayCycle.update()` took 79 µs in this run.

What the table shows:

- `ProceduralSkyMaterial` and `PhysicalSkyMaterial` cost the same within 0.13 ms. Their shaders evaluate a few closed-form expressions per pixel.
- The atmosphere shader in the half-resolution pass adds 5.7–5.8 ms in all three views, whether the sky fills the image (sky view) or a strip of it (start view). At full resolution it adds 19.0 ms in the sky view and 0.7 ms in the start view. The constant cost says that the half-resolution image is computed for the whole quarter-size frame, under the terrain as well, before Godot knows which pixels the sky will show; the full-resolution background is drawn only where no geometry covers it. The half-resolution pass therefore bounds the cost at about 5.7 ms; it saves time only in views where the full-resolution sky would cost more than that: the sky view, not the hollow and start views.
- Sample counts: 8/4 costs 0.36 times and 32/16 costs 3.2 times what 16/8 costs (2.04, 5.68, 18.38 ms in the sky view). P11 predicted 0.28 and 3.8 from the count of extinction evaluations; the part of the cost that does not depend on the counts (the ray–sphere roots, the phase functions, the half-resolution image itself) brings both ratios toward 1.
- A moving sun adds 0.55–0.67 ms to the median for either sky, and more to the 95th percentile: the radiance cubemap is re-rendered as the sky's uniforms change.
- Distance and height fog add 0.17–0.70 ms; they are a few instructions in the scene shader of every pixel drawn, so they cost more in the views with more terrain. Volumetric fog adds 0.43–0.73 ms more. Filling the whole frustum with fog (row 11) adds only 0.05–0.06 ms over the single box: the cost is in the grid of cells, which is processed whether one box or the whole view holds fog.

### 3.7 Fog in Godot 4.6.2

Godot's fog comes in three kinds, all set on the `Environment`. The first two are computed per pixel in the scene shader's `fog_process()`, whose text the executable stores; the passage, abridged:

```
fog_color = fog_light_color
if fog_aerial_perspective > 0:
    sky_fog_color = radiance_map(view direction, blurred by distance)
    fog_color = mix(fog_color, sky_fog_color, fog_aerial_perspective)
fog_amount = 1 - exp(-length(vertex) * fog_density)            # exponential mode
         or  pow(smoothstep(begin, end, length(vertex)), curve) * fog_density   # depth mode
if fog_height_density != 0:
    y = world height of the pixel's surface point
    fog_amount = max(fog_amount, 1 - exp(min(0, (y - fog_height) * fog_height_density)))
```

- **Distance fog** (Lesson 03): exponential in the distance to the camera. `fog_mode` Depth replaces it by a smoothstep between `fog_depth_begin` and `fog_depth_end`.
- **Height fog**: a function of the height of the pixel's surface point alone, combined with the distance fog by the larger of the two (P10 b).
- **Aerial perspective**: with `fog_aerial_perspective` 1, the fog's color is the sky's radiance in the direction of the pixel, read from the radiance cubemap. The Lesson 19 scene sets it, so distant hills take the sky's color at every hour; Lesson 03's fixed beige `fog_light_color` would glow at night.
- **Volumetric fog**: a 3D grid of cells over the view frustum, out to `volumetric_fog_length` (64 m). Read the header of `hollow_fog.gdshader`: the grid's size, the three steps of each frame (density per cell from every `FogVolume`, lighting of each cell with the lights' shadows, the march through the slices), and why the cost lies in the grid. The Lesson 19 scene sets `volumetric_fog_density` 0, so that only the `FogVolume` adds fog, and `volumetric_fog_ambient_inject` 1, so that the fog in shadow receives the sky's light.

`hollow_fog.gdshader` writes `DENSITY` as an exponential layer above the hollow's floor (the same law as the atmosphere's, with a scale height of 0.8 m), times a fade near the box's faces (`SDF`, the signed distance to the box), times drifting value noise. Read the comments on `hash()` and `value_noise()`; the smooth weight 3u² − 2u³ is the smoothstep of Lesson 03. The `HollowFog` node is a box 12 × 3 × 9 m centered at (5.5, 0.9, 43.5), over the hollow whose floor lies at −0.3 m in front of the climbing face.

### 3.8 `sky_and_time_of_day.gd` and the scene

`19_sky_and_time_of_day.tscn` is the Lesson 18 scene with the root script `sky_and_time_of_day.gd`, the name `SkyAndTimeOfDay`, a changed `Environment` (the sky material, aerial perspective, height fog, volumetric fog) and two nodes before `HUD`: `DayCycle` and `HollowFog`. The root's `sky_materials` lists the three skies of F10; the third is the `ProceduralSkyMaterial` sub-resource of Lessons 03–18.

The root script adds three actions to `_unhandled_input()`, reads the scrub keys in `_process()` (read the question there: polling once per frame moves the clock in proportion to the frame's duration), and appends two lines to `_update_hud()`. The sunrise and sunset on the HUD come from `SolarPosition`, the light's linear color and energy from `DayCycle.light_color()` and `light_energy()`. `_clock()` clamps rather than wraps, so that the 24 h sunset of a polar day prints as 24:00 (read its question).

### 3.9 The tests

`test_19_solar_position.gd` checks P1–P3 without the scene: the two derivations of the elevation against each other; the noon elevation on 119 pairs of latitude and declination; sunrise and sunset against 12 ∓ acos(−tan φ tan δ)/15°, the elevation 0 there and the sign of the elevation at 3348 sampled hours; 12-hour days at the equator and at the equinox; polar day and polar night; the declination at the solstices and equinoxes; and the defaults against the Lesson 18 sun.

`test_19_scattering.gd` integrates the phase functions over the sphere (a midpoint sum over θ with 20 000 steps and the area element sin θ dθ, times 2π for the φ integral of a function of θ alone) and checks the mean cosine of Henyey–Greenstein; the 1/λ⁴ ratios; the ray geometry against closed forms; the transmittance against the closed form of P4 a, its monotone fall with the zenith angle in all three channels and its order red > green > blue; the thin-atmosphere limit of the single scattering (radiance = βHP when nothing is absorbed); and that both shaders compile.

`test_19_day_cycle_scene.gd` runs the scene: wiring, start, clock and keys, a whole day in 3.75-minute steps (direction, body, color, energy and uniforms at every step; the color sRGB-encoded), the switch between sun and moon (a jump below 0.01, a dark light only at the two switches), F10, ;, Lesson 18's presets under the moving light, the HUD and the input map. (Its `run/main_scene` check moved to `test_20_detail_scene.gd` when Lesson 20 became the newest lesson.)

## 4. Run and observe

Open `scenes/lessons/19_sky_and_time_of_day.tscn` and press Cmd+R. The numbers in the answers come from the scratch harnesses and screenshots described in section 3, taken at 1280 × 720.

- **O1. A day.** Press / twice (×3600) and watch one day pass, then press / until the scale is ×60 again. Read the sunrise and sunset on the HUD and compare them with your answer to P3. At what hour is the sun highest, and how high? In which direction does the light's shadow point at 09:00 and at 15:00?
- **O2. Sunset.** Hold . until about 17:30, then use , and . to stand at 17:30, 17:45 and 17:50. Read the light's color on the HUD at each, and compare with P4 and P8. Look at the sky toward the sun (west) and away from it.
- **O3. Three skies.** At 12:00, 17:30 and 00:00, press F10 through the three skies. What does each sky do with the time of day? Which one darkens the scene's shadows most at noon?
- **O4. Twilight.** From 17:50 to 19:10 (tap , and . to move in small steps), watch the sky straight up and the sky above the western horizon. When does the scattered sunlight leave each? Then set **Night Radiance** to (0, 0, 0) in the sky material (Remote inspector, `WorldEnvironment` → Environment → Sky → Sky Material) and repeat. Compare with P9.
- **O5. Night.** At 00:00, which body lights the scene, from where, and in what color? Do the gallery rocks cast shadows? Find the moon's disc. Then go to 18:00 and compare the scene's brightness with midnight's (section 3.5).
- **O6. The hollow.** At 07:00 walk to the hollow in front of the climbing face (it lies between the start and the face). Press ; a few times. Walk down into the fog and out again. Look at the fog with the sun behind you and toward the sun.
- **O7. Presets at a low sun.** At 07:00, stand near the gallery and press F9 once (bias 0, normal bias 0, Lesson 18). Compare the acne on the ground with what Lesson 18 O3 showed at 27°. Press F9 until the preset's own bias returns and look again.
- **O8. The measurement.** Run `tools/sky_perf.sh 100 1` (a window appears for about two minutes) and compare its medians with section 3.6.

## 5. Tweak

Restore each change after the observation. Changes in the Remote inspector (the running game's scene tree in the editor) last until the game quits; changes to `.tres` files affect every scene that uses them (the `sky/` files are used only by the Lesson 19 scene).

- **T1.** Select `DayCycle` in the Remote tree. Set **Latitude Degrees** to 70 and **Day Of Year** to 172 (21 June), then to 355. What happens to sunrise and sunset on the HUD, and to the sun's path? Use P3 b to predict before looking.
- **T2.** In `atmosphere_sky_material.tres` (or the Remote inspector on the `WorldEnvironment`'s sky material), set **View Samples** to 4 and **Light Samples** to 2. Look at the horizon at 15:00 and at 17:40. Then 64 and 8.
- **T3.** In `earth_atmosphere.tres`, set **Mie Scattering** to 0.021 (Bruneton and Neyret's value) and then 0.1. Then restore it and set **Mie G** to 0.95, then **Mie Phase** to Cornette-Shanks at 0.8. Look toward the sun at 16:00.
- **T4.** In `earth_atmosphere.tres`, set **Wavelengths Nm** to (550, 550, 550). What color is the sky, and why? What color is the sunset?
- **T5.** In the sky material, set **Sky Energy** to 1 (the physical value). Look at the sky and at the shadows on the gallery at 12:00.
- **T6.** On the `WorldEnvironment`, set **Fog → Height Density** to 0.5, then set **Fog → Mode** to Depth with **Depth Begin** 20 and **Depth End** 120. Look at the low ground near the crawl gap and at the far hills.
- **T7.** On `HollowFog`'s material set **Noise Amount** to 0, then **Density** to 4. On the `WorldEnvironment` set **Volumetric Fog → Anisotropy** to 0.8 and look through the hollow toward the sun at 07:00.
- **T8.** In the sky material, switch **Use Half Res** off. Compare the frame time on the HUD with the sky filling the view (look up), and look for a difference at the horizon.

## 6. Exercises

- **E1 ★ Clock time.** `SolarPosition` uses local solar time. Add exported longitude and time zone to `DayCycle` and convert clock time to solar time: four minutes per degree of longitude from the zone's meridian, plus the equation of time (look up an approximation and cite it). Show both times on the HUD. How far apart are they at Joshua Tree (longitude −116°, zone UTC−8) on day 274?
- **E2 ★ Limb darkening.** The sun's disc is uniform. Real discs are darker at the edge: I(μ)/I(1) = 1 − u (1 − μ) with μ the cosine of the angle between the line of sight and the sun's surface normal, u ≈ 0.6 in visible light. Implement it in `disc()` while keeping the disc's total irradiance unchanged (integrate first, on paper).
- **E3 ★★ Stars that turn.** Add stars to the sky shader's night: a hash on a grid of directions, fixed on the celestial sphere. They must turn about the pole p of P1 by the hour angle: pass the rotation as a uniform from `DayCycle` and rotate `EYEDIR` before the lookup. Fade them with the scattered light so they vanish at dawn. Check that the pole star (a bright one you place at p) stays still while the others circle it.
- **E4 ★★ Uneven view samples.** The worst errors of section 3.4 lie near the horizon, where the density is concentrated near the eye. Place the view samples at t_i = L ((i + 0.5)/N)² (with the matching step lengths) in a copy of `Atmosphere.sky_radiance()`, repeat the table of section 3.4, then port the change to the shader and measure its cost with `tools/sky_perf.sh`.
- **E5 ★★ Moon phases.** Give the moon its own direction: an orbit of 29.53 days, inclined 5.1° to the ecliptic (or, simpler, in the ecliptic). Compute the phase from the angle between sun and moon, scale the moonlight's energy by the illuminated fraction, and let sun and moon share the sky. Decide what the key light shows when both are up, and write the decision down before coding.
- **E6 ★★★ A transmittance table.** Precompute T(r, μ) (P5 c) into a 2D texture (Bruneton and Neyret's parameterization, or a simple one of your own) with a `RenderingDevice` compute shader or on the CPU, and replace the inner loop of the sky shader by one texture lookup. Measure the cost with `tools/sky_perf.sh` and the error against `Atmosphere.sky_radiance()`.
- **E7 ★★★ Multiple scattering.** Read Hillaire (2020), section on the multiple-scattering table. Implement it (on top of E6) and remove `sky_energy`. Compare the zenith and the twilight with the table of section 3.4 and with `PhysicalSkyMaterial`.
- **E8 ★★ Ozone.** Ozone absorbs orange light high in the atmosphere (a layer centered near 25 km) and keeps the zenith blue in twilight. Add an absorbing layer with a tent-shaped density profile to `Atmosphere` and to the shader (find coefficients in Bruneton's or Hillaire's work and cite them). Compare the zenith at 18:20 with and without it.
- **E9 ★ Exposure.** The night is readable because the moon is far too bright. Try the opposite: set `moon_energy` to a physical fraction of the sun's (look up the full moon's illuminance), and add a `CameraAttributesPractical` with auto exposure to the `WorldEnvironment`. Describe what happens at dawn and dusk, and what the HUD's frame time does.

## 7. Reflect

- **R1.** Lesson 20 adds normal detail to the rocks. Under which sun does detail show most: high or low? Use Lambert's cosine (Lesson 17) to explain, and decide at which hours you would judge a normal map.
- **R2.** Lesson 18's bias steps were measured with the 27° sun (P3 there). What happens to the depth slope w tan θ_l on flat ground at e = 5°? Which preset would you use for dawn, and would you change the bias with the sun's elevation?
- **R3.** Lesson 25 adds water, which reflects the sky. Which of this lesson's results does a water shader need: the radiance cubemap, the sky shader itself, the sun's direction and color?
- **R4.** Lesson 28 makes the score follow the world. Which quantities of this lesson would you send to SuperCollider (Lesson 04), at which rate, and what might each control? Consider the hour, the sun's elevation, the light's color, the fog density at the player's position.
- **R5.** Lesson 26 adds thousands of plants. Which of the costs of section 3.6 grow with the number of plants, and which do not?

## 8. Answers

Numbers marked "measured" come from scratch harnesses: CPU calls of `SolarPosition`, `Atmosphere` and `DayCycle` (headless), screenshots of the running scene at 1280 × 720 (windowed), and `tools/sky_perf.sh` (section 3.6).

<details>
<summary>Predict</summary>

**P1.** (a) north and up are perpendicular unit vectors, and west is perpendicular to both. p · m = cos φ (−sin φ) + sin φ cos φ = 0; p · w = m · w = 0 because w has no north or up component. |p|² = |m|² = cos²φ + sin²φ = 1. (b) s(H) = sin δ · p + cos δ · (cos H · m + sin H · w). (c) The three vectors are orthonormal, so |s|² = sin²δ + cos²δ (cos²H + sin²H) = 1. (d) At H = 0, s = sin δ p + cos δ m lies in the meridian plane (north–up); its north component is sin δ cos φ − cos δ sin φ = sin(δ − φ), negative for φ > δ: the noon sun stands due south. At H = +45° its west component cos δ sin 45° is positive: the sun has crossed to the west, at 15:00.

**P2.** (a) up · p = sin φ, up · m = cos φ, up · w = 0, so sin e = s · up = sin φ sin δ + cos φ cos δ cos H. (b) The arc zenith–pole is 90° − φ (the pole stands φ high), pole–sun 90° − δ, zenith–sun 90° − e; the angle at the pole between the meridian and the arc to the sun is H. The spherical law of cosines, cos c = cos a cos b + sin a sin b cos C, with c = 90° − e, a = 90° − φ, b = 90° − δ, C = H, gives (a). (c) At H = 0: sin e = cos φ cos δ + sin φ sin δ = cos(φ − δ), so e = 90° − |φ − δ|. (d) 79.44° on 21 June, 32.56° on 21 December, 51.89° on day 274 (measured with `SolarPosition`: the same).

**P3.** (a) sin e = 0 gives cos H₀ = −tan φ tan δ. At φ = 34°: 21 June 04:52 to 19:08 (14.27 h), 21 December 07:08 to 16:52 (9.73 h), day 274 06:11 to 17:49 (11.63 h). (b) No solution when |tan φ tan δ| > 1, that is |φ| > 90° − |δ| (inside a polar circle). With φ and δ of the same sign the sun never sets (polar day); of opposite sign it never rises (polar night). `sunset_hour_angle()` returns π and 0 for the two cases. (c) For a direction on the horizon the north component is cos A. s · north = sin δ cos φ − cos δ sin φ cos H₀ = sin δ cos φ + sin δ sin²φ / cos φ = sin δ / cos φ. Sunrise azimuths: 61.33°, 118.67°, 94.96° (east of north). (d) d(sin e)/dt = cos e · de/dt = −cos φ cos δ sin H · dH/dt, with dH/dt = 15° h⁻¹. At e = 0, cos e = 1, so de/dt = −15° h⁻¹ cos φ cos δ sin H. At sunrise H = −H₀, sin H < 0 and de/dt > 0: the sun climbs. At sunset H = +H₀ and de/dt < 0. Both have the magnitude |de/dt| = 15° h⁻¹ cos φ cos δ sin H₀ = 12.39° h⁻¹ on day 274. The disc sets in 0.53 / 12.39 h = 2.57 min.

**P4.** (a) τ = β_R H_R (1 − e^(−60/8)) + β_M H_M (1 − e^(−60/1.2)) = (0.05153, 0.11327, 0.26886); T = (0.9498, 0.8929, 0.7643). The CPU transmittance with 2000 steps gives (0.94978, 0.89291, 0.76425). (b) Air mass 1/sin 27° = 2.20: T = (0.893, 0.779, 0.553). At 2°, air mass 28.65: T = (0.228, 0.039, 0.00045). The round planet (measured, 4000 steps): (0.893, 0.780, 0.555) at 27°, (0.369, 0.116, 0.0064) at 2°. The flat model holds at 27° and is far too dark at 2°. (c) The flat model gives an infinite path and T = 0 at 0°. On a round planet a horizontal ray rises out of the atmosphere (P5): measured T = (0.120, 0.0135, 0.000055).

**P5.** (a) (R + h)² = R² + t², so h = t²/(2R + h) ≈ t²/(2R). (b) τ = β ∫₀^∞ e^(−t²/(2RH)) dt = β √(πRH/2) = βH · √(πR/(2H)). The factor is 35.3 for molecules and 91.2 for aerosols; the thin aerosol layer curves away faster in relative terms. T = (0.120, 0.0135, 0.000055); the numerical integral (4000 steps) gives τ = (2.121, 4.305, 9.808) and the same T to three digits. (c) The density depends only on the distance from the planet's center, so any rotation about the center maps the atmosphere onto itself. A ray is fixed by its start point and direction (five numbers); rotations remove the position on the sphere (two) and the azimuth about the local vertical (one). What remains is the distance r of the start from the center and the angle to the vertical, μ = cos of that angle. This is why `optical_depth_to_space(r, μ)` takes two arguments and why E6's table is two-dimensional.

**P6.** (a) ∫₀^2π ∫₀^π 3/(16π) (1 + cos²θ) sin θ dθ dφ = 3/(16π) · 2π · ∫₋₁¹ (1 + u²) du = 3/(16π) · 2π · 8/3 = 1. (b) P_HG(0°)/P_HG(180°) = ((1 + g)²/(1 − g)²)^(3/2) = ((1 + g)/(1 − g))³ = 9³ = 729 for g = 0.8. Rayleigh: P_R(0°)/P_R(90°) = 2. (c) g = 0 gives 1/(4π): the same in every direction (isotropic). (d) A phase function is a probability density over directions: the share of the scattered light that goes into each solid angle. A negative share has no meaning; the shares must sum to 1 so that scattering only redistributes light. How much is scattered at all is the job of β.

**P7.** (a) A Lambertian surface of albedo ρ under irradiance E has radiance ρE/π. With ρ = 1 the pixel is e c, so E = π e c. (b) By π: the shader's `sun_irradiance = PI * sun_energy * sun_color`. (c) Ω = 2π(1 − cos 0.265°) = 6.72 × 10⁻⁵ sr; radiance π / Ω = 4.67 × 10⁴ for e = 1. AgX with white 6 maps every channel above a few units to near white, so the disc is a white dot even at sunset: red 0.120 × 4.67 × 10⁴ at the horizon is still far above 6 (the dots in the screenshots of O2 and O5).

**P8.** (a) Red (550/680)⁴ = 0.428, blue (550/440)⁴ = 2.441. (b) At 2° the transmittance (P4 b) leaves 37 % of red, 12 % of green and 0.6 % of blue: orange. At 0° (P5) 12 %, 1.4 % and 0.006 %: deep red and much dimmer. (c) β_R ∝ (0.43, 1, 2.44) times the zenith transmittance (0.95, 0.89, 0.76) gives about (0.41, 0.89, 1.86): blue wins. Measured with `sky_radiance()` at 12:00 with the scene's 16 view and 8 light samples: zenith (0.029, 0.060, 0.120) in scene units (× π × `sky_energy` 2), ratios 0.48 : 1 : 2.01. With 64/8 samples: (0.030, 0.061, 0.121), ratios 0.49 : 1 : 1.99.

**P9.** (a) cos α = R/(R + 60) gives a dip of 7.84°. (b) The top of the column is the last part lit; it leaves the sunlight when the sun is 7.84° below the horizon: 18:27 on day 274. (Lower points of the column go dark earlier.) (c) The exit point lies √(6420² − 6360²) = 876 km away; seen from the planet's center it is 7.84° from the observer, so its vertical is tilted by 7.84° toward the sun. It sees the sun until the sun is 7.84° below its own horizon, that is 15.7° below the observer's. Below that no reachable point is lit. (d) −7.8° at 18:27, −15.7° at 19:05 (measured, bisection with `SolarPosition`). The shader skips the sun below sin e = −0.25 (−14.5°, 18:59), where the measured radiance near the horizon is below 10⁻⁵ of the sun's irradiance per steradian.

**P10.** (a) 1 − e^(−0.4) = 0.330. (b) y − y_f = −0.86 m gives 1 − e^(−0.129) = 0.121; −3.46 m gives 0.405. It does not depend on the distance: a low point 1 m from the camera is fogged as much as one 100 m away. Physical fog would integrate the density along the ray. (c) ρ = 1.5 e^(−1) = 0.552 per m; T = e^(−2.21) = 0.110 over 4 m: 11 % passes, before the noise and the edge fade.

**P11.** (a) Each view sample evaluates the extinction once at the sample and `light_samples` times toward the light: N(1 + M) = 40, 144, 544 per light. Ratios to 16/8: 0.28 and 3.8. When the sun is below 14.5° the moon is above −14.5° and both lights run. (b) A quarter of the pixels, plus the radiance cubemap. (c) In the sky view, if the shader ran only on sky pixels. Section 3.6 shows that the half-resolution pass costs the same in all three views. (d) A written uniform makes Godot re-render the radiance cubemap. `DayCycle` writes a uniform only when its value changes (section 3.5), so with the clock stopped the cubemap is rendered once; with the clock running the sun's direction changes every frame, and so does the cubemap (rows 6 and 7 of section 3.6).

**P12.** (a) r² ≈ 4.045 × 10⁷ km² lies between 2²⁵ and 2²⁶; there 24 significant bits leave steps of 2²⁵⁻²³ = 4 km². In meters r² ≈ 4.045 × 10¹³ m² lies between 2⁴⁵ and 2⁴⁶: steps of 2²² m² = 4.19 × 10⁶ m². Near r the steps are 2⁻¹¹ km = 0.49 m and 2⁻¹ m = 0.5 m. (b) c = h (2R + h) = 25.44 km² = 2.544 × 10⁷ m². The step near r² is 0.157 c in kilometers and 0.165 c in meters: `r * r - R * R` keeps about one significant digit in either unit. A float's step relative to its value lies between 2⁻²⁴ and 2⁻²³ whatever the unit, so the unit changes the precision by less than a factor of 2 (here 0.157 against 0.165), and only because 10⁶ is not a power of 2. (c) 6360.002 lies 4.1 steps of 2⁻¹¹ above 6360; the nearest float is 6360 + 4 · 2⁻¹¹ = 6360.001953, so r − R = 1.953 m, 2.3 % low. (r − R)(r + R) computes c from the rounded r and is 2.3 % low as well: the rewrite cannot recover what the rounding of r has lost. In meters 6 360 002 is a whole number and exact, but an eye at 1.7 m rounds to 1.5 m (12 % low). A small height should enter on its own, as c = h (2R + h), which keeps the seven digits of h (in 32-bit floats in a scratch script: error below 10⁻⁶ for both heights).

</details>

<details>
<summary>Observe</summary>

**O1.** HUD: sunrise 06:11, sunset 17:49. The sun is highest at 12:00, 51.9° due south. At 09:00 it stands at 33.0°, azimuth 122.8°: the shadows point to 302.8° (west-northwest). At 15:00 the same elevation at 237.2°: the shadows point to 57.2° (east-northeast).

**O2.** Linear light colors on the HUD (energy 1): 17:30, sun 3.9°, (0.526, 0.246, 0.036); 17:45, sun 0.8°, (0.228, 0.044, 0.001); 17:50, sun −0.23°, (0, 0, 0): the disc center has set, and a ray below the horizon meets the ground (`transmittance_to_space()` returns 0). At 17:51 the light shows the moon. The colors follow P4 b and P8 b: blue goes first, then green. Toward the sun at 17:30 the screenshot shows an orange-yellow band above the horizon under a gray-blue sky: (185, 164, 113) just above the horizon (column 640, row 440 of the 1280 × 720 image; camera 5 m above the ground at (20, 46), pitched 14° up). Away from it (east, the same pixel) the band is dimmer and grayer: (127, 126, 78).

**O3.** Screenshot pixels (sRGB, 1280 × 720; means over a 100 × 40 patch of a box face and a 40 × 40 patch of ground). At 12:00 the three skies look alike; the shadowed face of a gallery box reads (121, 114, 105) with the atmosphere sky, (101, 93, 85) with `PhysicalSkyMaterial`, (118, 110, 102) with the procedural sky. `PhysicalSkyMaterial` darkens the shadows most: its sky, and so the ambient light from the cubemap, is less bright near the horizon (section 3.4). At 17:30 (looking west, the camera of O2, rows 440 and 10 of column 640): the atmosphere sky has the orange band ((185, 164, 113) just above the horizon, (39, 53, 58) high up); the physical sky is gray and darker ((79, 74, 65), (11, 19, 24)); the procedural sky stays a pale day sky ((162, 151, 139), (98, 118, 139)) with a red disc drawn from the light's color. At 00:00 the procedural sky is still a day sky and lights the ground to (52, 45, 33); the atmosphere and physical skies leave it at (27, 23, 17) and (25, 19, 11). The procedural sky does not know the time of day.

**O4.** Measured with `sky_radiance()`: the zenith luminance of the scattered sunlight falls by a factor of about 200 between sun 0° and −6° (18:18) and is 0 at −8° (18:27, P9 b). Near the horizon toward the sun some light remains at −14° and none at −16° (P9 c: −15.7° at 19:05). On the screen (the camera and pixels of O2) the night floor fades in from 17:21 to 18:17 and takes the place of the scattered sunlight. That camera does not show the zenith: row 10, near the top of the image, looks about 51° above the horizon (pitch 14° plus 37° from the center of a 75° field of view). Row 10 goes from (39, 53, 58) at 17:30 to (37, 52, 75) at 18:20 and stays near it. Just above the western horizon (row 440): (148, 103, 65) at 17:50, (82, 75, 70) at 18:00, (52, 67, 82) at 18:20, a faint warm band on the floor; (49, 68, 87) at 18:40, the floor and the scattered light of the moon, which has risen in the east. With **Night Radiance** 0 row 10 reads (11, 13, 14) at 18:00 and (1, 5, 11) at 18:20; row 440 reads (71, 55, 18), (29, 36, 30), then (23, 37, 41) at 18:40: from then on only the moon's scattered light is left, blue and brightest near the horizon.

**O5.** The moon, 60.1° high in the south (azimuth 180°, opposite the sun at −60.1° in the north), linear color (0.660, 0.702, 0.734) at energy 0.12. The light casts shadows as by day; they point north. The disc is a small white dot 60° up in the south, on the blue of the night floor. At 18:00 the start view's mean pixel is (14, 15, 16) against (32, 34, 34) at midnight: the moon stands 2.3° high and the scattered sunlight has faded, the darkest time of the day (section 3.5).

**O6.** At 07:00 the sun stands at 10° in the east (azimuth 102°). From the east, with the sun behind, the fog is a dim gray-blue haze over the hollow's shadowed floor; with ; off the hollow's floor shows its own color. Looking west to east, toward the sun, the fog that the sun reaches is bright and the part in the shadow of the climbing face stays dark: the volumetric fog uses the light's shadow map. Inside the box the fog surrounds the camera and the noise makes it patchy; it thins with height (scale height 0.8 m).

**O7.** At 07:00 (sun 10°) with F9's (0, 0), the sunlit ground and the faces of the gallery boxes show acne stripes. In a 200 × 150 patch of sunlit ground (gray level, 0–255) the mean falls from 32.4 to 25.4 and the high-frequency content (mean absolute difference from a 3 × 3 box blur) rises from 0.00 to 1.66; on a 120 × 60 patch of a box face it rises from 1.59 to 4.13. With the preset's own bias (0.1, 2.0) the surfaces are clean at 10°, as at 27° in Lesson 18. The acne at bias 0 is more widespread than at 27° because the depth slope across a texel grows as the sun drops (R2).

**O8.** On the machine of section 3.6 a run with 100 frames and 1 round matched every static row within 0.03 ms; the moving rows varied more (sky view 15.98 against 15.23 ms), because Godot re-renders the cubemap over several frames in portions of unequal cost. On another GPU the absolute numbers differ; the differences between rows are the result to compare.

</details>

<details>
<summary>Tweak</summary>

**T1.** At 70° on day 172 the HUD shows sunrise 00:00 and sunset 24:00 (polar day, P3 b): the sun circles at 43.4° at noon and 3.4° above the northern horizon at midnight, where the light turns orange (measured (0.495, 0.216, 0.027)). On day 355 sunrise and sunset both read 12:00 (polar night): at noon the sun is 3.4° below the southern horizon, the sky there glows, and the light shows the moon 3.4° above the northern horizon.

**T2.** At 15:00 (sun 33°) with 4/2 the glow around the sun disappears and a thin yellow line runs along the horizon: the four view steps are kilometers long, and the first lies above most of the 1.2 km aerosol layer. 16/8 and 64/8 look alike; 64/8 widens the glow a little. At 17:40 (sun 1.8°) 4/2 gives a narrower, flatter glow at the horizon than 16/8. Section 3.4 measured the errors: 10–22 % on average and up to 60 % for 4/2, 1.5–2.1 % and up to 18 % for 16/8.

**T3.** Measured at 16:00 (sun 21.9°). Mie 0.021: the light drops from (0.872, 0.740, 0.490) to (0.822, 0.698, 0.461); the sky 5° from the sun brightens from (0.23, 0.28, 0.32) to (0.89, 0.84, 0.69) and whitens; the horizon away from the sun darkens from (0.29, 0.42, 0.36) to (0.22, 0.31, 0.28). Mie 0.1: light (0.624, 0.530, 0.350), the glow saturates to white ((3.3, 2.8, 2.0)), the far horizon is dull (0.07, 0.10, 0.11). Mie G 0.95: the glow tightens and brightens near the disc ((0.53, 0.53, 0.49) at 5°); the zenith does not change. Cornette–Shanks at 0.8 is 9 % brighter than Henyey–Greenstein at 5°. Sky values in scene units (× π × `sky_energy`).

**T4.** β_R becomes 0.0135 per km in all three channels: the scattering no longer prefers blue, and the sky is gray (measured zenith at 12:00 with the scene's 16/8 samples: (0.060, 0.060, 0.060) against (0.029, 0.060, 0.120)). The sunset is gray too: at 17:30 the transmittance is 0.246 in every channel, so the light dims without reddening.

**T5.** The sky darkens by half. The shadowed box face goes from (121, 114, 105) to (109, 101, 91) and the sunlit ground from (108, 86, 57) to (105, 81, 51) (the patches of O3): the shadows lose more, because they receive only the sky's light.

**T6.** Height density 0.5: 0.349 at y = −1.86 m and 0.823 at −4.46 m, against 0.121 and 0.405 (P10 b); the low ground near the crawl gap turns to fog at any distance. Depth mode: Godot multiplies the smoothstep by `fog_density` (the passage in section 3.7), which is 0.004, so the distance fog falls to at most 0.4 %. Set **Density** to 1 to see the ramp from 20 m to 120 m.

**T7.** Noise 0: the fog becomes a uniform layer with a soft top. Density 4: thicker and whiter, the hollow's floor disappears. Anisotropy 0.8: looking toward the sun the sunlit fog glows orange, much brighter near the sun's direction; from the other side it darkens (forward scattering, as Mie's g).

**T8.** At 1280 × 720 no difference shows in the screenshots; section 3.4 measured 0.14–0.57 %. The frame time depends on the view (section 3.6, 4K): with the sky filling the view, full resolution costs 19.0 ms against 5.7 ms; with a strip of sky (start view), 0.7 ms against 5.8 ms. At window size the differences shrink in proportion to the pixel count.

</details>
