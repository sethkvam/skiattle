// Snow thrown into the air by planks (scripts/snow_contact.gd, task V19): each particle a puff of crystals that opens out,
// breaks up and settles. The sky and the sun light it and shadows fall on it; with the sun behind it, it glows, since
// crystals this fine send most of the light on ahead (Warren 1982).
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled;
#include "res://shaders/surface.gdshaderinc"

uniform sampler2D depth : hint_depth_texture, filter_nearest, repeat_disable;
uniform vec4 body = vec4(0.0);  // the middle of the rider's back, and 1 when there is a rider to keep in sight

varying flat float age;    // 0 as it is thrown, 1 as it is gone
varying flat vec2 own;     // where this puff lies in the noise
varying flat float across; // its width, metres
varying flat vec3 body_at; // the rider, before the camera

void vertex() {
	age = INSTANCE_CUSTOM.y;
	uint h = uint(INSTANCE_ID) * 747796405u + 2891336453u;
	h = ((h >> ((h >> 28u) + 4u)) ^ h) * 277803737u;
	own = vec2(float(h & 1023u), float((h >> 10u) & 1023u));
	float turn = float(h >> 20u) * 0.0015339808;  // of 4096, a whole turn
	across = length(MODEL_MATRIX[0].xyz) * mix(0.55, 2.1, sqrt(age));
	vec2 corner = VERTEX.xy;
	mat2 spun = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn)));
	vec3 middle = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0)).xyz;
	body_at = (VIEW_MATRIX * vec4(body.xyz, 1.0)).xyz;
	MODELVIEW_MATRIX = VIEW_MATRIX;
	VERTEX = (INV_VIEW_MATRIX * vec4(middle + vec3(spun * corner * across, 0.0), 1.0)).xyz;
	UV = vec2(UV.x, 1.0 - UV.y) * 2.0 - 1.0;
}

void fragment() {
	float r = length(UV);
	vec2 p = UV * 1.7 + own;
	float lumps = surface_noise(p) * 0.55 + surface_noise(p * 2.7 + 5.0) * 0.3 + surface_noise(p * 7.1 + 9.0) * 0.15;
	// It wears away from its edge inward as it opens.
	float cloud = smoothstep(0.0, 0.75, 1.0 - r + (lumps - 0.5) * 1.5 - age * 0.35);
	// Clumps that haven't broken up: specks a few millimetres across.
	vec2 cell = floor(p * 11.0);
	vec2 in_cell = fract(p * 11.0) - 0.5 - (vec2(surface_noise(cell * 1.37), surface_noise(cell * 2.11 + 3.0)) - 0.5) * 0.7;
	float big = surface_noise(cell * 3.7 + 1.5);
	float speck = smoothstep(0.60, 0.85, big) * smoothstep(0.05 + 0.22 * (big - 0.5), 0.0, length(in_cell)) * smoothstep(1.0, 0.6, r) * smoothstep(0.8, 3.0, -VERTEX.z);
	float a = max(cloud * COLOR.a, speck * min(COLOR.a * 3.0, 1.0));
	float stands = textureLod(depth, SCREEN_UV, 0.0).r;
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, stands, 1.0);
	float room = VERTEX.z - behind.z / behind.w;
	a *= clamp(room / max(across * 0.4, 0.02), 0.0, 1.0) * smoothstep(1.4, 3.6, -VERTEX.z);
	if (body.w > 0.5) {
		// What hangs between the camera and the rider thins out over them, for the player to see how they stand.
		vec2 aside = (VERTEX.xy * (body_at.z / VERTEX.z) - body_at.xy) / vec2(0.55, 0.90);
		float beyond = 1.0 - smoothstep(-0.5, 0.1, VERTEX.z - body_at.z);
		a *= mix(0.12, 1.0, max(smoothstep(0.60, 1.60, length(aside)), beyond));
	}
	ALBEDO = vec3(0.90, 0.93, 0.97);
	ALPHA = a;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	// Light goes in on every side of a puff and comes out on every other, so it takes the sky's light much as the ground does.
	vec3 round_ = normalize(vec3(UV + (lumps - 0.5) * 0.8, sqrt(max(1.0 - r * r, 0.0)) + 0.35));
	NORMAL = normalize(round_ * 0.45 + VIEW_MATRIX[1].xyz);
}

void light() {
	float wrapped = clamp(dot(NORMAL, LIGHT) * 0.4 + 0.6, 0.0, 1.0);
	float ahead = pow(clamp(dot(-VIEW, LIGHT), 0.0, 1.0), 8.0) * 2.2;
	DIFFUSE_LIGHT += (wrapped + ahead) * ATTENUATION * LIGHT_COLOR / PI;
}
