#[compute]
#version 450
// The longest motion in each 20 px tile (pass 0), then in each tile and its neighbours (pass 1), which is as far as any
// streak can reach (McGuire et al. 2012, "A Reconstruction Filter for Plausible Motion Blur").
#include "lens_frame.glslinc"

layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;
layout(set = 0, binding = 1) uniform sampler2D from;
layout(set = 0, binding = 2, rg16f) uniform restrict writeonly image2D to;
layout(push_constant) uniform Pass { ivec2 to_size; int which; int pad; } p;

const int TILE = 20;

void main() {
	ivec2 at = ivec2(gl_GlobalInvocationID.xy);
	if (any(greaterThanEqual(at, p.to_size))) {
		return;
	}
	vec2 most = vec2(0.0);
	float most2 = 0.0;
	ivec2 last = textureSize(from, 0) - 1;
	int n = p.which == 0 ? 5 : 3;
	for (int y = 0; y < n; y++) {
		for (int x = 0; x < n; x++) {
			ivec2 q = p.which == 0 ? at * TILE + ivec2(x, y) * 4 + 2 : at + ivec2(x, y) - 1;
			vec2 v = texelFetch(from, clamp(q, ivec2(0), last), 0).rg;
			if (dot(v, v) > most2) {
				most2 = dot(v, v);
				most = v;
			}
		}
	}
	imageStore(to, at, vec4(most, 0.0, 0.0));
}
