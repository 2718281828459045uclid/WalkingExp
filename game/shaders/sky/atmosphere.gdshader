// atmosphere.gdshader - a sky drawn by single scattering in an exponential
// atmosphere (Lesson 19).
//
// How this file relates to the others:
//   data/sky/atmosphere_sky_material.tres   the ShaderMaterial that uses it
//   src/sky/atmosphere.gd                   the CPU copy of the same model
//                                           (Atmosphere.sky_radiance()) and
//                                           the owner of the planet's
//                                           parameters
//   src/sky/day_cycle.gd                    writes every uniform below:
//                                           Atmosphere.shader_parameters()
//                                           once, the sun and the moon each
//                                           frame
//
// ---------------------------------------------------------------- the idea
// A sky shader answers one question per direction: how much light arrives
// at the eye from that direction? Godot calls sky() once per pixel of the
// background, with EYEDIR the unit direction from the eye through the
// pixel, and also when it renders the sky into a cubemap (the radiance
// map that lights the scene from the sky, Lesson 18 section 3.3).
//
// Nothing in the sky glows by itself in daytime: the blue is sunlight that
// air molecules have turned toward the eye. Follow one view ray outward
// from the eye. At each point x on it:
//
//   1. Sunlight arrives at x, dimmed on its way down through the air above:
//      transmittance T(x, sun).
//   2. A small fraction of it is scattered toward the eye: per km of ray,
//      beta(h) * P(theta), where beta(h) is the scattering coefficient at
//      the height h of x (how much the air scatters) and P(theta) the phase
//      function (into which directions it scatters; theta is the angle
//      between the sunlight and the reversed view direction).
//   3. On its way back to the eye that light is dimmed again:
//      transmittance T(eye, x).
//
// Summing over the ray gives the single-scattering integral
//
//   L(view) = E_sun * integral over t of
//             T(eye, x(t)) * beta(h(t)) * P(theta) * T(x(t), sun) dt
//
// "Single" because light that scatters twice or more is left out (the
// sky's brightness is then too low near the horizon and in twilight,
// README section 3.4). The integral is summed with a fixed number of
// samples along the view ray (view_samples) and, for every one of them,
// a second sum along the ray toward the sun (light_samples).
//
// Two kinds of particles scatter, with different rules:
//   Rayleigh (molecules, much smaller than the wavelength): beta goes as
//     1 / lambda^4, so blue scatters 2.4 times as much as green; phase
//     function 3 / (16 pi) (1 + cos^2 theta), symmetric front to back.
//   Mie (aerosols: dust, water droplets, comparable to the wavelength):
//     beta about the same for every color (white haze); a phase function
//     with a narrow forward peak (the bright glow around the sun); some
//     absorption.
// Both thin out with height as exp(-h / H): H about 8 km for molecules,
// 1.2 km for aerosols (most of the haze lies low).
//
// Units: kilometers for lengths, per km for coefficients. Kilometers give
// numbers of readable size (6360, 8, 0.0135); they do not change the float
// precision, which is relative (see the note above sphere_exit()).
//
// Light units: Godot's DirectionalLight3D of energy e and color c lights a
// white Lambertian surface that faces it to the pixel value e * c. That
// surface's radiance is albedo * E / pi, so the light's irradiance in the
// same units is E = pi * e * c. The sky below uses that E, so that the sky
// and the sunlit ground are drawn in the same units (README P7).

shader_type sky;

// Q: What does use_half_res_pass do?
// A: Godot then calls sky() twice for the background: first for an image
//    of half the width and height (AT_HALF_RES_PASS true), then for every
//    screen pixel, where HALF_RES_COLOR holds the half-resolution result,
//    filtered. The scattering below is smooth across the sky, so computing
//    it for a quarter of the pixels and filtering loses little; the sun
//    and moon discs, which are sharp, are added in the full-resolution
//    pass. The uniform use_half_res switches the scheme off without
//    removing the render mode (the half-resolution pass then writes
//    black and costs little). README section 3.6 measures both.
render_mode use_half_res_pass;

// ---------------------------------------------------------- the planet
// Written by DayCycle from data/sky/earth_atmosphere.tres; the defaults
// here equal that file's values.
uniform float planet_radius_km = 6360.0;
uniform float atmosphere_height_km = 60.0;
// beta_R at sea level for red, green, blue (per km); 1 / lambda^4 apart.
uniform vec3 rayleigh_scattering = vec3(0.005778, 0.0135, 0.032959);
uniform float rayleigh_scale_height_km = 8.0;
uniform float mie_scattering = 0.004;
// Scattering plus absorption: scattering / single-scattering albedo.
uniform float mie_extinction = 0.004444;
uniform float mie_scale_height_km = 1.2;
uniform float mie_g = 0.8;
// 0 Henyey-Greenstein, 1 Cornette-Shanks.
uniform int mie_phase_model : hint_range(0, 1) = 0;
uniform float ground_albedo = 0.3;
uniform float observer_altitude_km = 0.0;

// ------------------------------------------------------ sun and moon
// Unit vectors TOWARD the sun and the moon, in world space (+y up).
uniform vec3 sun_direction = vec3(0.0, 1.0, 0.0);
// The DirectionalLight3D energy the sun would have above the atmosphere,
// and its color there.
uniform float sun_energy = 1.0;
// Linear colors above the atmosphere. They carry no source_color hint, so
// the shader reads them as written. DayCycle writes its sun_color and
// moon_color here unchanged; the DirectionalLight3D receives the same
// color times the transmittance toward the body, encoded as sRGB, because
// Godot decodes a light's color from sRGB (README section 3.5).
uniform vec3 sun_color = vec3(1.0);
uniform float sun_angular_radius = 0.004625; // 0.265 degrees
uniform vec3 moon_direction = vec3(0.0, -1.0, 0.0);
uniform float moon_energy = 0.0;
uniform vec3 moon_color = vec3(1.0);
uniform float moon_angular_radius = 0.0045;

// ------------------------------------------------------------ quality
uniform int view_samples : hint_range(1, 64) = 16;
uniform int light_samples : hint_range(1, 32) = 8;
// Radiance added in every direction above the horizon once the sun has
// set: a stand-in for starlight, airglow and the multiple scattering this
// model leaves out, so that the night sky (and the ambient light it gives)
// is not black. It fades in as the sun goes down (scattered_light()).
uniform vec3 night_radiance = vec3(0.0);
// Compute the scattering at half resolution (see the render mode above).
uniform bool use_half_res = true;
// Multiplies the scattered light. 1 is the physical single-scattering
// value. Light scattered twice or more, which this model leaves out,
// brightens the real sky (most near the horizon and in twilight); the
// scene's material raises sky_energy as an aesthetic stand-in for it
// (README section 3.4 measures the difference to PhysicalSkyMaterial).
uniform float sky_energy = 1.0;

// ----------------------------------------------------- phase functions
// A phase function p(cos theta) is a probability density over directions:
// its integral over the whole sphere is 1 (README P6). theta is the angle
// between where the light was going and where it goes after scattering.

float rayleigh_phase(float cos_theta) {
	return 3.0 / (16.0 * PI) * (1.0 + cos_theta * cos_theta);
}

// Henyey-Greenstein: one parameter g in (-1, 1), the mean of cos theta.
// g = 0 scatters the same amount everywhere (1 / 4 pi); g near 1 makes a
// narrow forward peak. Aerosols in clear air: g about 0.76-0.8.
float henyey_greenstein(float cos_theta, float g) {
	float denominator = 1.0 + g * g - 2.0 * g * cos_theta;
	return (1.0 - g * g) / (4.0 * PI * pow(denominator, 1.5));
}

// Cornette-Shanks: Henyey-Greenstein multiplied by a (1 + cos^2) factor
// and renormalized; it tends to the Rayleigh function as g goes to 0.
float cornette_shanks(float cos_theta, float g) {
	float denominator = (2.0 + g * g) * pow(1.0 + g * g - 2.0 * g * cos_theta, 1.5);
	return 3.0 / (8.0 * PI) * (1.0 - g * g) * (1.0 + cos_theta * cos_theta) / denominator;
}

float mie_phase(float cos_theta) {
	if (mie_phase_model == 1) {
		return cornette_shanks(cos_theta, mie_g);
	}
	return henyey_greenstein(cos_theta, mie_g);
}

// ------------------------------------------------------- ray and sphere
// A ray starts at distance r from the planet's center, with mu the cosine
// of its angle to the local vertical. The point at distance t along it lies
// at radius rho, where (law of cosines)
//     rho^2 = r^2 + 2 r mu t + t^2.
// Meeting a sphere of radius s means rho = s:  t^2 + 2 b t + c = 0 with
// b = r mu and c = r^2 - s^2. Roots: t = -b -+ sqrt(b^2 - c).
//
// Float precision: a GPU float holds about 7 decimal digits. r^2 is about
// 4e7 km^2, where neighboring floats lie 4 km^2 apart, and the c of an eye
// 2 m above the ground is 2 r * 0.002 = 25 km^2. Computed as r * r - s * s,
// c would land on a grid of 4 km^2 steps, 16 % of c, keeping about one
// significant digit. In meters every one of these numbers is 10^6 times
// larger, the spacing too, so the loss is the same: the remedy is the
// order of the operations, not the unit.
//   - c is computed as (r - s) * (r + s): the small difference first.
//   - the root that would subtract two numbers close to each other is rewritten
//     with the identity t1 * t2 = c (product of the roots).

// Distance from (r, mu) to the exit from the sphere of radius s (r <= s).
float sphere_exit(float r, float mu, float s) {
	float b = r * mu;
	float c = (r - s) * (r + s);
	float discriminant = max(b * b - c, 0.0);
	if (b > 0.0) {
		return -c / (b + sqrt(discriminant));
	}
	return -b + sqrt(discriminant);
}

// Distance from (r, mu) to the ground, or -1.0 when the ray misses it.
float ground_hit(float r, float mu) {
	float b = r * mu;
	float c = (r - planet_radius_km) * (r + planet_radius_km);
	float discriminant = b * b - c;
	if (mu >= 0.0 || discriminant < 0.0) {
		return -1.0;
	}
	return c / (-b + sqrt(discriminant));
}

// Height above the ground at distance t along (r, mu):
// rho - R = (rho^2 - R^2) / (rho + R), with rho^2 - R^2 = c + t (t + 2 b).
float height_along(float r, float mu, float t) {
	float R = planet_radius_km;
	float rho_sq_minus_r_sq = (r - R) * (r + R) + t * (t + 2.0 * r * mu);
	return rho_sq_minus_r_sq / (sqrt(R * R + rho_sq_minus_r_sq) + R);
}

// Extinction per km at height h, per color: Rayleigh scatters only; Mie
// scatters and absorbs.
vec3 extinction_at(float h) {
	return rayleigh_scattering * exp(-h / rayleigh_scale_height_km)
		+ vec3(mie_extinction * exp(-h / mie_scale_height_km));
}

// Optical depth from (r, mu) to the top of the atmosphere:
//     tau = integral of extinction(h(t)) dt
// by the midpoint rule with light_samples steps. Transmittance = exp(-tau)
// (Beer-Lambert: each km removes the same fraction of what is left).
// A ray that hits the ground first returns a huge tau: the point it
// starts from is in the planet's shadow.
vec3 optical_depth_to_space(float r, float mu) {
	if (ground_hit(r, mu) >= 0.0) {
		return vec3(1e9);
	}
	float ray_length = sphere_exit(r, mu, planet_radius_km + atmosphere_height_km);
	float dt = ray_length / float(light_samples);
	vec3 tau = vec3(0.0);
	for (int j = 0; j < light_samples; j++) {
		tau += extinction_at(height_along(r, mu, (float(j) + 0.5) * dt)) * dt;
	}
	return tau;
}

// ---------------------------------------------------- single scattering
// Radiance scattered toward the eye along `view`, per unit of irradiance
// arriving from direction `light`. The CPU copy is
// Atmosphere.sky_radiance(); the sample positions are the same.
vec3 single_scattering(vec3 view, vec3 light) {
	float R = planet_radius_km;
	float r = R + observer_altitude_km;
	float mu = clamp(view.y, -1.0, 1.0);
	float cos_theta = dot(view, light);
	float phase_r = rayleigh_phase(cos_theta);
	float phase_m = mie_phase(cos_theta);

	// The view ray ends at the ground or at the top of the atmosphere.
	float ground = ground_hit(r, mu);
	float ray_length = ground >= 0.0 ? ground : sphere_exit(r, mu, R + atmosphere_height_km);
	float dt = ray_length / float(view_samples);

	vec3 tau_view = vec3(0.0);   // optical depth from the eye so far
	vec3 radiance = vec3(0.0);
	for (int i = 0; i < view_samples; i++) {
		float t = (float(i) + 0.5) * dt;
		float h = height_along(r, mu, t);
		float density_r = exp(-h / rayleigh_scale_height_km);
		float density_m = exp(-h / mie_scale_height_km);
		vec3 extinction = rayleigh_scattering * density_r + vec3(mie_extinction * density_m);
		// Optical depth from the eye to the middle of this step: everything
		// before the step, plus half of the step itself.
		vec3 tau_eye = tau_view + extinction * (0.5 * dt);
		tau_view += extinction * dt;

		// Where is this sample, seen from the planet's center? The eye sits
		// at (0, r, 0); the sample's radius and its cosine toward the light
		// give the second ray, toward the sun.
		vec3 p = vec3(0.0, r, 0.0) + view * t;
		float rho = length(p);
		vec3 tau_sun = optical_depth_to_space(rho, dot(p, light) / rho);
		if (tau_sun.x > 1e8) {
			continue; // in the planet's shadow: no sunlight to scatter
		}
		vec3 transmittance = exp(-(tau_eye + tau_sun));
		vec3 scattering = rayleigh_scattering * (density_r * phase_r)
			+ vec3(mie_scattering * density_m * phase_m);
		radiance += transmittance * scattering * dt;
	}

	// A ray that meets the ground sees it lit by the sun: a Lambertian
	// surface of albedo ground_albedo, radiance albedo / pi * E * cos,
	// dimmed on the way to the eye.
	if (ground >= 0.0) {
		vec3 p = vec3(0.0, r, 0.0) + view * ground;
		vec3 normal = normalize(p);
		float cos_sun = dot(normal, light);
		if (cos_sun > 0.0) {
			vec3 tau = tau_view + optical_depth_to_space(R, cos_sun);
			radiance += exp(-tau) * (ground_albedo / PI * cos_sun);
		}
	}
	return radiance;
}

// Transmittance from the eye to space along `view` (for the discs).
vec3 view_transmittance(vec3 view) {
	float r = planet_radius_km + observer_altitude_km;
	vec3 tau = optical_depth_to_space(r, view.y);
	return exp(-tau);
}

// A disc of angular radius `radius` around `center` that delivers the
// irradiance `irradiance`: its radiance is irradiance / solid angle, with
// solid angle 2 pi (1 - cos radius) (Lesson 18 P4 b). The edge is
// smoothed over the outer tenth of the radius against aliasing.
vec3 disc(vec3 view, vec3 center, float radius, vec3 irradiance) {
	float angle = acos(clamp(dot(view, center), -1.0, 1.0));
	float coverage = 1.0 - smoothstep(0.9 * radius, 1.1 * radius, angle);
	if (coverage <= 0.0) {
		return vec3(0.0);
	}
	float solid_angle = TAU * (1.0 - cos(radius));
	return coverage * irradiance / solid_angle * view_transmittance(view);
}

// Everything except the discs: the night floor and the light of the sun
// and the moon scattered once.
vec3 scattered_light(vec3 view) {
	// Q: Why does the night floor fade with the sun's elevation?
	// A: In twilight the single scattering of sunlight falls toward zero
	//    while the moon still stands low, so the scene would be darker
	//    around 18:20 than at midnight (README section 3.5). The floor
	//    fills that gap. By day the same floor would tint the sky: at the
	//    scene's value it adds 0.07 to the blue of a noon zenith of 0.12.
	//    So it is weighted by 1 - smoothstep() of the sun's height: 0 above
	//    sin e = 0.1 (5.7 degrees), 1 below sin e = -0.1, one half at
	//    sunset. sun_direction is a uniform, so all pixels share the weight.
	float night = 1.0 - smoothstep(-0.1, 0.1, sun_direction.y);
	vec3 color = night * night_radiance * smoothstep(-0.05, 0.05, view.y);

	// Irradiance of each light above the atmosphere, in Godot's units.
	vec3 sun_irradiance = PI * sun_energy * sun_color;
	vec3 moon_irradiance = PI * moon_energy * moon_color;

	// Q: Why skip a light that is far below the horizon?
	// A: Its single scattering is then zero: every point a view ray can
	//    reach (up to 60 km high, up to 876 km away) lies in the planet's
	//    shadow once the light is more than 2 x 7.84 = 15.7 degrees below
	//    the horizon (README P9). Below sin(-14.5 degrees) = -0.25 what is
	//    left is under 1e-5 of the sun's irradiance per steradian
	//    (measured with Atmosphere.sky_radiance()). The test is on a
	//    uniform, so every pixel takes the same branch and the loop does
	//    not run at all.
	if (sun_direction.y > -0.25 && sun_energy > 0.0) {
		color += sky_energy * sun_irradiance * single_scattering(view, sun_direction);
	}
	if (moon_direction.y > -0.25 && moon_energy > 0.0) {
		color += sky_energy * moon_irradiance * single_scattering(view, moon_direction);
	}
	return color;
}

void sky() {
	vec3 view = normalize(EYEDIR);

	// Q: Which pass is this, and what does it compute?
	// A: Three cases.
	//    - The cubemap pass (the scene's ambient light and reflections):
	//      the scattering, without discs (see below).
	//    - The half-resolution pass: the scattering only, when use_half_res
	//      is on; black otherwise (the result is then not read).
	//    - The full-resolution pass: the half-resolution result, or the
	//      scattering computed here when use_half_res is off; then the
	//      discs.
	vec3 color = vec3(0.0);
	if (AT_HALF_RES_PASS) {
		if (use_half_res) {
			color = scattered_light(view);
		}
		COLOR = color;
	} else {
		if (use_half_res && !AT_CUBEMAP_PASS) {
			color = HALF_RES_COLOR.rgb;
		} else {
			color = scattered_light(view);
		}

		// Q: Why leave the discs out of the cubemap pass?
		// A: The cubemap becomes the scene's ambient light and reflections.
		//    The sun's direct light already comes from the
		//    DirectionalLight3D; a disc in the cubemap would add the sun a
		//    second time, as a bright speck in every glossy reflection.
		if (!AT_CUBEMAP_PASS && view.y > 0.0) {
			color += disc(view, sun_direction, sun_angular_radius, PI * sun_energy * sun_color);
			color += disc(view, moon_direction, moon_angular_radius, PI * moon_energy * moon_color);
		}
		COLOR = color;
	}
}
