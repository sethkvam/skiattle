// Buildings from the lidar pipeline (pipeline/50_export_engine.py): the look of V3's James Street (game/v3), on
// every wall in the city (task V5).
//
// What a vertex carries:
//   COLOR  rgb = facade albedo (sRGB), a = openings (0 blank wall, 0.5 punched windows, 1 curtain wall). A house's or a
//          midrise's punched wall has 56 to 182 of 255, which also says which is the last floor whose windows stand whole
//          under the roof (facade_layout.gd's last_floor_of());
//   UV     the building's class and ID (pipeline/building_id.py). Landmarks have none, which reads as (0, 0): class 0,
//          ID 0. Their openings come from COLOR.a alone, and their walls stay the colour they were modelled in, without the
//          ordinary buildings' brick, stone, tints and trim.
//   UV2    on buildings over 25 m, where on its wall it is (pipeline/meshkit.py's wall_spans()): metres from the wall's right-hand
//          end, and the wall's width plus 512 times its number. A curtain wall's bays are fitted to it, and no window is cut by
//          a corner. Elsewhere (0, 0): the bays run on past the corners, as facade_layout.gd counts them.
//   NORMAL flat, the face's own. Faces pointing up are snow-covered roofs.
// The class and ID pick a finish and a window grid by facade_layout.gd's rules: the constants below are its numbers,
// and tools/check_copies.py keeps them equal. walker.gd climbs the same grid.
//
// Detail fades with the size of a window cell on screen:
//   near (over ~20 px): a recessed opening with its reveal, frame and snowy sill, a room behind the glass (one ray
//        against a box), panes tilted a little each, a scanned surface on the wall, panel joints and streaks under the sills;
//   mid  (over ~2 px): flat windows, lit or dark by their cell;
//   far: the box-filtered mean, so it keeps the right tone at distance instead of shimmering.
// pipeline/90_preview.py mirrors the far tone of a plain wall for the CPU preview.
shader_type spatial;
#include "res://shaders/surface.gdshaderinc"

uniform vec3 snow : source_color = vec3(0.93, 0.95, 0.98);
uniform vec3 glass : source_color = vec3(0.13, 0.17, 0.22);   // a landmark's panes
uniform bool landmark = false;       // hand-modelled walls (seattle.gd): neutral whatever their UVs say
uniform float lit_fraction = 0.05;   // share of rooms with their lights on
uniform float lit_energy = 0.0;      // radiance of a lit room's light, in scene units; by day it doesn't show (V6)
uniform float interiors = 1.0;       // 0 skips the room ray (the cheap tier)
uniform float pane_wobble = 1.0;     // 0 keeps panes flat

// facade_layout.gd's numbers, by its names.
const int CLASS_HOUSE = 2;
const int CLASS_MIDRISE = 3;
const int CLASS_CURTAIN = 4;
const int CLASS_BLANK = 1;
const int CLASS_BITS = 3;
const int LOW_BITS = 16;
const float WINDOWS_OVER = 0.2;
const float CURTAIN_OVER = 0.75;
const int FINISH_NEUTRAL = 0;
const int FINISH_PAINTED = 1;
const int FINISH_BRICK = 2;
const int FINISH_STONE = 3;
const int FINISH_GLASS = 4;
const float BRICK_BELOW = 0.359375;
const float STONE_OVER = 0.6875;
const float FLOOR_M = 3.4;
const float CURTAIN_FLOOR_M = 4.0;
const float BAY_M = 3.2;
const float BRICK_BAY_M = 3.9;
const float STONE_BAY_M = 2.55;
const float CURTAIN_BAY_M = 1.6;
const float OPEN_W = 0.45;
const float BRICK_OPEN_W = 0.74;
const float CURTAIN_OPEN_W = 0.88;
const float OPEN_H = 0.5;
const float STONE_OPEN_H = 0.64;
const float CURTAIN_OPEN_H = 0.72;
const float OPEN_MID = 0.55;
const float ARCH_DROP = 0.135;
const int LAST_FLOOR_FROM = 56;
const float LAST_FLOORS = 64.0;
const float WALL_STEP = 512.0;
const float ARCH_RED = 1.12;
const uint MIX_A = 2146121005u;
const uint MIX_B = 2221713035u;

varying vec3 world_pos;
varying vec3 world_normal;
varying flat int cls;
varying flat int finish;
varying flat int arched;
varying flat float roll;             // the building's own random number in [0, 1), from its ID
varying flat float last_floor;       // the highest floor with windows, modulo LAST_FLOORS; under 0 where nobody says
varying float wall_at;               // metres from the wall's right-hand end
varying flat vec2 wall;              // the wall's width in metres (0 unknown), and its number on the building

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	wall_at = UV2.x;
	wall = landmark ? vec2(0.0) : vec2(mod(UV2.y, WALL_STEP), floor(UV2.y / WALL_STEP));
	// Decoded here, where the UV is exact: interpolated over a triangle it would be a whole number give or take.
	int u = int(UV.x + 0.5);
	int v = int(UV.y + 0.5);
	cls = landmark ? 0 : v & ((1 << CLASS_BITS) - 1);
	uint h = landmark ? 0u : uint((v >> CLASS_BITS) << LOW_BITS | u);
	h ^= h >> 16u;
	h *= MIX_A;
	h ^= h >> 15u;
	h *= MIX_B;
	h ^= h >> 16u;
	roll = float(h >> 8u) / 16777216.0;
	finish = FINISH_NEUTRAL;
	if (cls == CLASS_CURTAIN) {
		finish = FINISH_GLASS;
	} else if (cls == CLASS_BLANK) {
		finish = FINISH_PAINTED;
	} else if (cls == CLASS_HOUSE || cls == CLASS_MIDRISE) {
		finish = roll > STONE_OVER ? FINISH_STONE : (cls == CLASS_MIDRISE && roll < BRICK_BELOW ? FINISH_BRICK : FINISH_PAINTED);
	}
	int style = int(round(COLOR.a * 255.0));
	last_floor = cls == CLASS_HOUSE || cls == CLASS_MIDRISE ? float((style - LAST_FLOOR_FROM) / 2) : -1.0;
	// By the wall's own colour, before any tint: segmental arches in red brick, square industrial panes in the rest.
	arched = finish == FINISH_BRICK && round(COLOR.r * 255.0) - round(COLOR.b * 255.0) * ARCH_RED > 0.005 ? 1 : 0;
}

// Integer hashes of lattice points: the map is 20 km across, and a float hash of coordinates that large bands.
float h21(vec2 p) {
	uvec2 q = uvec2(ivec2(floor(p)));
	uint h = q.x * 1597334677u ^ q.y * 3812015801u;
	h = (h ^ (h >> 16u)) * 2246822519u;
	h ^= h >> 13u;
	return float(h >> 8u) * (1.0 / 16777216.0);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x), mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0, 1.0)), f.x), f.y);
}

float fbm(vec2 p) {
	return 0.5 * vnoise(p) + 0.3 * vnoise(p * 2.13 + 7.1) + 0.2 * vnoise(p * 4.37 + 3.3);
}

float pulse_integral(float t, float a, float b) {
	return floor(t) * (b - a) + clamp(fract(t), a, b) - a;
}

// Fraction of [x - w/2, x + w/2] covered by the pulse [a, b) repeating with period 1.
float coverage(float x, float a, float b, float width) {
	float w = max(width, 1e-4);
	return (pulse_integral(x + 0.5 * w, a, b) - pulse_integral(x - 0.5 * w, a, b)) / w;
}

vec3 srgb_to_linear(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c));
}

// 1 inside [lo, hi], antialiased over w.
float box(float x, float lo, float hi, float w) {
	return smoothstep(lo - w, lo + w, x) * (1.0 - smoothstep(hi - w, hi + w, x));
}

// A lamp's colour from warm (0) to cool (1) white: about 2700 K to 5000 K, linear.
vec3 lamp_colour(float k) {
	return mix(vec3(1.0, 0.62, 0.30), vec3(0.92, 0.95, 1.0), k);
}

// One row of the buildings across the way, `away` metres off, as a pane sees it along r: their radiance, and how much of
// what is behind them they hide. The sun lights the faces that look back at a pane in the shade.
vec4 row_of_towers(vec3 from, vec3 r, float seed, float away, float wide, float foot, float height) {
	float level = max(length(r.xz), 0.02);
	vec2 way = r.xz / level;
	float y = from.y + r.y / level * away;
	vec2 side = vec2(-way.y, way.x);
	float along = dot(from.xz + way * away, side) + dot(from.xz, vec2(0.37, 0.61));
	float tower = floor(along / wide);
	float tall = h21(vec2(tower, seed));
	// Some stand back from the lot's edge, so that the sky shows between them.
	float inset = 0.10 * h21(vec2(tower, seed + 11.0));
	float in_lot = fract(along / wide);
	float px = max(fwidth(along) / wide, 0.004);
	float between = box(in_lot, inset, 1.0 - inset, min(px, 0.2));
	float roof = foot + height * (0.18 + 0.82 * tall * sqrt(tall));
	float aa = max(fwidth(y), 0.5);
	float hides = (1.0 - smoothstep(roof - aa, roof + aa, y)) * between;
	vec2 grid = vec2(along / 2.4, y / 3.6);
	float sharp = clamp(1.35 - 2.4 * max(fwidth(grid.x), fwidth(grid.y)), 0.0, 1.0);
	float window = box(fract(grid.x), 0.15, 0.85, 0.05) * box(fract(grid.y), 0.2, 0.8, 0.05);
	float on = step(h21(floor(grid) + tower * 7.0), lit_fraction * 0.9) * window;
	float pale = h21(vec2(tower, seed + 3.0));
	vec3 paint = mix(vec3(0.10, 0.11, 0.13), mix(vec3(0.30, 0.22, 0.17), vec3(0.42, 0.40, 0.37), step(0.5, fract(pale * 7.0))), step(0.35, pale)) * mix(0.7, 1.2, fract(pale * 13.0));
	paint *= mix(0.72, mix(1.0, 0.35, window), sharp);
	vec3 light = skylight * 0.5 + sunshine * max(-dot(way, sunward.xz), 0.0);
	vec3 rooms = lamp_colour(h21(floor(grid) + 5.0) * 0.8) * lit_energy * 0.4;
	return vec4(paint * light + rooms * mix(lit_fraction * 0.4, on, sharp), hides);
}

// What glass sees of the town: the sky's picture has no buildings in it, so a pane that looks level or down would mirror
// open sky. In their place stand two rows of towers, 45 and 170 m off, each its own height, with its own lit rooms.
vec4 across_the_street(vec3 from, vec3 r, float seed, bool downtown) {
	// In the game's stretched metres (README, "Vertical exaggeration") downtown's streets lie near 110 and its towers stand 80
	// to 460 over them. Elsewhere a pane looks out on buildings much like its own, whatever hill they are on.
	float foot = downtown ? 110.0 : from.y - 12.0;
	vec4 near = row_of_towers(from, r, seed, 45.0, 27.0, foot, downtown ? 300.0 : 46.0);
	vec4 far = row_of_towers(from, r, seed + 41.0, 170.0, 46.0, foot, downtown ? 460.0 : 80.0);
	return vec4(mix(far.rgb, near.rgb, near.a), max(near.a, far.a));
}

void fragment() {
	vec3 n = normalize(world_normal);
	if (n.y > 0.6) {
		// Roof snow: wind-packed, in drifts and hollows about the same mean.
		vec3 drift = surface_snow(world_pos.xz);
		ALBEDO = min(snow * (1.0 + drift.z * vec3(0.30, 0.26, 0.19)), vec3(1.0));
		NORMAL = normalize(NORMAL + mat3(VIEW_MATRIX) * vec3(drift.x, 0.0, drift.y) * 0.8);
		ROUGHNESS = 0.72;
		SPECULAR = 0.3;
		lit_specular = 0.3;
	} else {
		vec3 base = srgb_to_linear(COLOR.rgb);
		bool curtain = COLOR.a > CURTAIN_OVER;
		bool neutral = finish == FINISH_NEUTRAL;
		bool in_brick = finish == FINISH_BRICK;
		bool in_stone = finish == FINISH_STONE;
		bool house = cls == CLASS_HOUSE;
		float has_win = step(WINDOWS_OVER, COLOR.a);

		// ---- the window grid: facade_layout.gd's wall() ----
		float bay = curtain ? CURTAIN_BAY_M : (in_brick ? BRICK_BAY_M : (in_stone ? STONE_BAY_M : BAY_M));
		float floor_h = curtain ? CURTAIN_FLOOR_M : FLOOR_M;
		float wx = curtain ? CURTAIN_OPEN_W : (in_brick ? BRICK_OPEN_W : OPEN_W);
		float wy = curtain ? CURTAIN_OPEN_H : (in_stone ? STONE_OPEN_H : OPEN_H);
		vec2 level = vec2(n.x, n.z);
		level = length(level) > 1e-4 ? normalize(level) : vec2(0.0, 1.0);
		vec3 t3 = vec3(-level.y, 0.0, level.x);
		vec3 up3 = cross(t3, n);
		float xm = dot(world_pos.xz, t3.xz);
		float ym = world_pos.y;
		vec2 uv = vec2(xm / bay, ym / floor_h);
		bool fitted = curtain && wall.x > 0.0;
		float bays = max(floor(wall.x / bay + 0.5), 1.0);
		if (fitted) {
			bay = wall.x / bays;
			uv.x = wall_at / bay;
		}
		vec2 cell = floor(uv);
		vec2 f = fract(uv);
		vec2 fw = fwidth(uv);
		float fwm = max(fw.x, fw.y);
		float near = clamp((0.08 - fwm) / 0.05, 0.0, 1.0);   // 1 once a cell is over ~33 px, 0 under ~12 px
		float mid = clamp((0.6 - fwm) / 0.3, 0.0, 1.0);      // 1 over ~3 px, 0 under ~1.7 px
		vec2 lo = vec2(0.5 - 0.5 * wx, OPEN_MID - 0.5 * wy);
		vec2 hi = vec2(0.5 + 0.5 * wx, OPEN_MID + 0.5 * wy);
		// A window that a corner would cut isn't there, nor one on a wall too narrow for it.
		float whole = 1.0;
		if (wall.x > 0.0) {
			vec2 ends = curtain ? vec2(-1.0, step(0.7, wall.x) * 1e5) : xm - wall_at + vec2(0.12, wall.x - 0.12);
			whole = mix(1.0, step(ends.x, (cell.x + lo.x) * bay) * step((cell.x + hi.x) * bay, ends.y), mid);
		}
		// Nor one that the roof would cut: the wall goes on up past the last whole floor without windows.
		if (last_floor > -0.5 && !curtain) {
			float over = mod(cell.y - last_floor, LAST_FLOORS);
			whole *= 1.0 - mid * step(0.5, over) * step(over, 0.5 * LAST_FLOORS);
		}
		float win_far = coverage(uv.x, lo.x, hi.x, fw.x) * coverage(uv.y, lo.y, hi.y, fw.y) * has_win * whole;
		// Seattle's towers seen from Kerry Park: near half stand in a pale frame of concrete or stone, whose piers come every
		// few bays and whose floors show as bands, some have the bands alone, and the rest are glass from edge to edge.
		float dress = curtain && !neutral ? fract(roll * 53.0) : 1.0;
		bool framed = dress < 0.62;
		float piers = 0.0;
		if (dress < 0.44) {
			float every = 2.0 + floor(fract(roll * 71.0) * 4.0);
			// Where the wall's ends are known there is a pier at each, shared with the next wall round the corner.
			every = fitted ? bays / max(floor(bays / every + 0.5), 1.0) : every;
			float share = min((0.55 + 0.5 * fract(roll * 83.0)) / every, 0.34);
			piers = coverage(uv.x / every + 0.5 * share, 0.0, share, fw.x / every);
			win_far *= 1.0 - piers;
		}

		float rolli = floor(roll * 4096.0);
		// Coated glass by its reflectance: blue-grey, green-grey, a silver, and now and then a bronze.
		float ware = fract(roll * 13.0);
		vec3 coat = ware < 0.40 ? vec3(0.18, 0.235, 0.29) : (ware < 0.64 ? vec3(0.205, 0.255, 0.258) : (ware < 0.90 ? vec3(0.29, 0.315, 0.34) : vec3(0.27, 0.215, 0.16)));
		coat *= mix(0.8, 1.6, fract(roll * 29.0));
		vec2 own = fitted ? cell + vec2(wall.y * 997.0, 0.0) : cell;
		float room = h21(own + rolli * vec2(1.0, 3.0));
		float room2 = h21(own + vec2(517.0, 133.0) + rolli);
		// Some buildings are nearly dark and some nearly all lit; the landmarks, which share a roll, are in between.
		// Offices light by the floor, flats by the room.
		float lf = lit_fraction * (neutral ? 1.0 : mix(0.25, 1.7, fract(roll * 17.0)));
		float floor_lit = step(h21(vec2(cell.y, rolli + 77.0)), lf * 1.1);
		float lit = curtain ? floor_lit * step(room, 0.72) : step(room, lf);
		// Rooms differ: most are dim, one in ten is far brighter than the rest.
		lit *= 0.35 + 0.9 * room2 + 2.2 * pow(fract(room2 * 37.0), 9.0);
		vec3 light_col = lamp_colour(curtain ? 0.10 + 0.55 * fract(roll * 41.0) + 0.15 * h21(vec2(cell.y, rolli + 5.0)) : room2 * 0.7) * (curtain ? 1.25 : 1.0);

		// ---- wall ----
		float top = max(base.r, max(base.g, base.b));
		float sat = (top - min(base.r, min(base.g, base.b))) / max(top, 1e-3);
		float brick = curtain || neutral ? 0.0 : smoothstep(0.3, 0.5, sat) * step(base.b, base.r);
		if (in_brick && has_win > 0.5) {
			base = mix(base, vec3(0.27, 0.112, 0.074), 0.48);
			brick = 1.0;
		} else if (in_stone && has_win > 0.5) {
			base = mix(base, vec3(0.54, 0.42, 0.29), 0.32);
		}
		if (!neutral) {
			// The map names some walls by a screen's pure colours ("red"), which no paint reaches, and every wall has weathered:
			// both come down to the chroma and the brightness of masonry and exterior paint in the open.
			float grey = dot(base, vec3(0.2126, 0.7152, 0.0722));
			base = mix(vec3(grey), base, 0.80 / (1.0 + 1.6 * max(sat - 0.62, 0.0)));
			float bright = max(base.r, max(base.g, base.b));
			base *= 0.86 * min(1.0, mix(1.0, 0.34 / max(bright, 1e-3), smoothstep(0.6, 0.9, sat)));
		}
		vec3 face = base;
		float wall_rough = neutral ? 0.85 : 0.88;
		float wall_metal = 0.0;
		vec2 tilt = vec2(0.0);
		// Blotches and rain streaks, on every ordinary wall.
		float streak = fbm(vec2(xm * 1.3, ym * 0.09) + roll * 9.0);
		// The wall's own surface, scanned (59_surfaces.py): brick, dressed stone, boards on a house, concrete and render.
		int layer = PLASTER;
		if (brick > 0.5) {
			layer = roll < 0.18 ? BRICK_OLD : BRICK;
		} else if (in_stone || (neutral && sat > 0.25)) {
			layer = SANDSTONE;
		} else if (house) {
			layer = SIDING;
		} else if (neutral || fract(roll * 23.0) < 0.6) {
			layer = CONCRETE;
		}
		if (!curtain) {
			vec2 on_wall = vec2(xm, ym);
			vec3 lean = surface_lean(on_wall, layer);
			face *= surface_ratio(on_wall, layer);
			tilt += lean.xy * (house ? 0.6 : 0.9);
			wall_rough = clamp(wall_rough + (lean.z - 0.8) * 0.6, 0.35, 0.97);
			// On concrete and panel a joint a floor and a bay. A house's boards have none.
			float joint = house || neutral ? 0.0 : 1.0 - box(f.x, 0.012, 1.0, fw.x) * box(f.y, 0.014, 1.0, fw.y);
			face *= 1.0 - 0.45 * joint * near * (1.0 - brick);
		}
		if (!neutral) {
			float blotch = fbm(vec2(xm, ym) * 0.07 + roll * 40.0);
			face *= mix(1.0, mix(0.72, 1.08, blotch) * mix(0.80, 1.04, streak), mid);
		}
		if (curtain && !neutral) {
			// What is not vision glass on a curtain wall: back-painted spandrel glass and metal caps.
			wall_rough = 0.22;
			wall_metal = 0.35;
			face = mix(mix(base, vec3(dot(base, vec3(0.3, 0.6, 0.1))), 0.65) * 0.42, coat * 0.6, 0.55);
			float cap = 1.0 - box(f.x, 0.03, 0.97, fw.x) * box(f.y, 0.015, 0.985, fw.y);
			face = mix(face, vec3(0.30, 0.31, 0.33), cap * near);
			wall_rough = mix(wall_rough, 0.45, cap * near);
			wall_metal = mix(wall_metal, 0.9, cap * near);
			if (framed) {
				// White, cream, grey and tan, in the shares they have in photographs of downtown.
				float hue = fract(roll * 97.0);
				vec3 cast = hue < 0.34 ? vec3(0.62, 0.61, 0.58) : (hue < 0.62 ? vec3(0.58, 0.51, 0.41) : (hue < 0.86 ? vec3(0.42, 0.42, 0.42) : vec3(0.40, 0.31, 0.24)));
				vec2 on_wall = vec2(xm, ym);
				cast *= surface_ratio(on_wall, CONCRETE) * mix(0.82, 1.06, fract(roll * 19.0)) * mix(1.0, mix(0.80, 1.04, streak), mid);
				tilt += surface_lean(on_wall, CONCRETE).xy * 0.9 * near;
				float slab = 1.0 - box(f.y, 0.014, 1.0, fw.y);
				face = cast * (1.0 - 0.35 * slab * near);
				wall_rough = 0.85;
				wall_metal = 0.0;
			}
		}

		// ---- the opening, seen along the view ray ----
		vec3 vdir = normalize(world_pos - CAMERA_POSITION_WORLD);
		vec3 vf = vec3(dot(vdir, t3), dot(vdir, up3), max(-dot(vdir, n), 0.05));   // along the wall, up, inward
		float recess = curtain ? 0.05 : 0.22;                                       // metres from wall face to glass
		vec2 f2 = f + vf.xy / vf.z * recess / vec2(bay, floor_h);
		float open = box(f.x, lo.x, hi.x, fw.x) * box(f.y, lo.y, hi.y, fw.y) * has_win * whole;
		float through = box(f2.x, lo.x, hi.x, fw.x) * box(f2.y, lo.y, hi.y, fw.y);
		open *= 1.0 - piers;
		// Segmental brick arches: the same curve at the face and at the recessed glazing, so that the underside shows
		// on oblique approaches.
		if (arched == 1 && has_win > 0.5) {
			float dx = (f.x - 0.5) / (wx * 0.5);
			float dx2 = (f2.x - 0.5) / (wx * 0.5);
			float crown = hi.y - ARCH_DROP * dx * dx;
			float aa = max(fw.y + abs(dx) * fw.x * 0.73, 0.0001);
			open *= 1.0 - smoothstep(crown - aa, crown + aa, f.y);
			through *= 1.0 - smoothstep(-aa, aa, f2.y - hi.y + ARCH_DROP * dx2 * dx2);
			float arch = box(f.y - crown, 0.0, 0.059, aa) * box(dx, -1.12, 1.12, fw.x * 3.0) * whole;
			face = mix(face, vec3(0.56, 0.38, 0.24), arch * near);
		}
		float glass_near = open * through;
		float reveal = open * (1.0 - through);
		float glass_w = mix(win_far, glass_near, near);

		// Frame and one sash bar, in metres from the glass edge; a brick building's industrial sash has more.
		vec2 edge_m = min(f2 - lo, hi - f2) * vec2(bay, floor_h);
		float frame_m = curtain ? 0.035 : 0.06;
		float frame = 1.0 - smoothstep(frame_m - fw.x * bay, frame_m + fw.x * bay, min(edge_m.x, edge_m.y));
		if (!curtain) {
			float bar = abs(f2.x - 0.5) * bay;
			frame = max(frame, 1.0 - smoothstep(0.025 - fw.x * bay, 0.025 + fw.x * bay, bar));
		}
		if (in_brick) {
			float muntin = min(abs(abs(f2.x - 0.5) - 0.185) * bay, abs(f2.y - 0.57) * floor_h);
			frame = max(frame, 1.0 - smoothstep(0.018, 0.035 + fwm * bay, muntin));
		}
		frame *= glass_near * near;
		vec3 frame_col = mix(vec3(0.03, 0.03, 0.035), vec3(0.55, 0.54, 0.50), step(0.6, roll));

		// ---- the room ----
		vec3 room_albedo = vec3(0.02, 0.025, 0.03);
		vec3 room_emit = vec3(0.0);
		float mean_emit = lf * (curtain ? 0.8 : 1.0) * 0.45;
		if (near > 0.0 && interiors > 0.5) {
			vec3 size = vec3(bay, floor_h, curtain ? 6.0 : 4.5);
			vec3 o = vec3(f2.x * bay, f2.y * floor_h, 0.0);
			// Distance along the ray to the side wall, the floor or ceiling, and the back wall. A ray that runs
			// parallel to a pair of faces never reaches them, so it takes the far distance and loses the min().
			vec3 tt = vec3(
					abs(vf.x) < 1e-4 ? 1e6 : (vf.x > 0.0 ? size.x - o.x : -o.x) / vf.x,
					abs(vf.y) < 1e-4 ? 1e6 : (vf.y > 0.0 ? size.y - o.y : -o.y) / vf.y,
					size.z / vf.z);
			float th = min(tt.x, min(tt.y, tt.z));
			vec3 hit = o + vf * th;
			vec3 surf;
			if (th == tt.y) {
				// Ceiling (with a light fitting) or floor.
				bool ceil_hit = vf.y > 0.0;
				float fitting = box(hit.x / size.x, 0.3, 0.7, 0.03) * box(fract(hit.z / 2.4), 0.35, 0.65, 0.03);
				surf = ceil_hit ? vec3(0.75) + vec3(6.0) * fitting * lit : mix(vec3(0.10, 0.08, 0.07), vec3(0.22, 0.2, 0.18), room2);
			} else if (th == tt.x) {
				surf = mix(vec3(0.55, 0.52, 0.47), vec3(0.70, 0.70, 0.68), room2);
			} else {
				// Back wall, with something dark standing against it.
				surf = mix(vec3(0.50, 0.46, 0.40), vec3(0.72, 0.70, 0.66), room);
				float thing = box(hit.x / size.x, 0.15 + 0.3 * room2, 0.55 + 0.3 * room, 0.02) * step(hit.y / size.y, 0.25 + 0.35 * room2);
				surf *= mix(1.0, 0.25, thing);
			}
			// Light falls off into the room; daylight reaches a few metres in.
			float depth_fade = exp(-hit.z * 0.25);
			vec3 lit_room = surf * light_col * lit * mix(0.5, 1.0, hit.y / size.y);
			room_emit = lit_room * 0.55;
			room_albedo = surf * 0.22 * depth_fade;
			// Blinds, some of the way down.
			float blind = step(curtain ? 0.88 : 0.68, room2) * step(1.0 - (0.25 + 0.75 * room), (f2.y - lo.y) / (hi.y - lo.y));
			float slat = 0.85 + 0.15 * step(0.5, fract(f2.y * floor_h / 0.05));
			// In half of the flats a cloth in folds, and in all a lamp behind it, off to one side, whose light dies away toward the edges.
			float folds = f2.x * bay * 7.0;
			slat = !curtain && fract(room2 * 53.0) > 0.5 ? 0.72 + 0.28 * sin(folds * 6.283 + 2.0 * sin(folds * 1.7 + room * 40.0)) : slat;
			vec2 off = (f2 - vec2(0.25 + 0.5 * fract(room * 31.0), 0.45 + 0.25 * fract(room * 17.0))) * vec2(bay, floor_h);
			float glow = 0.22 + 0.78 * exp(-dot(off, off) * 1.6);
			room_albedo = mix(room_albedo, vec3(0.62, 0.60, 0.56) * slat, blind);
			room_emit = mix(room_emit, light_col * lit * 0.30 * slat * glow, blind);
		}
		vec3 flat_emit = light_col * lit * 0.45;
		vec3 emit_mid = mix(light_col * mean_emit * (curtain ? 0.9 : 1.0), flat_emit, mid);
		vec3 emit = mix(emit_mid, (interiors > 0.5) ? room_emit : flat_emit, near) * lit_energy;
		// Coated curtain-wall glass reflects 15 to 45 % at normal incidence, tinted by its coating; clear double glazing
		// about 8 %. With metallic m the engine's F0 is mix(0.04 to 0.08, albedo, m).
		float see_in = near * step(0.5, interiors);
		vec3 glass_albedo = curtain ? mix(coat, room_albedo, see_in * 0.5) : mix(vec3(0.03, 0.035, 0.04), room_albedo, see_in);
		float glass_rough = mix(curtain ? 0.11 : 0.14, 0.05, mid * pane_wobble);   // unresolved, the panes' tilts are roughness
		float glass_metal = curtain ? mix(0.9, 0.5, see_in) : 0.0;
		if (neutral) {
			glass_albedo = mix(glass, room_albedo, see_in);
			glass_metal = 0.5 * (1.0 - see_in);
		}

		// ---- sill: a stone strip under a punched window, with snow lying on it ----
		float sill = 0.0;
		float sill_snow = 0.0;
		if (!curtain) {
			float sy = (lo.y - f.y) * floor_h;   // metres below the opening
			float sx = box(f.x, lo.x - 0.012, hi.x + 0.012, fw.x) * whole;
			sill = box(sy, 0.0, 0.09, fw.y * floor_h) * sx * near * has_win;
			sill_snow = box(sy, -0.05, 0.02, fw.y * floor_h) * sx * near * has_win;
			// Streaks run down from the ends of the sill.
			float under = smoothstep(0.0, 0.3, sy) * (1.0 - smoothstep(0.6, 1.6, sy)) * sx;
			face *= 1.0 - 0.16 * under * streak * near * has_win;
		}

		// ---- trim: a stone building's surrounds, a brick one's piers, a belt course a floor on the other midrises ----
		if (has_win > 0.5 && !curtain && !neutral) {
			if (in_stone) {
				float casing = box(f.x, lo.x - 0.049, hi.x + 0.049, fw.x) * box(f.y, lo.y - 0.04, hi.y + 0.065, fw.y);
				float lintel = box(f.x, lo.x - 0.08, hi.x + 0.08, fw.x) * box(f.y, hi.y + 0.04, hi.y + 0.096, fw.y);
				face = mix(face, vec3(0.63, 0.54, 0.42), max(casing * 0.72, lintel) * near * whole);
			}
			if (!house) {
				float band = box(f.y, 0.065, 0.13, fw.y) * mid;
				float pier = box(f.x, 0.04, 0.10, fw.x) * mid;
				face = mix(face, in_brick ? vec3(0.39, 0.30, 0.23) : vec3(0.48, 0.46, 0.42), 0.56 * (in_brick ? pier : band));
				face *= 1.0 - 0.28 * box(f.y, 0.02, 0.065, fw.y) * near;
				if (!in_brick) {
					face = mix(face, snow, box(f.y, 0.13, 0.15 + 0.024 * streak, fw.y) * near);
				}
			}
		}

		// ---- compose ----
		vec3 alb = mix(face, vec3(0.60, 0.59, 0.56), sill);
		alb = mix(alb, face * 0.45, reveal * near);
		alb = mix(alb, glass_albedo, glass_w);
		float rough = mix(wall_rough, glass_rough, glass_w);
		float metal = mix(wall_metal, glass_metal, glass_w);
		alb = mix(alb, frame_col, frame);
		rough = mix(rough, 0.45, frame);
		metal = mix(metal, 0.0, frame);
		ALBEDO = mix(alb, snow, sill_snow);
		ROUGHNESS = mix(rough, 0.75, sill_snow);
		METALLIC = metal;
		SPECULAR = mix(0.5, 1.0, glass_w);
		lit_specular = SPECULAR;
		EMISSION = emit * glass_w * (1.0 - frame) * (1.0 - sill_snow);
		AO = 1.0 - 0.5 * reveal * near;
		AO_LIGHT_AFFECT = 0.6;

		// Glazing is never flat: each pane sits a fraction of a degree off, and sealed units bow.
		vec2 pane = (vec2(room, room2) - 0.5) * (curtain ? 0.030 : 0.016) + (f2 - vec2(0.5, OPEN_MID)) * (curtain ? 0.05 : 0.03);
		tilt *= 1.0 - glass_w;
		tilt += pane * glass_w * (1.0 - frame) * pane_wobble * mid;
		vec3 leans = normalize(n + t3 * tilt.x + up3 * tilt.y);
		NORMAL = normalize(mat3(VIEW_MATRIX) * leans);
		if (glass_w > 0.01) {
			vec4 town = across_the_street(world_pos, reflect(vdir, leans), rolli, curtain);
			RADIANCE = vec4(town.rgb, town.a * glass_w * (1.0 - frame));
		}
	}
}
#include "res://shaders/lit.gdshaderinc"
