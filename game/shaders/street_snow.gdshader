// Snow heaps of the street kits (scripts/street_kits.gd, task V7): one smooth mound, stretched for each drift and sheared to
// lie on its ground, in the ground's own snow and light (task V19).
shader_type spatial;

#include "res://shaders/snow.gdshaderinc"

uniform vec3 toe : source_color = vec3(0.95, 0.965, 0.99);   // what a drift's foot is tinted, where it meets the street's own snow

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
	pr_wpos = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	pr_footprint = sqrt(length(dFdx(pr_wpos)) * length(dFdy(pr_wpos)));
	pr_snow = 1.0;
	vec3 form = pr_snow_form(pr_wpos.xz);
	ALBEDO = PR_PHOTO * PR_SNOW * mix(toe, vec3(1.0), smoothstep(0.05, 0.3, depth)) * pr_wind_snow(form.z);
	ROUGHNESS = 0.7;
	SPECULAR = 0.3;
	pr_specular = SPECULAR;
	pr_crisp = mat3(VIEW_MATRIX) * vec3(form.x, 0.0, form.y) * pr_micro;
	NORMAL = normalize(NORMAL + pr_crisp * PR_SKY_RELIEF);
	pr_crisp *= 1.0 - PR_SKY_RELIEF;
}
#include "res://shaders/snow_light.gdshaderinc"
