// The ski areas' plain buildings (scripts/lodges.gd, task V19): boarded walls on a stone foot, with windows in rows, a door,
// and snow on every ledge; boards for the eaves; and the snow on the roof. The mesh says which is which in COLOR.a, and
// where on its wall a point is, in metres: UV from the wall's left end and the lowest ground, UV2 how long and high it is.
shader_type spatial;
#include "res://shaders/surface.gdshaderinc"

const float BOARD_M = 0.24;
const float FOOT_M = 0.75;
const float STOREY_M = 3.0;
const float BAY_M = 3.1;
const vec2 WINDOW_M = vec2(1.25, 1.30);
const float SILL_M = 1.75;     // over the lowest ground, so that a metre of snow leaves it clear
const vec2 DOOR_M = vec2(1.05, 2.15);

varying vec3 at;
varying vec3 facing;
varying flat float wall_id;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	facing = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	wall_id = fract(UV2.x * 7.31 + UV2.y * 3.17 + dot(NORMAL.xz, vec2(0.37, 0.71)));
}

vec3 from_srgb(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c));
}

// Inside a rectangle round `c`, `half_` across: below zero, metres.
float box(vec2 p, vec2 c, vec2 half_) {
	vec2 d = abs(p - c) - half_;
	return max(d.x, d.y);
}

void fragment() {
	vec3 base;
	vec3 n = NORMAL;
	float rough = 0.8;
	float spec = 0.4;
	float shade = 1.0;
	vec3 wn = normalize(facing);
	const vec3 WHITE = vec3(0.86, 0.885, 0.93);
	if (COLOR.a < 0.25) {
		base = WHITE;
		rough = 0.72;
		// The same snow as the ground's, laid from the three sides in the share each faces, so a steep roof has it undrawn.
		vec3 share = pow(abs(wn), vec3(3.0)) + 1e-4;
		share /= share.x + share.y + share.z;
		vec3 top = surface_snow(at.xz);
		vec3 east = surface_snow(at.zy);
		vec3 south = surface_snow(at.xy);
		vec3 lean = vec3(top.x, 0.0, top.y) * share.y + vec3(0.0, east.y, east.x) * share.x + vec3(south.x, south.y, 0.0) * share.z;
		n = normalize(NORMAL + (VIEW_MATRIX * vec4(lean * 0.9, 0.0)).xyz);
		shade = 1.0 + 0.10 * dot(share, vec3(east.z, top.z, south.z));
		// Where a roof is too steep for it (UV.x) its boards show, a course every 20 cm, rimed here and there.
		float lie = 0.5 * dot(share, vec3(east.z, top.z, south.z)) + (surface_noise(at.xz * 0.9 + at.y) - 0.5) * 0.5;
		float bare = smoothstep(0.42, 0.62, UV.x + lie * 0.6);
		if (bare > 0.0) {
			float px = max(fwidth(at.y), 1e-4);
			float course = fract(at.y / 0.2) * 0.2;
			float lap = smoothstep(0.03 + px, 0.03, course) * clamp(1.0 - px / 0.1, 0.0, 1.0);
			vec3 sheet = from_srgb(COLOR.rgb) * mix(vec3(1.0), surface_ratio(vec2(at.x + at.z, at.y), SIDING), 0.6);
			float rime = surface_noise(at.xz * 1.1 + at.y * 0.7) * 0.6 + surface_noise(vec2(at.x + at.z, at.y * 2.0) * 4.3) * 0.4;
			sheet = mix(sheet * (1.0 - 0.45 * lap), WHITE, smoothstep(0.35, 0.95, rime + (0.5 - course / 0.2) * 0.25) * 0.55);
			base = mix(base, sheet, bare);
			n = normalize(mix(n, NORMAL, bare));
		}
	} else if (COLOR.a < 0.45) {
		// A lift's terminal: panels in white enamel, a band of glass round it and a stripe of the maker's red.
		base = from_srgb(COLOR.rgb);
		rough = 0.34;
		spec = 0.5;
		vec2 px = max(fwidth(UV), vec2(1e-4));
		float seam = abs(fract(UV.x / 1.25) - 0.5) * 1.25;
		base *= 1.0 - 0.45 * smoothstep(0.012 + px.x, 0.012, 0.625 - seam) * clamp(0.03 / px.x, 0.0, 1.0);
		float glass = smoothstep(-px.y, px.y, UV.y - 0.02) * smoothstep(px.y, -px.y, UV.y - 0.50) * step(0.3, length(wn.xz));
		float mullion = smoothstep(0.03 + px.x, 0.03, 0.625 - seam);
		glass *= 1.0 - mullion;
		float stripe = smoothstep(-px.y, px.y, UV.y + 0.42) * smoothstep(px.y, -px.y, UV.y + 0.24);
		base = mix(base, vec3(0.42, 0.030, 0.026), stripe);
		base = mix(base, vec3(0.012, 0.014, 0.017), glass);
		rough = mix(rough, 0.05, glass);
		// Grime and rime in the lee of things.
		float streak = surface_noise(vec2(UV.x * 6.0, UV.y * 0.7)) * surface_noise(vec2(UV.x * 1.3 + 3.0, UV.y));
		base *= 1.0 - 0.30 * streak * (1.0 - glass);
	} else if (COLOR.a < 0.55) {
		// A modelled lodge's window: UV from its middle in metres, UV2 half its size. Bars, and a dim room behind the glass.
		vec2 px = max(fwidth(UV), vec2(1e-4));
		vec2 panes = vec2(max(round(UV2.x * 2.0 / 0.6), 1.0), max(round(UV2.y * 2.0 / 0.75), 1.0));
		vec2 cell = (UV / UV2 * 0.5 + 0.5) * panes;
		vec2 to_bar = (0.5 - abs(fract(cell) - 0.5)) * (UV2 * 2.0 / panes);
		float glass = smoothstep(0.024, 0.024 + px.x, to_bar.x) * smoothstep(0.024, 0.024 + px.y, to_bar.y);
		float own = surface_hash(floor(at.xz * 0.7) + floor(at.y / STOREY_M) * 31.0);
		vec3 room = mix(vec3(0.012, 0.013, 0.015), vec3(0.20, 0.155, 0.10), step(0.6, own) * smoothstep(-UV2.y, UV2.y, UV.y) * 0.7);
		base = mix(from_srgb(COLOR.rgb), room, glass);
		rough = mix(0.55, 0.06, glass);
		spec = mix(0.4, 0.6, glass);
		shade = mix(0.45, 1.0, smoothstep(0.0, 0.12, min(UV2.y - UV.y, UV2.x - UV.x)));
		vec2 wave = vec2(surface_noise(at.xz * 1.9 + at.y), surface_noise(at.zx * 2.3 + at.y * 1.7)) - 0.5;
		n = normalize(NORMAL + (VIEW_MATRIX * vec4(wn.z * wave.x, wave.y, -wn.x * wave.x, 0.0)).xyz * 0.03 * glass);
		float lies = 0.03 + 0.09 * surface_noise(vec2(UV.x * 5.0, own * 40.0)) - UV2.y;
		float snow = smoothstep(px.y, -px.y, UV.y - lies);
		base = mix(base, WHITE, snow);
		rough = mix(rough, 0.75, snow);
		n = normalize(mix(n, normalize(NORMAL + (VIEW_MATRIX * vec4(0.0, 0.9, 0.0, 0.0)).xyz), snow));
	} else if (COLOR.a < 0.8) {
		base = from_srgb(COLOR.rgb) * surface_ratio(vec2(at.x + at.z, at.y), SIDING);
		rough = 0.7;
	} else {
		vec3 along = normalize(vec3(wn.z, 0.0, -wn.x));   // the way UV.x runs, to the right as the wall is seen
		vec2 p = UV;
		vec2 px = max(fwidth(p), vec2(1e-4));
		float fine = clamp(1.0 - px.x / (BOARD_M * 0.5), 0.0, 1.0);
		// Boards, each a little its own colour, with a batten over every joint.
		float board = floor(p.x / BOARD_M);
		float in_board = (fract(p.x / BOARD_M) - 0.5) * BOARD_M;
		vec3 stain = from_srgb(COLOR.rgb);
		float own = surface_hash(vec2(board, wall_id * 997.0));
		vec3 wood = stain * mix(1.0, 0.82 + 0.36 * own, fine);
		vec2 grain_at = vec2(p.y, p.x) + own * 7.0;
		wood *= mix(vec3(1.0), surface_ratio(grain_at, SIDING), 0.8);
		vec3 lean3 = surface_lean(grain_at, SIDING);
		// Weather: greyer and paler toward the foot, darker under the eaves.
		wood = mix(wood, vec3(dot(wood, vec3(0.33))) * 1.25, 0.35 * (1.0 - smoothstep(0.8, 2.6, p.y + surface_noise(vec2(p.x * 3.0, 1.0)))));
		float edge = BOARD_M * 0.5 - abs(in_board);
		float batten = 1.0 - smoothstep(0.022, 0.022 + px.x, edge);
		float beside = (1.0 - smoothstep(0.022, 0.050, edge)) * (1.0 - batten);
		wood *= 1.0 - 0.35 * beside * fine;
		float side_lean = sign(in_board) * (smoothstep(0.012, 0.022, edge) - smoothstep(0.022, 0.030, edge)) * fine;
		n = normalize(NORMAL + (VIEW_MATRIX * vec4(along * (lean3.y * 0.4 - side_lean * 0.7) + vec3(0.0, lean3.x * 0.4, 0.0), 0.0)).xyz);
		base = wood;
		rough = 0.82;

		// The foot of it, in stone.
		float ragged = FOOT_M;
		if (p.y < ragged) {
			base = vec3(0.17, 0.165, 0.155) * surface_ratio(p, ROCK);
			vec3 l = surface_lean(p, ROCK);
			n = normalize(NORMAL + (VIEW_MATRIX * vec4(along * l.x + vec3(0.0, l.y, 0.0), 0.0)).xyz * 0.9);
			rough = 0.9;
		} else if (p.y < ragged + 0.09) {
			base = stain * 0.55;
			n = normalize(NORMAL + (VIEW_MATRIX * vec4(0.0, 0.5, 0.0, 0.0)).xyz);
		}

		// Windows: bays of the same width, centred on the wall, a row to a storey under the eaves.
		float bays = floor((UV2.x - 0.8) / BAY_M);
		vec3 trim = mix(vec3(0.60, 0.57, 0.52), vec3(0.030, 0.026, 0.022), step(0.5, fract(COLOR.r * 31.0 + COLOR.b * 17.0)));
		float dark_glass = 0.0;
		float ledge = 0.0;
		if (bays >= 1.0) {
			float bay_m = (UV2.x - 0.8) / bays;
			float x = p.x - 0.4;
			float bay = clamp(floor(x / bay_m), 0.0, bays - 1.0);
			float storey = max(floor((p.y - SILL_M + 0.6) / STOREY_M), 0.0);
			vec2 c = vec2(0.4 + (bay + 0.5) * bay_m, SILL_M + storey * STOREY_M + WINDOW_M.y * 0.5);
			float pick = surface_hash(vec2(bay * 3.0 + storey * 101.0, wall_id * 733.0));
			bool door = storey < 0.5 && bay == floor(bays * 0.5) && fract(wall_id * 5.0) < 0.55;
			vec2 half_ = WINDOW_M * 0.5 * vec2(pick > 0.8 && bay_m > 2.9 ? 1.35 : 1.0, 1.0);
			if (door) {
				half_ = DOOR_M * 0.5;
				c.y = FOOT_M + 0.09 + half_.y;
			}
			bool fits = c.y + half_.y + 0.35 < UV2.y && (door || pick > 0.18);
			if (fits) {
				float d = box(p, c, half_);
				if (d < 0.0) {
					vec2 q = p - c;
					if (door) {
						// Two planks deep in a frame, a pane in the top of it.
						base = stain * 0.5 * surface_ratio(p.yx, SIDING);
						float pane = box(q, vec2(0.0, 0.45), vec2(0.30, 0.36));
						dark_glass = 1.0 - smoothstep(-px.x, 0.0, pane);
						base *= 1.0 - 0.5 * (1.0 - smoothstep(0.0, 0.03, abs(abs(q.x) - 0.42)));
					} else {
						// Panes between bars 5 cm wide.
						vec2 panes = vec2(half_.x > 0.7 ? 3.0 : 2.0, 2.0);
						vec2 g = abs(fract((q / half_ * 0.5 + 0.5) * panes) - 0.5) * (half_ * 2.0 / panes);
						vec2 to_bar = half_ / panes - g;
						float bar = min(to_bar.x, to_bar.y);
						dark_glass = smoothstep(0.022, 0.022 + px.x, bar);
						base = trim;
					}
					// The wall's thickness stands in the light at the top and one side.
					shade = mix(0.45, 1.0, smoothstep(0.0, 0.13, min(half_.y - q.y, half_.x + q.x)));
					n = NORMAL;
					rough = 0.5;
				} else if (d < 0.11) {
					base = trim * mix(vec3(1.0), surface_ratio(p.yx, SIDING), 0.4);
					vec2 q = (p - c) / half_;
					vec2 way = abs(q.x) * half_.x - half_.x > abs(q.y) * half_.y - half_.y ? vec2(sign(q.x), 0.0) : vec2(0.0, sign(q.y));
					float bevel = smoothstep(0.075, 0.105, d) - (1.0 - smoothstep(0.0, 0.03, d));
					n = normalize(NORMAL + (VIEW_MATRIX * vec4(along * way.x * bevel + vec3(0.0, way.y * bevel, 0.0), 0.0)).xyz * 0.8);
					rough = 0.6;
				} else if (d < 0.22) {
					shade = mix(0.72, 1.0, smoothstep(0.11, 0.22, d));
				}
				// Snow on the sill and over the frame.
				float lump = surface_noise(vec2(p.x * 5.0, storey * 9.0 + wall_id * 50.0));
				float reach = half_.x + 0.13;
				float rest = p.y - (c.y - half_.y);
				float head = p.y - (c.y + half_.y + 0.11);
				float on_sill = door ? -1.0 : 0.035 + 0.10 * lump - 0.10 * pow(abs(p.x - c.x) / reach, 4.0);
				float on_head = 0.03 + 0.07 * lump - 0.08 * pow(abs(p.x - c.x) / reach, 4.0);
				if (abs(p.x - c.x) < reach) {
					ledge = max(step(0.0, rest) * smoothstep(px.y, -px.y, rest - on_sill), step(0.0, head) * smoothstep(px.y, -px.y, head - on_head));
				}
			}
		}
		if (dark_glass > 0.0) {
			// Behind the glass a dim room, and curtains drawn on some.
			float drawn = step(0.72, surface_hash(vec2(floor(p.x / 3.0), wall_id * 311.0)));
			vec3 room = mix(vec3(0.012, 0.013, 0.015), vec3(0.22, 0.20, 0.17), drawn * 0.5);
			base = mix(base, room, dark_glass);
			rough = mix(rough, 0.06, dark_glass);
			spec = mix(spec, 0.6, dark_glass);
			vec2 wave = vec2(surface_noise(p * 1.9 + 4.0), surface_noise(p * 2.3 + 9.0)) - 0.5;
			n = normalize(mix(n, normalize(NORMAL + (VIEW_MATRIX * vec4(along * wave.x + vec3(0.0, wave.y, 0.0), 0.0)).xyz * 0.03), dark_glass));
		}
		base = mix(base, WHITE, ledge);
		rough = mix(rough, 0.75, ledge);
		if (ledge > 0.5) {
			n = normalize(NORMAL + (VIEW_MATRIX * vec4(0.0, 0.9, 0.0, 0.0)).xyz);
			spec = 0.3;
		}
		// Corner boards, and the shade up under the eaves.
		float to_end = min(p.x, UV2.x - p.x);
		if (to_end < 0.13 && p.y > FOOT_M) {
			base = trim * mix(vec3(1.0), surface_ratio(p.yx, SIDING), 0.4);
			n = NORMAL;
		}
		shade *= mix(0.62, 1.0, smoothstep(0.0, 0.9, UV2.y - p.y));
		// Snow blown against the foot of the wall.
		float reach = 0.35 + 0.9 * surface_noise(vec2(p.x * 0.8, wall_id * 90.0));
		float wide = max(px.x, px.y) * 5.0;
		float blown = mix(0.12, 0.82, 1.0 - smoothstep(0.0, reach, p.y - 0.03)) - surface_crumble(vec2(p.x, p.y * 0.8) * 5.0 + wall_id * 31.0, wide);
		blown = smoothstep(0.0, 0.10 + min(wide * 0.3, 0.25), blown);
		base = mix(base, WHITE * (0.90 + 0.10 * blown), blown * 0.92 * (1.0 - dark_glass));
	}
	ALBEDO = base;
	ROUGHNESS = rough;
	SPECULAR = spec;
	lit_specular = spec;
	AO = shade;
	AO_LIGHT_AFFECT = 0.5;
	NORMAL = n;
}
#include "res://shaders/lit.gdshaderinc"
