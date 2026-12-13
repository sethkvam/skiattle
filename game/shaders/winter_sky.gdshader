// Seattle's blue hour (scripts/city_light.gd, task V6, and the V3 study, v3/winter.gd): the sky a quarter of an hour
// after sunset. Godot's PhysicalSkyMaterial goes black as the sun passes the horizon (it has no multiple scattering
// and no ozone, which is what keeps the twilight zenith blue: Hulburt 1953), so this paints the twilight's known
// structure instead: the orange-to-yellow arch over the sunset, deep blue overhead, and opposite the sun the pink
// Belt of Venus over the grey-blue band of the Earth's shadow.
shader_type sky;

uniform vec3 sunset_dir = vec3(-0.9, 0.0, 0.4);   // horizontal, toward where the sun went down
uniform float energy = 1.0;
uniform vec3 ground : source_color = vec3(0.10, 0.13, 0.20);

void sky() {
	vec3 d = normalize(EYEDIR);
	float el = d.y;
	float toward = dot(normalize(d.xz + vec2(1e-5)), normalize(sunset_dir.xz)) * 0.5 + 0.5;
	float arch = pow(toward, 3.0);
	vec3 zenith = vec3(0.020, 0.045, 0.135);
	vec3 high = vec3(0.045, 0.10, 0.26);
	vec3 col = mix(high, zenith, smoothstep(0.0, 0.9, el));
	// The arch: orange at the horizon, yellow then green-white above it, narrow in elevation.
	vec3 glow_low = vec3(1.25, 0.40, 0.09);
	vec3 glow_high = vec3(0.60, 0.52, 0.34);
	float band = exp(-max(el, 0.0) * 9.0);
	float band_wide = exp(-max(el, 0.0) * 3.2);
	col = mix(col, glow_high, band_wide * arch * 0.75);
	col = mix(col, glow_low, band * arch);
	// Opposite: the Earth's shadow up to about 4 degrees, the Belt of Venus above it.
	float anti = pow(1.0 - toward, 2.0);
	vec3 belt = vec3(0.30, 0.17, 0.24);
	vec3 shadow = vec3(0.055, 0.075, 0.15);
	float belt_w = exp(-pow(abs(el - 0.13) / 0.09, 2.0));
	col = mix(col, belt, belt_w * anti * 0.8);
	col = mix(col, shadow, (1.0 - smoothstep(0.02, 0.09, el)) * anti);
	// Haze brightens the last degree all round.
	col = mix(col, col * 1.25 + vec3(0.02, 0.025, 0.035), exp(-max(el, 0.0) * 25.0) * 0.5);
	if (el < 0.0) {
		col = mix(col, ground, 1.0 - smoothstep(-0.04, 0.0, el));
	}
	// Keep a peach band visible from Kerry Park, looking away from sunset.
	// Leave the sky's radiance map alone so shady streets stay cool.
	if (!AT_CUBEMAP_PASS) {
		float edge = 1.0 - smoothstep(0.01, 0.16, abs(el));
		col = mix(col, vec3(1.95, 0.69, 0.38), edge * 0.88);
	}
	COLOR = col * energy;
}
