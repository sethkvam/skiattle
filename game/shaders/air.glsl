#[compute]
#version 450
// The air between the camera and everything it sees (task V19). Haze lies thick by the water and thins with height, and
// the clear air above it scatters blue out of a view and into it, so that a far hill goes blue before it goes pale. What
// the air adds is the photographed sky's own colour on the horizon that way round, so the last ridge fades into the sky
// behind it. Also writes each pixel's motion and distance for the blur.
#include "lens_frame.glslinc"

layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;
layout(set = 0, binding = 1) uniform sampler2D depth;
layout(set = 0, binding = 2) uniform sampler2D velocity;
layout(set = 0, binding = 3, rgba16f) uniform restrict image2D colour;
layout(set = 0, binding = 4, rgba16f) uniform restrict writeonly image2D blurred_from;
layout(set = 0, binding = 5, rgba16f) uniform restrict writeonly image2D motion;

// Rayleigh scattering goes as wavelength to the -4: red 680, green 550, blue 440 nm (Bucholtz 1995), blue taken as 1.
const vec3 CLEAR_AIR = vec3(0.175, 0.41, 1.0);

// Extinction along a ray through air that thins with height: the closed form of its integral.
float thickness(float at_sea, float h, float from, float rise, float length_m) {
	float k = rise / h;
	float mean = abs(k) < 1e-3 ? 1.0 - k * 0.5 : (1.0 - exp(-k)) / k;
	return at_sea * exp(-max(from, -200.0) / h) * mean * length_m;
}

vec3 horizon(vec3 dir) {
	float az = atan(dir.x, -dir.z) - atan(f.toward.x, -f.toward.z);
	float at = fract(az / 6.2831853) * 32.0;
	int i = int(at);
	return mix(f.rim[i % 32].rgb, f.rim[(i + 1) % 32].rgb, smoothstep(0.0, 1.0, fract(at)));
}

// The light of the street lamps in the ice that hangs in the air of a cold night: what a line of sight gathers as it passes a
// point that shines evenly all round has a closed form (Sun et al. 2005, whose thinning of the light over so few metres is left out).
vec3 lamplight(vec3 dir, float far) {
	const float HEAD = 0.22;   // m, the lamp's own glass
	const float REACH = 9.0;   // m, where the last of it goes
	float sum = 0.0;
	for (int i = 0; i < int(f.lamp_air.w); i++) {
		vec3 to = f.lamps[i].xyz - f.to_world[3].xyz;
		float along = dot(to, dir);
		float past2 = dot(to, to) - along * along;
		if (past2 > REACH * REACH || along < -REACH) {
			continue;
		}
		float h = sqrt(max(past2, 0.0) + HEAD * HEAD);
		float edge = 1.0 - max(past2, 0.0) / (REACH * REACH);
		sum += f.lamps[i].w * (atan((far - along) / h) + atan(along / h)) / h * edge * edge;
	}
	return f.lamp_air.rgb * sum;
}

void main() {
	// Godot's ambient occlusion (4.7) leaves the picture's last column of pixels black, so the one before it is written to both.
	ivec2 px = ivec2(gl_GlobalInvocationID.xy);
	int last = int(f.size.x) - 1;
	if (px.x >= last || px.y >= int(f.size.y)) {
		return;
	}
	bool twice = px.x == last - 1;
	ivec2 beside = px + ivec2(1, 0);
	vec2 uv = (vec2(px) + 0.5) * f.size.zw;
	float d = texelFetch(depth, px, 0).r;
	float z = metres(d);
	vec3 seen = seen_at(uv, z);
	vec3 ray = mat3(f.to_world) * seen;
	vec4 c = imageLoad(colour, px);
	if (d > 0.0) {
		float far = length(ray);
		vec3 dir = ray / far;
		float from = f.to_world[3].y - f.haze_more.x;
		float mist = thickness(f.haze.x, f.haze.z, from, ray.y, far);
		float air = thickness(f.haze.y, f.haze.w, from, ray.y, far);
		vec3 through = exp(-(CLEAR_AIR * air + mist));
		// Round the sun the haze scatters forward (Henyey and Greenstein 1941).
		float g = f.sun_colour.w;
		float c_sun = dot(dir, f.toward.xyz);
		float phase = (1.0 - g * g) / pow(1.0 + g * g - 2.0 * g * c_sun, 1.5) * 0.0796;
		vec3 glow = horizon(dir) + f.sun_colour.rgb * phase * f.haze_more.y;
		c.rgb = c.rgb * through + glow * (1.0 - through);
	}
	if (f.lamp_air.w > 0.5) {
		float far = d > 0.0 ? length(ray) : 1e4;
		c.rgb += lamplight(normalize(ray), far);
	}
	if (f.blur.w < 0.5) {
		vec2 off = (uv - 0.5) * vec2(f.size.x * f.size.w, 1.0);
		c.rgb *= 1.0 / pow(1.0 + dot(off, off) * f.blur.z, 2.0);
		imageStore(colour, px, c);
		if (twice) imageStore(colour, beside, c);
		return;
	}
	imageStore(blurred_from, px, c);
	if (twice) imageStore(blurred_from, beside, c);
	// Where it was a frame ago, in pixels. Godot writes the way back (last minus this) for what it drew, and leaves the sky.
	vec2 way = texelFetch(velocity, px, 0).rg;
	if (d <= 0.0 || way.x <= -0.99) {
		vec4 then = f.prev_clip * (d <= 0.0 ? vec4(ray, 0.0) : vec4(ray + f.to_world[3].xyz, 1.0));
		way = then.w > 0.0 ? vec2(then.x / then.w * 0.5 + 0.5, 0.5 - then.y / then.w * 0.5) - uv : vec2(0.0);
	}
	vec2 px_way = way * f.size.xy * f.blur.x * 0.5;
	float long_ = length(px_way);
	px_way *= min(1.0, f.blur.y / max(long_, 1e-3));
	vec4 moves = vec4(px_way, d <= 0.0 ? 1e5 : z, 0.0);
	imageStore(motion, px, moves);
	if (twice) imageStore(motion, beside, moves);
}
