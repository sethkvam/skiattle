// V4 look development, direction "photoreal": a procedural PBR facade for the pipeline's buildings.
// Same inputs as shaders/building.gdshader (vertex colour rgb = facade albedo in sRGB, a = style: 0 blank,
// 0.5 punched windows, 1 curtain wall; flat normals; up-facing faces are snow roofs) and the same window
// grid, so the far city keeps its tone. What it adds, each faded out as a window cell shrinks on screen:
//   near (a cell over ~20 px): a recessed opening with a reveal, frame and snow-topped sill; a room behind
//       the glass (interior mapping: one ray against a box, no texture); panes tilted and bowed a little so
//       reflections break up the way real glazing does; brick courses, panel joints, streaks under sills;
//   mid  (a cell over ~2 px): a flat window whose room is lit or dark by its cell's hash;
//   far: the box-filtered mean of both, as the shipped shader does.
// Nothing here is a texture: hashes and value noise only (the brief's rule). Real texture sets would replace
// the brick, concrete and grime functions.
shader_type spatial;

uniform vec3 snow : source_color = vec3(0.90, 0.92, 0.95);
uniform float lit_fraction = 0.05;   // share of rooms with their lights on
uniform float lit_energy = 0.0;      // radiance of a lit room's light, in scene units
uniform float interiors = 1.0;       // 0 skips the room ray (the cheap tier)
uniform float pane_wobble = 1.0;     // 0 keeps panes flat

varying vec3 world_pos;
varying vec3 world_normal;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float hf21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

// Integer hashes of lattice points: the map is 20 km across, and a float hash of coordinates that large
// bands (it showed as corduroy across the snow).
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
	vec3 base = srgb_to_linear(COLOR.rgb);
	if (n.y > 0.6) {
		// Roof snow: wind-packed, with drifts a little brighter than the scoured patches.
		float drift = fbm(world_pos.xz * 0.21);
		float px = fwidth(world_pos.x) + fwidth(world_pos.z);
		ALBEDO = snow * mix(0.90, 1.0, mix(0.5, drift, clamp(1.0 - px * 0.3, 0.0, 1.0)));
		ROUGHNESS = 0.72;
		SPECULAR = 0.3;
	} else {
		float style = COLOR.a;
		bool curtain = style > 0.75;
		float has_win = step(0.2, style);
		// One number per building, near enough: the facade colour (tiles are merged, so there is no id).
		float bid = hf21(COLOR.rg * 91.7 + COLOR.b * 13.1);
		// Keep the floor spacing while varying the rhythm of the masonry bays.
		bool warehouse = !curtain && bid < 0.36;
		bool townhouse = !curtain && bid > 0.69;
		float bay = curtain ? 1.6 : (warehouse ? 3.9 : (townhouse ? 2.55 : 3.2));
		float floor_h = curtain ? 4.0 : 3.4;
		vec3 t3 = normalize(vec3(-n.z, 0.0, n.x) + vec3(1e-6, 0.0, 0.0));
		vec3 up3 = cross(t3, n);
		float xm = dot(world_pos, t3);
		float ym = world_pos.y;
		vec2 uv = vec2(xm / bay, ym / floor_h);
		vec2 cell = floor(uv);
		vec2 f = fract(uv);
		vec2 fw = fwidth(uv);
		float fwm = max(fw.x, fw.y);
		float near = clamp((0.08 - fwm) / 0.05, 0.0, 1.0);   // 1 once a cell is over ~33 px, 0 under ~12 px
		float mid = clamp((0.6 - fwm) / 0.3, 0.0, 1.0);      // 1 over ~3 px, 0 under ~1.7 px
		float wx = curtain ? 0.88 : (warehouse ? 0.74 : 0.45);
		float wy = curtain ? 0.72 : (townhouse ? 0.64 : 0.5);
		vec2 lo = vec2(0.5 - 0.5 * wx, 0.55 - 0.5 * wy);
		vec2 hi = vec2(0.5 + 0.5 * wx, 0.55 + 0.5 * wy);
		float win_far = coverage(uv.x, lo.x, hi.x, fw.x) * coverage(uv.y, lo.y, hi.y, fw.y) * has_win;

		float bidi = floor(bid * 4096.0);
		vec3 coat = mix(mix(vec3(0.26, 0.42, 0.58), vec3(0.36, 0.52, 0.48), step(0.5, fract(bid * 7.0))), vec3(0.55, 0.45, 0.33), step(0.86, fract(bid * 13.0)));
		coat *= mix(0.45, 1.1, fract(bid * 29.0));
		float room = h21(cell + bidi * vec2(1.0, 3.0));
		float room2 = h21(cell + vec2(517.0, 133.0) + bidi);
		// Offices light by the floor, flats by the room.
		// Some buildings are nearly dark and some nearly all lit.
		float lf = lit_fraction * mix(0.25, 1.7, fract(bid * 17.0));
		float floor_lit = step(h21(vec2(cell.y, bidi + 77.0)), lf * 1.1);
		float lit = curtain ? floor_lit * step(room, 0.72) : step(room, lf);
		vec3 light_col = lamp_colour(curtain ? 0.45 + 0.5 * fract(bid * 41.0) : room2 * 0.7) * (curtain ? 0.6 : 1.0);

		// ---- wall ----
		float sat = (max(base.r, max(base.g, base.b)) - min(base.r, min(base.g, base.b))) / max(max(base.r, max(base.g, base.b)), 1e-3);
		float brick = curtain ? 0.0 : smoothstep(0.3, 0.5, sat) * step(base.b, base.r);
		// Colour stays tied to the building across tile boundaries.
		if (warehouse && has_win > 0.5) {
			base = mix(base, vec3(0.31,0.115,0.071), 0.48);
			brick = 1.0;
		} else if (townhouse && has_win > 0.5) {
			base = mix(base, vec3(0.54,0.42,0.29), 0.32);
		}
		vec3 wall = base;
		float wall_rough = 0.88;
		vec2 tilt = vec2(0.0);
		// Blotches and rain streaks, on every wall.
		float blotch = fbm(vec2(xm, ym) * 0.07 + bid * 40.0);
		float streak = fbm(vec2(xm * 1.3, ym * 0.09) + bid * 9.0);
		float grime = mix(1.0, mix(0.72, 1.08, blotch) * mix(0.80, 1.04, streak), mid);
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
		// Concrete, stone, panel: a joint a floor and a bay, and fine grain.
		float panel_w = near * (1.0 - brick);
		if (panel_w > 0.0 && !curtain) {
			float joint = 1.0 - box(f.x, 0.012, 1.0, fw.x) * box(f.y, 0.014, 1.0, fw.y);
			float grain = vnoise(vec2(xm, ym) * 14.0);
			wall *= mix(1.0, mix(0.93, 1.05, grain) * (1.0 - 0.45 * joint), panel_w);
			wall_rough = mix(wall_rough, mix(0.75, 0.95, grain), panel_w);
		}
		wall *= grime;
		float wall_metal = 0.0;
		if (curtain) {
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
		// Segmental brick arches. Use the same curve at the face and the
		// recessed glazing so the underside is visible on oblique approaches.
		if (warehouse && has_win > 0.5 && COLOR.r > COLOR.b * 1.12) {
			float dx = (f.x - 0.5) / (wx * 0.5);
			float dx2 = (f2.x - 0.5) / (wx * 0.5);
			float crown = hi.y - 0.135 * dx * dx;
			float aa = max(fw.y + abs(dx) * fw.x * 0.73, 0.0001);
			open *= 1.0 - smoothstep(crown-aa, crown+aa, f.y);
			through *= 1.0 - smoothstep(-aa, aa, f2.y-hi.y+0.135*dx2*dx2);
			float arch = box(f.y-crown,0.0,0.059,aa) * box(dx,-1.12,1.12,fw.x*3.0);
			wall = mix(wall, vec3(0.56,0.38,0.24), arch*near);
		}
		float glass_near = open * through;
		float reveal = open * (1.0 - through);
		float glass_w = mix(win_far, glass_near, near);

		// Frame and one sash bar, in metres from the glass edge.
		vec2 edge_m = min(f2 - lo, hi - f2) * vec2(bay, floor_h);
		float frame_m = curtain ? 0.035 : 0.06;
		float frame = 1.0 - smoothstep(frame_m - fw.x * bay, frame_m + fw.x * bay, min(edge_m.x, edge_m.y));
		if (!curtain) {
			float bar = abs(f2.x - 0.5) * bay;
			frame = max(frame, 1.0 - smoothstep(0.025 - fw.x * bay, 0.025 + fw.x * bay, bar));
		}
		if (warehouse) {
			float muntin = min(abs(abs(f2.x-0.5)-0.185)*bay, abs(f2.y-0.57)*floor_h);
			frame = max(frame, 1.0-smoothstep(0.018,0.035+fwm*bay,muntin));
		}
		frame *= glass_near * near;
		vec3 frame_col = mix(vec3(0.03, 0.03, 0.035), vec3(0.55, 0.54, 0.50), step(0.6, bid));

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
			float blind = step(curtain ? 0.88 : 0.62, room2) * step(1.0 - (0.25 + 0.75 * room) * 1.0, (f2.y - lo.y) / (hi.y - lo.y));
			float slat = 0.85 + 0.15 * step(0.5, fract(f2.y * floor_h / 0.05));
			room_albedo = mix(room_albedo, vec3(0.62, 0.60, 0.56) * slat, blind);
			room_emit = mix(room_emit, light_col * lit * 0.30 * slat, blind);
		}
		vec3 flat_emit = light_col * lit * 0.45;
		vec3 emit_mid = mix(light_col * mean_emit * (curtain ? 0.9 : 1.0), flat_emit, mid);
		vec3 emit = mix(emit_mid, (interiors > 0.5) ? room_emit : flat_emit, near) * lit_energy;
		// Coated curtain-wall glass reflects 15 to 45 % at normal incidence, tinted by its coating; clear
		// double glazing about 8 %. With metallic m the engine's F0 is mix(0.04 to 0.08, albedo, m).
		float see_in = near * step(0.5, interiors);
		vec3 glass_albedo = curtain ? mix(coat, room_albedo, see_in * 0.5) : mix(vec3(0.03, 0.035, 0.04), room_albedo, see_in);

		// ---- sill: a stone strip under a punched window, with snow lying on it ----
		float sill = 0.0;
		float sill_snow = 0.0;
		if (!curtain) {
			float sy = (lo.y - f.y) * floor_h;   // metres below the opening
			float sx = box(f.x, lo.x - 0.012, hi.x + 0.012, fw.x);
			sill = box(sy, 0.0, 0.09, fw.y * floor_h) * sx * near * has_win;
			sill_snow = box(sy, -0.05, 0.02, fw.y * floor_h) * sx * near * has_win;
			// Streaks run down from the ends of the sill.
			float under = smoothstep(0.0, 0.3, sy) * (1.0 - smoothstep(0.6, 1.6, sy)) * sx;
			wall *= 1.0 - 0.16 * under * streak * near;
		}

		// ---- compose ----
		if (has_win > 0.5 && !curtain) {
			if (townhouse) {
				float casing = box(f.x,lo.x-0.049,hi.x+0.049,fw.x) * box(f.y,lo.y-0.04,hi.y+0.065,fw.y);
				float lintel = box(f.x,lo.x-0.08,hi.x+0.08,fw.x) * box(f.y,hi.y+0.04,hi.y+0.096,fw.y);
				wall = mix(wall,vec3(0.63,0.54,0.42),max(casing*0.72,lintel)*near);
			}
			float band = box(f.y, 0.065, 0.13, fw.y) * mid;
			float pier = box(f.x, 0.04, 0.10, fw.x) * mid;
			vec3 trim = warehouse ? vec3(0.39,0.30,0.23) : vec3(0.48,0.46,0.42);
			wall = mix(wall, trim, 0.56 * (warehouse ? pier : band));
			wall *= 1.0 - 0.28 * box(f.y, 0.02, 0.065, fw.y) * near;
			float ledge = box(f.y, 0.13, 0.15 + 0.024 * streak, fw.y);
			if (!warehouse) wall = mix(wall, snow, ledge * near);
		}
		vec3 alb = wall;
		float rough = wall_rough;
		float metal = wall_metal;
		float spec = 0.5;
		alb = mix(alb, vec3(0.60, 0.59, 0.56), sill);
		alb = mix(alb, wall * 0.45, reveal * near);
		alb = mix(alb, glass_albedo, glass_w);
		// Unresolved, the panes' tilts are roughness (their variance widens the lobe).
		rough = mix(rough, mix(curtain ? 0.11 : 0.14, 0.05, mid * pane_wobble), glass_w);
		metal = mix(metal, curtain ? mix(0.9, 0.5, see_in) : 0.0, glass_w);
		spec = mix(spec, 1.0, glass_w);
		alb = mix(alb, frame_col, frame);
		rough = mix(rough, 0.45, frame);
		metal = mix(metal, 0.0, frame);
		alb = mix(alb, snow, sill_snow);
		rough = mix(rough, 0.75, sill_snow);
		ALBEDO = alb;
		ROUGHNESS = rough;
		METALLIC = metal;
		SPECULAR = spec;
		EMISSION = emit * glass_w * (1.0 - frame) * (1.0 - sill_snow);
		AO = 1.0 - 0.5 * reveal * near;
		AO_LIGHT_AFFECT = 0.6;

		// Glazing is never flat: each pane sits a fraction of a degree off, and sealed units bow.
		vec2 pane = (vec2(room, room2) - 0.5) * (curtain ? 0.030 : 0.016) + (f2 - vec2(0.5, 0.55)) * (curtain ? 0.05 : 0.03);
		tilt += pane * glass_w * (1.0 - frame) * pane_wobble * mid;
		vec3 nw = normalize(n + t3 * tilt.x + up3 * tilt.y);
		NORMAL = normalize(mat3(VIEW_MATRIX) * nw);
	}
}
