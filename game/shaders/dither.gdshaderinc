// The threshold a surface that lets part of the light through is cut out by, pixel by pixel (task V18). Whatever the share,
// the pixels kept are evenly spread, so that a share of a twig reads as a fine even grain and never as a pattern of its own.

/** 128 x 128 thresholds, pipeline/59_surfaces.py's blue_noise(). */
global uniform sampler2D blue_noise : filter_nearest, repeat_enable;
/** Steps with each frame where temporal anti-aliasing averages them, and stands still elsewhere (scripts/city_light.gd). */
global uniform float dither_turn;

// In [0, 1), and evenly spread over any few frames in a row as well (golden ratio steps). `draw` other than 0 gives a second
// threshold at the same pixel that has nothing to do with the first.
float dither_at(vec2 pixel, int draw) {
	float at = texelFetch(blue_noise, (ivec2(pixel) + draw * ivec2(47, 79)) & ivec2(127), 0).r * (255.0 / 256.0) + 0.5 / 256.0;
	return fract(at + dither_turn * 0.61803399);
}
