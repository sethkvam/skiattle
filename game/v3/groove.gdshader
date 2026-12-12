shader_type spatial;

// On a convex break the chase camera can skim the snow. Sink the nearest
// sections under the surface instead of letting a shoulder clip the lens.
void vertex() {
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float clearance = smoothstep(0.55, 2.3, distance(world, CAMERA_POSITION_WORLD));
	VERTEX.y -= 0.13 * (1.0 - clearance);
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.58;
}
