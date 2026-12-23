// Distant terrain outside the lidar area (pipeline/47_backdrop.py).
// Vertex colour = albedo (sRGB). Earth curvature with standard refraction is
// applied relative to the camera: y -= vscale * d^2 / (2 R'), R' = R / (1 - 0.13),
// stretched like the mountains (vscale = tower scale). It fades in over the
// first 5 km outside the lidar area, where the backdrop meets the flat map.
//
// The mesh is a sample every 150 to 600 m. What stands between them is made here (task V18): ridges and gullies
// (pipeline/59_surfaces.py's `PEAKS`), snow that slides off what is steep and lies in what is hollow, and forest that thins
// into it, in stands and clearings.
shader_type spatial;

#include "res://shaders/surface.gdshaderinc"

uniform vec4 aoi = vec4(-10240.0, -16384.0, 9760.0, 13616.0);  // x0, z0, x1, z1 in the Godot frame
uniform float vscale = 1.0;
const float R_EFF = 6371000.0 / (1.0 - 0.13);
const vec3 FOREST = vec3(0.020, 0.034, 0.029);  // firs from afar, darker than any one of them
const vec3 STONE = vec3(0.115, 0.110, 0.108);
const vec3 WHITE = vec3(0.838, 0.880, 0.939);   // the exporters' SNOW

/** The light the sun below the horizon still throws on the peaks, and the height (m) of the cloud they stand in, both set with
the light by scripts/city_light.gd. */
global uniform vec3 alpenglow;
global uniform float cloud_base;
global uniform float dither_turn;

varying vec3 at;
varying vec3 facing;

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	at = w;
	facing = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	vec2 cam = INV_VIEW_MATRIX[3].xz;
	vec2 o = max(max(aoi.xy - w.xz, w.xz - aoi.zw), vec2(0.0));
	float s = clamp(length(o) / 5000.0, 0.0, 1.0);
	vec2 d = w.xz - cam;
	VERTEX.y -= s * vscale * dot(d, d) / (2.0 * R_EFF);
}

void fragment() {
	// Up into the cloud: gone over a few hundred metres, a pixel here and a pixel there.
	float in_cloud = smoothstep(-0.45, 0.10, at.y / (cloud_base * vscale) - 1.0 + (surface_noise(at.xz / 2300.0) - 0.5) * 0.35);
	if (in_cloud > fract(52.9829189 * fract(dot(floor(FRAGCOORD.xy) + dither_turn * 5.588238, vec2(0.06711056, 0.00583715))))) {
		discard;
	}
	vec3 c = COLOR.rgb;
	c = mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c));
	bool lake = c.b > c.r * 1.45 && c.b < 0.3;  // 47_backdrop.py's LAKE
	vec3 n = normalize(facing);
	float steep = 1.0 - n.y;
	const mat2 TURN = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
	vec3 wide = surface_lean(at.xz, PEAKS);
	vec3 near = surface_lean(TURN * at.xz * 3.7, PEAKS);
	vec2 near_lean = transpose(TURN) * vec2(near.x, -near.y);
	float rough = smoothstep(0.02, 0.22, steep);  // lowland is smooth, mountains are cut
	vec2 lean = (vec2(wide.x, -wide.y) + near_lean * 0.7) * mix(0.25, 1.0, rough);
	float hollow = (0.5 - wide.z) + (0.5 - near.z) * 0.7;
	// A face too steep to be drawn on from above is cut from the side: buttresses and gullies, and beds of rock that dip
	// across it, with a ledge of snow on each.
	float cliff = smoothstep(0.16, 0.42, steep);
	float ledge = 0.0;
	float crack = 0.5;
	if (cliff > 0.0) {
		vec2 out_ = normalize(n.xz + vec2(1e-4));
		vec2 on = abs(out_.x) > abs(out_.y) ? vec2(at.z * sign(out_.x), at.y) : vec2(-at.x * sign(out_.y), at.y);
		vec3 along = abs(out_.x) > abs(out_.y) ? vec3(0.0, 0.0, sign(out_.x)) : vec3(-sign(out_.y), 0.0, 0.0);
		vec3 cut = surface_lean(on * vec2(4.6, 2.3), PEAKS);
		vec3 fine = surface_lean(TURN * on * 15.0, PEAKS);
		vec2 way = cut.xy * 1.1 + (transpose(TURN) * fine.xy) * 0.8;
		float dip = on.y + on.x * 0.22 + (surface_noise(on / 170.0) - 0.5) * 120.0 + (surface_noise(on / 37.0) - 0.5) * 26.0;
		float px = max(fwidth(dip), 1e-3);
		float bed = fract(dip / 46.0);
		float seen = clamp(46.0 / (px * 5.0) - 0.4, 0.0, 1.0);
		float deep = surface_noise(vec2(floor(dip / 46.0) * 7.7, on.x / 60.0)) * 0.42 - 0.06;
		ledge = smoothstep(deep, deep - 0.10, bed) * seen * smoothstep(0.75, 0.45, steep);
		crack = fine.z * 0.5 + cut.z * 0.5;
		n = normalize(mix(n + vec3(-lean.x, 0.0, -lean.y) * -0.9, n - (along * way.x + vec3(0.0, way.y, 0.0)) * 0.9, cliff));
		hollow = mix(hollow, (0.5 - cut.z) * 1.4 + (0.5 - fine.z) * 0.8, cliff);
	} else {
		n = normalize(n + vec3(-lean.x, 0.0, -lean.y) * -0.9);
	}
	// The colour map's own mix of forest and snow, 0 to 1, broken into stands and clearings.
	float white = clamp((dot(c, vec3(0.333)) - 0.04) / 0.80, 0.0, 1.0);
	float stands = surface_noise(at.xz / 640.0) * 0.5 + surface_noise(TURN * at.xz / 210.0) * 0.3 + (0.5 - hollow) * 0.4;
	float open = smoothstep(stands - 0.16, stands + 0.16, white * 1.25 - 0.10);
	vec3 trees = mix(FOREST, WHITE, 0.13 + 0.12 * surface_noise(at.xz / 90.0));
	float bare = smoothstep(0.42, 0.62, 1.0 - n.y + (0.5 - hollow) * 0.10 - 0.06) * smoothstep(0.55, 0.9, white);
	bare *= 1.0 - ledge * 0.9;
	vec3 stone = STONE * mix(0.7, 1.3, near.z) * mix(1.0, mix(0.45, 1.45, crack), cliff);
	vec3 ground = mix(WHITE, stone, bare);
	ALBEDO = lake ? vec3(0.05, 0.08, 0.10) : mix(trees, ground, open);
	NORMAL = normalize((VIEW_MATRIX * vec4(lake ? vec3(0.0, 1.0, 0.0) : n, 0.0)).xyz);
	// The last of the sun reaches over the horizon: the earth's shadow climbs the mountains, and what stands over it is lit from
	// the side, level.
	vec3 level = normalize(vec3(sunward.x, 0.06, sunward.z));
	float over_shadow = smoothstep(500.0, 2600.0, at.y / vscale);
	EMISSION = ALBEDO * alpenglow * clamp(dot(n, level) * 1.25 + 0.10, 0.0, 1.0) * over_shadow;
	ROUGHNESS = lake ? 0.35 : 0.92;
	SPECULAR = 0.2;
	lit_specular = 0.2;
}
#include "res://shaders/lit.gdshaderinc"
