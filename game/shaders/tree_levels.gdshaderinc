// The distances at which a tree changes from one of its drawings to the next, shared by tree_crown.gdshader (the detailed
// and middle crowns) and tree_tile.gdshader (the kilometre tiles' cards), so that the levels always add up to one
// tree (task V13). scripts/winter_trees.gd sets both bands and has the same sum as shares().

/** Metres from the camera over which the detailed crown gives way to the middle one. */
uniform vec2 near_band = vec2(80.0, 100.0);
/** Metres from the camera over which the middle crown gives way to the tile's own card. */
uniform vec2 far_band = vec2(150.0, 180.0);

// The pixels this drawing of the tree keeps: those whose dither_at() lies in [x, y). The levels' intervals meet end to end.
varying flat vec2 keep;

// Distance from the camera to the foot of the tree. The shadow passes measure from the main camera too, so a tree's
// shadow changes with the tree.
float tree_distance(vec3 foot, mat4 main_camera) {
	return distance(foot, main_camera[3].xyz);
}

/** Steps with each frame where temporal anti-aliasing averages them, and stands still elsewhere (scripts/city_light.gd). */
global uniform float dither_turn;

// Interleaved gradient noise (Jimenez, "Next Generation Post Processing in Call of Duty: Advanced Warfare", 2014), in [0, 1).
float dither_at(vec2 pixel) {
	return fract(52.9829189 * fract(dot(floor(pixel) + dither_turn * 5.588238, vec2(0.06711056, 0.00583715))));
}
