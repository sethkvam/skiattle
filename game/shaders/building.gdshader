// Buildings from the lidar pipeline (pipeline/50_export_engine.py): the look of V3's James Street (game/v3), on
// every wall in the city (task V5).
//
// What a vertex carries:
//   COLOR  rgb = facade albedo (sRGB), a = openings (0 blank wall, 0.5 punched windows, 1 curtain wall);
//   UV     the building's class and ID (pipeline/building_id.py). Landmarks have none, which reads as (0, 0): class 0,
//          ID 0. Their openings come from COLOR.a alone, and their walls stay the colour they were modelled in.
//   NORMAL flat, the face's own. Faces pointing up are snow-covered roofs.
// The class and ID pick a finish and a window grid by facade_layout.gd's rules: the constants below are its numbers,
// and tools/check_copies.py keeps them equal. walker.gd climbs the same grid.
//
// Detail fades with the size of a window cell on screen:
//   near (over ~20 px): a recessed opening with its reveal, frame and snowy sill, a room behind the glass (one ray
//        against a box), panes tilted a little each, brick courses, panel joints and streaks under the sills;
//        a landmark has none of these at any distance: its panes are flat, as before V5;
//   mid  (over ~2 px): flat windows, lit or dark by their cell;
//   far: the box-filtered mean, so it keeps the right tone at distance instead of shimmering.
// Nothing is a texture. pipeline/90_preview.py mirrors the far tone of a plain wall for the CPU preview.
shader_type spatial;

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
const float ARCH_RED = 1.12;
const uint MIX_A = 2146121005u;
const uint MIX_B = 2221713035u;

varying vec3 world_pos;
varying vec3 world_normal;
varying flat int cls;
varying flat int finish;
varying flat int arched;
varying flat float roll;             // the building's own random number in [0, 1), from its ID

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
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

void fragment() {
	vec3 n = normalize(world_normal);
	if (n.y > 0.6) {
		// Roof snow: wind-packed, with drifts a little brighter than the scoured patches, about the same mean.
		float px = fwidth(world_pos.x) + fwidth(world_pos.z);
		float drift = (fbm(world_pos.xz * 0.21) - 0.5) * clamp(1.0 - px * 0.3, 0.0, 1.0);
		ALBEDO = min(snow * (1.0 + 0.1 * drift), vec3(1.0));
		ROUGHNESS = 0.72;
		SPECULAR = 0.3;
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
		vec2 cell = floor(uv);
		vec2 f = fract(uv);
		vec2 fw = fwidth(uv);
		float fwm = max(fw.x, fw.y);
		// A landmark (neutral) keeps the panes it always had, near and far: flat glass in its own wall, with none of
		// the recess, reveal, frame, sash bar, room or tilt below.
		float near = neutral ? 0.0 : clamp((0.08 - fwm) / 0.05, 0.0, 1.0);   // 1 once a cell is over ~33 px, 0 under ~12 px
		float mid = clamp((0.6 - fwm) / 0.3, 0.0, 1.0);      // 1 over ~3 px, 0 under ~1.7 px
		vec2 lo = vec2(0.5 - 0.5 * wx, OPEN_MID - 0.5 * wy);
		vec2 hi = vec2(0.5 + 0.5 * wx, OPEN_MID + 0.5 * wy);
		float win_far = coverage(uv.x, lo.x, hi.x, fw.x) * coverage(uv.y, lo.y, hi.y, fw.y) * has_win;

		float rolli = floor(roll * 4096.0);
		vec3 coat = mix(mix(vec3(0.26, 0.42, 0.58), vec3(0.36, 0.52, 0.48), step(0.5, fract(roll * 7.0))), vec3(0.55, 0.45, 0.33), step(0.86, fract(roll * 13.0)));
		coat *= mix(0.45, 1.1, fract(roll * 29.0));
		float room = h21(cell + rolli * vec2(1.0, 3.0));
		float room2 = h21(cell + vec2(517.0, 133.0) + rolli);
		// Some buildings are nearly dark and some nearly all lit; the landmarks, which share a roll, are in between.
		// Offices light by the floor, flats by the room.
		float lf = lit_fraction * (neutral ? 1.0 : mix(0.25, 1.7, fract(roll * 17.0)));
		float floor_lit = step(h21(vec2(cell.y, rolli + 77.0)), lf * 1.1);
		float lit = curtain ? floor_lit * step(room, 0.72) : step(room, lf);
		vec3 light_col = lamp_colour(curtain ? 0.45 + 0.5 * fract(roll * 41.0) : room2 * 0.7) * (curtain ? 0.6 : 1.0);

		// ---- wall ----
		float top = max(base.r, max(base.g, base.b));
		float sat = (top - min(base.r, min(base.g, base.b))) / max(top, 1e-3);
		float brick = curtain || neutral ? 0.0 : smoothstep(0.3, 0.5, sat) * step(base.b, base.r);
		if (in_brick && has_win > 0.5) {
			base = mix(base, vec3(0.31, 0.115, 0.071), 0.48);
			brick = 1.0;
		} else if (in_stone && has_win > 0.5) {
			base = mix(base, vec3(0.54, 0.42, 0.29), 0.32);
		}
		vec3 wall = base;
		float wall_rough = neutral ? 0.85 : 0.88;
		float wall_metal = 0.0;
		vec2 tilt = vec2(0.0);
		// Blotches and rain streaks, on every ordinary wall.
		float streak = fbm(vec2(xm * 1.3, ym * 0.09) + roll * 9.0);
		// Brick: 215 x 65 mm stretchers on 10 mm joints, running bond.
		float course = ym / 0.075;
		float brick_w = clamp(1.5 - max(fwidth(course), fwidth(xm / 0.225) * 0.6) * 3.2, 0.0, 1.0) * brick;
		if (brick_w > 0.0) {
			float row = floor(course);
			float bx = xm / 0.225 + 0.5 * mod(row, 2.0);
			vec2 bf = vec2(fract(bx), fract(course));
			float aw = fwidth(course) * 0.7;
			float mx = box(bf.x, 0.045, 1.0, aw * 0.33);
			float my = box(bf.y, 0.13, 1.0, aw);
			float face = mx * my;
			float tone = mix(0.72, 1.2, h21(vec2(floor(bx), row)));
			vec3 mortar = vec3(0.42, 0.40, 0.37);
			wall = mix(wall, mix(mortar, base * tone, face), brick_w);
			tilt += vec2((1.0 - mx) * (bf.x < 0.5 ? -1.0 : 1.0), (1.0 - my) * (bf.y < 0.5 ? -1.0 : 1.0)) * 0.35 * brick_w;
		}
		// Fine grain, and on concrete, stone and panel a joint a floor and a bay. A house's painted walls have no joints.
		float panel_w = near * (1.0 - brick);
		if (panel_w > 0.0 && !curtain && !neutral) {
			float joint = house ? 0.0 : 1.0 - box(f.x, 0.012, 1.0, fw.x) * box(f.y, 0.014, 1.0, fw.y);
			float grain = vnoise(vec2(xm, ym) * 14.0);
			wall *= mix(1.0, mix(0.93, 1.05, grain) * (1.0 - 0.45 * joint), panel_w);
			wall_rough = mix(wall_rough, mix(0.75, 0.95, grain), panel_w);
		}
		if (!neutral) {
			float blotch = fbm(vec2(xm, ym) * 0.07 + roll * 40.0);
			wall *= mix(1.0, mix(0.72, 1.08, blotch) * mix(0.80, 1.04, streak), mid);
		}
		if (curtain && !neutral) {
			// What is not vision glass on a curtain wall: back-painted spandrel glass and metal caps.
			wall_rough = 0.22;
			wall_metal = 0.35;
			wall = mix(base * 0.7, coat * 0.5, 0.5);
			float cap = 1.0 - box(f.x, 0.03, 0.97, fw.x) * box(f.y, 0.015, 0.985, fw.y);
			wall = mix(wall, vec3(0.30, 0.31, 0.33), cap * near);
			wall_rough = mix(wall_rough, 0.45, cap * near);
			wall_metal = mix(wall_metal, 0.9, cap * near);
		}

		// ---- the opening, seen along the view ray ----
		vec3 vdir = normalize(world_pos - CAMERA_POSITION_WORLD);
		vec3 vf = vec3(dot(vdir, t3), dot(vdir, up3), max(-dot(vdir, n), 0.05));   // along the wall, up, inward
		float recess = curtain ? 0.05 : 0.22;                                       // metres from wall face to glass
		vec2 f2 = f + vf.xy / vf.z * recess / vec2(bay, floor_h);
		float open = box(f.x, lo.x, hi.x, fw.x) * box(f.y, lo.y, hi.y, fw.y) * has_win;
		float through = box(f2.x, lo.x, hi.x, fw.x) * box(f2.y, lo.y, hi.y, fw.y);
		// Segmental brick arches: the same curve at the face and at the recessed glazing, so that the underside shows
		// on oblique approaches.
		if (arched == 1 && has_win > 0.5) {
			float dx = (f.x - 0.5) / (wx * 0.5);
			float dx2 = (f2.x - 0.5) / (wx * 0.5);
			float crown = hi.y - ARCH_DROP * dx * dx;
			float aa = max(fw.y + abs(dx) * fw.x * 0.73, 0.0001);
			open *= 1.0 - smoothstep(crown - aa, crown + aa, f.y);
			through *= 1.0 - smoothstep(-aa, aa, f2.y - hi.y + ARCH_DROP * dx2 * dx2);
			float arch = box(f.y - crown, 0.0, 0.059, aa) * box(dx, -1.12, 1.12, fw.x * 3.0);
			wall = mix(wall, vec3(0.56, 0.38, 0.24), arch * near);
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
			float blind = step(curtain ? 0.88 : 0.62, room2) * step(1.0 - (0.25 + 0.75 * room), (f2.y - lo.y) / (hi.y - lo.y));
			float slat = 0.85 + 0.15 * step(0.5, fract(f2.y * floor_h / 0.05));
			room_albedo = mix(room_albedo, vec3(0.62, 0.60, 0.56) * slat, blind);
			room_emit = mix(room_emit, light_col * lit * 0.30 * slat, blind);
		}
		vec3 flat_emit = light_col * lit * 0.45;
		vec3 emit_mid = mix(light_col * mean_emit * (curtain ? 0.9 : 1.0), flat_emit, mid);
		vec3 emit = mix(emit_mid, (interiors > 0.5) ? room_emit : flat_emit, near) * lit_energy;
		// Coated curtain-wall glass reflects 15 to 45 % at normal incidence, tinted by its coating; clear double glazing
		// about 8 %. With metallic m the engine's F0 is mix(0.04 to 0.08, albedo, m). A landmark keeps its own panes.
		float see_in = near * step(0.5, interiors);
		vec3 glass_albedo = curtain ? mix(coat, room_albedo, see_in * 0.5) : mix(vec3(0.03, 0.035, 0.04), room_albedo, see_in);
		float glass_rough = mix(curtain ? 0.11 : 0.14, 0.05, mid * pane_wobble);   // unresolved, the panes' tilts are roughness
		float glass_metal = curtain ? mix(0.9, 0.5, see_in) : 0.0;
		if (neutral) {
			glass_albedo = mix(glass, room_albedo, see_in * 0.5);
			glass_rough = 0.12;
			glass_metal = 0.5;
		}

		// ---- sill: a stone strip under a punched window, with snow lying on it ----
		float sill = 0.0;
		float sill_snow = 0.0;
		if (!curtain && !neutral) {
			float sy = (lo.y - f.y) * floor_h;   // metres below the opening
			float sx = box(f.x, lo.x - 0.012, hi.x + 0.012, fw.x);
			sill = box(sy, 0.0, 0.09, fw.y * floor_h) * sx * near * has_win;
			sill_snow = box(sy, -0.05, 0.02, fw.y * floor_h) * sx * near * has_win;
			// Streaks run down from the ends of the sill.
			float under = smoothstep(0.0, 0.3, sy) * (1.0 - smoothstep(0.6, 1.6, sy)) * sx;
			wall *= 1.0 - 0.16 * under * streak * near * has_win;
		}

		// ---- trim: a stone building's surrounds, a brick one's piers, a belt course a floor on the other midrises ----
		if (has_win > 0.5 && !curtain && !neutral) {
			if (in_stone) {
				float casing = box(f.x, lo.x - 0.049, hi.x + 0.049, fw.x) * box(f.y, lo.y - 0.04, hi.y + 0.065, fw.y);
				float lintel = box(f.x, lo.x - 0.08, hi.x + 0.08, fw.x) * box(f.y, hi.y + 0.04, hi.y + 0.096, fw.y);
				wall = mix(wall, vec3(0.63, 0.54, 0.42), max(casing * 0.72, lintel) * near);
			}
			if (!house) {
				float band = box(f.y, 0.065, 0.13, fw.y) * mid;
				float pier = box(f.x, 0.04, 0.10, fw.x) * mid;
				wall = mix(wall, in_brick ? vec3(0.39, 0.30, 0.23) : vec3(0.48, 0.46, 0.42), 0.56 * (in_brick ? pier : band));
				wall *= 1.0 - 0.28 * box(f.y, 0.02, 0.065, fw.y) * near;
				if (!in_brick) {
					wall = mix(wall, snow, box(f.y, 0.13, 0.15 + 0.024 * streak, fw.y) * near);
				}
			}
		}

		// ---- compose ----
		vec3 alb = mix(wall, vec3(0.60, 0.59, 0.56), sill);
		alb = mix(alb, wall * 0.45, reveal * near);
		alb = mix(alb, glass_albedo, glass_w);
		float rough = mix(wall_rough, glass_rough, glass_w);
		float metal = mix(wall_metal, glass_metal, glass_w);
		alb = mix(alb, frame_col, frame);
		rough = mix(rough, 0.45, frame);
		metal = mix(metal, 0.0, frame);
		ALBEDO = mix(alb, snow, sill_snow);
		ROUGHNESS = mix(rough, 0.75, sill_snow);
		METALLIC = metal;
		SPECULAR = mix(0.5, 1.0, neutral ? 0.0 : glass_w);
		EMISSION = emit * glass_w * (1.0 - frame) * (1.0 - sill_snow);
		AO = 1.0 - 0.5 * reveal * near;
		AO_LIGHT_AFFECT = 0.6;

		// Glazing is never flat: each pane sits a fraction of a degree off, and sealed units bow.
		vec2 pane = (vec2(room, room2) - 0.5) * (curtain ? 0.030 : 0.016) + (f2 - vec2(0.5, OPEN_MID)) * (curtain ? 0.05 : 0.03);
		tilt += pane * glass_w * (1.0 - frame) * pane_wobble * mid * (neutral ? 0.0 : 1.0);
		NORMAL = normalize(mat3(VIEW_MATRIX) * normalize(n + t3 * tilt.x + up3 * tilt.y));
	}
}
