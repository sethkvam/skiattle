// Light on a tree: soft round a crown, since its needles face every way, and through them from behind (Barré-Brisebois and
// Bouchard 2011). Append it after fragment(). A drawing
// that casts no shadow on itself defines SELF_SHADE(ndl), the share of the sun its boughs leave of it (tree_tile.gdshader), and one
// whose leaves are not green THROUGH, the colour of what comes through them, and SCATTERED, the least of the sun that finds
// its way into the crown.
#ifndef SELF_SHADE
#define SELF_SHADE(ndl) 1.0
#endif
#ifndef SCATTERED
#define SCATTERED 0.0
#endif
#ifndef THROUGH
#define THROUGH vec3(0.95, 1.0, 0.45)
#endif
void light() {
	float reaches = ATTENUATION * sun_through(FRAGCOORD, VIEWPORT_SIZE, LIGHT_IS_DIRECTIONAL);
	float ndl = dot(NORMAL, LIGHT);
	reaches = max(reaches, LIGHT_IS_DIRECTIONAL ? SCATTERED : 0.0) * SELF_SHADE(ndl);
	const float WRAP = 0.30;
	float front = clamp((ndl + WRAP) / ((1.0 + WRAP) * (1.0 + WRAP)), 0.0, 1.0);
	float through = pow(clamp(dot(-LIGHT, VIEW) * 0.5 + 0.5, 0.0, 1.0), 4.0) * 0.55 * needles;
	DIFFUSE_LIGHT += (vec3(front) + through * THROUGH) * reaches * LIGHT_COLOR / PI;
	vec3 h = normalize(VIEW + LIGHT);
	float ndh = clamp(dot(NORMAL, h), 0.0, 1.0);
	SPECULAR_LIGHT += pow(ndh, 24.0) * 0.04 * clamp(ndl, 0.0, 1.0) * reaches * LIGHT_COLOR * SPECULAR_AMOUNT;
}
