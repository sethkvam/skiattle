#include "res://shaders/sunlight.gdshaderinc"
// The snow's light, appended by scripts/snow_surface.gd to Terrain3D's generated shader (see snow.gdshaderinc, which
// declares the varyings and uniforms used here). Godot's lights arrive premultiplied by pi, so Lambert is
// LIGHT_COLOR / PI (the shading-language docs). The functions before light() read no varyings.

// Diffuse light off snow for one light, to multiply by LIGHT_COLOR.
vec3 pr_snow_diffuse(float ndl, float attenuation, vec3 sss) {
	const float WRAP = 0.28;
	float wrapped = clamp((ndl + WRAP) / ((1.0 + WRAP) * (1.0 + WRAP)), 0.0, 1.0);
	// Blue where the light has had to travel through the pack: at the terminator and in a penumbra.
	float direct = smoothstep(0.0, 0.45, ndl) * smoothstep(0.0, 0.9, attenuation);
	return wrapped * mix(sss, vec3(1.0), direct) * attenuation / PI;
}

// Specular light off snow for one light, before its glints: to multiply by max(ndl, 0), ATTENUATION and LIGHT_COLOR.
float pr_snow_specular(vec3 n, vec3 l, vec3 v) {
	vec3 h = normalize(l + v);
	float cndl = max(dot(n, l), 0.0);
	float ndh = max(dot(n, h), 0.0);
	float ndv = max(dot(n, v), 1e-3);
	float vdh = max(dot(v, h), 0.0);
	// A rough dielectric lobe (ice, n = 1.31, F0 = 0.018).
	float a = 0.5 * 0.5;
	float dd = ndh * ndh * (a * a - 1.0) + 1.0;
	float d_ggx = a * a / (PI * dd * dd);
	float fres = 0.018 + (1.0 - 0.018) * pow(1.0 - vdh, 5.0);
	float vis = 0.25 / max(mix(cndl, 1.0, a) * mix(ndv, 1.0, a), 1e-3);
	// Forward scatter at grazing angles: the glare of a low sun down a slope.
	float sheen = pow(1.0 - ndv, 4.0) * pow(max(dot(-v, l), 0.0), 3.0) * 0.1;
	return d_ggx * fres * vis + sheen;
}

// Godot 4.7's own light (light_compute() with diffuse_burley and specular_schlick_ggx, the generated shader's render
// mode, on a dielectric), since a light() replaces it for the whole terrain. x is the diffuse term and y the specular,
// to multiply by ATTENUATION and LIGHT_COLOR. Left out: the light's own size (at most 0.53 degrees on Ultra) and the
// energy compensation, under 1 % on ground this rough.
vec2 pr_ground_light(vec3 n, vec3 l, vec3 v, float rough, float specular) {
	float ndl = clamp(dot(n, l), 0.0, 1.0);
	if (ndl <= 0.0) {
		return vec2(0.0);
	}
	vec3 h = normalize(v + l);
	float ndv = max(dot(n, v), 1e-4);
	float ndh = clamp(dot(n, h), 0.0, 1.0);
	float ldh = clamp(dot(l, h), 0.0, 1.0);
	float fd90 = 2.0 * ldh * ldh * rough - 0.5;
	float diffuse = (1.0 + fd90 * pow(1.0 - ndv, 5.0)) * (1.0 + fd90 * pow(1.0 - ndl, 5.0)) * ndl / PI;
	float alpha = max(rough * rough, 1e-4);
	float a = ndh * alpha;
	float k = alpha / (1.0 - ndh * ndh + a * a);
	float vis = 0.5 / mix(2.0 * ndl * ndv, ndl + ndv, alpha);
	float f0 = 0.16 * specular * specular;
	float f90 = clamp(f0 * 50.0, 0.0, 1.0);
	return vec2(diffuse, ndl * k * k / PI * vis * (f0 + (f90 - f0) * pow(1.0 - ldh, 5.0)));
}

void light() {
	vec3 n = normalize(NORMAL + pr_crisp);
	vec3 diffuse = vec3(0.0);
	float specular = 0.0;
	float reaches = ATTENUATION * sun_through(FRAGCOORD, VIEWPORT_SIZE, LIGHT_IS_DIRECTIONAL);
#ifdef SNOW_OWN_SHADOW
	reaches *= SNOW_OWN_SHADOW(LIGHT);  // a shader whose snow has a shape of its own says what of it the light passes
#endif
	if (pr_snow > 0.0) {
		float ndl = dot(n, LIGHT);
		// The blue of a penumbra belongs to a sun's shadow edge. A lamp's ATTENUATION is distance falloff, which would
		// tint the snow blue at the edge of every street lamp's pool.
		diffuse = pr_snow_diffuse(ndl, reaches, LIGHT_IS_DIRECTIONAL ? pr_sss : vec3(1.0));
		specular = pr_snow_specular(n, LIGHT, VIEW);
		if (pr_glint > 0.0) {
			mat3 to_world = mat3(INV_VIEW_MATRIX);
			specular += pr_glints(pr_wpos, to_world * n, to_world * normalize(LIGHT + VIEW), pr_footprint) * 22.0 * pr_glint;
		}
		specular *= max(ndl, 0.0) * reaches * SPECULAR_AMOUNT;
	}
	if (pr_snow < 1.0) {
		vec2 ground = pr_ground_light(n, LIGHT, VIEW, ROUGHNESS, pr_specular) * reaches;
		diffuse = mix(vec3(ground.x), diffuse, pr_snow);
		specular = mix(ground.y * SPECULAR_AMOUNT, specular, pr_snow);
	}
	DIFFUSE_LIGHT += diffuse * LIGHT_COLOR;
	SPECULAR_LIGHT += specular * LIGHT_COLOR;
}
