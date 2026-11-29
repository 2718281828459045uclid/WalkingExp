# 0019. A single-scattering sky shader driven by a CPU clock; one key light for sun and moon

Status: accepted, 2026-11-27 (Lesson 19).

## Context

Lesson 19 adds a sky, fog and a day cycle to the Lesson 18 scene. Constraints and measured facts:

- Decision 0004: code holds no asset paths or tuning values that belong in data.
- The Lesson 18 scene's `DirectionalLight3D` "Sun" carries the shadow presets of decision 0018 (F8, F9). Lesson 17's HUD reads its direction. `PhysicalSkyMaterial` and `ProceduralSkyMaterial` read the first directional light (`LIGHT0_*`).
- Godot 4.6.2 splits the directional shadow atlas between all shadowed directional lights that are visible.
- A sky shader cannot write a node's property: the light's color must be computed on the CPU.
- Godot reads `DirectionalLight3D.light_color` as an sRGB color and decodes it to linear before lighting (measured: `light_color` 0.5 lights a white Lambertian surface to 0.214 = srgb_to_linear(0.5)). The CPU transmittance is linear.
- `PhysicalSkyMaterial` (its generated shader is stored as text in the Godot binary) is an analytic model after Preetham et al. with an optical-mass formula, a Rayleigh phase written as `1 + ((cos θ + 1) / 2)²`, two exponents applied to the result, and a black sky when the light is disabled. It does not use the scattering coefficients or scale heights the lesson derives.
- Measured with `tools/sky_perf.sh` (README section 3.6, Apple M1 Pro, 3840 × 2160): the single-scattering shader at 16 view and 8 light samples adds 19.0 ms per frame at full resolution when the sky fills most of the view and 0.7 ms when a strip of sky shows; `PhysicalSkyMaterial` adds 0.13 ms or less over `ProceduralSkyMaterial`. In Godot's half-resolution sky pass the shader adds 5.7–5.8 ms in every view, since the half-resolution image is computed for the whole frame.
- A sky shader that uses custom uniforms is processed by Godot in incremental mode (`Sky.PROCESS_MODE_AUTOMATIC`): a uniform change re-renders the radiance cubemap over several frames. Writing a uniform with an unchanged value also triggers it (measured: 15.15 ms against 14.58 ms static in the sky view at 3840 × 2160).

## Decision

1. **The sky is a shader of our own.** `shaders/sky/atmosphere.gdshader` computes single scattering (Rayleigh and Mie, exponential densities, a ray-marched transmittance) per pixel, in kilometers, with the ray-sphere roots written to keep 32-bit precision near the ground. It runs in Godot's half-resolution pass (`render_mode use_half_res_pass`, uniform `use_half_res`), which bounds its cost whatever the view, at the price of 5 ms in views with little sky; the sun and moon discs are added at full resolution and left out of the radiance cubemap.
2. **The atmosphere is a Resource with a CPU copy.** `Atmosphere` (`src/sky/atmosphere.gd`, data `data/sky/earth_atmosphere.tres`) holds the planet and the coefficients and repeats the shader's formulas in GDScript: the transmittance (the light's color), the phase functions and the single-scattering integral (tests and measurements). `shader_parameters()` lists the uniforms the Resource owns.
3. **A DayCycle node owns the clock.** `DayCycle` (`src/sky/day_cycle.gd`) turns latitude, day of the year and solar hour into the sun's direction (`SolarPosition`, `src/sky/solar_position.gd`), writes the light every frame with its color encoded by `linear_to_srgb()`, writes a sky uniform only when its value changes, and copies the Atmosphere into the material when it changes. It is not a `@tool` script, so the editor never writes a moved sun into the scene file.
4. **One light for the sun and the moon.** The moon is a full moon opposite the sun. The light "Sun" shows the sun while any of its disc is above the horizon and the moon afterward; both are faded by the visible fraction of their disc, so the switch happens at a near-zero brightness (measured jump 0.0043 in luminance). The presets of Lesson 18 apply to whichever body is shown, and no second shadowed light shares the atlas.
5. **Defaults reproduce the Lesson 18 sun.** Latitude 34° (Joshua Tree), day 274, 15.56 h put the sun 0.10° from the Lesson 18 Sun; the clock runs at 60 game seconds per real second.
6. **The skies to compare are materials in a list.** The scene root holds `sky_materials` (the atmosphere material, `data/sky/physical_sky_material.tres`, the Lesson 18 `ProceduralSkyMaterial`); F10 swaps `Environment.sky.sky_material`. The DayCycle writes the atmosphere material whether or not it is shown.
7. **Fog in three layers.** Exponential distance fog (Lesson 03) colored by the sky (`fog_aerial_perspective` 1), Godot's height fog, and volumetric fog with zero global density, so that only the `FogVolume` "HollowFog" (`shaders/sky/hollow_fog.gdshader`) adds fog.

## Consequences

- No Lesson 00–18 script, shader or scene changes. `test_18_light_presets.gd` hands its `run/main_scene` check to `test_19_day_cycle_scene.gd`.
- The light's color and the sky depend on the same Resource; editing `earth_atmosphere.tres` changes both, in the running game as well.
- The sky lacks multiple scattering: it is darker than `PhysicalSkyMaterial` near the zenith and goes black in deep twilight. The scene's material sets `sky_energy` 2 and a `night_radiance` of (0.024, 0.036, 0.072) as aesthetic stand-ins; Lesson 19 exercises E6 and E7 replace them with precomputed tables (transmittance, multiple scattering).
- The moon stands opposite the sun and is low in twilight. Without a floor the scene is darkest around 18:20 (start view mean (7, 7, 7) against (27, 27, 24) at midnight). The shader fades `night_radiance` in as the sun goes from +5.7° to −5.7°, so that it fills the twilight and leaves the day sky alone; the darkest time is then 18:00 with (14, 15, 16) against (32, 34, 34) at midnight.
- The light's color and the sky are in the same linear units: the sky shader reads `sun_color` and `moon_color` as written, the light receives them times the transmittance, sRGB-encoded.
- The presets' bias steps (decision 0018) were measured with the 27° sun; at low sun the same bias leaves more acne (Lesson 19 R2).
- A moving sun re-renders the radiance cubemap every frame; its cost is part of the "moving" rows of the measurement. With the clock stopped no uniform is written and the cubemap is rendered once (the "static" rows).
- The moon has no phases and no orbit of its own (exercise E5).
