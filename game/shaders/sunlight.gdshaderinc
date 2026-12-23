#ifndef SKIATTLE_SUNLIGHT
#define SKIATTLE_SUNLIGHT
// Contact shadows on a material (scripts/lens.gd, task V18): include this and multiply ATTENUATION by sun_through() in
// light(). It is white where nothing stands in the sun's way and on every preset without them.
global uniform sampler2D contact_shadow : filter_nearest, repeat_disable;

float sun_through(vec4 fragcoord, vec2 viewport, bool sun) {
	return sun ? textureLod(contact_shadow, fragcoord.xy / viewport, 0.0).r : 1.0;
}
#endif
