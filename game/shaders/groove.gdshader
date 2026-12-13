shader_type spatial;
// A cut in the snow: scripts/snow_contact.gd's tracks and the V3 study's (v3/winter.gd). Both lay one groove mesh as
// the instances of a MultiMesh, coloured by vertex.

// INSTANCE_CUSTOM.x widens the floor of the cut by that many metres a side and leaves the lips as they are, so one mesh
// serves a 9 cm ski and a 25 cm board. It reads 0 on a MultiMesh without custom data, which is V3's groove.
//
// On a convex break the chase camera can skim the snow. Sink the nearest
// sections under the surface instead of letting a shoulder clip the lens.
void vertex() {
	VERTEX.x += sign(VERTEX.x) * INSTANCE_CUSTOM.x;
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float clearance = smoothstep(0.55, 2.3, distance(world, CAMERA_POSITION_WORLD));
	VERTEX.y -= 0.13 * (1.0 - clearance);
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.58;
}
