// The snow's surface (V4's "photoreal" study, the V3 descents, then all of Seattle in task V10).
// scripts/snow_surface.gd splices it into a copy of Terrain3D's generated shader, ahead of fragment(), and appends
// snow_light.gdshaderinc after it. The terrain's own height, colour-map and texture code stays as generated.
// Another shader can have the same snow: include this file before its fragment(), write the four varyings there, and
// include snow_light.gdshaderinc after it.
//
// What a snowpack does that a white Lambert plane doesn't, and what stands in for it here:
//   - light enters, scatters and leaves a few centimetres away, losing red on the way (ice absorbs red:
//     Warren 1982, "Optical properties of snow"): a wrapped diffuse term whose terminator and penumbra
//     are tinted blue;
//   - the surface is grains and wind ripples: two octaves of procedural normal, each faded out before it
//     falls under two pixels;
//   - single crystals mirror the sun: glints from a hashed grid of facets whose cell grows with the
//     pixel's footprint, so they neither swim nor vanish as the ground recedes;
//   - grazing light scatters forward: a broad sheen toward the light at low view angles.

uniform float pr_glint = 1.0;      // glint strength; 0 turns them off
uniform float pr_micro = 1.0;      // micro-normal strength
uniform vec3 pr_sss : source_color = vec3(0.55, 0.78, 1.0);
uniform float pr_everywhere = 0.0; // 1 dresses every pixel whatever its colour, as the V3 descents did
uniform float pr_snow_scale = 1.0; // multiplies the whole snow; 0 leaves the built ground, to repeat the mask-at-0 check

varying vec3 pr_wpos;        // world position, metres
varying float pr_footprint;  // the pixel's size on the ground, metres
varying float pr_snow;       // snow_mask: 1 on snow, 0 on ground that keeps its own look
varying float pr_specular;   // fragment()'s SPECULAR, which light() can't read

// snow_mask: how much of the ground is snow, from Terrain3D's colour map (linear, before the texture and macro
// variation). Snow is bright in every channel and no warmer than grey. The exporters' colours
// (pipeline/50_export_engine.py, pipeline/r50_export.py and the landmarks' ground_paint):
//   1: SNOW, both GROOMED, and BARE. BARE is snow under leafless crowns, greyed by their twigs from afar, so it takes the
//      snow's grain and light and keeps its grey from the colour map.
//   0: too dark for snow: both CANOPY, ROCK, ROAD, the brick, granite, dirt, dock and fountain-liner paints;
//      too warm for snow: SHORE and the Quad's fallen petals.
// A vertex between two colours blends, so the snow thins out over the 2 m to its edge.
// game/tools/test_snow.gd evaluates this return line against every one of those colours; keep it one expression of c.
float pr_snow_mask(vec3 c) {
	return smoothstep(0.38, 0.52, min(c.r, min(c.g, c.b))) * (1.0 - smoothstep(0.08, 0.20, 1.0 - c.b / max(c.r, 0.001)));
}

// Integer hashes of lattice points: the map is 20 km across, and a float hash of coordinates that large
// bands (it showed as corduroy across the snow).
float pr_h21(vec2 p) {
	uvec2 q = uvec2(ivec2(floor(p)));
	uint h = q.x * 1597334677u ^ q.y * 3812015801u;
	h = (h ^ (h >> 16u)) * 2246822519u;
	h ^= h >> 13u;
	return float(h >> 8u) * (1.0 / 16777216.0);
}

vec3 pr_h33(vec3 p) {
	uvec3 q = uvec3(ivec3(floor(p)));
	uint h = q.x * 1597334677u ^ q.y * 3812015801u ^ q.z * 2798796415u;
	h = (h ^ (h >> 16u)) * 2246822519u;
	h ^= h >> 13u;
	uvec3 r = h * uvec3(1u, 747796405u, 2891336453u);
	r ^= r >> 15u;
	return vec3(r >> 8u) * (1.0 / 16777216.0);
}

// Value noise and its gradient (xy = d/dx, d/dy; z = value).
vec3 pr_noised(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	vec2 du = 6.0 * f * (1.0 - f);
	float a = pr_h21(i);
	float b = pr_h21(i + vec2(1.0, 0.0));
	float c = pr_h21(i + vec2(0.0, 1.0));
	float d = pr_h21(i + vec2(1.0, 1.0));
	return vec3(du * (vec2(b - a, c - a) + (a - b - c + d) * u.yx), a + (b - a) * u.x + (c - a) * u.y + (a - b - c + d) * u.x * u.y);
}

// World-space tilt of the snow's normal at wp for a pixel footprint (metres).
vec3 pr_snow_bump(vec3 wp, float footprint) {
	float ripple = clamp(1.0 - footprint / 0.35, 0.0, 1.0);
	float grain = clamp(1.0 - footprint / 0.03, 0.0, 1.0);
	// Wind ripples run across the wind: stretch the noise along x.
	vec2 g1 = pr_noised(wp.xz * vec2(0.45, 1.1)).xy * vec2(0.45, 1.1);
	vec2 g2 = pr_noised(wp.xz * 31.0).xy;
	vec2 g3 = pr_noised(wp.xz * 5.7 + 13.0).xy;
	vec2 g = g1 * 0.03 * ripple + g3 * 0.03 * ripple + g2 * 0.22 * grain;
	return vec3(g.x, 0.0, g.y) * pr_micro;
}

// Glints: the share of crystal facets in this pixel that mirror the light to the eye.
float pr_glints(vec3 wp, vec3 n, vec3 h, float footprint) {
	const float CELL = 0.009;   // a facet, metres
	float lvl = log2(max(footprint * 1.0 / CELL, 1.0));
	float l0 = floor(lvl);
	float fr = lvl - l0;
	float g = 0.0;
	for (int i = 0; i < 2; i++) {
		float cs = CELL * exp2(l0 + float(i));
		vec3 r = pr_h33(floor(wp / cs) + float(i) * 17.0);
		vec3 facet = normalize(n + (r * 2.0 - 1.0) * 0.85);
		float s = smoothstep(0.9955, 0.9993, dot(facet, h));
		g += s * (i == 0 ? 1.0 - fr : fr);
	}
	// Past a few metres a pixel holds many crystals: fewer, dimmer sparks.
	return g / (1.0 + footprint * 25.0);
}

// World-anchored broken wind ridges give the eye a moving reference in shade.
// Fade fine grains first to avoid sparkling bands at grazing angles.
vec3 pr_wind_snow(vec2 p, float pixel) {
	vec2 wind = vec2(dot(p, vec2(0.8,-0.6)), dot(p, vec2(0.6,0.8)));
	float swell = pr_noised(wind * vec2(0.42,0.73)).z;
	vec3 ridge = pr_noised(wind * vec2(0.95,5.2) + vec2(0.0,2.7*swell));
	float flecks = pr_noised(p * 15.0).z - 0.5;
	float drift = (swell-0.5) * 0.19 * (1.0-smoothstep(0.09,0.52,pixel));
	drift += (ridge.z-0.5 + ridge.y*0.31) * 0.14 * (1.0-smoothstep(0.025,0.13,pixel));
	drift += flecks * 0.15 * (1.0-smoothstep(0.008,0.052,pixel));
	return vec3(1.0) + drift * vec3(1.1,1.0,0.72);
}
