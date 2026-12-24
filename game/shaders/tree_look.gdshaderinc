// What every drawing of a tree shares (task V19): how snow, needles and bark look and how they take the light, so that a
// crown (tree_crown.gdshader) and the picture of it that stands in for it far off (tree_tile.gdshader) match.
#include "res://shaders/surface.gdshaderinc"

const vec3 TREE_SNOW = vec3(0.84, 0.87, 0.92);

varying float needles;   // 1 on needles, which let light through; 0 on bark and snow

/** Height of salt water. A tree whose foot is well under it is a boat or a pile that the lidar caught, and is drawn as piles. */
uniform float sea_level = -1e6;
const float SEABED_M = 2.0;    // this far under and more
const float PILE_M = 4.2;      // what stands out of the water
const float DEEP_M = 14.0;     // where the sea floor is this far down there are no piers, and nothing is drawn

// A number for a tree from where it stands, in eighths of a metre: the same in every drawing of it.
uint tree_seed(vec3 foot) {
	uvec2 q = uvec2(ivec2(floor(foot.xz * 8.0)));
	uint h = q.x * 1597334677u ^ q.y * 3812015801u;
	h = (h ^ (h >> 16u)) * 2246822519u;
	return h ^ (h >> 13u);
}

// Which of its kind's three shapes a tree has, as crown_of() of scripts/tree_crowns.gd picks it.
int tree_crown(vec3 foot) {
	return int(tree_seed(foot) % 3u);
}

// Three more numbers of its own in [0, 1).
vec3 tree_hash(vec3 foot) {
	uint h = tree_seed(foot);
	return vec3(uvec3(h, h * 747796405u, h * 2891336453u) >> 8u) * (1.0 / 16777216.0);
}

// No two trees quite the same green.
vec3 tree_tint(vec3 roll) {
	return mix(vec3(0.70, 0.86, 0.96), vec3(1.04, 1.05, 0.98), roll.x) * mix(0.85, 1.12, roll.y);
}

// Which way a normal of a crown's unit space faces in the world, for a tree of its own height and width: through the
// inverse of its scale, which MODEL_NORMAL_MATRIX leaves out for the instances of a MultiMesh.
vec3 tree_normal(vec3 n, mat4 model) {
	mat3 m = mat3(model);
	return normalize(m * (n / vec3(dot(m[0], m[0]), dot(m[1], m[1]), dot(m[2], m[2]))));
}
