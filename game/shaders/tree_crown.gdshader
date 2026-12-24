// A streamed tree's detailed or middle crown (scripts/winter_trees.gd, tasks V13, V19), drawn inside its own band of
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

const float GIRTHS = 0.1;  // tree_crowns.gd's
const float SUNK_M = 0.16;  // how far the ends of the roots go under the snow

varying flat vec3 roll;
varying vec3 own_normal;
varying vec3 world_up;
varying vec2 bark_m;
varying float foot_m;    // metres over the snow it stands in
varying flat vec3 ground_up;  // the snow's own normal there, before the camera
varying flat float banked;    // 1 where snow lies, 0 on a face too steep for it
varying vec2 blossom_m;
varying vec3 out_;       // from the middle of the crown, before the camera and in the tree's own frame
varying vec3 own_out;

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
	float tall = length(MODEL_MATRIX[1].xyz);
	// As many whole metres of bark as go round the limb, so that it joins up.
	bark_m = vec2(UV.x * max(round(6.283 * COLOR.g * GIRTHS * length(MODEL_MATRIX[0].xyz)), 1.0), UV.y * tall * 0.25);
	// The ground stands over the foot the lidar's trees were given by INSTANCE_CUSTOM.x, and rises by yz of it a metre east and south
	// (winter_trees.gd): the tree stands in it, and its roots lie along it. A trunk's lowest ring stays at the foot, under the snow.
	foot_m = VERTEX.y * tall;
	// Boughs, which reach far out, follow a slope by half a metre at most.
	float lies_by = dot((MODEL_MATRIX * vec4(VERTEX.x, 0.0, VERTEX.z, 0.0)).xz, INSTANCE_CUSTOM.yz);
	float buried = INSTANCE_CUSTOM.x + (COLOR.a > 0.5 ? lies_by : clamp(lies_by, -0.5, 0.5));
	if (COLOR.a < 0.5 || VERTEX.y > 0.0005) {
		VERTEX.y += (max(INSTANCE_CUSTOM.x - SUNK_M, 0.0) * (1.0 - smoothstep(0.0, max(2.0, INSTANCE_CUSTOM.x * 2.5), foot_m))
				+ (buried - INSTANCE_CUSTOM.x) * (1.0 - smoothstep(0.0, 1.2, foot_m))) / tall;
	}
	foot_m = VERTEX.y * tall - buried;
	ground_up = mat3(VIEW_MATRIX) * normalize(vec3(-INSTANCE_CUSTOM.y, 1.0, -INSTANCE_CUSTOM.z));
	banked = 1.0 - smoothstep(0.7, 1.1, length(INSTANCE_CUSTOM.yz));
	blossom_m = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz + (MODEL_MATRIX * vec4(VERTEX, 1.0)).yy * vec2(0.6, -0.8);
	own_out = normalize(VERTEX * vec3(1.0, 4.0, 1.0) - vec3(0.0, 2.1, 0.0));
	out_ = (VIEW_MATRIX * vec4(tree_normal(own_out * vec3(1.0, 0.25, 1.0), MODEL_MATRIX), 0.0)).xyz;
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
	float at = dither_at(FRAGCOORD.xy, 0);
	if (at < keep.x || at >= keep.y) {
		discard;
	}
	float open = COLOR.r;
	vec3 base;
	vec3 n = NORMAL;
	float lies = 0.0;
	if (COLOR.a > 0.5) {
		vec3 lean;
		if (UV.x > 2.0) {
			// A fir's: thick plates between furrows.
			lean = surface_lean(bark_m, BARK_PINE);
			vec3 plates = surface_ratio(bark_m, BARK_PINE);
			base = vec3(0.088, 0.068, 0.053) * mix(vec3(dot(plates, vec3(0.333))), plates, 0.35);
		} else {
			// The willow was scanned with its grain leaning: this stands it up.
			const float LEANS = 0.55;
			vec2 grain = vec2(bark_m.x + bark_m.y * LEANS, bark_m.y);
			lean = surface_lean(grain, BARK);
			lean.y -= lean.x * LEANS;
			base = vec3(0.085, 0.066, 0.052) * surface_ratio(grain, BARK);
		}
		// On top of a limb, and plastered up the side the storm came from.
		float drift = surface_noise(bark_m * vec2(9.0, 4.0)) * 0.45 + surface_noise(bark_m * vec2(31.0, 13.0)) * 0.35 + surface_noise(bark_m * vec2(83.0, 47.0)) * 0.2;
		lies = smoothstep(0.56, 0.74, max(world_up.y, dot(world_up, vec3(-0.76, 0.1, 0.64)) * 0.70) + (drift - 0.5) * 0.9 + (lean.x + lean.y) * 0.25);
		// Snow banks up round the foot.
		lies = max(lies, (1.0 - smoothstep(0.06, 0.24, foot_m + (drift - 0.5) * 0.40)) * banked);
		n = normalize(NORMAL + (TANGENT * lean.x + BINORMAL * lean.y) * 0.9 * (1.0 - lies));
		// The bank turns into the ground, and takes its light.
		float level = lies * (1.0 - smoothstep(-0.02, 0.22, foot_m));
		n = normalize(mix(n, ground_up, level));
		open = mix(open, 1.0, level);
		needles = 0.0;
		ROUGHNESS = 0.88;
	} else {
		vec2 on = blossom > 0.5 ? vec2(UV.x, UV.y * 2.0 - 1.0) : UV;
		vec4 c = texture(sprays, on);
		bool twigs = UV.y > 0.5;
		// A cut-out thins as its mips blur it; this puts back what it loses (Golus 2017). Bare twigs finer than a pixel let
		// through the share of the light that passes between them instead.
		float lod = max(textureQueryLod(sprays, on).x, 0.0);
		float fine = twigs && blossom < 0.5 ? smoothstep(0.6, 2.0, lod) : 0.0;
		float cover = c.a * mix(1.0 + lod * 0.28, bake > 0 ? 0.85 : 0.60, fine);
		if (bake == 0) {
			// A card seen along its own plane is a line: it wears away before it gets there.
			float faces = abs(dot(normalize(cross(dFdx(VERTEX), dFdy(VERTEX))), VIEW));
			cover *= smoothstep(0.03, 0.20, faces);
			if (blossom > 0.5) {
				// Close to, flowers drawn out along the card would show what it is.
				cover *= smoothstep(0.22, 0.42, faces + smoothstep(6.0, 22.0, length(VERTEX)) * 0.4);
			}
		}
		if (blossom > 0.5) {
			// Sky shows between the sprays, and those at the lens itself give way to it.
			cover *= 1.0 - smoothstep(0.50, 0.62, surface_noise(blossom_m * 1.7) * 0.6 + surface_noise(blossom_m.yx * 4.1 + 9.0) * 0.4);
			cover *= smoothstep(0.8, 2.4, length(VERTEX));
		}
		if (cover < mix(0.32, 0.05, fine) + mix(0.22, 0.90, fine) * dither_at(FRAGCOORD.xy, 1)) {
			discard;
		}
		vec3 form = texture(sprays_form, on).rgb;
		vec2 lean = form.xy * 2.0 - 1.0;
		float from_above = FRONT_FACING || twigs ? 1.0 : 0.0;
		float thin = 0.0;
		float laden = twigs ? -0.04 : (COLOR.g - 1.0) * 0.45 + (roll.z - 0.5) * 0.14;
		lies = smoothstep(0.16, 0.40, form.b + laden) * from_above;
		lies = mix(lies, 0.62 * smoothstep(0.02, 0.45, form.b), fine);
		if (!middle && !twigs && from_above > 0.0) {
			// Snow on a bough is a pillow with a round edge: its height falls away over the last few centimetres.
			const vec2 STEP = vec2(1.6 / 2048.0, 0.0);
			vec2 rise = vec2(texture(sprays_form, on + STEP.xy).b - texture(sprays_form, on - STEP.xy).b,
					texture(sprays_form, on + STEP.yx).b - texture(sprays_form, on - STEP.yx).b);
			vec2 round_ = clamp(-rise * vec2(1.0, -1.0) * 7.0, -1.6, 1.6);
			// Its edge crumbles, needles stand up through it where it is thin, and a dusting lies between the pillows.
			float crumbs = surface_noise(on * 90.0) * 0.55 + surface_noise(on * 270.0) * 0.45 - 0.5;
			float needle = clamp(c.g / 0.037 - 1.0, -1.0, 1.0);
			float deep = form.b + laden + crumbs * 0.40 - needle * 0.20;
			float dusted = smoothstep(0.02, 0.30, form.b) * smoothstep(-0.35, 0.75, needle + crumbs * 0.8);
			lies = max(smoothstep(0.16, 0.46, deep), 0.42 * dusted) * from_above;
			lean = mix(lean, round_ + crumbs * 0.5, lies);
			thin = 1.0 - smoothstep(0.25, 0.85, deep);
		}
		base = c.rgb * (twigs ? vec3(1.7, 1.65, 1.6) : tree_tint(roll) * 1.35);
		base *= mix(0.55, 1.10, open) * mix(0.80, 1.0, from_above);
		open *= 1.0 - thin * 0.45;  // the light that goes into the thin edge of a pillow is lost among the needles
		if (blossom > 0.5) {
			base = c.rgb * vec3(1.0, 0.90, 0.94) * mix(0.80, 1.0, open);
			lies = 0.0;
		}
		n = normalize((FRONT_FACING ? NORMAL : -NORMAL) + (TANGENT * lean.x + BINORMAL * lean.y) * mix(0.8, 1.1, lies));
		// The finer the twigs, the more they take the light as one round cloud and the less as cards.
		n = twigs && blossom < 0.5 ? normalize(mix(n, normalize(out_), mix(0.35, 0.80, fine))) : n;
		needles = twigs ? blossom : 1.0 - lies;  // petals let light through too
		ROUGHNESS = 0.75;
	}
	base = mix(base, TREE_SNOW * mix(0.72, 1.0, open), lies);
	ALBEDO = base;
	AO = mix(0.68, 1.0, open);
	AO_LIGHT_AFFECT = 0.25;
	SPECULAR = 0.3;
	lit_specular = 0.3;
	NORMAL = n;
	if (bake > 0) {
		vec3 own = normalize(own_normal) * (FRONT_FACING ? 1.0 : -1.0);
		if (COLOR.a < 0.5 && UV.y > 0.5) {
			own = normalize(mix(own, normalize(own_out), 0.80));
		}
		ALBEDO = vec3(0.0);
		SPECULAR = 0.0;
		EMISSION = bake == 1 ? base : vec3(own * 0.5 + 0.5);
	}
}
#define THROUGH mix(vec3(0.95, 1.0, 0.45), vec3(1.0, 0.90, 0.93), blossom)
#define SCATTERED mix(0.05, 0.16, blossom)
#include "res://shaders/tree_light.gdshaderinc"
