extends Node3D
## Root of the Seattle map. Applies shared materials and draw distances to the
## meshes imported from the lidar pipeline, and attaches the secret buildings (scripts/secrets.gd).

const Secrets = preload("res://scripts/secrets.gd")

const LOW_BUILDING_RANGE := 3500.0
const TREE_RANGE := 2600.0
const DECIDUOUS_RANGE := 1600.0


func _ready() -> void:
	var building := ShaderMaterial.new()
	building.shader = load("res://shaders/building.gdshader")
	var painted := StandardMaterial3D.new()  # vertex colours are sRGB albedo
	painted.vertex_color_use_as_albedo = true
	painted.vertex_color_is_srgb = true
	painted.roughness = 0.85
	var two_sided := painted.duplicate() as StandardMaterial3D
	two_sided.cull_mode = BaseMaterial3D.CULL_DISABLED
	# Water: dark, dielectric, with a noise wave normal map so it reads as water
	# rather than a sky mirror at the grazing angles of shore views.
	var water := StandardMaterial3D.new()
	water.albedo_color = Color8(71, 97, 112)  # sRGB; same as the preview and lakes.glb
	water.roughness = 0.2
	water.metallic = 0.0
	var waves := NoiseTexture2D.new()
	waves.noise = FastNoiseLite.new()
	waves.seamless = true
	waves.as_normal_map = true
	waves.bump_strength = 6.0
	water.normal_enabled = true
	water.normal_texture = waves
	water.normal_scale = 0.5
	water.uv1_triplanar = true
	water.uv1_scale = Vector3(0.05, 0.05, 0.05)
	water.cull_mode = BaseMaterial3D.CULL_DISABLED
	var pool := water.duplicate() as StandardMaterial3D  # Colman Pool: saltwater over a pale floor
	pool.albedo_color = Color8(64, 150, 168)
	pool.normal_scale = 0.2
	var backdrop := ShaderMaterial.new()
	backdrop.shader = load("res://shaders/backdrop.gdshader")
	var aoi: Array = get_meta("aoi_godot")
	backdrop.set_shader_parameter("aoi", Vector4(aoi[0], aoi[1], aoi[2], aoi[3]))
	backdrop.set_shader_parameter("vscale", get_meta("tower_scale"))

	$PugetSound.material_override = water
	for tile in $Buildings.get_children():
		for mi: MeshInstance3D in tile.find_children("*", "MeshInstance3D", true, false):
			mi.material_override = building
			if tile.name.begins_with("low_"):
				_fade_out(mi, LOW_BUILDING_RANGE)
	for mi: MeshInstance3D in $Landmarks.find_children("*", "MeshInstance3D", true, false):
		var path := String(mi.get_path())
		if _in_water(mi):
			mi.material_override = pool if path.contains("pool") else water
		elif path.contains("bridges"):
			mi.material_override = two_sided
		elif path.contains("_facade"):  # landmark walls with the facade window grid (pipeline/lidarkit.py)
			mi.material_override = building
		elif path.contains("backdrop"):
			mi.material_override = backdrop
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.extra_cull_margin = 4000.0  # curvature moves vertices below the mesh AABB
		else:
			mi.material_override = painted
	for mmi: MultiMeshInstance3D in $Trees.get_children():
		mmi.material_override = painted
		# Bare deciduous crowns (d_* tiles) are sub-pixel twigs beyond ~1.5 km: fade them sooner.
		_fade_out(mmi, DECIDUOUS_RANGE if mmi.name.begins_with("d_") else TREE_RANGE)
	Secrets.attach(self)


## Part of a water glb (the lakes, Colman Pool's water: tools/build_scene.gd puts them in "water").
func _in_water(n: Node) -> bool:
	while n and n != $Landmarks:
		if n.is_in_group("water"):
			return true
		n = n.get_parent()
	return false


func _fade_out(gi: GeometryInstance3D, range_end: float) -> void:
	gi.visibility_range_end = range_end
	gi.visibility_range_end_margin = 300.0
	gi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
