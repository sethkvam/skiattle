#[compute]
#version 450
// Contact shadows (task V18): from every pixel a short walk toward the sun through the depth the camera sees, for the
// shadow of what is too small or too close for the shadow map: a ski on the snow, a sill, a rail, the foot of a trunk.
// The materials multiply the sun by it (shaders/sunlight.gdshaderinc).
#include "lens_frame.glslinc"

layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;
layout(set = 0, binding = 1) uniform sampler2D depth;
layout(set = 0, binding = 2, r8) uniform restrict writeonly image2D lit;

const int STEPS = 14;
const float FARTHEST = 900.0;  // m

vec3 at(ivec2 p) {
	p = clamp(p, ivec2(0), ivec2(f.size.xy) - 1);
	return seen_at((vec2(p) + 0.5) * f.size.zw, metres(texelFetch(depth, p, 0).r));
}

void main() {
	ivec2 px = ivec2(gl_GlobalInvocationID.xy);
	if (any(greaterThanEqual(px, ivec2(f.size.xy)))) {
		return;
	}
	float d = texelFetch(depth, px, 0).r;
	float z = metres(d);
	float light = 1.0;
	if (d > 0.0 && z < FARTHEST) {
		vec3 p = at(px);
		// The surface's own normal, from whichever neighbours lie on it.
		vec3 r = at(px + ivec2(1, 0)) - p, l = p - at(px - ivec2(1, 0));
		vec3 u = at(px - ivec2(0, 1)) - p, b = p - at(px + ivec2(0, 1));
		vec3 n = normalize(cross(abs(r.z) < abs(l.z) ? r : l, abs(u.z) < abs(b.z) ? u : b));
		vec3 sun = f.to_sun.xyz;
		float facing = dot(n, sun);
		if (facing > 0.02) {
			float reach = clamp(z * 0.03, 0.3, 9.0) * f.haze_more.w;
			float px_m = z / (f.lens.y * f.size.y * 0.5);  // a pixel's height there, m
			vec3 from = p + n * (px_m * 1.5 + 0.002);
			float thick = reach * 0.35 + px_m * 2.0;
			float shift = grain(vec2(px), f.haze_more.z);
			for (int i = 0; i < STEPS; i++) {
				float t = (float(i) + shift) / float(STEPS);
				t = t * t * 0.9 + t * 0.1;
				vec3 q = from + sun * (reach * t);
				if (q.z > -f.lens.z) break;
				vec2 uv = vec2(q.x * f.lens.x / -q.z * 0.5 + 0.5, 0.5 - q.y * f.lens.y / -q.z * 0.5);
				if (any(lessThan(uv, vec2(0.0))) || any(greaterThan(uv, vec2(1.0)))) break;
				float gap = -q.z - metres(texelFetch(depth, ivec2(uv * f.size.xy), 0).r);
				if (gap > px_m * 0.5 + 0.001 && gap < thick) {
					light = smoothstep(0.55, 1.0, t);
					break;
				}
			}
			light = mix(light, 1.0, smoothstep(FARTHEST * 0.6, FARTHEST, z));
		}
	}
	imageStore(lit, px, vec4(light));
}
