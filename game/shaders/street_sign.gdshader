// The street kits' signs (scripts/street_kits.gd, task V7). One mesh holds every word, with a vertex's word in UV2.x, and an
// instance shows the one its custom data names: the others' triangles shrink to a point. So a cell's signs are one draw call.
shader_type spatial;

uniform float lit : hint_range(0.0, 1.0) = 0.0;   // street_detail.gd's set_lamps_lit()
uniform float energy = 1.45;                      // V3's

void vertex() {
	COLOR.rgb = mix(COLOR.rgb / 12.92, pow((COLOR.rgb + 0.055) / 1.055, vec3(2.4)), step(0.04045, COLOR.rgb));
	if (abs(UV2.x - INSTANCE_CUSTOM.x) > 0.5) {
		VERTEX = vec3(0.0);
	}
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.7;
	EMISSION = COLOR.rgb * lit * energy;
}
