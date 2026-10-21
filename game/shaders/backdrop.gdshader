// Distant terrain outside the lidar area (pipeline/47_backdrop.py).
// Vertex colour = albedo (sRGB). Earth curvature with standard refraction is
// applied relative to the camera: y -= vscale * d^2 / (2 R'), R' = R / (1 - 0.13),
// stretched like the mountains (vscale = tower scale). It fades in over the
// first 5 km outside the lidar area, where the backdrop meets the flat map.
shader_type spatial;

uniform vec4 aoi = vec4(-10240.0, -16384.0, 9760.0, 13616.0);  // x0, z0, x1, z1 in the Godot frame
uniform float vscale = 1.0;
const float R_EFF = 6371000.0 / (1.0 - 0.13);

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec2 cam = INV_VIEW_MATRIX[3].xz;
	vec2 o = max(max(aoi.xy - w.xz, w.xz - aoi.zw), vec2(0.0));
	float s = clamp(length(o) / 5000.0, 0.0, 1.0);
	vec2 d = w.xz - cam;
	VERTEX.y -= s * vscale * dot(d, d) / (2.0 * R_EFF);
}

void fragment() {
	vec3 c = COLOR.rgb;
	ALBEDO = mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c));
	ROUGHNESS = 0.92;
}
