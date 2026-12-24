// The Space Needle (task V19). Its shape is lidar's, a lathe with no detail of its own (pipeline/45_space_needle.py), so
// what the shape can't hold is drawn here by height and by the turn round its axis: the restaurant's glass and the
// observation deck's, the ribs under the halo and over the roof, the lattice of the core, and at night the floodlights that
// climb it from the ground and the lamps under its rings.
shader_type spatial;

#include "res://shaders/surface.gdshaderinc"

uniform vec2 axis = vec2(-1345.39, -2711.29);  // x and z of its middle
uniform float lit_energy = 0.0;                 // as the building shader's: how bright a lit room is, 0 by day

const float BASE_Y = 103.3;     // where it stands in the city's frame, whose towers stand twice as tall as they are
const float DECK_Y = 408.6;     // the underside of its rings
const vec3 PAINT = vec3(0.70, 0.69, 0.655);  // "Astronaut White"
const vec3 LAMP = vec3(1.0, 0.80, 0.56);

varying vec3 at;
varying vec3 facing;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	facing = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

// 1 between lo and hi, softened over a pixel.
float band(float x, float lo, float hi) {
	float w = max(fwidth(x), 1e-4);
	return smoothstep(lo - w * 0.5, lo + w * 0.5, x) * (1.0 - smoothstep(hi - w * 0.5, hi + w * 0.5, x));
}

// A thin line at the start of each of `n` equal parts of a turn, `wide` of the part; it fades to its mean when small.
float ribs(float turn, float n, float wide) {
	float x = turn * n;
	float w = fwidth(turn) < 0.4 ? fwidth(x) : 0.0;
	float f = abs(fract(x) - 0.5) * 2.0;
	float line = smoothstep(1.0 - wide - w, 1.0 - wide + w, f);
	return mix(line, wide, smoothstep(0.5, 1.2, w));
}

void fragment() {
	vec2 out_ = at.xz - axis;
	float r = length(out_);
	float turn = atan(out_.y, out_.x) / TAU + 0.5;
	vec3 n = normalize(facing);
	float y = at.y;
	vec3 colour = PAINT * mix(0.94, 1.04, surface_noise(vec2(turn * 60.0, y * 0.25)));
	float rough = 0.42;
	float metal = 0.0;
	vec3 glow = vec3(0.0);

	if (y > DECK_Y && r > 5.0) {
		float upright = 1.0 - abs(n.y);
		float panes = 1.0 - ribs(turn, 48.0, 0.10);
		float dine = band(y, 411.9, 416.2) * step(0.6, upright);
		float deck = band(y, 422.0, 424.6) * step(0.5, upright);
		float glass = (dine + deck) * panes;
		colour = mix(colour, vec3(0.035, 0.045, 0.055), glass);
		metal = 0.25 * glass;
		rough = mix(rough, 0.07, glass);
		float lit = 0.55 + 0.45 * surface_noise(vec2(turn * 48.0, floor(y / 3.0)));
		glow += LAMP * glass * lit * (dine * 0.55 + deck * 0.22);
		// Ribs under the halo and the drum, and standing seams on the roof.
		float under = smoothstep(-0.05, -0.35, n.y);
		float over = smoothstep(0.15, 0.4, n.y);
		colour *= 1.0 - 0.38 * ribs(turn, 96.0, 0.24) * under - 0.16 * ribs(turn, 48.0, 0.10) * over;
		colour *= mix(1.0, 0.72, under);
		// A ring of lamps along the edge of each disc.
		float edge = band(y, 418.3, 419.1) + band(y, 426.2, 426.9);
		glow += LAMP * edge * (1.0 - ribs(turn, 96.0, 0.55)) * 1.6;
		glow += LAMP * PAINT * under * 0.16;
	} else if (y > DECK_Y) {
		float grille = band(y, 434.9, 440.0);
		colour = mix(colour, vec3(0.34, 0.345, 0.35) * (1.0 - 0.4 * ribs(y / 100.0, 90.0, 0.4)), grille);
		glow += vec3(1.0, 0.10, 0.05) * step(473.0, y) * 14.0;
		glow += LAMP * PAINT * 0.10 * (1.0 - grille);
	} else {
		// The core between the legs is a lattice of girders with the lift shafts in it; the legs are plain box steel.
		float core = 1.0 - smoothstep(3.35, 3.5, r);
		vec2 cell = vec2(turn * 6.0, (y - BASE_Y) / 9.0);
		vec2 f = abs(fract(cell) - 0.5);
		float brace = 1.0 - smoothstep(0.04, 0.07, abs(f.x - f.y));
		float girt = step(0.45, f.y) + step(0.44, f.x);
		float solid = clamp(max(brace, girt), 0.0, 1.0);
		solid = mix(solid, 0.45, smoothstep(0.15, 0.5, fwidth(cell.y)));
		colour = mix(colour, colour * mix(0.22, 1.0, solid), core);
		float up = (y - BASE_Y) / (DECK_Y - BASE_Y);
		float flood = 0.75 * exp(-up * 2.6) + 0.32 * exp(-(1.0 - up) * 5.0) + 0.10;
		glow += LAMP * colour * flood * 0.55;
	}
	ALBEDO = colour;
	EMISSION = glow * lit_energy;
	METALLIC = metal;
	ROUGHNESS = rough;
	SPECULAR = 0.5;
	lit_specular = 0.5;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
}
#include "res://shaders/lit.gdshaderinc"
