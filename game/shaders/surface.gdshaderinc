#ifndef SKIATTLE_SURFACE
#define SKIATTLE_SURFACE
// What the photographed materials share (task V19): the scanned surfaces of pipeline/59_surfaces.py, snow lying on what
// faces up, and the light on all of it. A shader includes this before its fragment() and lit.gdshaderinc after it, and
// writes `lit_specular` in fragment().
#include "res://shaders/sunlight.gdshaderinc"

global uniform sampler2DArray surface_colour : filter_linear_mipmap_anisotropic, repeat_enable;
global uniform sampler2DArray surface_form : filter_linear_mipmap_anisotropic, repeat_enable;
// The radiance of a level white surface under the sky alone (scripts/city_light.gd): how bright what isn't seen is.
global uniform vec3 skylight;
// Toward the sun, and the radiance it gives a white surface that faces it.
global uniform vec3 sunward;
global uniform vec3 sunshine;

// The layers of 59_surfaces.py, and the metres each covers.
const int BRICK_OLD = 0;
const int BRICK = 1;
const int CONCRETE = 2;
const int SANDSTONE = 3;
const int PLASTER = 4;
const int SIDING = 5;
const int ROCK = 6;
const int BARK_PINE = 7;
const int BARK = 8;
const int SNOW_WIND = 9;   // surface_form alone, with height for roughness
const int SNOW_CLOSE = 10;
const int SEA = 11;
const int PEAKS = 12;
const float LAYER_M[13] = {1.05, 1.05, 3.0, 2.2, 3.0, 2.4, 4.0, 1.0, 1.0, 14.0, 1.4, 24.0, 6000.0};

varying float lit_specular;  // fragment()'s SPECULAR, which light() can't read

// The colour a layer multiplies a material's own by, 1 on the mean.
vec3 surface_ratio(vec2 m, int layer) {
	vec3 c = texture(surface_colour, vec3(m / LAYER_M[layer], float(layer))).rgb;
	return c * c * 4.0;
}

// xy the surface's lean along the two axes `m` is measured on, z its roughness.
vec3 surface_lean(vec2 m, int layer) {
	vec3 f = texture(surface_form, vec3(m / LAYER_M[layer], float(layer))).rgb;
	vec2 xy = f.xy * 2.0 - 1.0;
	return vec3(xy / sqrt(max(1.0 - dot(xy, xy), 0.05)), f.z);
}

float surface_hash(vec2 p) {
	uvec2 q = uvec2(ivec2(floor(p)));
	uint h = q.x * 1597334677u ^ q.y * 3812015801u;
	h = (h ^ (h >> 16u)) * 2246822519u;
	h ^= h >> 13u;
	return float(h >> 8u) * (1.0 / 16777216.0);
}

// Snow that lies on something built, at p (metres): xy how it leans along the world's x and z, z how high it stands over
// what is round it, -1 to 1. The ground's own snow (snow.gdshaderinc) is made of the same surfaces.
vec3 surface_snow(vec2 p) {
	const mat2 TURN = mat2(vec2(0.391, -0.920), vec2(0.920, 0.391));
	vec3 near = surface_lean(p, SNOW_WIND);
	vec3 wide = surface_lean(TURN * p * 0.31 + 4.7, SNOW_WIND);
	vec2 g = vec2(near.x, -near.y) + transpose(TURN) * vec2(wide.x, -wide.y) * 0.9;
	return vec3(g, clamp((near.z - 0.5) * 1.1 + (wide.z - 0.5) * 0.8, -0.6, 0.6));
}

float surface_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(surface_hash(i), surface_hash(i + vec2(1.0, 0.0)), f.x),
			mix(surface_hash(i + vec2(0.0, 1.0)), surface_hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

// Noise for an edge that crumbles, 0 to 1: five sizes from a cell of 1 down to a fortieth, each turned from the last, so that
// a cut through it has bays and crumbs and never the squares of one size. Sizes under a pixel, `px` of a cell wide, are left out.
float surface_crumble(vec2 p, float px) {
	const mat2 TURN = mat2(vec2(0.755, 0.656), vec2(-0.656, 0.755));
	float sum = 0.0;
	float share = 0.36;
	float cell = 1.0;
	for (int i = 0; i < 5; i++) {
		sum += (surface_noise(p) - 0.5) * share * (1.0 - smoothstep(0.3, 0.9, px / cell));
		p = TURN * p * 2.53 + 17.3;
		cell /= 2.53;
		share *= 0.74;
	}
	return 0.5 + sum;
}
#endif
