extends Node3D
## Root of the Seattle map. Applies shared materials and draw distances to the
## meshes imported from the lidar pipeline.

const LOW_BUILDING_RANGE := 3500.0


func _ready() -> void:
	var concrete := StandardMaterial3D.new()
	concrete.vertex_color_use_as_albedo = true
	concrete.roughness = 0.85
	var two_sided := concrete.duplicate() as StandardMaterial3D
	two_sided.cull_mode = BaseMaterial3D.CULL_DISABLED
	var water := StandardMaterial3D.new()
	water.albedo_color = Color(0.11, 0.2, 0.27)
	water.roughness = 0.06
	water.metallic = 0.3
	water.cull_mode = BaseMaterial3D.CULL_DISABLED

	$PugetSound.material_override = water
	for tile in $Buildings.get_children():
		for mi: MeshInstance3D in tile.find_children("*", "MeshInstance3D", true, false):
			mi.material_override = concrete
			if tile.name.begins_with("low_"):
				mi.visibility_range_end = LOW_BUILDING_RANGE
				mi.visibility_range_end_margin = 300.0
				mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	for mi: MeshInstance3D in $Landmarks.find_children("*", "MeshInstance3D", true, false):
		var owner_name := String(mi.get_path())
		if owner_name.contains("lakes"):
			mi.material_override = water
		elif owner_name.contains("bridges"):
			mi.material_override = two_sided
		else:
			mi.material_override = concrete
