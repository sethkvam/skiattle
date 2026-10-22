// Buildings from the lidar pipeline (pipeline/50_export_engine.py).
// Vertex colour: rgb = facade albedo (sRGB), a = facade style
// (0 blank wall, 0.5 punched windows, 1 curtain wall). Faces pointing up are
// snow-covered roofs. The window grid is box-filtered by its screen footprint,
// so it averages to the right tone at distance instead of shimmering.
// pipeline/90_preview.py mirrors these rules for the CPU preview.
shader_type spatial;

uniform vec3 snow : source_color = vec3(0.93, 0.95, 0.98);
uniform vec3 glass : source_color = vec3(0.13, 0.17, 0.22);

varying vec3 world_pos;
varying vec3 world_normal;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float pulse_integral(float t, float a, float b) {
	return floor(t) * (b - a) + clamp(fract(t), a, b) - a;
}

// Fraction of [x - w/2, x + w/2] covered by the pulse [a, b) repeating with period 1.
float coverage(float x, float a, float b, float width) {
	float w = max(width, 1e-4);
	return (pulse_integral(x + 0.5 * w, a, b) - pulse_integral(x - 0.5 * w, a, b)) / w;
}

vec3 srgb_to_linear(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c));
}

void fragment() {
	// The face's own normal from screen-space derivatives, on the vertex normal's side: the
	// glbs carry no normals, and the normals Godot generates (and its LOD meshes) can blend a
	// roof with its walls, which would dress a roof as a wall.
	vec3 n = normalize(cross(dFdx(world_pos), dFdy(world_pos)));
	n = dot(n, world_normal) < 0.0 ? -n : n;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	if (n.y > 0.6) {
		ALBEDO = snow;
		ROUGHNESS = 0.8;
	} else {
		float style = COLOR.a;
		bool curtain = style > 0.75;
		float bay = curtain ? 1.6 : 3.2;
		float floor_h = curtain ? 4.0 : 3.4;
		vec2 t = normalize(vec2(-n.z, n.x) + vec2(1e-6));
		float u = dot(world_pos.xz, t) / bay;
		float v = world_pos.y / floor_h;
		float wx = curtain ? 0.88 : 0.45;
		float wy = curtain ? 0.72 : 0.5;
		float win = coverage(u, 0.5 - 0.5 * wx, 0.5 + 0.5 * wx, fwidth(u))
				* coverage(v, 0.55 - 0.5 * wy, 0.55 + 0.5 * wy, fwidth(v));
		win *= step(0.2, style);
		ALBEDO = mix(srgb_to_linear(COLOR.rgb), glass, win);
		ROUGHNESS = mix(0.85, 0.12, win);
		METALLIC = mix(0.0, 0.5, win);
	}
}
