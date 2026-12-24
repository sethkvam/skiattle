// A kilometre tile of lidar trees, each a card that turns to the camera and shows the near crowns' own picture from that
// side (tasks V13, V19). pipeline/61_far_trees.py took the pictures: each crown from 8 sides at 3 heights, its colour and
// its normals, so a card takes the light as the crown does. In a cell handed to streamed crowns (scripts/winter_trees.gd)
// only the trees past the far band are drawn.
shader_type spatial;
render_mode cull_disabled;

#include "res://shaders/tree_levels.gdshaderinc"
#include "res://shaders/tree_look.gdshaderinc"

uniform sampler2DArray pictures : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2DArray pictures_form : filter_linear_mipmap, repeat_disable;

// The marked cells: 16 rows along z, four to a vector, each with one bit per cell along x. They belong to the tile's node,
// so marking a cell writes one vector and the tile's MultiMesh stays as it was loaded.
instance uniform ivec4 rows_0;
instance uniform ivec4 rows_1;
instance uniform ivec4 rows_2;
instance uniform ivec4 rows_3;

// What a picture covers of the frame the crowns are built in, 4 m tall and 1 m round (tools/bake_trees.gd): COVERS_M, half
// of that across, and the heights it was taken from.
const float COVERS_M = 4.6;
const vec3 HEIGHTS = vec3(0.0, 28.0, 60.0);
const float SIDES = 8.0;

varying flat vec3 roll;
varying flat float crown;    // 0 to 2 firs, 3 to 5 broadleaves
varying flat float side;     // which of the 8 sides faces the camera, and how far on to the next
varying flat vec2 height;    // which of the 3 heights likewise, and how much shorter the trunk looks from here
varying flat float below;    // 0 level with the tree or above it, 1 from 30 degrees below
varying flat vec3 way_x;     // from the crowns' frame to the world, for its normals
varying flat vec3 way_y;
varying flat vec3 way_z;
varying flat float pile;     // 1 on piles standing in the water

bool marked(vec3 foot) {
	// A tile starts on a multiple of 1,024 m, so the low four bits of the world's cell are the cell within the tile.
	ivec2 cell = ivec2(floor(foot.xz / 64.0)) & ivec2(15);
	ivec4 four = cell.y < 8 ? (cell.y < 4 ? rows_0 : rows_1) : (cell.y < 12 ? rows_2 : rows_3);
	return ((four[cell.y & 3] >> cell.x) & 1) == 1;
}

void vertex() {
	vec3 foot = MODEL_MATRIX[3].xyz;
	mat3 m = mat3(MODEL_MATRIX);
	vec3 scale2 = vec3(dot(m[0], m[0]), dot(m[1], m[1]), dot(m[2], m[2]));
	const vec3 TO_FRAME = vec3(1.0, 4.0, 1.0);  // from the unit space of the pipeline's trees

	// The eye in the tree's own space: a line of sight stays one however the tree is stretched.
	bool parallel = PROJECTION_MATRIX[3][3] == 1.0;  // a directional light's shadow map
	vec3 eye = parallel ? INV_VIEW_MATRIX[2].xyz * 1e5 : INV_VIEW_MATRIX[3].xyz - foot;
	eye = (eye * m) / scale2;
	vec3 to_eye = normalize(eye * TO_FRAME - (parallel ? vec3(0.0) : vec3(0.0, 2.0, 0.0)));
	vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), to_eye + vec3(1e-5, 0.0, 0.0)));
	vec3 up = cross(to_eye, right);
	vec3 at = vec3(0.0, 2.0, 0.0) + (right * VERTEX.x * 0.5 + up * VERTEX.y) * COVERS_M;
	VERTEX = at / TO_FRAME;
	if (!parallel) {
		// Stand the card at the front of the crown, which changes nothing of what is seen of it but what it hides.
		VERTEX = mix(VERTEX, eye, min(0.7 / length(eye.xz), 0.5));
	}

	float turn = atan(to_eye.x, to_eye.z) / TAU * SIDES;
	side = mod(turn, SIDES);
	float over = degrees(asin(clamp(to_eye.y, -1.0, 1.0)));
	height.x = over < HEIGHTS.y ? max(over, 0.0) / HEIGHTS.y : 1.0 + min((over - HEIGHTS.y) / (HEIGHTS.z - HEIGHTS.y), 1.0);
	below = smoothstep(2.0, -30.0, over);
	height.y = cos(radians(clamp(over, -50.0, 68.0)));
	roll = tree_hash(foot);
	crown = float(tree_crown(foot)) + (COLOR.r > 0.5 ? 3.0 : 0.0);
	way_x = m[0] / scale2.x;
	way_y = m[1] / scale2.y * 4.0;
	way_z = m[2] / scale2.z;

	keep = vec2(0.0, 1.0);
	pile = foot.y < sea_level - SEABED_M ? 1.0 : 0.0;
	if (foot.y < sea_level - DEEP_M) {
		VERTEX = vec3(0.0);
	} else if (pile > 0.5) {
		// A pile 0.7 m across, upright, a little out of the water and a little into it.
		vec3 flat_right = normalize(m * right);
		vec3 stands = vec3(foot.x, sea_level, foot.z) + flat_right * UV.x * 0.7 - flat_right * 0.35
				+ vec3(0.0, mix(PILE_M * (0.7 + 0.6 * roll.x), -1.0, UV.y), 0.0);
		VERTEX = ((stands - foot) * m) / scale2;
		way_x = flat_right;
		way_z = normalize(cross(flat_right, vec3(0.0, 1.0, 0.0)));
	} else if (marked(foot)) {
		keep.y = smoothstep(far_band.x, far_band.y, tree_distance(foot, MAIN_CAM_INV_VIEW_MATRIX));
		if (IN_SHADOW_PASS) {
			keep.y = step(0.5, keep.y);
		}
		if (keep.y <= 0.0) {
			VERTEX = vec3(0.0);
		}
	}
}

void fragment() {
	float at = dither_at(FRAGCOORD.xy, 0);
	if (at >= keep.y) {
		discard;
	}
	if (pile > 0.5) {
		float round_ = UV.x * 2.0 - 1.0;
		vec3 out_ = normalize(way_x * round_ + way_z * sqrt(max(1.0 - round_ * round_, 0.0)));
		vec2 on = vec2(UV.x * 0.9 + roll.y * 7.0, UV.y * 5.0);
		float cap = 1.0 - smoothstep(0.045, 0.06, UV.y);
		needles = 0.0;
		ALBEDO = mix(vec3(0.075, 0.060, 0.047) * surface_ratio(on, BARK) * mix(1.0, 0.35, smoothstep(0.60, 0.72, UV.y)), TREE_SNOW, cap);
		NORMAL = normalize((VIEW_MATRIX * vec4(mix(out_, vec3(0.0, 1.0, 0.0), cap), 0.0)).xyz);
		ROUGHNESS = 0.85;
		SPECULAR = 0.3;
		lit_specular = 0.3;
	} else {
	// Two sides mix over the middle of the turn between them, and two heights by the dither.
	float up = min(floor(height.x) + step(dither_at(FRAGCOORD.xy, 2), smoothstep(0.3, 0.7, fract(height.x))), 2.0);
	vec2 uv = vec2(UV.x, 0.5 + (UV.y - 0.5) * cos(radians(HEIGHTS[int(up)])) / height.y);
	if (uv.y < 0.0 || uv.y > 1.0) {
		discard;
	}
	float first = crown * 24.0 + up * 8.0;
	float a = floor(side);
	float b = mod(a + 1.0, SIDES);
	float to_b = smoothstep(0.35, 0.65, side - a);
	float thin = dither_at(FRAGCOORD.xy, 1);
	vec4 c = mix(texture(pictures, vec3(uv, first + a)), texture(pictures, vec3(uv, first + b)), to_b);
	float lod = textureQueryLod(pictures, uv).x;
	if (crown < 3.0) {
		if (c.a * (1.0 + lod * 0.25) < 0.30 + 0.30 * thin) {
			discard;
		}
	} else if (c.a * mix(1.25, 1.10, clamp(lod * 0.5, 0.0, 1.0)) < 0.08 + 0.88 * thin) {
		// Bare twigs are finer than a texel: each lets through the share of the light that passes between them.
		discard;
	}
	vec3 form = mix(texture(pictures_form, vec3(uv, first + a)).rgb, texture(pictures_form, vec3(uv, first + b)).rgb, to_b) * 2.0 - 1.0;
	vec3 n = normalize(way_x * form.x + way_y * form.y + way_z * form.z);
	float snow = smoothstep(0.08, 0.35, c.r);
	needles = crown < 3.0 ? 1.0 - snow : 0.0;
	ALBEDO = c.rgb * mix(vec3(1.0), tree_tint(roll), needles);
	// From below, a fir shows the undersides of its boughs, which hold no snow.
	ALBEDO *= mix(1.0, 0.22, below * snow * step(crown, 2.5));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	AO = 0.62;
	AO_LIGHT_AFFECT = 0.25;
	ROUGHNESS = 0.8;
	SPECULAR = 0.3;
	lit_specular = 0.3;
	}
}
// What the sun leaves of a crown whose own boughs stand in its way: matched by eye and by level to the near crowns, which
// have it from the shadow map.
// A bare crown stops far less of it.
#define SELF_SHADE(ndl) mix(crown < 3.0 ? 0.05 : 0.22, crown < 3.0 ? 0.40 : 0.85, smoothstep(0.0, 1.0, ndl))
#include "res://shaders/tree_light.gdshaderinc"
