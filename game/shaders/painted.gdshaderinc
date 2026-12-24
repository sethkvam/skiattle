// Whatever is modelled in plain colour (task V19): landmarks, bridges, piers, street furniture, lifts, vehicles, the
// rider. Its colour comes from the vertices or from `tint`; its grain, relief and roughness from a scanned surface laid on
// the face it points along most; and outdoors snow lies on what faces up.
#include "res://shaders/surface.gdshaderinc"

uniform vec4 tint : source_color = vec4(1.0);
uniform float from_vertices = 1.0;     // 1: multiply `tint` by the vertex colour (authored in sRGB)
uniform float roughness = 0.8;
uniform float metallic = 0.0;
uniform float specular = 0.5;
uniform vec3 glow : source_color = vec3(0.0);
uniform float glow_energy = 0.0;
uniform int grain = -1;                // a layer of surface.gdshaderinc, or -1: concrete for the greys, `rich_grain` for strong colours and `warm_grain` for the rest
uniform int warm_grain = 4;            // plaster
uniform int rich_grain = 4;            // for strong colours: brick on a building of brick
uniform float grain_scale = 1.0;       // on the layer's own size
uniform float grain_amount = 1.0;
uniform float moves = 0.0;             // 1: the grain sticks to the thing and not to the world
uniform float snow = 0.0;              // how much snow lies on what faces up

varying vec3 at;
varying vec3 facing;
varying vec3 up_facing;

void vertex() {
	vec4 w = MODEL_MATRIX * vec4(VERTEX, 1.0);
	at = mix(w.xyz, VERTEX * vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz)), moves);
	up_facing = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	facing = moves > 0.5 ? NORMAL : up_facing;
}

vec3 from_srgb(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c));
}

#ifdef STANDS
#include "res://shaders/stands.gdshaderinc"
#endif

void fragment() {
	vec3 base = tint.rgb * mix(vec3(1.0), from_srgb(COLOR.rgb), from_vertices);
	vec3 n = normalize(facing);
	vec3 a = abs(n);
	// The grain lies on the axis the face points along most. Its gradients come from the place, so no seam shows.
	vec3 dx = dFdx(at);
	vec3 dy = dFdy(at);
	vec3 across, upward;
	if (a.y > a.x && a.y > a.z) {
		across = vec3(1.0, 0.0, 0.0);
		upward = vec3(0.0, 0.0, -1.0);
	} else if (a.x > a.z) {
		across = vec3(0.0, 0.0, -1.0);
		upward = vec3(0.0, 1.0, 0.0);
	} else {
		across = vec3(1.0, 0.0, 0.0);
		upward = vec3(0.0, 1.0, 0.0);
	}
	float top = max(base.r, max(base.g, base.b));
	float sat = (top - min(base.r, min(base.g, base.b))) / max(top, 1e-3);
	int layer = grain >= 0 ? grain : (sat < 0.22 && top < 0.62 ? CONCRETE : (sat > 0.55 ? rich_grain : warm_grain));
	// The models' glazing is their one dark blue-grey (GLASS and its like in pipeline/): it takes the sky as glass does.
	float glazed = from_vertices * (1.0 - moves) * smoothstep(1.42, 1.62, base.b / max(base.r, 1e-3)) * (1.0 - smoothstep(0.13, 0.17, top));
	// Their other colours were picked to read in flat light. Paint, brick and stone out of doors are duller and darker.
	float grey = dot(base, vec3(0.2126, 0.7152, 0.0722));
	base = mix(base, mix(vec3(grey), base, 0.80) * mix(1.0, 0.74, smoothstep(0.15, 0.6, sat)), from_vertices * (1.0 - moves));
	float m = LAYER_M[layer] / grain_scale;
	vec3 uvw = vec3(vec2(dot(at, across), dot(at, upward)) / m, float(layer));
	vec2 gx = vec2(dot(dx, across), dot(dx, upward)) / m;
	vec2 gy = vec2(dot(dy, across), dot(dy, upward)) / m;
	vec3 ratio = textureGrad(surface_colour, uvw, gx, gy).rgb;
	ratio = mix(vec3(1.0), ratio * ratio * 4.0, grain_amount);
	vec3 form = textureGrad(surface_form, uvw, gx, gy).rgb;
	vec2 lean = (form.xy * 2.0 - 1.0) * grain_amount;
	base *= mix(ratio, vec3(1.0), glazed);
	lean *= 1.0 - glazed;
	float rough = mix(clamp(roughness + (form.z - 0.8) * 0.5 * grain_amount, 0.05, 1.0), 0.07, glazed);
	float metal = metallic;
	vec3 wn = normalize(up_facing);
#ifdef STANDS
	vec3 lamps_in = vec3(0.0);
#endif
	vec3 bent = lean.x * across + lean.y * upward;
	if (moves > 0.5) {
		bent = mat3(MODEL_MATRIX) * bent;
	}
#ifdef STANDS
	rough = mix(rough, 0.8, glazed);
	concourse(wn, normalize(at - CAMERA_POSITION_WORLD), base, bent, rough, lamps_in);
#endif
	if (snow > 0.0) {
		// It keeps to a roof of up to some 50 degrees, and comes away from a steeper one in sheets.
		float lump = surface_noise(at.xz * 0.45) * 0.55 + surface_noise(at.xz * 1.6 + 9.0) * 0.30 + surface_noise(at.xz * 6.0) * 0.15;
		float lies = smoothstep(0.56, 0.62, wn.y + (lump - 0.5) * 0.34) * snow;
		vec3 drift = surface_snow(at.xz);
		base = mix(base, vec3(0.86, 0.885, 0.93) * (1.0 + drift.z * vec3(0.30, 0.26, 0.19)), lies);
		rough = mix(rough, 0.72, lies);
		metal *= 1.0 - lies;
		bent = mix(bent, vec3(drift.x, 0.0, drift.y) * 0.8, lies);
	}
#ifdef STANDS
	rows(wn, base, bent);
#endif
	ALBEDO = base;
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = specular;
	lit_specular = specular;
	EMISSION = glow * glow_energy;
#ifdef STANDS
	EMISSION += lamps_in;
#endif
	NORMAL = normalize(NORMAL + mat3(VIEW_MATRIX) * bent * (FRONT_FACING ? 1.0 : -1.0));
}
#include "res://shaders/lit.gdshaderinc"
