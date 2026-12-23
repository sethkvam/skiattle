#[compute]
#version 450
// The picture over the time the shutter is open (task V18): each pixel gathers along the longest motion near it, taking a
// sample in front where that one's streak covers it and one behind where its own streak uncovers it (McGuire et al. 2012).
// The rider, who moves with the camera, has next to no motion and stays sharp over streaming snow.
#include "lens_frame.glslinc"

layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;
layout(set = 0, binding = 1) uniform sampler2D picture;
layout(set = 0, binding = 2) uniform sampler2D motion;
layout(set = 0, binding = 3) uniform sampler2D longest;
layout(set = 0, binding = 4, rgba16f) uniform restrict writeonly image2D colour;

const float APART_PX = 2.8;  // between samples: farther, and the grain that hides the steps shows as a weave
const float MOST = 20.0;
const float TILE = 20.0;

float nearer(float a, float b) {  // 1 where a is in front of b, easing over a twentieth of the distance
	return clamp(1.0 - (a - b) / (0.05 * min(a, b)), 0.0, 1.0);
}

void main() {
	ivec2 px = ivec2(gl_GlobalInvocationID.xy);
	if (any(greaterThanEqual(px, ivec2(f.size.xy)))) {
		return;
	}
	vec2 uv = (vec2(px) + 0.5) * f.size.zw;
	vec4 c = texelFetch(picture, px, 0);
	float shift = grain(vec2(px), f.haze_more.z) - 0.5;
	// Neighbouring tiles share an edge at random, so none shows.
	vec2 jitter = (vec2(shift, grain(vec2(px.yx) + 31.0, f.haze_more.z) - 0.5)) * 0.5;
	vec2 way = texelFetch(longest, clamp(ivec2(vec2(px) / TILE + jitter), ivec2(0), textureSize(longest, 0) - 1), 0).rg;
	float reach = length(way);
	if (reach > 0.75) {
		float samples = floor(clamp(2.0 * reach / APART_PX, 4.0, MOST));
		vec3 mine = texelFetch(motion, px, 0).xyz;
		float own = max(length(mine.xy), 0.5);
		float weight = samples / (own * 6.0 + 1.0) + 1e-3;
		vec3 sum = min(c.rgb, vec3(24.0)) * weight;
		for (float i = 0.5; i < samples; i++) {
			float t = mix(-1.0, 1.0, (i + shift) / samples);
			vec2 at = uv + way * t * f.size.zw;
			if (any(lessThan(at, vec2(0.0))) || any(greaterThan(at, vec2(1.0)))) continue;
			ivec2 q = ivec2(at * f.size.xy);
			vec3 theirs = texelFetch(motion, q, 0).xyz;
			float off = abs(t) * reach;
			float its = max(length(theirs.xy), 0.5);
			float w = nearer(theirs.z, mine.z) * clamp(1.0 - off / its, 0.0, 1.0)
					+ nearer(mine.z, theirs.z) * clamp(1.0 - off / own, 0.0, 1.0)
					+ (1.0 - smoothstep(0.95 * its, 1.05 * its, off)) * (1.0 - smoothstep(0.95 * own, 1.05 * own, off)) * 2.0;
			weight += w;
			// A spark isn't let to outweigh the rest of the streak.
			sum += min(textureLod(picture, at, 0.0).rgb, vec3(24.0)) * w;
		}
		c.rgb = sum / weight;
	}
	vec2 off = (uv - 0.5) * vec2(f.size.x * f.size.w, 1.0);
	c.rgb *= 1.0 / pow(1.0 + dot(off, off) * f.blur.z, 2.0);
	imageStore(colour, px, c);
}
