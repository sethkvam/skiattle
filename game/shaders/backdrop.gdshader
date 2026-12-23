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
	n = normalize(n + vec3(-lean.x, 0.0, -lean.y) * -0.9);
	// The colour map's own mix of forest and snow, 0 to 1, broken into stands and clearings.
	float white = clamp((dot(c, vec3(0.333)) - 0.04) / 0.80, 0.0, 1.0);
	float stands = surface_noise(at.xz / 640.0) * 0.5 + surface_noise(TURN * at.xz / 210.0) * 0.3 + (0.5 - hollow) * 0.4;
	float open = smoothstep(stands - 0.16, stands + 0.16, white * 1.25 - 0.10);
	vec3 trees = mix(FOREST, WHITE, 0.13 + 0.12 * surface_noise(at.xz / 90.0));
	float bare = smoothstep(0.42, 0.62, 1.0 - n.y + (0.5 - hollow) * 0.10 - 0.06) * smoothstep(0.55, 0.9, white);
	vec3 ground = mix(WHITE, STONE * mix(0.7, 1.3, near.z), bare);
	ALBEDO = lake ? vec3(0.05, 0.08, 0.10) : mix(trees, ground, open);
	NORMAL = normalize((VIEW_MATRIX * vec4(lake ? vec3(0.0, 1.0, 0.0) : n, 0.0)).xyz);
	ROUGHNESS = lake ? 0.35 : 0.92;
	SPECULAR = 0.2;
	lit_specular = 0.2;
}
#include "res://shaders/lit.gdshaderinc"
