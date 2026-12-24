// Shop windows, lamps and dark panes of the street kits (scripts/street_kits.gd, task V7), all in one draw call a cell.
// An instance's colour is its light's, and its alpha says what it is: 0 a dark pane, 0.5 a lamp's own glass, 1 a window
// onto a shop. `lit` is one uniform on the one material they share, so evening comes to every cell at once.
// Behind a shop's window is the shop (task V19): one ray to its ceiling, its floor or the shelves on its back wall, as
// building.gdshader's rooms have. A lamp's glass is as much brighter than what it lights as a real one's, so that it blooms.
shader_type spatial;

uniform float lit : hint_range(0.0, 1.0) = 0.0;   // street_detail.gd's set_lamps_lit()
uniform vec3 pane : source_color = vec3(0.13, 0.17, 0.22);   // building.gdshader's glass
uniform float room_energy = 0.85;                 // V3's
uniform float lamp_energy = 7.0;

const float DEEP_M = 4.2;    // from the glass to the back wall
const float CEILING_M = 3.7;  // over the floor, and 0.25 over the panes' head
const float SHELF_M = 0.44;  // from one shelf to the next
const float LAMP_M = 1.5;    // from one ceiling lamp to the next

varying flat vec3 light;
varying flat vec2 kind;                           // 1 for a room, 1 for a lamp
varying flat vec3 size;                           // of the pane, in metres
varying vec3 on_pane;                             // metres from its middle
varying vec3 ray;                                 // from the eye, along the pane, up, and out of the wall
varying flat vec3 front;
varying flat vec2 stands;                         // metres along the street of the pane's middle, and the shop's own number

float h21(vec2 p) {
	uvec2 q = uvec2(ivec2(floor(p)));
	uint h = q.x * 1597334677u ^ q.y * 3812015801u;
	h = (h ^ (h >> 16u)) * 2246822519u;
	h ^= h >> 13u;
	return float(h >> 8u) * (1.0 / 16777216.0);
}

void vertex() {
	light = mix(COLOR.rgb / 12.92, pow((COLOR.rgb + 0.055) / 1.055, vec3(2.4)), step(0.04045, COLOR.rgb));
	kind = vec2(step(0.75, COLOR.a), step(0.25, COLOR.a) * step(COLOR.a, 0.75));
	size = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	on_pane = VERTEX * size;
	front = NORMAL;
	vec3 middle = MODEL_MATRIX[3].xyz;
	stands = vec2(dot(middle, MODEL_MATRIX[0].xyz) / size.x, floor(h21(floor(middle.xz / 24.0)) * 512.0));
	vec3 sees = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - CAMERA_POSITION_WORLD;
	ray = vec3(dot(sees, MODEL_MATRIX[0].xyz), dot(sees, MODEL_MATRIX[1].xyz), dot(sees, MODEL_MATRIX[2].xyz)) / size;
}

// What a shop shows along `r`, as a share of its light. `along` is metres along the street and `up` metres over the shop's floor, so
// that the panes of one shop look into one room.
vec3 shop(float along, float up, vec3 r, float ceiling, float seed) {
	float back = DEEP_M / max(-r.z, 1e-3);
	float over = r.y > 1e-3 ? (ceiling - up) / r.y : 1e6;
	float under = r.y < -1e-3 ? -up / r.y : 1e6;
	float reach = min(back, min(over, under));
	vec3 hit = vec3(along, up, 0.0) + r * reach;
	float lamps = abs(fract(hit.x / LAMP_M) - 0.5) * LAMP_M;  // to the nearest row of ceiling lamps
	if (reach == over) {
		vec2 off = vec2(lamps, (fract(-hit.z / LAMP_M) - 0.5) * LAMP_M);
		return mix(vec3(0.42, 0.40, 0.37), vec3(9.0), 1.0 - smoothstep(0.07, 0.10 + fwidth(hit.x), length(off)));
	}
	if (reach == under) {
		return vec3(0.13, 0.10, 0.08) * (0.6 + 0.5 * exp(-lamps * lamps * 2.0));
	}
	// Goods on shelves, of their own widths, heights and colours, with a gap here and there.
	float shelf = floor(hit.y / SHELF_M);
	float high = fract(hit.y / SHELF_M);
	float wide = 0.05 + 0.10 * h21(vec2(shelf, seed));
	float item = floor(hit.x / wide);
	float pick = h21(vec2(item, shelf + seed));
	vec3 goods = mix(mix(vec3(0.30, 0.11, 0.08), vec3(0.10, 0.15, 0.18), step(0.35, pick)), mix(vec3(0.52, 0.46, 0.36), vec3(0.13, 0.15, 0.11), step(0.85, pick)), step(0.62, pick));
	goods *= 0.6 + 0.8 * fract(pick * 17.0);
	float tall = 0.45 + 0.42 * fract(pick * 31.0);
	vec3 board = vec3(0.24, 0.17, 0.12);
	vec3 seen = high < 0.08 ? board : (high < tall && pick < 0.92 ? goods : board * 0.45);
	seen = mix(seen, vec3(0.22, 0.17, 0.12), smoothstep(0.3, 1.2, fwidth(hit.x) / wide));
	seen = hit.y > ceiling - 0.5 ? vec3(0.50, 0.44, 0.36) : seen;  // plaster over the top shelf
	// Each lamp throws a scallop of light down the wall.
	float falls = (ceiling - hit.y) / ceiling;
	return seen * (0.45 + 1.7 * exp(-lamps * lamps / (0.03 + 0.35 * falls)) * (1.0 - 0.55 * falls));
}

void fragment() {
	bool window = kind.x > 0.5 && front.z > 0.5;
	vec3 room = vec3(0.0);
	if (window && size.y > 1.2) {
		// Its panes share a head and not a sill, so its height is counted down from there.
		room = shop(stands.x + on_pane.x, CEILING_M - 0.25 + on_pane.y - size.y * 0.5, normalize(ray), CEILING_M, stands.y);
	} else if (kind.x > 0.5) {
		room = vec3(0.45 + 0.35 * on_pane.y / size.y);  // a hall, brighter towards its lamp
	}
	ALBEDO = mix(mix(pane * 0.5, pane * 0.3, kind.x), vec3(0.75, 0.74, 0.70), kind.y);
	ROUGHNESS = mix(0.08, 0.5, kind.y);
	vec3 bulbs = mix(light, vec3(0.80, 0.68, 0.54), 0.6);  // the shop's own are paler than the street's
	EMISSION = mix(room * bulbs, light, kind.y) * lit * (kind.x * room_energy * 1.5 + kind.y * lamp_energy);
	EMISSION += room * kind.x * (1.0 - lit) * 0.05;  // by day, what the street's light leaves of it
}
