// A photographed sky (pipeline/58_skies.py, task V18) behind every map and in the light it casts on it: Godot filters
// this picture into the ambient light and every reflection.
//
// The picture runs clockwise from the photograph's sun and from the zenith down to `LOWEST` degrees, each channel the cube
// root of its radiance over `top`. `turn` brings its sun round to the game's. What stands below the horizon is haze to a
// camera, and to the light on things it is the snow all round them, which is what fills the undersides of eaves and boughs.
shader_type sky;

const float LOWEST = 6.0;            // degrees below the horizon the picture ends at, as 58_skies.py has it
const float WIDTH_PX = 8192.0;

uniform sampler2D photo : filter_linear_mipmap, repeat_enable;
uniform float top = 10.0;            // the radiance of a full channel (skies.json's `range`)
uniform float energy = 1.0;          // the radiance of a level white surface under this sky
uniform float turn = 0.0;            // the sun's azimuth (radians clockwise from north, -Z)
uniform vec3 toward_sun = vec3(0.0, 1.0, 0.0);
uniform vec3 disk = vec3(0.0);       // the sun's own radiance as it is seen, nothing where it is behind cloud
uniform vec3 snow = vec3(0.5);       // what the snow below sends back up
uniform vec3 balance = vec3(1.0);    // tints the light on things and not the sky: a camera's white balance for shade
uniform float haze_deg = 1.6;        // up to here the sky is the haze's own colour, which the farthest hills fade into

vec3 radiance(vec2 uv, float lod) {
	vec3 c = textureLod(photo, uv, lod).rgb;
	return c * c * c * (top * energy);
}

void sky() {
	vec3 d = normalize(EYEDIR);
	float el = degrees(asin(clamp(d.y, -1.0, 1.0)));
	float u = (atan(d.x, -d.z) - turn) / TAU;
	float lod = AT_CUBEMAP_PASS ? 3.0 : 0.0;
	float el_px = 96.0 / 2185.0;     // degrees a row
	float v = (90.0 - max(el, el_px)) / (90.0 + LOWEST);
	vec3 col = radiance(vec2(u, v), lod);
	vec3 rim = radiance(vec2(u, (90.0 - haze_deg) / (90.0 + LOWEST)), 5.0);
	col = mix(rim, col, smoothstep(0.0, haze_deg * 2.0, el));
	if (AT_CUBEMAP_PASS) {
		col = mix(col, snow, smoothstep(0.0, -3.0, el)) * balance;
	} else {
		float off = degrees(acos(clamp(dot(d, toward_sun), -1.0, 1.0)));
		// The disk is 0.53 degrees across (Allen's Astrophysical Quantities), darker toward its limb.
		float r = off / 0.266;
		col += disk * (1.0 - smoothstep(0.9, 1.1, r)) * (0.4 + 0.6 * sqrt(max(1.0 - r * r, 0.0)));
	}
	COLOR = col;
}
