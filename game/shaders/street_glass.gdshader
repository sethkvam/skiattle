// Shop windows, lamps and dark panes of the street kits (scripts/street_kits.gd, task V7), all in one draw call a cell.
// An instance's colour is its light's, and its alpha says what it is: 0 a dark pane, 0.5 a lamp's own glass, 1 the back
// of a lit room. `lit` is one uniform on the one material they share, so evening comes to every cell at once.
shader_type spatial;

uniform float lit : hint_range(0.0, 1.0) = 0.0;   // street_detail.gd's set_lamps_lit()
uniform vec3 pane : source_color = vec3(0.13, 0.17, 0.22);   // building.gdshader's glass
uniform float room_energy = 0.85;                 // V3's
uniform float lamp_energy = 1.45;

varying flat vec3 light;
varying flat vec2 kind;                           // 1 for a room, 1 for a lamp

void vertex() {
	light = mix(COLOR.rgb / 12.92, pow((COLOR.rgb + 0.055) / 1.055, vec3(2.4)), step(0.04045, COLOR.rgb));
	kind = vec2(step(0.75, COLOR.a), step(0.25, COLOR.a) * step(COLOR.a, 0.75));
}

void fragment() {
	ALBEDO = mix(mix(pane, light, kind.x * lit), vec3(0.75, 0.74, 0.7), kind.y);
	ROUGHNESS = mix(0.15, 0.6, kind.y);
	EMISSION = light * lit * (kind.x * room_energy + kind.y * lamp_energy);
}
