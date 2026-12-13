extends Node3D
## Root script for the Seattle map.
##
## Applies shared materials and visibility fade distances to meshes imported from the lidar pipeline
## (buildings, landmarks, water surfaces, backdrop mountains, and tree tiles), then attaches the
## secret indoor locations via `scripts/secrets.gd`, the near-detail cell manager
## (`scripts/visual_cells.gd`), which idles until a provider registers, and, on High and Ultra, the
## snow's surface via `scripts/snow_surface.gd` (`Settings.apply_map()` attaches and detaches it as
## the preset changes).

const Secrets = preload("res://scripts/secrets.gd")
const SnowSurface = preload("res://scripts/snow_surface.gd")
const VisualCells = preload("res://scripts/visual_cells.gd")

## Maximum visibility range in metres for low-rise building tiles before fading out.
const LOW_BUILDING_RANGE := 3500.0
## Maximum visibility range in metres for evergreen tree tiles before fading out.
const TREE_RANGE := 2600.0
## Maximum visibility range in metres for bare deciduous tree tiles before fading out.
const DECIDUOUS_RANGE := 1600.0


func _ready() -> void:
	var building := ShaderMaterial.new()
	building.shader = load("res://shaders/building.gdshader")
	var painted := StandardMaterial3D.new()  # vertex colors are authored in sRGB
	painted.vertex_color_use_as_albedo = true
	painted.vertex_color_is_srgb = true
	painted.roughness = 0.85
	var two_sided := painted.duplicate() as StandardMaterial3D
	two_sided.cull_mode = BaseMaterial3D.CULL_DISABLED
	# Dark dielectric water with a seamless noise normal map so grazing shoreline views read as water
	# rather than a flat sky mirror.
	var water := StandardMaterial3D.new()
	water.albedo_color = Color8(71, 97, 112)  # sRGB, matching the preview render and lakes.glb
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
		elif path.contains("_facade"):  # landmark walls carrying the procedural window grid
			mi.material_override = building
		elif path.contains("backdrop"):
			mi.material_override = backdrop
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.extra_cull_margin = 4000.0  # earth curvature drops vertices below the static AABB
		else:
			mi.material_override = painted
	for mmi: MultiMeshInstance3D in $Trees.get_children():
		mmi.material_override = painted
		# Bare deciduous crowns (d_* tiles) become sub-pixel twigs beyond ~1.5 km, so fade them earlier.
		_fade_out(mmi, DECIDUOUS_RANGE if mmi.name.begins_with("d_") else TREE_RANGE)
	Secrets.attach(self)
	var settings := get_node_or_null("/root/Settings")
	if settings and settings.wants_snow_surface(settings.values):
		SnowSurface.attach(self)
	VisualCells.attach(self)


# Returns true if `n` belongs to a water landmark group (lakes or Colman Pool).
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
