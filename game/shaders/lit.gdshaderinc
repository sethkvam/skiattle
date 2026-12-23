// Godot 4.7's own light (light_compute()'s Burley diffuse and GGX specular, tinted on metal) times the contact shadow, for
// every shader that includes surface.gdshaderinc. Left out: the light's own size and the energy compensation.
void light() {
	float reaches = ATTENUATION * sun_through(FRAGCOORD, VIEWPORT_SIZE, LIGHT_IS_DIRECTIONAL);
	float ndl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	if (ndl > 0.0) {
		vec3 h = normalize(VIEW + LIGHT);
		float ndv = max(dot(NORMAL, VIEW), 1e-4);
		float ndh = clamp(dot(NORMAL, h), 0.0, 1.0);
		float ldh = clamp(dot(LIGHT, h), 0.0, 1.0);
		float fd90 = 2.0 * ldh * ldh * ROUGHNESS - 0.5;
		float diffuse = (1.0 + fd90 * pow(1.0 - ndv, 5.0)) * (1.0 + fd90 * pow(1.0 - ndl, 5.0)) * ndl / PI;
		float alpha = max(ROUGHNESS * ROUGHNESS, 1.5e-3);
		float a = ndh * alpha;
		float k = alpha / (1.0 - ndh * ndh + a * a);
		float vis = 0.5 / mix(2.0 * ndl * ndv, ndl + ndv, alpha);
		vec3 f0 = mix(vec3(0.16 * lit_specular * lit_specular), ALBEDO, METALLIC);
		float f90 = clamp(dot(f0, vec3(50.0 * 0.33)), METALLIC, 1.0);
		DIFFUSE_LIGHT += diffuse * reaches * LIGHT_COLOR * (1.0 - METALLIC);
		SPECULAR_LIGHT += min(ndl * k * k / PI * vis, 64.0) * (f0 + (f90 - f0) * pow(1.0 - ldh, 5.0)) * reaches * LIGHT_COLOR * SPECULAR_AMOUNT;
	}
}
