// The snow's light function, appended to Terrain3D's generated shader by look.gd (see snow.gdshaderinc).
// Godot's lights arrive premultiplied by pi, so Lambert is LIGHT_COLOR / PI (the shading-language docs).
void light() {
	float ndl = dot(NORMAL, LIGHT);
	const float WRAP = 0.28;
	float wrapped = clamp((ndl + WRAP) / ((1.0 + WRAP) * (1.0 + WRAP)), 0.0, 1.0);
	// Blue where the light has had to travel through the pack: at the terminator and in a penumbra.
	float direct = smoothstep(0.0, 0.45, ndl) * smoothstep(0.0, 0.9, ATTENUATION);
	vec3 tint = mix(pr_sss, vec3(1.0), direct);
	float shade = ATTENUATION;
	DIFFUSE_LIGHT += wrapped * tint * shade * LIGHT_COLOR / PI;

	vec3 h = normalize(LIGHT + VIEW);
	float cndl = max(ndl, 0.0);
	float ndh = max(dot(NORMAL, h), 0.0);
	float ndv = max(dot(NORMAL, VIEW), 1e-3);
	float vdh = max(dot(VIEW, h), 0.0);
	// A rough dielectric lobe (ice, n = 1.31, F0 = 0.018).
	float a = 0.5 * 0.5;
	float dd = ndh * ndh * (a * a - 1.0) + 1.0;
	float d_ggx = a * a / (PI * dd * dd);
	float fres = 0.018 + (1.0 - 0.018) * pow(1.0 - vdh, 5.0);
	float vis = 0.25 / max(mix(cndl, 1.0, a) * mix(ndv, 1.0, a), 1e-3);
	// Forward scatter at grazing angles: the glare of a low sun down a slope.
	float sheen = pow(1.0 - ndv, 4.0) * pow(max(dot(-VIEW, LIGHT), 0.0), 3.0) * 0.1;
	float glint = 0.0;
	if (pr_glint > 0.0) {
		mat3 to_world = mat3(INV_VIEW_MATRIX);
		glint = pr_glints(pr_wpos, to_world * NORMAL, to_world * h, pr_footprint) * 22.0 * pr_glint;
	}
	SPECULAR_LIGHT += (d_ggx * fres * vis + sheen + glint) * cndl * ATTENUATION * LIGHT_COLOR;
}
