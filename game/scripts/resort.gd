extends Node3D
## Root script for ski-area maps (Mt. Baker, Stevens Pass, and Crystal Mountain).
##
## Applies the shared vertex-color material to lifts, lodges, and tree multimeshes, configures tree
## draw-distance fading, and assigns the curved-earth backdrop shader to surrounding mountain meshes.

## Maximum visibility range in metres for tree multimesh instances before fading out.
const TREE_RANGE := 2600.0


func _ready() -> void:
	var painted := StandardMaterial3D.new()  # vertex colors are authored in sRGB
	painted.vertex_color_use_as_albedo = true
	painted.vertex_color_is_srgb = true
	painted.roughness = 0.85
	var backdrop := ShaderMaterial.new()
	backdrop.shader = load("res://shaders/backdrop.gdshader")
	var aoi: Array = get_meta("aoi_godot")
	backdrop.set_shader_parameter("aoi", Vector4(aoi[0], aoi[1], aoi[2], aoi[3]))
	backdrop.set_shader_parameter("vscale", 1.0)  # true vertical scale, matching the terrain
	for mi: MeshInstance3D in $Landmarks.find_children("*", "MeshInstance3D", true, false):
		if String(mi.get_path()).contains("backdrop"):
			mi.material_override = backdrop
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.extra_cull_margin = 4000.0  # earth curvature drops vertices below the static AABB
		else:
			mi.material_override = painted
	for mmi: MultiMeshInstance3D in $Trees.get_children():
		mmi.material_override = painted
		mmi.visibility_range_end = TREE_RANGE
		mmi.visibility_range_end_margin = 300.0
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
