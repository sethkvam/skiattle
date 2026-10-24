# What Seattle's ground would cost at its 1 m master spacing instead of the engine's 2 m: disk, load time
# and memory of Terrain3D regions, measured on an 8 x 8 km block cut by tools/terrain_block.py. Frame
# time is tools/bench.gd's (-- --terrain <dir> --spacing 1), on a display.
#   .tools/env/bin/python tools/terrain_block.py <block>
#   godot --headless --path game --script res://tools/bench_terrain.gd -- import <block>     # writes <block>/terrain_2m, terrain_1m
#   godot --headless --path game --script res://tools/bench_terrain.gd -- load <dir> <spacing>
# Run each load in its own process, so its memory starts clean. Headless, Terrain3D keeps its maps in
# memory but the dummy renderer makes no GPU copies; the report adds what those would take.
extends SceneTree


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() >= 2 and args[0] == "import":
		for s in [2, 1]:
			await _import(args[1], s)
		quit(0)
	elif args.size() >= 3 and args[0] == "load":
		await _load(args[1], float(args[2]))
		quit(0)
	else:
		push_error("usage: -- import <block_dir> | -- load <terrain_dir> <spacing>")
		quit(1)


func _new_terrain(spacing: float) -> Terrain3D:
	var t := Terrain3D.new()
	get_root().add_child(t)
	await process_frame  # Terrain3D resets region size and spacing set before its first frame (build_scene.gd)
	t.region_size = Terrain3D.SIZE_1024
	t.vertex_spacing = spacing
	return t


func _import(block: String, spacing: int) -> void:
	var t0 := Time.get_ticks_msec()
	var b: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(block.path_join("block.json")))
	var t := await _new_terrain(spacing)
	var images: Array[Image] = [Terrain3DUtil.load_image(block.path_join("heights_%dm.exr" % spacing), ResourceLoader.CACHE_MODE_IGNORE),
			null, Terrain3DUtil.load_image(block.path_join("color_%dm.png" % spacing), ResourceLoader.CACHE_MODE_IGNORE)]
	var ip: Array = b.import_position
	t.data.import_images(images, Vector3(ip[0], 0, ip[2]), 0.0, 1.0)
	images.clear()
	var dir := block.path_join("terrain_%dm" % spacing)
	DirAccess.make_dir_recursive_absolute(dir)
	t.data.save_directory(dir)
	print("import %d m: %d regions, saved to %s in %.1fs" % [spacing, t.data.get_region_count(), dir,
			(Time.get_ticks_msec() - t0) / 1000.0])
	t.queue_free()
	await process_frame


func _load(dir: String, spacing: float) -> void:
	var path := ProjectSettings.globalize_path(dir)
	var files := DirAccess.get_files_at(dir)
	var bytes := 0
	for f in files:
		if f.ends_with(".res"):
			var fa := FileAccess.open(dir.path_join(f), FileAccess.READ)
			bytes += fa.get_length()
	var t := await _new_terrain(spacing)
	var mem0 := OS.get_static_memory_usage()
	var t0 := Time.get_ticks_usec()
	t.data_directory = dir
	var regions := t.data.get_region_count()
	var t1 := Time.get_ticks_usec()
	await process_frame
	var mem1 := OS.get_static_memory_usage()
	var samples := regions * 1024 * 1024
	# GPU: Terrain3D's height and control maps (32-bit float each) and colour map (RGBA8 with mipmaps).
	var gpu_mb := samples * (4.0 + 4.0 + 4.0 * 4.0 / 3.0) / 1048576.0
	var probe := t.data.get_height(Vector3(-2158.0, 0.0, -3695.0))  # Kerry Park
	var km2 := regions * pow(1024.0 * spacing / 1000.0, 2)
	print(JSON.stringify({"dir": path, "spacing_m": spacing, "regions": regions, "km2": km2, "disk_mb": bytes / 1048576.0,
			"load_s": (t1 - t0) / 1e6, "ram_mb": (mem1 - mem0) / 1048576.0, "gpu_mb_estimate": gpu_mb,
			"kerry_park_height": probe}))
