# Builds res://resorts/<key>/<key>.tscn from res://resorts/<key>/manifest.json (pipeline/r50_export.py),
# for each ski area named, or all three. Run headless after `godot --headless --import`:
#   godot --headless --path game --script res://tools/build_resort_scene.gd [-- baker stevens crystal]
# The scene has Seattle's layout (tools/build_scene.gd): Terrain3D, sun, environment, the lifts and lodges,
# the trees with their streamed trunk collision, the runs as Path3D courses under Courses, the Ride game
# and a free camera, so scripts/ride.gd and the tests work on it unchanged.
extends SceneTree

const Features = preload("res://scripts/features.gd")
const BuiltFrom = preload("res://tools/built_from.gd")


func _initialize() -> void:
	var keys := OS.get_cmdline_user_args()
	if keys.is_empty():
		keys = PackedStringArray(["baker", "stevens", "crystal"])
	var err := OK
	for key in keys:
		err = max(err, await _build(key))
	quit(err)


func _build(key: String) -> int:
	var t0 := Time.get_ticks_msec()
	var dir := "res://resorts/%s" % key
	var built_from := BuiltFrom.of([dir + "/manifest.json", dir + "/features.json", "res://tools/build_resort_scene.gd",
			"res://tools/built_from.gd", "res://scripts/features.gd", "res://scripts/course.gd"])
	var m: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(dir + "/manifest.json"))

	var root := Node3D.new()
	root.name = key.capitalize()
	get_root().add_child(root)

	var terrain := Terrain3D.new()
	terrain.name = "Terrain3D"
	root.add_child(terrain)
	terrain.owner = root
	await process_frame  # Terrain3D resets region size and spacing set before its first frame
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
	# heights.exr holds true heights (the resorts are at true scale): import at scale 1.
	var images: Array[Image] = [Terrain3DUtil.load_image(m.heights, ResourceLoader.CACHE_MODE_IGNORE), null,
			Terrain3DUtil.load_image(m.color, ResourceLoader.CACHE_MODE_IGNORE)]
	var ip: Array = m.import_position
	terrain.data.import_images(images, Vector3(ip[0], 0, ip[2]), 0.0, 1.0)
	images.clear()
	var data_dir := dir + "/terrain_data"
	DirAccess.make_dir_recursive_absolute(data_dir)
	terrain.data.save_directory(data_dir)
	terrain.data_directory = data_dir
	print("%s: terrain %d regions, %.1fs" % [key, terrain.data.get_region_count(), (Time.get_ticks_msec() - t0) / 1000.0])

	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	var alt_az: Array = m.sun_altitude_azimuth_deg
	sun.rotation_degrees = Vector3(-alt_az[0], 180.0 - alt_az[1], 0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 3000.0
	_add(root, sun)
	var env := WorldEnvironment.new()
	env.name = "Environment"
	env.environment = load("res://assets/environment.tres")
	_add(root, env)

	var extras := Node3D.new()
	extras.name = "Landmarks"
	_add(root, extras)
	for path in m.extras:
		var inst: Node3D = load(path).instantiate()
		inst.name = String(path).get_file().get_basename()
		_add(extras, inst)

	var trees := Node3D.new()
	trees.name = "Trees"
	_add(root, trees)
	for kind in m.trees.kinds:
		var tree_scene: Node = load(m.trees.kinds[kind].mesh).instantiate()
		var tree_mesh: Mesh = (tree_scene.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
		tree_scene.free()
		for t in m.trees.kinds[kind].tiles:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = tree_mesh
			mm.instance_count = t.count
			mm.buffer = FileAccess.get_file_as_bytes(String(t.buffer).replace(".res", ".bin")).to_float32_array()
			ResourceSaver.save(mm, t.buffer)
			var mmi := MultiMeshInstance3D.new()
			mmi.name = String(t.buffer).get_file().get_basename()
			mmi.multimesh = load(t.buffer)
			_add(trees, mmi)
	var col: Dictionary = m.trees.collision
	var tc := Node3D.new()
	tc.name = "TreeCollision"
	tc.set_script(load("res://scripts/tree_collision.gd"))
	tc.data_dir = col.dir
	tc.origin_xz = Vector2(col.origin_xz[0], col.origin_xz[1])
	tc.tile_m = m.trees.tile_m
	tc.cell_m = col.cell_m
	_add(root, tc)

	var courses := Node3D.new()
	courses.name = "Courses"
	_add(root, courses)
	# Its built features (pipeline/r41_banked_slalom.py): a course that rides over one is lifted onto it.
	var fj := Features.load_data(dir + "/features.json")
	var fruns := Features.runs_of(m.courses)
	for c in m.courses:
		var p := Path3D.new()
		p.name = String(c.name).validate_node_name()
		p.curve = Curve3D.new()
		var pts := PackedVector3Array()
		for pt in c.points:
			pts.append(Vector3(pt[0], pt[1], pt[2]))
		if not fj.is_empty():
			pts = Features.lift(pts, fj, fruns, c.name)
		for q in pts:
			p.curve.add_point(q)
		p.set_meta("title", c.name)
		p.set_meta("kind", c.kind)
		p.set_meta("rating", c.rating if c.rating else "")
		p.set_meta("about", c.about)
		p.set_meta("drop_m", c.drop_m)
		p.set_meta("length_m", c.length_m)
		if c.has("gates_m"):
			p.set_meta("gates_m", c.gates_m)
		_add(courses, p)

	if not fj.is_empty():
		var built: Dictionary = Features.build(fj, terrain.data, m.courses)
		var packed := PackedScene.new()
		packed.pack(built.node)
		built.node.free()
		var scn := dir + "/features.scn"
		ResourceSaver.save(packed, scn, ResourceSaver.FLAG_COMPRESS)
		_add(root, load(scn).instantiate())
		print("%s: features built: %d (%d triangles)" % [key, built.report.built.size(), built.report.faces])

	var ride := Node.new()
	ride.name = "Ride"
	ride.set_script(load("res://scripts/ride.gd"))
	_add(root, ride)

	var cam := Camera3D.new()
	cam.name = "Camera"
	cam.far = 120000.0  # the backdrop reaches 60 km past the map (Rainier is 22 km from Crystal)
	cam.set_script(load("res://scripts/free_camera.gd"))
	_add(root, cam)
	var arr: Dictionary = m.arrival
	var at := Vector3(arr.position[0], arr.position[1] + 1.0, arr.position[2])
	cam.look_at_from_position(at, Vector3(arr.look_at[0], arr.look_at[1], arr.look_at[2]))

	root.set_meta("map_key", key)
	root.set_meta("title", m.title)
	root.set_meta("arrival", arr)
	root.set_meta("aoi_godot", m.aoi_godot)
	root.set_meta("built_from", built_from)
	root.set_script(load("res://scripts/resort.gd"))
	var scene := PackedScene.new()
	var err := scene.pack(root)
	err = max(err, ResourceSaver.save(scene, "%s/%s.tscn" % [dir, key]))
	print("%s.tscn saved (err %d), %d courses, %.1fs" % [key, err, m.courses.size(), (Time.get_ticks_msec() - t0) / 1000.0])
	root.queue_free()
	await process_frame
	return err


func _add(parent: Node, child: Node) -> void:
	parent.add_child(child)
	child.owner = parent.owner if parent.owner else parent
