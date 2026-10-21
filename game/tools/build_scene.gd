# Builds res://seattle.tscn from res://manifest.json (written by pipeline/50_export_engine.py).
# Run headless after `godot --headless --import`:
#   godot --headless --path game --script res://tools/build_scene.gd
extends SceneTree


func _initialize() -> void:
	var t0 := Time.get_ticks_msec()
	var m: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://manifest.json"))
	var k: float = m.exaggeration

	var root := Node3D.new()
	root.name = "Seattle"
	get_root().add_child(root)

	var terrain := Terrain3D.new()
	terrain.name = "Terrain3D"
	root.add_child(terrain)
	terrain.owner = root
	# Terrain3D builds its data, material and assets on the first frame in the
	# tree; region size and spacing set before that are reset to defaults.
	await process_frame
	terrain.region_size = Terrain3D.SIZE_1024
	terrain.vertex_spacing = m.vertex_spacing
	terrain.material.world_background = Terrain3DMaterial.NONE
	terrain.material.texture_filtering = Terrain3DMaterial.LINEAR
	var snow := Terrain3DTextureAsset.new()
	snow.name = "Snow"
	snow.albedo_texture = load("res://assets/textures/snow_albedo.png")
	snow.normal_texture = load("res://assets/textures/snow_normal.png")
	snow.uv_scale = 0.08
	terrain.assets = Terrain3DAssets.new()
	terrain.assets.set_texture(0, snow)

	var heights := Terrain3DUtil.load_image(m.heights, ResourceLoader.CACHE_MODE_IGNORE)
	var color := Terrain3DUtil.load_image(m.color, ResourceLoader.CACHE_MODE_IGNORE)
	var images: Array[Image] = [heights, null, color]
	var ip: Array = m.import_position
	terrain.data.import_images(images, Vector3(ip[0], 0, ip[2]), 0.0, k)
	heights = null
	color = null
	print("terrain imported: %d regions, %.1fs" % [terrain.data.get_region_count(), (Time.get_ticks_msec() - t0) / 1000.0])
	DirAccess.make_dir_recursive_absolute("res://terrain_data")
	terrain.data.save_directory("res://terrain_data")
	terrain.data_directory = "res://terrain_data"
	print("terrain saved %.1fs" % ((Time.get_ticks_msec() - t0) / 1000.0))

	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-38, -140, 0)  # low winter sun from the south-southwest
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 1500.0
	_add(root, sun)

	var env := WorldEnvironment.new()
	env.name = "Environment"
	env.environment = load("res://assets/environment.tres")
	_add(root, env)

	var sound := MeshInstance3D.new()
	sound.name = "PugetSound"
	var plane := PlaneMesh.new()
	plane.size = Vector2(60000, 60000)
	sound.mesh = plane
	sound.position = Vector3(0, m.puget_sound_level, 0)
	_add(root, sound)

	var buildings := Node3D.new()
	buildings.name = "Buildings"
	_add(root, buildings)
	for b in m.buildings:
		var inst: Node3D = load(b.path).instantiate()
		inst.name = b.path.get_file().get_basename()
		_add(buildings, inst)
	var extras := Node3D.new()
	extras.name = "Landmarks"
	_add(root, extras)
	for path in m.extras:
		var inst: Node3D = load(path).instantiate()
		inst.name = path.get_file().get_basename()
		_add(extras, inst)

	var courses := Node3D.new()
	courses.name = "Courses"
	_add(root, courses)
	for c in m.courses:
		var p := Path3D.new()
		p.name = String(c.name).validate_node_name()
		p.curve = Curve3D.new()
		for pt in c.points:
			p.curve.add_point(Vector3(pt[0], pt[1], pt[2]))
		p.set_meta("drop_m", c.drop_m)
		p.set_meta("length_m", c.length_m)
		_add(courses, p)

	var cam := Camera3D.new()
	cam.name = "Camera"
	cam.far = 40000.0
	cam.set_script(load("res://scripts/free_camera.gd"))
	_add(root, cam)
	var start: Array = m.courses[0].points[0]
	cam.position = Vector3(start[0], start[1] + 6.0, start[2])
	var next: Array = m.courses[0].points[min(10, m.courses[0].points.size() - 1)]
	cam.look_at_from_position(cam.position, Vector3(next[0], next[1], next[2]))

	root.set_meta("exaggeration", k)
	# Attached last so its _ready (material setup) runs when the scene loads, not here.
	root.set_script(load("res://scripts/seattle.gd"))
	root.set_meta("origin_utm10n", m.origin_utm10n)
	var scene := PackedScene.new()
	var err := scene.pack(root)
	err = max(err, ResourceSaver.save(scene, "res://seattle.tscn"))
	print("seattle.tscn saved (err %d), total %.1fs" % [err, (Time.get_ticks_msec() - t0) / 1000.0])
	quit(err)


func _add(parent: Node, child: Node) -> void:
	parent.add_child(child)
	child.owner = parent.owner if parent.owner else parent
