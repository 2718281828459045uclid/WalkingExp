class_name Atmosphere
extends Resource
## Parameters of a planet's atmosphere, and a CPU copy of the light
## transport that shaders/sky/atmosphere.gdshader computes (Lesson 19).
##
## How this file relates to the others:
##   data/sky/earth_atmosphere.tres      the values the scene uses
##   src/sky/day_cycle.gd                copies shader_parameters() into the
##                                       sky material and colors the sun's
##                                       DirectionalLight3D with
##                                       transmittance_to_space()
##   shaders/sky/atmosphere.gdshader     the same model in GLSL, per pixel
##   tests/test_19_scattering.gd         phase functions, transmittance,
##                                       wavelength dependence
##
## Q: Why repeat shader math in GDScript?
## A: Two reasons. The sun's color on the ground is the transmittance along
##    one ray toward the sun: one number per frame, needed on the CPU to
##    set the light's color (a shader cannot write a node's property).
##    And the questions of this lesson ("does the phase function integrate
##    to 1?", "how many samples are enough?") are sums over thousands of
##    directions, which GDScript computes headless. The scalar geometry
##    (distance_to_exit(), distance_to_ground(), height_along()) runs in
##    64-bit floats; the per-channel sums are Vector3, whose components
##    are 32-bit floats, as on the GPU.
##    If you change a formula in atmosphere.gdshader, change its copy here.
##
## Units: lengths in kilometers, coefficients per kilometer, for numbers of
## readable size (6360, 8, 0.0135). The unit does not change the precision
## of a float, which is relative; the ray-sphere formulas keep their
## precision by the order of their operations (README section 3.3).
##
## Geometry: the planet is a sphere of radius R; the atmosphere ends at
## R + atmosphere_height. Because the planet is round and the density
## depends on height alone, a ray is described by two numbers (README P5):
##   r    its starting distance from the planet's center
##   mu   the cosine of its angle with the local vertical (1 straight up,
##        0 horizontal, negative downward)

# Every setter emits `changed`, so that the DayCycle copies the new values
# into the sky material while the game runs.

## Planet radius, km (Earth: 6360 in Bruneton and Neyret 2008).
@export var planet_radius_km: float = 6360.0:
	set(value):
		planet_radius_km = value
		emit_changed()
## Thickness of the atmosphere, km. Above it the density is zero.
@export var atmosphere_height_km: float = 60.0:
	set(value):
		atmosphere_height_km = value
		emit_changed()

@export_group("Rayleigh (molecules)")
## Wavelengths of the red, green and blue channels, nanometers.
@export var wavelengths_nm: Vector3 = Vector3(680.0, 550.0, 440.0):
	set(value):
		wavelengths_nm = value
		emit_changed()
## Rayleigh scattering coefficient at sea level for the green wavelength,
## per km. The other channels follow from the 1 / lambda^4 law
## (rayleigh_scattering()).
@export var rayleigh_scattering_green: float = 0.0135:
	set(value):
		rayleigh_scattering_green = value
		emit_changed()
## Height over which the molecules' density falls by the factor e, km.
@export var rayleigh_scale_height_km: float = 8.0:
	set(value):
		rayleigh_scale_height_km = value
		emit_changed()

@export_group("Mie (aerosols)")
## Mie scattering coefficient at sea level, per km, the same for all
## channels (aerosol particles are not much smaller than the wavelength).
@export var mie_scattering: float = 0.004:
	set(value):
		mie_scattering = value
		emit_changed()
## Fraction of the light an aerosol particle removes that it scatters
## (the rest it absorbs): extinction = scattering / albedo.
@export_range(0.01, 1.0) var mie_albedo: float = 0.9:
	set(value):
		mie_albedo = value
		emit_changed()
## Height over which the aerosols' density falls by the factor e, km.
@export var mie_scale_height_km: float = 1.2:
	set(value):
		mie_scale_height_km = value
		emit_changed()
## Asymmetry of the Mie phase function: 0 scatters the same amount in all
## directions, toward 1 more and more forward.
@export_range(-0.99, 0.99) var mie_g: float = 0.8:
	set(value):
		mie_g = value
		emit_changed()
## Which formula gives the Mie phase function.
@export var mie_phase: MiePhase = MiePhase.HENYEY_GREENSTEIN:
	set(value):
		mie_phase = value
		emit_changed()

@export_group("Ground and observer")
## Diffuse reflectance of the ground the sky shader draws below the
## horizon.
@export_range(0.0, 1.0) var ground_albedo: float = 0.3:
	set(value):
		ground_albedo = value
		emit_changed()
## Height of the eye above the planet's surface, km. The scene's y = 0
## sits at this height.
@export var observer_altitude_km: float = 0.0:
	set(value):
		observer_altitude_km = value
		emit_changed()

enum MiePhase {
	HENYEY_GREENSTEIN,  ## Henyey and Greenstein (1941)
	CORNETTE_SHANKS,    ## Cornette and Shanks (1992)
}


# ------------------------------------------------------------ coefficients --

## Q: Why does the sky scatter blue more than red?
## A: A molecule much smaller than the wavelength scatters in proportion to
##    1 / lambda^4 (Rayleigh). Relative to green (550 nm), blue at 440 nm
##    scatters (550 / 440)^4 = 2.44 times as much and red at 680 nm
##    (550 / 680)^4 = 0.43 times.
func rayleigh_scattering() -> Vector3:
	var g := wavelengths_nm.y
	return rayleigh_scattering_green * Vector3(
		pow(g / wavelengths_nm.x, 4.0),
		1.0,
		pow(g / wavelengths_nm.z, 4.0))


func mie_extinction() -> float:
	return mie_scattering / mie_albedo


func top_radius_km() -> float:
	return planet_radius_km + atmosphere_height_km


## Relative density at height h (km) above the ground: 1 at the ground,
## falling by e every scale height (the exponential atmosphere, README P4).
func rayleigh_density(h_km: float) -> float:
	return exp(-h_km / rayleigh_scale_height_km)


func mie_density(h_km: float) -> float:
	return exp(-h_km / mie_scale_height_km)


## Extinction coefficient (per km, per channel) at height h: the light
## lost per km to scattering out of the ray and to absorption. Molecules
## only scatter; aerosols also absorb.
func extinction_at(h_km: float) -> Vector3:
	return rayleigh_scattering() * rayleigh_density(h_km) + Vector3.ONE * mie_extinction() * mie_density(h_km)


# --------------------------------------------------------- phase functions --
# A phase function p(cos theta) gives the fraction of scattered light that
# leaves per steradian at angle theta from the original direction. Its
# integral over the sphere is 1 (README P6; tests/test_19_scattering.gd).

## Rayleigh: 3 / (16 pi) * (1 + cos^2 theta).
static func rayleigh_phase(cos_theta: float) -> float:
	return 3.0 / (16.0 * PI) * (1.0 + cos_theta * cos_theta)


## Henyey-Greenstein: (1 - g^2) / (4 pi (1 + g^2 - 2 g cos theta)^(3/2)).
static func henyey_greenstein(cos_theta: float, g: float) -> float:
	var denominator := 1.0 + g * g - 2.0 * g * cos_theta
	return (1.0 - g * g) / (4.0 * PI * pow(denominator, 1.5))


## Cornette-Shanks: Henyey-Greenstein reshaped toward Rayleigh's
## (1 + cos^2) at small g:
##   3 / (8 pi) * (1 - g^2) (1 + cos^2) / ((2 + g^2) (1 + g^2 - 2 g cos)^(3/2)).
static func cornette_shanks(cos_theta: float, g: float) -> float:
	var denominator := (2.0 + g * g) * pow(1.0 + g * g - 2.0 * g * cos_theta, 1.5)
	return 3.0 / (8.0 * PI) * (1.0 - g * g) * (1.0 + cos_theta * cos_theta) / denominator


func mie_phase_value(cos_theta: float) -> float:
	if mie_phase == MiePhase.CORNETTE_SHANKS:
		return cornette_shanks(cos_theta, mie_g)
	return henyey_greenstein(cos_theta, mie_g)


# ------------------------------------------------------------ ray geometry --

## Q: How far does a ray from radius r with direction cosine mu travel
##    before it leaves a sphere of radius s?
## A: A point at distance t along the ray lies at radius
##        rho(t)^2 = r^2 + 2 r mu t + t^2
##    (law of cosines). Setting rho = s gives t^2 + 2 b t + c = 0 with
##    b = r mu and c = r^2 - s^2, so t = -b +- sqrt(b^2 - c).
##    The exit is the larger root. When b > 0 the form -b + sqrt(...)
##    subtracts two numbers close to each other; the equivalent form
##    -c / (b + sqrt(b^2 - c)) does not (README section 3.3).
static func distance_to_exit(r: float, mu: float, s: float) -> float:
	var b := r * mu
	var c := (r - s) * (r + s)
	var discriminant := maxf(b * b - c, 0.0)
	if b > 0.0:
		return -c / (b + sqrt(discriminant))
	return -b + sqrt(discriminant)


## Q: Does a ray from radius r with direction cosine mu hit the ground,
##    and where?
## A: It hits when it points below the horizon of radius r, that is when
##    mu < 0 and b^2 - c >= 0 for the planet's sphere. The hit is the
##    smaller root, written as c / (-b + sqrt(b^2 - c)) to keep the
##    precision when the eye is close to the ground (c small).
##    Returns INF when the ray misses the ground.
static func distance_to_ground(r: float, mu: float, radius: float) -> float:
	var b := r * mu
	var c := (r - radius) * (r + radius)
	var discriminant := b * b - c
	if mu >= 0.0 or discriminant < 0.0:
		return INF
	return c / (-b + sqrt(discriminant))


## Height above the ground of the point at distance t along the ray (r, mu),
## from rho^2 - R^2 = c + t (t + 2 b), divided by rho + R, so that no large
## numbers are subtracted.
func height_along(r: float, mu: float, t: float) -> float:
	var radius := planet_radius_km
	var rho_sq_minus_r_sq := (r - radius) * (r + radius) + t * (t + 2.0 * r * mu)
	return rho_sq_minus_r_sq / (sqrt(radius * radius + rho_sq_minus_r_sq) + radius)


# ------------------------------------------------------------ transmittance --

## Q: What fraction of the light survives a path through the atmosphere?
## A: Along the path every km removes the fraction sigma(h) of what is
##    left, so the light obeys dL/dt = -sigma(h(t)) L, and
##        T = exp(-tau),  tau = integral of sigma(h(t)) dt
##    (Beer-Lambert). tau, the optical depth, is summed here by the
##    midpoint rule with `steps` equal steps, from the start of the ray to
##    the top of the atmosphere. A ray that meets the ground first returns
##    an optical depth of INF: no sunlight reaches the point along it
##    (the point lies in the planet's shadow).
func optical_depth_to_space(r: float, mu: float, steps: int) -> Vector3:
	if distance_to_ground(r, mu, planet_radius_km) < INF:
		return Vector3.INF
	var ray_length := distance_to_exit(r, mu, top_radius_km())
	var dt := ray_length / steps
	var tau := Vector3.ZERO
	for i in steps:
		tau += extinction_at(height_along(r, mu, (i + 0.5) * dt)) * dt
	return tau


## The transmittance from radius r along direction cosine mu to space,
## per channel (red, green, blue).
func transmittance_to_space(r: float, mu: float, steps: int = 64) -> Vector3:
	var tau := optical_depth_to_space(r, mu, steps)
	if tau.x == INF:
		return Vector3.ZERO
	return Vector3(exp(-tau.x), exp(-tau.y), exp(-tau.z))


## The fraction of a body's light that reaches the observer when the body
## stands at the given elevation (radians): the light color of the
## DirectionalLight3D, before the body's own color.
func transmittance_toward(elevation: float, steps: int = 64) -> Vector3:
	return transmittance_to_space(planet_radius_km + observer_altitude_km, sin(elevation), steps)


# --------------------------------------------------------- single scattering --

## Q: What does the sky shader compute for one pixel?
## A: The light scattered toward the eye once, by molecules and aerosols
##    along the view ray, of light that came straight from the sun
##    (single scattering, README section 3.4). For each of `view_steps`
##    points x on the view ray, at the middle of its step:
##        T(eye, x)                      transmittance back to the eye
##        T(x, sun)                      transmittance from the sun to x
##                                       (0 in the planet's shadow)
##        beta_R(h) P_R(theta) + beta_M(h) P_M(theta)
##                                       what fraction scatters toward
##                                       the eye, per km and per steradian
##    summed times the step length. A view ray that meets the ground adds
##    the ground's diffuse reflection of the sun at the hit point, seen
##    through T(eye, ground).
##    The result is radiance per unit of solar irradiance (per steradian):
##    multiply it by the sun's irradiance E to get the sky's radiance.
##    The shader uses the same sample positions, so with the same step
##    counts the two agree to float precision (README section 3.4).
func sky_radiance(view: Vector3, light: Vector3, view_steps: int, light_steps: int) -> Vector3:
	var radius := planet_radius_km
	var r := radius + observer_altitude_km
	var mu := clampf(view.y, -1.0, 1.0)
	var cos_theta := view.dot(light)
	var beta_r := rayleigh_scattering()
	var phase_r := rayleigh_phase(cos_theta)
	var phase_m := mie_phase_value(cos_theta)
	var ground := distance_to_ground(r, mu, radius)
	var ray_length := ground if ground < INF else distance_to_exit(r, mu, top_radius_km())
	var dt := ray_length / view_steps
	var tau_view := Vector3.ZERO
	var radiance := Vector3.ZERO
	for i in view_steps:
		var t := (i + 0.5) * dt
		var h := height_along(r, mu, t)
		var density_r := rayleigh_density(h)
		var density_m := mie_density(h)
		var extinction := beta_r * density_r + Vector3.ONE * mie_extinction() * density_m
		# Optical depth from the eye to the middle of this step.
		var tau_eye := tau_view + extinction * (0.5 * dt)
		tau_view += extinction * dt
		var tau_sun := _light_optical_depth(r, view, t, light, light_steps)
		if tau_sun.x == INF:
			continue
		var tau := tau_eye + tau_sun
		var transmittance := Vector3(exp(-tau.x), exp(-tau.y), exp(-tau.z))
		var scattering := beta_r * (density_r * phase_r) + Vector3.ONE * (mie_scattering * density_m * phase_m)
		radiance += transmittance * scattering * dt
	if ground < INF:
		radiance += _ground_radiance(r, view, ground, light, tau_view, light_steps)
	return radiance


## Optical depth from the point at distance t along the view ray to space,
## toward the light. The point's own (r, mu) toward the light follow from
## its position in a frame centered on the planet, with the eye at (0, r, 0).
func _light_optical_depth(r: float, view: Vector3, t: float, light: Vector3, steps: int) -> Vector3:
	var p := Vector3(0.0, r, 0.0) + view * t
	var rho := p.length()
	return optical_depth_to_space(rho, p.dot(light) / rho, steps)


## The ground at the end of the view ray reflects the sun as a Lambertian
## (diffuse) surface:
## L = albedo / pi * E * cos(sun angle) * T(ground, sun), seen through
## T(eye, ground). Per unit E.
func _ground_radiance(r: float, view: Vector3, t: float, light: Vector3, tau_view: Vector3, steps: int) -> Vector3:
	var p := Vector3(0.0, r, 0.0) + view * t
	var normal := p.normalized()
	var cos_sun := normal.dot(light)
	if cos_sun <= 0.0:
		return Vector3.ZERO
	var tau := tau_view + optical_depth_to_space(planet_radius_km, cos_sun, steps)
	var transmittance := Vector3(exp(-tau.x), exp(-tau.y), exp(-tau.z))
	return transmittance * (ground_albedo / PI * cos_sun)


# ------------------------------------------------------------------ shader --

## The uniforms of shaders/sky/atmosphere.gdshader that this Resource
## owns, by name. The DayCycle writes them into the sky material.
func shader_parameters() -> Dictionary:
	return {
		"planet_radius_km": planet_radius_km,
		"atmosphere_height_km": atmosphere_height_km,
		"rayleigh_scattering": rayleigh_scattering(),
		"rayleigh_scale_height_km": rayleigh_scale_height_km,
		"mie_scattering": mie_scattering,
		"mie_extinction": mie_extinction(),
		"mie_scale_height_km": mie_scale_height_km,
		"mie_g": mie_g,
		"mie_phase_model": int(mie_phase),
		"ground_albedo": ground_albedo,
		"observer_altitude_km": observer_altitude_km,
	}
