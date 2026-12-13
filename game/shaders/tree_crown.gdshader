// A streamed tree's detailed or middle crown (scripts/winter_trees.gd, task V13), drawn inside its own band of distances.
shader_type spatial;

#include "res://shaders/tree_levels.gdshaderinc"

/** True for the middle crown, which also casts the shadow of the detailed one. */
uniform bool middle = false;

void vertex() {
	float d = tree_distance(MODEL_MATRIX[3].xyz, MAIN_CAM_INV_VIEW_MATRIX);
	float past_near = smoothstep(near_band.x, near_band.y, d);
	float past_far = smoothstep(far_band.x, far_band.y, d);
	if (IN_SHADOW_PASS) {
		// The detailed crown casts nothing (its nodes have shadows off). The middle one, the same trunk and boughs without
		// the twigs, casts for both, and hands over to the tile half way through the far band with no dither in the shadow.
		past_near = 1.0;
		past_far = step(0.5, past_far);
	}
	keep = middle ? vec2(past_far, past_near) : vec2(past_near, 1.0);
	if (keep.x >= keep.y) {
		VERTEX = vec3(0.0);  // nothing of this tree is drawn at this level: every triangle is a point
	}
	COLOR.rgb = from_srgb(COLOR.rgb);
}

void fragment() {
	float at = dither_at(FRAGCOORD.xy);
	if (at < keep.x || at >= keep.y) {
		discard;
	}
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.85;
	SPECULAR = 0.5;
}
