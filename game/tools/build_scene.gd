# Builds res://seattle.tscn from res://manifest.json (written by pipeline/50_export_engine.py).
# Run headless after `godot --headless --import`:
#   godot --headless --path game --script res://tools/build_scene.gd
extends SceneTree

const Spots = preload("res://scripts/spots.gd")
const Features = preload("res://scripts/features.gd")
const BuiltFrom = preload("res://tools/built_from.gd")


func _initialize() -> void:
	var t0 := Time.get_ticks_msec()
	var built_from := BuiltFrom.of(["res://manifest.json", Features.data_path(), Spots.data_path(), "res://tools/build_scene.gd",
			"res://tools/built_from.gd", "res://scripts/spots.gd", "res://scripts/features.gd", "res://scripts/course.gd"])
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
	# heights.exr holds engine heights (pipeline config.engine_y): import at scale 1.
	terrain.data.import_images(images, Vector3(ip[0], 0, ip[2]), 0.0, 1.0)
	heights = null
	color = null
	print("terrain imported: %d regions, %.1fs" % [terrain.data.get_region_count(), (Time.get_ticks_msec() - t0) / 1000.0])
	DirAccess.make_dir_recursive_absolute("res://terrain_data")
	terrain.data.save_directory("res://terrain_data")
	terrain.data_directory = "res://terrain_data"
	print("terrain saved %.1fs" % ((Time.get_ticks_msec() - t0) / 1000.0))

	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	# The light shines along its -Z: pitch down by the altitude, yaw 180 - azimuth.
	var alt_az: Array = m.sun_altitude_azimuth_deg
	sun.rotation_degrees = Vector3(-alt_az[0], 180.0 - alt_az[1], 0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 3000.0
	_add(root, sun)

	var env := WorldEnvironment.new()
	env.name = "Environment"
	env.environment = load("res://assets/environment.tres")
	_add(root, env)

	var sound := MeshInstance3D.new()
	sound.name = "PugetSound"
	var plane := PlaneMesh.new()
	plane.size = Vector2(400000, 400000)  # out past the backdrop mountains
	sound.mesh = plane
	sound.position = Vector3(0, m.puget_sound_level, 0)
	_add(root, sound)
	# Water a rider planes on (scripts/rider.gd): the Sound as a plane, and the meshes of the
	# manifest's skim_water glbs (the lakes, Colman Pool), on their own collision layer.
	var sound_body := StaticBody3D.new()
	sound_body.name = "PugetSoundWater"
	var plane_shape := CollisionShape3D.new()
	plane_shape.shape = WorldBoundaryShape3D.new()
	sound_body.add_child(plane_shape)
	sound_body.position = sound.position
	_add(root, sound_body)
	_water_body(sound_body)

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
	var skim: Array = m.get("skim_water", [])
	var skim_bodies := Node3D.new()  # beside the glbs: a node added inside an instanced glb is not saved
	skim_bodies.name = "SkimWater"
	_add(root, skim_bodies)
	for path in m.extras:
		var inst: Node3D = load(path).instantiate()
		inst.name = path.get_file().get_basename()
		_add(extras, inst)
		if path in skim:
			inst.add_to_group("water", true)
			for mi: MeshInstance3D in inst.find_children("*", "MeshInstance3D", true, false):
				var body := StaticBody3D.new()
				body.name = "%s_%s" % [inst.name, mi.name]
				var cs := CollisionShape3D.new()
				cs.shape = mi.mesh.create_trimesh_shape()
				body.add_child(cs)
				_add(skim_bodies, body)
				body.global_transform = mi.global_transform
				_water_body(body)

	# Trees: one MultiMesh per 1 km tile and kind (t_* conifers, d_* bare deciduous), saved as
	# its own binary resource so the scene file stays small. The buffers come straight from
	# pipeline/treekit.py.
	var trees := Node3D.new()
	trees.name = "Trees"
	_add(root, trees)
	var kinds: Dictionary = m.trees.kinds if m.trees.has("kinds") else {"conifer": m.trees}
	var n_tiles := 0
	for kind in kinds:
		var tree_scene: Node = load(kinds[kind].mesh).instantiate()
		var tree_mesh: Mesh = (tree_scene.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
		tree_scene.free()
		for t in kinds[kind].tiles:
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
			n_tiles += 1
	# Trunk collision, streamed around the camera at run time (scripts/tree_collision.gd).
	if m.trees.has("collision"):
		var col: Dictionary = m.trees.collision
		var tc := Node3D.new()
		tc.name = "TreeCollision"
		tc.set_script(load("res://scripts/tree_collision.gd"))
		tc.data_dir = col.dir
		tc.origin_xz = Vector2(col.origin_xz[0], col.origin_xz[1])
		tc.tile_m = m.trees.tile_m
		tc.cell_m = col.cell_m
		_add(root, tc)
	print("%d trees in %d tiles, %.1fs" % [m.trees.count, n_tiles, (Time.get_ticks_msec() - t0) / 1000.0])

	# Built features (pipeline/features.py, scripts/features.gd): a course that rides over one is lifted
	# onto it, and the event courses on them (kind "event") follow the hand-picked runs in the picker.
	var fj := Features.load_data()
	var runs := Features.runs_of(m.courses)
	var courses := Node3D.new()
	courses.name = "Courses"
	_add(root, courses)
	for c in m.courses:
		var p := Path3D.new()
		p.name = String(c.name).validate_node_name()
		p.curve = Curve3D.new()
		var pts := PackedVector3Array()
		for pt in c.points:
			pts.append(Vector3(pt[0], pt[1], pt[2]))
		if not fj.is_empty():
			pts = Features.lift(pts, fj, runs, c.name if c.get("kind", "") == "hand-picked" else "")
		for q in pts:
			p.curve.add_point(q)
		p.set_meta("title", c.name)
		p.set_meta("kind", c.get("kind", "fall line"))
		p.set_meta("about", c.get("about", ""))
		p.set_meta("drop_m", c.drop_m)
		p.set_meta("length_m", c.length_m)
		p.set_meta("skim_m", c.get("skim_m", []))
		_add(courses, p)
	for i in fj.get("courses", []).size():
		var c: Dictionary = fj.courses[i]
		var p := Path3D.new()
		p.name = String(c.name).validate_node_name()
		p.curve = Curve3D.new()
		var pts := Features.course_points(c, fj, runs)
		var plan := 0.0
		for j in pts.size():
			p.curve.add_point(pts[j])
			if j > 0:
				plan += Vector2(pts[j].x - pts[j - 1].x, pts[j].z - pts[j - 1].z).length()
		p.set_meta("title", c.name)
		p.set_meta("kind", "event")
		p.set_meta("event", c.event)
		p.set_meta("about", "%s on %s" % [c.event.capitalize(), c.get("run", "Lumen Field")])
		p.set_meta("drop_m", snappedf(pts[0].y - pts[pts.size() - 1].y, 0.1))
		p.set_meta("length_m", snappedf(plan, 0.1))
		p.set_meta("skim_m", [])
		_add(courses, p)
		courses.move_child(p, i)
	print("%d courses, %d event courses, %.1fs" % [m.courses.size(), fj.get("courses", []).size(),
			(Time.get_ticks_msec() - t0) / 1000.0])

	# Street spots (pipeline/56_street_spots.py), placed on the terrain's heights and saved as
	# their own binary scene (scripts/spots.gd).
	var spots_json := Spots.data_path()
	if FileAccess.file_exists(spots_json):
		var sj: Dictionary = Spots.load_data()
		var built: Dictionary = Spots.build(sj.spots, terrain.data, m.courses)
		var packed := PackedScene.new()
		packed.pack(built.node)
		built.node.free()
		DirAccess.make_dir_recursive_absolute("res://assets/spots")
		ResourceSaver.save(packed, "res://assets/spots/spots.scn", ResourceSaver.FLAG_COMPRESS)
		_add(root, load("res://assets/spots/spots.scn").instantiate())
		var f := FileAccess.open("res://spots_out.json", FileAccess.WRITE)
		f.store_string(JSON.stringify(built.report, " "))
		f.close()
		print("street spots placed %s, unrideable %s (by the exaggeration %s), %d cut back from runs, %.1fs" % [
				built.report.placed, built.report.unrideable, built.report.unrideable_by_exaggeration,
				built.report.cut.size(), (Time.get_ticks_msec() - t0) / 1000.0])
	else:
		print("no %s: street spots left out (run pipeline/56_street_spots.py)" % spots_json)

	# The built features, saved as their own binary scene like the spots.
	if not fj.is_empty():
		var built: Dictionary = Features.build(fj, terrain.data, m.courses)
		var packed := PackedScene.new()
		packed.pack(built.node)
		built.node.free()
		DirAccess.make_dir_recursive_absolute("res://assets/features")
		ResourceSaver.save(packed, "res://assets/features/features.scn", ResourceSaver.FLAG_COMPRESS)
		_add(root, load("res://assets/features/features.scn").instantiate())
		print("features built: %d (%d triangles), %.1fs" % [built.report.built.size(), built.report.faces,
				(Time.get_ticks_msec() - t0) / 1000.0])
	else:
		print("no %s: built features left out (run pipeline/features.py)" % Features.data_path())

	# The game: run picker, rider, chase camera and HUD, built at run time (scripts/ride.gd).
	var ride := Node.new()
	ride.name = "Ride"
	ride.set_script(load("res://scripts/ride.gd"))
	_add(root, ride)

	var cam := Camera3D.new()
	cam.name = "Camera"
	cam.far = 300000.0  # Mount Baker is 130 km out; Forward+ uses reverse-Z depth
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
	root.set_meta("tower_scale", m.tower_scale)
	root.set_meta("aoi_godot", m.aoi_godot)
	root.set_meta("built_from", built_from)
	var scene := PackedScene.new()
	var err := scene.pack(root)
	err = max(err, ResourceSaver.save(scene, "res://seattle.tscn"))
	print("seattle.tscn saved (err %d), total %.1fs" % [err, (Time.get_ticks_msec() - t0) / 1000.0])
	quit(err)


## On the water layer only (rider.gd WATER_LAYER), colliding with nothing itself.
func _water_body(body: StaticBody3D) -> void:
	body.collision_layer = 4
	body.collision_mask = 0
	for c in body.get_children():
		c.owner = body.owner


func _add(parent: Node, child: Node) -> void:
	parent.add_child(child)
	child.owner = parent.owner if parent.owner else parent
