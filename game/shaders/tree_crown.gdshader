// A streamed tree's detailed or middle crown (scripts/winter_trees.gd, tasks V13, V18), drawn inside its own band of
// distances: boughs and twigs cut out of the sprays of pipeline/60_sprays.py, and limbs in scanned bark.
shader_type spatial;
render_mode cull_disabled;

#include "res://shaders/tree_levels.gdshaderinc"
#include "res://shaders/tree_look.gdshaderinc"

uniform sampler2D sprays : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D sprays_form : filter_linear_mipmap_anisotropic, repeat_disable;
/** True for the middle crown, which also casts the shadow of the detailed one. */
uniform bool middle = false;
/** 1 for a cherry in bloom: `sprays` is then the one row of tree_blossom.webp (scripts/blossoms.gd). */
uniform float blossom = 0.0;
/** For the pictures of tools/bake_trees.gd: 0 the tree as it stands, 1 its colour, 2 its normal in its own frame. */
uniform int bake = 0;

varying flat vec3 roll;
varying vec3 own_normal;
varying vec3 world_up;
varying vec2 bark_m;

void vertex() {
	vec3 foot = MODEL_MATRIX[3].xyz;
	float d = tree_distance(foot, MAIN_CAM_INV_VIEW_MATRIX);
	float past_near = smoothstep(near_band.x, near_band.y, d);
	float past_far = smoothstep(far_band.x, far_band.y, d);
	if (IN_SHADOW_PASS) {
		// The detailed crown casts nothing (its nodes have shadows off). The middle one, the same trunk and boughs with
		// fewer cards, casts for both, and hands over to the tile half way through the far band with no dither in the shadow.
		past_near = 1.0;
		past_far = step(0.5, past_far);
	}
	keep = middle ? vec2(past_far, past_near) : vec2(past_near, 1.0);
	if (bake > 0) {
		keep = vec2(0.0, 1.0);
	}
	roll = bake > 0 ? vec3(0.5) : tree_hash(foot);
	bark_m = vec2(UV.x, UV.y * length(MODEL_MATRIX[1].xyz) * 0.25);
	own_normal = NORMAL * vec3(1.0, 0.25, 1.0);  // in the frame 4 m tall and 1 m round that the crowns are built in
	world_up = tree_normal(NORMAL, MODEL_MATRIX);
	mat3 back = inverse(MODEL_NORMAL_MATRIX);
	NORMAL = back * world_up;
	TANGENT = back * normalize(mat3(MODEL_MATRIX) * TANGENT);
	BINORMAL = back * normalize(cross(world_up, mat3(MODEL_MATRIX) * TANGENT));
	if (bake == 0) {
		// A breath of wind: the tips move a few centimetres.
		float sway = sin(TIME * 1.3 + foot.x * 0.7 + VERTEX.y * 9.0) + 0.5 * sin(TIME * 2.9 + foot.z + VERTEX.x * 5.0);
		VERTEX.xz += vec2(0.006, 0.004) * sway * COLOR.b;
	}
	bool spare = COLOR.a < 0.5 && UV.y > 0.5 && COLOR.g > clamp(length(MODEL_MATRIX[1].xyz) / 13.0, 0.35, 0.85);
	bool pile = foot.y < sea_level - SEABED_M;  // the tile draws those, near and far
	if (keep.x >= keep.y || (spare && bake == 0 && blossom < 0.5) || pile) {
		VERTEX = vec3(0.0);  // nothing of this tree is drawn at this level: every triangle is a point
	}
}

void fragment() {
	float at = dither_at(FRAGCOORD.xy);
	if (at < keep.x || at >= keep.y) {
		discard;
	}
	float open = COLOR.r;
	vec3 base;
	vec3 n = NORMAL;
	float lies = 0.0;
	if (COLOR.a > 0.5) {
		vec3 lean = surface_lean(bark_m, BARK);
		base = vec3(0.085, 0.066, 0.052) * surface_ratio(bark_m, BARK);
		// On top of a limb, and plastered up the side the storm came from.
		float drift = surface_noise(bark_m * vec2(9.0, 4.0)) * 0.45 + surface_noise(bark_m * vec2(31.0, 13.0)) * 0.35 + surface_noise(bark_m * vec2(83.0, 47.0)) * 0.2;
		lies = smoothstep(0.56, 0.74, max(world_up.y, dot(world_up, vec3(-0.76, 0.1, 0.64)) * 0.70) + (drift - 0.5) * 0.9 + (lean.x + lean.y) * 0.25);
		n = normalize(NORMAL + (TANGENT * lean.x + BINORMAL * lean.y) * 0.9 * (1.0 - lies));
		needles = 0.0;
		ROUGHNESS = 0.88;
	} else {
		vec2 on = blossom > 0.5 ? vec2(UV.x, UV.y * 2.0 - 1.0) : UV;
		vec4 c = texture(sprays, on);
		// A cut-out thins as its mips blur it; this puts back what it loses (Golus 2017).
		float cover = c.a * (1.0 + max(textureQueryLod(sprays, on).x, 0.0) * 0.28);
		if (bake == 0) {
			// A card seen along its own plane is a line: it wears away before it gets there.
			cover *= smoothstep(0.03, 0.20, abs(dot(normalize(cross(dFdx(VERTEX), dFdy(VERTEX))), VIEW)));
		}
		if (cover < 0.32 + 0.22 * fract(at * 7.0)) {
			discard;
		}
		vec3 form = texture(sprays_form, on).rgb;
		vec2 lean = form.xy * 2.0 - 1.0;
		bool twigs = UV.y > 0.5;
		float from_above = FRONT_FACING || twigs ? 1.0 : 0.0;
		float laden = twigs ? 0.10 : (COLOR.g - 1.0) * 0.45 + (roll.z - 0.5) * 0.14;
		lies = smoothstep(0.16, 0.40, form.b + laden) * from_above;
		base = c.rgb * (twigs ? vec3(1.7, 1.65, 1.6) : tree_tint(roll));
		base *= mix(0.38, 1.15, open) * mix(0.65, 1.0, from_above);
		if (blossom > 0.5) {
			base = c.rgb * vec3(1.0, 0.90, 0.94) * mix(0.80, 1.0, open);
			lies = 0.0;
		}
		n = normalize((FRONT_FACING ? NORMAL : -NORMAL) + (TANGENT * lean.x + BINORMAL * lean.y) * mix(0.8, 1.1, lies));
		needles = twigs ? blossom : 1.0 - lies;  // petals let light through too
		ROUGHNESS = 0.75;
	}
	base = mix(base, TREE_SNOW * mix(0.72, 1.0, open), lies);
	ALBEDO = base;
	AO = mix(0.55, 1.0, open);
	AO_LIGHT_AFFECT = 0.25;
	SPECULAR = 0.3;
	lit_specular = 0.3;
	NORMAL = n;
	if (bake > 0) {
		vec3 own = normalize(own_normal) * (FRONT_FACING ? 1.0 : -1.0);
		ALBEDO = vec3(0.0);
		SPECULAR = 0.0;
		EMISSION = bake == 1 ? base : vec3(own * 0.5 + 0.5);
	}
}
#define THROUGH mix(vec3(0.95, 1.0, 0.45), vec3(1.0, 0.90, 0.93), blossom)
#define SCATTERED (0.16 * blossom)
#include "res://shaders/tree_light.gdshaderinc"
