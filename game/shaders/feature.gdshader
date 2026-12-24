// The built jumps, ramps and boxes (scripts/features.gd, task V19), told apart by their vertices' colours: shaped snow, which has
// the ground's own surface and light, so that a landing runs out into the piste without a seam; steel; and the scaffold
// that holds the big air up, tubes in front of tubes with the dark between them.
shader_type spatial;

varying vec3 facing;

#include "res://shaders/snow.gdshaderinc"

const float SNOW_OVER = 0.75;       // features.gd's SNOW and SNOW_SIDE are lighter than this (sRGB red), its STEELs darker
const float SCAFFOLD_UNDER = 0.35;  // and its SCAFFOLD darker than this
const vec2 BAY_M = vec2(2.57, 2.0);  // a system scaffold's bay and lift (Layher's Allround: 2.57 m by 2.0 m)
const float TUBE_M = 0.0242;         // the radius of its tubes (48.3 mm)

void vertex() {
	facing = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

// How much of the pixel at p (metres, on a plane of the scaffold) tubes cover, in x, and how far off the middle of the nearest
// one it is, -1 to 1, in y and z. `px` is the pixel's size there.
vec3 tubes(vec2 p, float px) {
	vec2 cell = floor(p / BAY_M);
	vec2 f = p / BAY_M - cell;
	vec2 off = (fract(p / BAY_M + 0.5) - 0.5) * BAY_M;
	// A brace runs corner to corner of every other bay, turning at each lift.
	bool braced = mod(cell.x, 2.0) < 0.5;
	float slope = mod(cell.y, 2.0) < 0.5 ? 1.0 : -1.0;
	float brace = (f.y - 0.5 - slope * (f.x - 0.5)) * BAY_M.y * BAY_M.x / length(BAY_M);
	vec3 far = vec3(abs(off), braced ? abs(brace) : 1e3);
	float nearest = min(far.x, min(far.y, far.z));
	float covers = clamp((TUBE_M + 0.5 * px - nearest) / px, 0.0, 1.0) * min(2.0 * TUBE_M / px, 1.0);
	vec2 round_ = nearest == far.x ? vec2(off.x, 0.0) : (nearest == far.y ? vec2(0.0, off.y) : vec2(-slope, 1.0) * brace * 0.7);
	return vec3(covers, clamp(round_ / TUBE_M, -1.0, 1.0));
}

void fragment() {
	vec3 n = normalize(facing);
	vec3 a = abs(n);
	pr_wpos = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	pr_footprint = sqrt(length(dFdx(pr_wpos)) * length(dFdy(pr_wpos)));
	pr_snow = COLOR.r > SNOW_OVER ? 1.0 : 0.0;
	vec3 bent = vec3(0.0);
	if (pr_snow > 0.5) {
		// Laid from the three sides, each in the share the face looks its way.
		vec3 share = pow(a, vec3(4.0));
		share /= share.x + share.y + share.z;
		vec3 top = share.y > 0.01 ? pr_snow_form(pr_wpos.xz) : vec3(0.0);
		vec3 east = share.x > 0.01 ? pr_snow_form(pr_wpos.zy) : vec3(0.0);
		vec3 south = share.z > 0.01 ? pr_snow_form(pr_wpos.xy) : vec3(0.0);
		bent = (vec3(top.x, 0.0, top.y) * share.y + vec3(0.0, east.y, east.x) * share.x + vec3(south.x, south.y, 0.0) * share.z) * pr_micro;
		ALBEDO = PR_PHOTO * PR_SNOW * pr_wind_snow(dot(share, vec3(east.z, top.z, south.z)));
		ROUGHNESS = 0.7;
		SPECULAR = 0.3;
	} else if (COLOR.r > SCAFFOLD_UNDER) {
		vec2 on = a.y > 0.7 ? pr_wpos.xz : vec2(a.x > a.z ? pr_wpos.z : pr_wpos.x, pr_wpos.y);
		float worn = surface_noise(on * 1.7) * 0.6 + surface_noise(on * vec2(9.0, 31.0)) * 0.4;
		ALBEDO = COLOR.rgb * COLOR.rgb * mix(0.85, 1.1, worn);
		METALLIC = 0.6;
		ROUGHNESS = mix(0.28, 0.5, worn);
		SPECULAR = 0.5;
	} else {
		vec2 level = normalize(vec2(n.x, n.z) + 1e-5);
		vec3 along = vec3(-level.y, 0.0, level.x);
		vec2 at = vec2(dot(pr_wpos, along), pr_wpos.y);
		vec3 look = normalize(pr_wpos - CAMERA_POSITION_WORLD);
		vec2 past = vec2(dot(look, along), look.y) / max(-dot(look, n), 0.08);  // for each metre behind the face
		float px = max(max(length(dFdx(at)), length(dFdy(at))), 1e-4);
		// The snow it stands on and the planks over it light it a little, deep inside.
		ALBEDO = vec3(0.022, 0.025, 0.030);
		vec3 tube = vec3(0.0);
		for (int i = 3; i >= 0; i--) {
			float deep = float(i) * 1.09;
			vec3 here = tubes(at + past * deep + vec2(float(i) * 0.37, 0.0), px);
			ALBEDO = mix(ALBEDO, vec3(0.34, 0.35, 0.36) * exp(-0.55 * deep), here.x);
			tube = mix(tube, here, here.x);
		}
		bent = (along * tube.y + vec3(0.0, tube.z, 0.0)) * tube.x;
		ROUGHNESS = 0.55;
		SPECULAR = 0.5;
		AO = 0.7;
	}
	pr_specular = SPECULAR;
	bent = mat3(VIEW_MATRIX) * bent;
	float sky = mix(1.0, PR_SKY_RELIEF, pr_snow);
	NORMAL = normalize(NORMAL + bent * sky);
	pr_crisp = bent * (1.0 - sky);
}
#include "res://shaders/snow_light.gdshaderinc"
