// A kilometre tile of lidar trees with some of its 64 m cells handed to streamed crowns (scripts/winter_trees.gd, task
// V13). In a marked cell only the trees past the far band are drawn. Everywhere else the tile looks as it does with the
// painted StandardMaterial3D of seattle.gd and resort.gd, which goes back on when the last cell is unmarked.
shader_type spatial;

#include "res://shaders/tree_levels.gdshaderinc"

// The marked cells: 16 rows along z, four to a vector, each with one bit per cell along x. They belong to the tile's node,
// so marking a cell writes one vector and the tile's MultiMesh stays as it was loaded.
instance uniform ivec4 rows_0;
instance uniform ivec4 rows_1;
instance uniform ivec4 rows_2;
instance uniform ivec4 rows_3;

bool marked(vec3 foot) {
	// A tile starts on a multiple of 1,024 m, so the low four bits of the world's cell are the cell within the tile.
	ivec2 cell = ivec2(floor(foot.xz / 64.0)) & ivec2(15);
	ivec4 four = cell.y < 8 ? (cell.y < 4 ? rows_0 : rows_1) : (cell.y < 12 ? rows_2 : rows_3);
	return ((four[cell.y & 3] >> cell.x) & 1) == 1;
}

void vertex() {
	vec3 foot = MODEL_MATRIX[3].xyz;
	keep = vec2(0.0, 1.0);
	if (marked(foot)) {
		keep.y = smoothstep(far_band.x, far_band.y, tree_distance(foot, MAIN_CAM_INV_VIEW_MATRIX));
		if (IN_SHADOW_PASS) {
			keep.y = step(0.5, keep.y);
		}
		if (keep.y <= 0.0) {
			VERTEX = vec3(0.0);
		}
	}
	COLOR.rgb = from_srgb(COLOR.rgb);
}

void fragment() {
	if (dither_at(FRAGCOORD.xy) >= keep.y) {
		discard;
	}
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.85;
	SPECULAR = 0.5;
}
