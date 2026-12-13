// Snow heaps of the street kits (scripts/street_kits.gd, task V7): one smooth mound, stretched for each drift and sheared to
// lie on its ground.
shader_type spatial;

uniform vec3 toe : source_color = vec3(0.56, 0.68, 0.86);   // V3's, where a drift meets the street's own snow

varying float depth;

void vertex() {
	COLOR.rgb = mix(COLOR.rgb / 12.92, pow((COLOR.rgb + 0.055) / 1.055, vec3(2.4)), step(0.04045, COLOR.rgb));
	// Godot turns a MultiMesh instance's normals by its transform as it is, which leans them the wrong way on a mound
	// 5 m long and 0.5 m high. This undoes that first, so they come out as the stretched surface's own.
	mat3 m = mat3(MODEL_MATRIX);
	NORMAL = normalize(inverse(transpose(m) * m) * NORMAL);
	depth = VERTEX.y * length(m[1]);
}

void fragment() {
	ALBEDO = mix(toe, COLOR.rgb, smoothstep(0.05, 0.3, depth));
	ROUGHNESS = 0.86;
	SPECULAR = 0.3;
}
