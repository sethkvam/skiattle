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
//   - the surface is worked by the wind and grained close to: two made surfaces (pipeline/59_surfaces.py), one 14 m
//     across laid twice at sizes and turns that never line up, one 1.4 m across under the rider;
//   - single crystals mirror the sun: glints from a hashed grid of facets whose cell grows with the
//     pixel's footprint, so they neither swim nor vanish as the ground recedes;
//   - grazing light scatters forward: a broad sheen toward the light at low view angles.

#include "res://shaders/surface.gdshaderinc"

uniform float pr_glint = 1.0;      // glint strength; 0 turns them off
uniform float pr_micro = 1.0;      // strength of the snow's own shape
uniform vec3 pr_sss : source_color = vec3(0.84, 0.93, 1.0);
uniform float pr_everywhere = 0.0; // 1 dresses every pixel whatever its colour, as the V3 descents did
uniform float pr_snow_scale = 1.0; // multiplies the whole snow; 0 leaves the built ground, to repeat the mask-at-0 check

uniform vec2 pr_woods_m = vec2(700.0, 2000.0);  // over these distances the ground under a wood comes to be painted as the wood is seen from afar, for the trees that aren't drawn
uniform float pr_crags = 0.0;      // 1 where the exporter paints steep ground as rock (the ski areas' ROCK)

varying vec3 pr_wpos;        // world position, metres
varying float pr_footprint;  // the pixel's size on the ground, metres
varying float pr_snow;       // snow_mask: 1 on snow, 0 on ground that keeps its own look
varying float pr_specular;   // fragment()'s SPECULAR, which light() can't read
varying vec3 pr_crisp;       // the share of the snow's relief that only the sun and the lamps show, before the camera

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

// The snow's own shape at p (metres), from its two made surfaces: xy the slope along x and z, z how high it stands over
// what is round it, -1 to 1. A normal map's mips fade each out as it falls under a pixel.
vec3 pr_snow_form(vec2 p) {
	const mat2 TURN_A = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
	const mat2 TURN_B = mat2(vec2(0.391, -0.920), vec2(0.920, 0.391));
	vec3 near = surface_lean(TURN_A * p, SNOW_WIND);
	vec3 wide = surface_lean(TURN_B * p * 0.31 + 4.7, SNOW_WIND);
	vec3 close = surface_lean(p, SNOW_CLOSE);
	// Out of each texture's frame into the world's: right is +x of it, up is -z.
	vec2 g = transpose(TURN_A) * vec2(near.x, -near.y) + transpose(TURN_B) * vec2(wide.x, -wide.y) * 0.9 + vec2(close.x, -close.y) * 0.55;
	return vec3(g, (near.z - 0.5) * 1.1 + (wide.z - 0.5) * 0.8 + (close.z - 0.5) * 0.5);
}

// Glints: how brightly the crystal facets in this pixel mirror the light to the eye. A flash is a point: its cell is a
// pixel or two wide at any distance, and most are faint for each one that is not.
float pr_glints(vec3 wp, vec3 n, vec3 h, float footprint) {
	const float CELL = 0.0025;   // a facet, metres
	float lvl = log2(max(footprint * 1.4 / CELL, 1.0));
	float l0 = floor(lvl);
	float fr = lvl - l0;
	float g = 0.0;
	for (int i = 0; i < 2; i++) {
		float cs = CELL * exp2(l0 + float(i));
		vec3 cell = floor(wp / cs);
		vec3 r = pr_h33(cell + float(i) * 17.0);
		vec3 facet = normalize(n + (r * 2.0 - 1.0) * 0.8);
		float s = smoothstep(0.9982, 0.9998, dot(facet, h));
		vec3 off = (wp / cs - cell) - 0.5;
		s *= smoothstep(0.75, 0.15, length(off)) * mix(0.08, 1.0, pow(fract(r.x * 91.7 + r.z * 37.3), 5.0));
		g += s * (i == 0 ? 1.0 - fr : fr);
	}
	// Past a few metres a pixel holds many crystals, whose flashes even out into the sheen.
	return g * smoothstep(0.045, 0.006, footprint);
}

// How the snow's shape shades it: hollows hold a little blue shadow and crests catch the light, which gives the eye a
// reference that moves even where no sun falls.
vec3 pr_wind_snow(float height) {
	float sunless = 1.0 - smoothstep(0.1, 1.2, sunshine.g / max(skylight.g, 1e-4));
	return vec3(1.0) + clamp(height, -0.6, 0.6) * mix(vec3(0.34, 0.30, 0.22), vec3(0.50, 0.46, 0.40), sunless);
}

// How much of the snow's relief the sky lights it by: skylight goes into the pack and comes out centimetres away, which smooths
// over what is smaller. fragment() puts this share in NORMAL and the rest in pr_crisp, for light().
const float PR_SKY_RELIEF = 0.4;

// The snow the exporters paint (their SNOW), linear.
const vec3 PR_SNOW = vec3(0.838, 0.880, 0.939);
// The mean of textures/snow_albedo.png, the picture of snow the terrain lays over that paint, linear.
const vec3 PR_PHOTO = vec3(0.846, 0.879, 0.929);

// The ground under evergreens. The exporters paint it the green of the crowns, for where the trees themselves are no
// longer drawn; under trees that are, it is snow with the needles they drop on it. Only that green stands over the mean of
// the red and the blue, and it still does a sixth of the way into its blend with snow.
float pr_under_crowns(vec3 c) {
	return smoothstep(-0.006, 0.012, c.g - 0.5 * (c.r + c.b)) * smoothstep(1.0, 1.03, c.g / max(c.r, 0.001));
}

// What to multiply snow of colour c by to bring it most of the way to fresh snow. From afar the runs are painted darker and
// the ground under bare crowns greyer, so that they read as such; from close to, a groomed run is as white as the rest.
vec3 pr_fresh(vec3 c) {
	return mix(vec3(1.0), PR_SNOW / max(c, vec3(0.2)), 0.72);
}

// How much of a patch of ground is painted as wood (x) and as snow under bare crowns (y), from the mean colour of the patch:
// the exporters' SNOW, CANOPY and BARE differ in how far green stands over the other two and in how far red stands over blue.
// SHORE is warmer than any of them. The ski areas' darker CANOPY is the one green they paint.
vec2 pr_cover(vec3 c) {
	float green = c.g - 0.5 * (c.r + c.b) + 0.0085;
	float warm = c.r - c.b + 0.101;
	if (pr_crags > 0.5) {
		return vec2(clamp(green / 0.046, 0.0, 1.0), 0.0);
	}
	float shore = smoothstep(0.09, 0.16, 1.0 - c.b / max(c.r, 0.001));
	return clamp(vec2(12.58 * green - 1.35 * warm, (7.87 * warm - 6.74 * green) * (1.0 - shore)), 0.0, 1.0);
}

// The ground seen from so far off that a crown is a few pixels, at p: a wood of snowy firs is dark, with the snow on it in
// clumps, and bare crowns are a brown haze over the white. `ground` is its colour without either, `cover` pr_cover() of the
// patch round p, whose edge the crowns break up, and `px` a pixel's size on the ground, metres. w is how much of it is snow.
vec4 pr_far_ground(vec3 ground, vec2 cover, vec2 p, float px) {
	float crowns = mix(surface_noise(p / 7.0), 0.5, smoothstep(3.0, 9.0, px)) - 0.5;
	float groves = mix(surface_noise(p / 23.0), 0.5, smoothstep(10.0, 30.0, px)) - 0.5;
	float stands = surface_noise(p / 60.0) - 0.5;
	vec2 rim = smoothstep(0.0, 0.3, cover) * smoothstep(0.0, 0.3, 1.0 - cover);
	cover = smoothstep(vec2(0.30, 0.20), vec2(0.70, 0.80), cover + (groves * 0.8 + crowns * 0.7) * rim);
	vec3 wood = mix(vec3(0.020, 0.033, 0.030), PR_SNOW, clamp(0.045 + crowns * 0.17 + stands * 0.06 + groves * 0.06, 0.004, 0.5));
	float haze = clamp(0.42 + crowns * 0.55 + groves * 0.35 + stands * 0.25, 0.05, 0.85) * cover.y;
	return vec4(mix(mix(ground, vec3(0.200, 0.172, 0.155), haze), wood, cover.x), 1.0 - max(haze, cover.x * 0.9));
}

// Bare rock on a steep face, seen at w from the side `n` faces: xyz its colour, w how much of it stands out of the snow,
// which lies in its beds and gullies. `lean` is how far its surface leans along x, y and z. `level` is how level the ground's own
// triangle is, whatever its smoothed normal says: at the foot of a bank it lies nearly flat, and is seen from above.
vec4 pr_crag_from(bool above, vec3 w, vec3 n, out vec3 lean) {
	bool by_x = abs(n.x) > abs(n.z);
	vec2 on = above ? w.xz : vec2(by_x ? w.z : w.x, w.y);
	float dip = on.y + on.x * 0.18 + (surface_noise(on / 11.0) - 0.5) * 9.0;
	float beds = surface_noise(vec2(on.x / 19.0, dip / 2.6)) * 0.55 + surface_noise(vec2(on.x / 5.0, dip / 0.9) + 7.0) * 0.45;
	float masses = surface_noise(on / 23.0) * 0.6 + surface_noise(w.xz / 8.0) * 0.4;
	vec3 form = surface_lean(on, ROCK);
	vec3 wide = surface_lean(on * 0.23 + 3.0, ROCK);
	vec2 g = form.xy * 0.8 + wide.xy * 0.8;
	lean = above ? vec3(g.x, 0.0, g.y) : (by_x ? vec3(0.0, g.y, g.x) : vec3(g.x, g.y, 0.0));
	vec3 stone = vec3(0.120, 0.112, 0.105) * surface_ratio(on, ROCK) * mix(vec3(1.0), surface_ratio(on * 0.23 + 3.0, ROCK), 0.7) * mix(0.65, 1.25, beds);
	return vec4(stone, beds * 0.55 + masses * 0.45 + wide.y * 0.12);
}

vec4 pr_crag(vec3 w, vec3 n, float level, out vec3 lean) {
	float above = smoothstep(0.70, 0.86, level);
	vec4 rock = vec4(0.0);
	lean = vec3(0.0);
	vec3 its;
	if (above < 1.0) {
		rock = pr_crag_from(false, w, n, lean) * (1.0 - above);
		lean *= 1.0 - above;
	}
	if (above > 0.0) {
		rock += pr_crag_from(true, w, n, its) * above;
		lean += its * above;
	}
	rock.w = smoothstep(0.40, 0.52, rock.w);
	return rock;
}

// How far c is on its way from snow to the ski areas' ROCK, the only grey of theirs that is warmer than it is blue.
float pr_rocky(vec3 c) {
	return smoothstep(0.004, 0.018, c.r - 0.9 * c.b) * (1.0 - pr_under_crowns(c));
}

// How far c is on its way from snow to the exporters' brick paving (RS_BRICK, QUAD_PATH, BRICK_PAVERS), which stands out
// by how much redder than green it is. Their petals are red over a blue that beats the green, and SHORE's green keeps up.
float pr_paving(vec3 c) {
	float red = c.r - c.g;
	return clamp((red + 0.042) / 0.19, 0.0, 1.0) * step(c.g - c.b, 0.9 * red) * (1.0 - smoothstep(-0.03, 0.03, min(c.r, c.b) - c.g + 0.6 * max(c.g - 0.5, 0.0) - 0.02));
}

// Swept brick at p under windblown snow: xyz its colour, w how much of it shows, by `t`, how far the paint is on its way
// to brick. The paint changes over 2 m; the snow on it ends at a line.
vec4 pr_brick(vec2 p, vec3 paint, float t, float height, out vec2 lean) {
	vec2 on = mat2(vec2(0.72, 0.69), vec2(-0.69, 0.72)) * p * 1.35;
	float drifts = surface_noise(p * vec2(0.16, 0.24) + 31.0) * 0.50 + surface_noise(p * 0.7 + 5.0) * 0.28 + surface_noise(p * 2.9) * 0.14 + surface_noise(p * 11.0) * 0.08;
	float shows = smoothstep(0.0, 0.10, t + (drifts - 0.5) * 1.5 - height * 0.16 - 1.08);
	vec3 form = surface_lean(on, BRICK);
	lean = form.xy * 0.8;
	// Snow keeps in the joints, which lie low.
	float worn = 0.75 + 0.5 * surface_noise(p * 0.9 + 77.0);
	vec3 brick = paint * surface_ratio(on, BRICK) * worn * 0.72;
	return vec4(mix(brick, PR_SNOW * 0.8, smoothstep(0.52, 0.80, surface_noise(p * 5.0) * 0.6 + surface_noise(p * 19.0) * 0.4) * 0.6), shows);
}

// How far c is on its way from snow, GROOMED or not, to the ski areas' ROAD (x), as far as it is on that way at all (y): their
// ROCK is warmer and their CANOPY greener.
vec2 pr_road(vec3 c) {
	float sure = smoothstep(0.030, 0.010, max(1.115 * c.r - c.b, 0.0) + max(c.g - 0.5 * (c.r + c.b), 0.0) * 2.0);
	return vec2(clamp((0.72 - c.g) / 0.51, 0.0, 1.0) * sure, sure);
}

// A ploughed mountain road at p: packed snow, worn to the asphalt here and there. w is how much of the asphalt shows.
vec4 pr_ploughed(vec2 p, float px) {
	float crumbs = surface_crumble(p * 2.6 + 3.0, px * 2.6);
	float worn = surface_noise(p * 0.21 + 11.0) * 0.38 + surface_noise(p * 0.83 + 3.0) * 0.24 + crumbs * 0.38;
	float shows = smoothstep(0.555, 0.60 + min(px * 2.0, 0.05), worn);
	float grit = surface_crumble(p * 41.0, px * 41.0);
	vec3 packed = vec3(0.50, 0.53, 0.57) * (0.80 + 0.24 * surface_noise(p * 1.9 + 40.0) + 0.16 * crumbs);
	vec3 asphalt = mix(vec3(0.085, 0.086, 0.090) * (0.45 + 1.1 * grit), vec3(0.42, 0.45, 0.49), smoothstep(0.52, 0.62, grit + crumbs * 0.3 - 0.12) * 0.55);
	return vec4(mix(packed, asphalt, shows * 0.9), shows);
}

// Cherry petals on the snow at p: how much of a pixel `px` metres wide they cover, by `t`, how thick the paint is.
float pr_petals(vec2 p, float t, float px) {
	float thick = t * (0.35 + 0.65 * surface_noise(p * 0.45 + 3.0));
	float each = 0.0;
	for (int i = 0; i < 2; i++) {
		vec2 q = p / 0.042 + float(i) * 13.7;
		vec2 cell = floor(q);
		vec2 seat = vec2(surface_hash(cell + 3.0), surface_hash(cell + 91.0)) * 0.6 + 0.2;
		vec2 off = fract(q) - seat;
		off.x *= 1.0 + surface_hash(cell + 17.0);
		each = max(each, step(surface_hash(cell + 41.0), thick * 0.75) * smoothstep(0.24, 0.16, length(off)));
	}
	return mix(each, thick * 0.22, smoothstep(0.008, 0.03, px));
}

// x how much of the forest floor shows through the snow at p, y the light and dark of it.
vec2 pr_litter(vec2 p, float height) {
	float patch_ = surface_noise(p * 0.33) * 0.55 + surface_noise(p * 1.1 + 9.0) * 0.45;
	float bits = surface_noise(p * 7.0) * 0.5 + surface_noise(p * 23.0) * 0.5;
	return vec2(smoothstep(0.62, 0.80, patch_ + (bits - 0.5) * 0.5 - height * 0.25), bits);
}
