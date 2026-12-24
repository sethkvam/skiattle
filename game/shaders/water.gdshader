// Puget Sound, the lakes and Colman Pool (task V19). Waves of one made patch of sea (pipeline/59_surfaces.py's `SEA`), laid
// four times at sizes and turns that never line up and each running at its own waves' speed. Far off, the waves are smaller
// than a pixel; what they do to a reflection stays, as roughness and as a lean toward the eye.
shader_type spatial;
render_mode cull_disabled;

#include "res://shaders/surface.gdshaderinc"

uniform vec3 deep : source_color = vec3(0.085, 0.165, 0.225);  // the light that comes back up out of it
uniform float wind = 1.0;       // how high its waves are beside the made patch's, a harbour's in 5 m/s of wind
uniform float bearing = 0.6;    // the way they run, radians

varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// The slope of the patch laid `size` times as large, turned by `turn`, whose waves have run `way` metres.
vec2 waves(vec2 p, float size, float turn, float way) {
	mat2 to = mat2(vec2(cos(turn), -sin(turn)), vec2(sin(turn), cos(turn)));
	vec2 lean = surface_lean((to * p - vec2(way, 0.0)) / size, SEA).xy;
	return transpose(to) * vec2(lean.x, -lean.y);
}

void fragment() {
	vec2 p = world.xz;
	// Gusts darken some of it and leave slicks between.
	float gust = surface_noise(p * 0.006 + TIME * 0.01) * 0.55 + surface_noise(p * vec2(0.019, 0.031) - TIME * 0.02) * 0.45;
	float high = wind * mix(0.78, 1.10, smoothstep(0.15, 0.85, gust));
	vec2 slope = waves(p, 4.3, bearing, 3.0 * TIME) * 0.45 + waves(p, 1.0, bearing + 0.5, 1.6 * TIME) * 0.60
			+ waves(p, 0.83, bearing - 0.7, 1.35 * TIME) * 0.50 + waves(p, 0.21, bearing + 0.2, 0.55 * TIME) * 0.55;
	slope *= high;
	// A pixel's length on the water, which a low line of sight stretches, against waves from 6 cm to 25 m that hold about as
	// much slope in each doubling (Phillips 1958).
	float footprint = max(length(dFdx(world)), length(dFdy(world)));
	float lost = clamp(log2(max(footprint, 0.05) / 0.05) / 8.5, 0.0, 1.0);
	float mss = 0.029 * high * high * lost;
	vec3 to_eye = normalize(CAMERA_POSITION_WORLD - world);
	// At a low angle the faces turned to the eye are the ones it sees.
	vec2 lean = normalize(to_eye.xz + 1e-5) * sqrt(mss) * (1.0 - clamp(to_eye.y, 0.0, 1.0)) * 0.85;
	vec3 n = normalize(vec3(lean.x - slope.x, 1.0, lean.y - slope.y));
	n = normalize(n + to_eye * max(0.03 - dot(n, to_eye), 0.0));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	// From above, where little of the sky comes back, the ruffled water is the darker (cat's paws), and the wind lines its
	// foam and film up in rows a few tens of metres apart (Langmuir 1938).
	vec2 rows = vec2(p.x * cos(bearing) + p.y * sin(bearing), p.y * cos(bearing) - p.x * sin(bearing));
	float row = surface_noise(rows * vec2(0.004, 0.045) + TIME * 0.004) * 0.6 + surface_noise(rows * vec2(0.013, 0.12)) * 0.4;
	ALBEDO = deep * mix(1.08, 0.92, smoothstep(0.15, 0.85, gust)) * mix(0.90, 1.12, smoothstep(0.2, 0.85, row));
	ROUGHNESS = clamp(sqrt(sqrt(2.0 * mss)), 0.06, 0.55);
	// The faces of waves finer than a pixel mirror the sky from the horizon to overhead, not one patch of it.
	RADIANCE = vec4(skylight * vec3(0.82, 1.08, 1.42), 0.30 + 0.40 * lost);
	SPECULAR = 0.354;  // water's 0.02 head on (n = 1.33), as 0.16 of a square
	lit_specular = 0.354;
}
#include "res://shaders/lit.gdshaderinc"
